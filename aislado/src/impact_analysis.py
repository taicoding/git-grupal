from __future__ import annotations

import os
import re
from datetime import date, timedelta
from pathlib import Path

import mssql_python
import polars as pl
import plotly.express as px
from IPython.display import display


BASE_DIR = Path(__file__).resolve().parents[1]
IDENTIFIER = r"(?:\[[A-Za-z_][A-Za-z0-9_$]*\]|[A-Za-z_][A-Za-z0-9_$]*)"
MAX_TRANSACTION_DATE = date(2026, 12, 7)


def _table_name(value: str, variable_name: str) -> str:
    if not re.fullmatch(IDENTIFIER + r"\." + IDENTIFIER, value):
        raise ValueError(
            f"{variable_name} debe ser un identificador de dos partes, "
            "por ejemplo dbo.Transacciones."
        )
    return value


def _render_sql(
    filename: str,
    dates: dict[str, date],
    table_replacements: dict[str, str],
    data_through: date,
) -> str:
    query = (BASE_DIR / "sql" / filename).read_text(encoding="utf-8")
    for variable, value in dates.items():
        pattern = re.compile(
            rf"(DECLARE\s+@{re.escape(variable)}\s+date\s*=\s*)'[^']+'",
            re.IGNORECASE,
        )
        query, count = pattern.subn(
            lambda match: f"{match.group(1)}'{value.isoformat()}'", query
        )
        if count != 1:
            raise ValueError(
                f"Se esperaba una declaracion de @{variable} en {filename}; "
                f"encontradas: {count}."
            )

    pattern = re.compile(
        r"(DECLARE\s+@FechaDatosHasta\s+date\s*=\s*)'[^']+'",
        re.IGNORECASE,
    )
    query, count = pattern.subn(
        lambda match: f"{match.group(1)}'{data_through.isoformat()}'", query
    )
    if count > 1:
        raise ValueError(f"Declaracion duplicada de @FechaDatosHasta en {filename}.")

    for placeholder, table_name in table_replacements.items():
        query = query.replace(placeholder, table_name)
    if "NOMBRE_TABLA_" in query:
        raise ValueError(f"Falta configurar una tabla fuente para {filename}.")
    return query


def _run_query(connection, query: str) -> pl.DataFrame:
    with connection.cursor() as cursor:
        cursor.execute(query)
        if cursor.description is None:
            raise RuntimeError("La consulta SQL no devolvio un conjunto de resultados.")
        columns = [column[0] for column in cursor.description]
        rows = cursor.fetchall()
    return pl.DataFrame(rows, schema=columns, orient="row", infer_schema_length=None)


def _connect(server: str, database: str, windows_auth: bool, username: str | None,
             password: str | None, trust_certificate: str):
    options = {
        "server": server,
        "database": database,
        "encrypt": "yes",
        "trust_server_certificate": trust_certificate,
    }
    if windows_auth:
        options["trusted_connection"] = "yes"
    else:
        if not username or not password:
            raise ValueError(
                "Define MSSQL_USER y MSSQL_PASSWORD para autenticacion SQL."
            )
        options["uid"] = username
        options["pwd"] = password
    return mssql_python.connect(**options)


def _pct_change(current: float, reference: float) -> float | None:
    return None if reference == 0 else 100 * (current - reference) / reference


def run_pipeline() -> None:
    server = os.getenv("MSSQL_SERVER", "localhost")
    database = os.getenv("MSSQL_DATABASE", "TU_BASE")
    transaction_table = os.getenv("MSSQL_TRX_TABLE")
    balance_table = os.getenv("MSSQL_BALANCE_TABLE")
    windows_auth = os.getenv("MSSQL_USE_WINDOWS_AUTH", "true").lower() in {
        "1", "true", "yes"
    }
    username = os.getenv("MSSQL_USER")
    password = os.getenv("MSSQL_PASSWORD")
    trust_certificate = os.getenv("MSSQL_TRUST_SERVER_CERTIFICATE", "no").lower()

    base_start = date.fromisoformat(os.getenv("MSSQL_BASE_START", "2026-10-31"))
    base_end = date.fromisoformat(os.getenv("MSSQL_BASE_END", "2026-11-05"))
    event_start = date.fromisoformat(os.getenv("MSSQL_EVENT_START", "2026-11-28"))
    event_end = date.fromisoformat(os.getenv("MSSQL_EVENT_END", "2026-12-03"))
    data_through = date.fromisoformat(
        os.getenv("MSSQL_DATA_THROUGH", MAX_TRANSACTION_DATE.isoformat())
    )

    if not transaction_table:
        raise ValueError("Define MSSQL_TRX_TABLE, por ejemplo dbo.Transacciones.")
    transaction_table = _table_name(transaction_table, "MSSQL_TRX_TABLE")
    if balance_table:
        balance_table = _table_name(balance_table, "MSSQL_BALANCE_TABLE")
    if base_start > base_end or event_start > event_end:
        raise ValueError(
            "Las fechas de inicio deben ser anteriores o iguales a las fechas finales."
        )
    if (base_end - base_start) != (event_end - event_start):
        raise ValueError("Referencia e incidente deben tener igual duracion.")
    if data_through < event_end:
        raise ValueError("MSSQL_DATA_THROUGH debe cubrir toda la ventana del incidente.")
    if data_through > MAX_TRANSACTION_DATE:
        raise ValueError(
            "MSSQL_DATA_THROUGH no puede superar 2026-12-07: "
            "no hay transacciones disponibles despues de esa fecha."
        )
    if trust_certificate not in {"yes", "no"}:
        raise ValueError("MSSQL_TRUST_SERVER_CERTIFICATE debe ser yes o no.")

    pre_start = event_start - timedelta(days=30)
    post_end = event_end + timedelta(days=30)
    followup_complete = data_through >= post_end
    post_days_observed = max(0, (min(data_through, post_end) - event_end).days)
    common_dates = {
        "FechaBaseInicio": base_start,
        "FechaBaseFin": base_end,
        "FechaEventoInicio": event_start,
        "FechaEventoFin": event_end,
    }
    transaction_replacement = {
        "dbo.NOMBRE_TABLA_TRANSACCIONES": transaction_table
    }
    daily_query = _render_sql(
        "01_resumen_diario.sql",
        {**common_dates, "FechaPostFin": post_end},
        transaction_replacement,
        data_through,
    )
    cohort_query = _render_sql(
        "02_cohortes_clientes.sql",
        {
            **common_dates,
            "FechaPreInicio": pre_start,
            "FechaPostFin": post_end,
        },
        transaction_replacement,
        data_through,
    )

    connection = _connect(
        server, database, windows_auth, username, password, trust_certificate
    )
    try:
        daily = _run_query(connection, daily_query)
        cohorts = _run_query(connection, cohort_query)
        balances = None
        if balance_table:
            balance_query = _render_sql(
                "03_saldos_clientes.sql",
                {
                    "FechaAntes": event_start - timedelta(days=1),
                    "FechaDespues": event_end,
                    "FechaPreInicio": pre_start,
                },
                {
                    **transaction_replacement,
                    "dbo.NOMBRE_TABLA_SALDOS": balance_table,
                },
                data_through,
            )
            balances = _run_query(connection, balance_query)
    finally:
        connection.close()

    if daily.is_empty():
        raise RuntimeError("La consulta diaria no devolvio datos; revisa fechas y tabla.")

    print(
        f"Referencia: {base_start} a {base_end} | "
        f"Incidente: {event_start} a {event_end}"
    )
    print(
        f"Datos completos hasta: {data_through} | "
        f"Seguimiento posterior observado: {post_days_observed}/30 dias | "
        f"Ventana completa: {followup_complete}"
    )
    print(
        f"Dias analizados: {daily.height} | "
        f"Clientes de cohortes (identificadores no mostrados): {cohorts.height:,}"
    )

    summary = daily.group_by("periodo").agg(
        pl.len().alias("dias"),
        pl.col("trx_total").sum().alias("transacciones"),
        pl.col("trx_total").mean().alias("trx_promedio_diario"),
        pl.col("clientes_activos").mean().alias("clientes_activos_promedio_diario"),
        pl.col("monto_credito").sum().alias("creditos"),
        pl.col("monto_debito").sum().alias("debitos"),
        pl.col("monto_neto").sum().alias("flujo_neto"),
        pl.col("monto_credito").mean().alias("credito_promedio_diario"),
        pl.col("monto_debito").mean().alias("debito_promedio_diario"),
    )
    display(summary.sort("periodo"))
    summary_by_period = {row["periodo"]: row for row in summary.to_dicts()}
    if "referencia" not in summary_by_period or "incidente" not in summary_by_period:
        raise RuntimeError("Faltan datos de referencia o del incidente en el resumen.")

    reference = summary_by_period["referencia"]
    incident = summary_by_period["incidente"]
    changes = []
    for label, column in (
        ("Transacciones promedio/dia", "trx_promedio_diario"),
        ("Clientes activos promedio/dia", "clientes_activos_promedio_diario"),
        ("Creditos promedio/dia", "credito_promedio_diario"),
        ("Debitos promedio/dia", "debito_promedio_diario"),
    ):
        base_value = reference[column]
        event_value = incident[column]
        changes.append(
            {
                "indicador": label,
                "referencia": base_value,
                "incidente": event_value,
                "cambio_absoluto": event_value - base_value,
                "cambio_pct": _pct_change(event_value, base_value),
            }
        )
    display(pl.DataFrame(changes))

    daily_rows = daily.to_dicts()
    px.line(
        daily_rows,
        x="fecha",
        y="trx_total",
        color="periodo",
        title="Transacciones diarias: referencia, incidente y seguimiento",
        labels={"fecha": "Fecha", "trx_total": "Transacciones", "periodo": "Periodo"},
        markers=True,
    ).show()
    px.line(
        daily_rows,
        x="fecha",
        y="clientes_activos",
        color="periodo",
        title="Clientes activos por dia",
        labels={
            "fecha": "Fecha",
            "clientes_activos": "Clientes activos",
            "periodo": "Periodo",
        },
        markers=True,
    ).show()

    if cohorts.is_empty():
        print("No hay filas de clientes en las ventanas consultadas.")
    else:
        previous_users = cohorts.filter(pl.col("trx_pre_30d") > 0)
        previous_count = previous_users.height
        active_reference = cohorts.filter(pl.col("trx_referencia") > 0).height
        active_incident = cohorts.filter(pl.col("trx_incidente") > 0).height
        returned_so_far = previous_users.filter(
            pl.col("trx_post_observado") > 0
        ).height
        cohort_rows = [
            ("Clientes con actividad en 30d previos", previous_count),
            ("Activos en ventana de referencia", active_reference),
            ("Activos durante incidente", active_incident),
            ("Con actividad posterior observada", returned_so_far),
        ]
        if followup_complete:
            cohort_rows.append(
                ("Sin regreso en los 30d posteriores", previous_count - returned_so_far)
            )
        cohort_summary = pl.DataFrame(
            [
                {
                    "indicador": label,
                    "clientes": count,
                    "porcentaje_cohorte_previa": (
                        100 * count / previous_count if previous_count else None
                    ),
                }
                for label, count in cohort_rows
            ]
        )
        display(cohort_summary)
        post_users = cohorts.filter(pl.col("trx_post_observado") > 0).height
        print(
            f"Clientes con actividad posterior observada hasta {data_through} "
            f"({post_days_observed}/30 dias): {post_users:,}"
        )
        if not followup_complete:
            print(
                f"Seguimiento incompleto: faltan datos completos hasta {post_end}. "
                "No se reporta abandono."
            )
        else:
            print(
                "La falta de transacciones es una senal de no retorno, "
                "no una prueba causal de abandono."
            )
        display(
            previous_users.select(
                pl.col("credito_pre_30d").mean().alias("credito_promedio_pre_30d"),
                pl.col("debito_pre_30d").mean().alias("debito_promedio_pre_30d"),
                pl.col("credito_post_observado")
                .mean()
                .alias("credito_promedio_post_observado"),
                pl.col("debito_post_observado")
                .mean()
                .alias("debito_promedio_post_observado"),
            )
        )

    if balances is None:
        print(
            "No se configuro MSSQL_BALANCE_TABLE; no es posible medir saldos "
            "agotados con transacciones solamente."
        )
    else:
        valid_balance = balances.filter(
            pl.col("saldo_antes").is_not_null()
            & pl.col("saldo_despues").is_not_null()
        )
        depleted = valid_balance.filter(pl.col("saldo_agotado") == 1).height
        comparable = valid_balance.height
        at_risk = valid_balance.filter(pl.col("saldo_antes") > 0.01).height
        print(f"Clientes con ambos snapshots: {comparable:,}")
        print(f"Clientes con saldo positivo previo (denominador): {at_risk:,}")
        print(
            "Saldo positivo antes y cero/casi cero al cierre del incidente: "
            f"{depleted:,}"
        )
        if at_risk:
            print(
                f"Porcentaje de clientes con saldo positivo previo: "
                f"{100 * depleted / at_risk:.2f}%"
            )
        else:
            print("No hay clientes con saldo positivo previo para calcular la tasa.")
        if comparable:
            display(
                valid_balance.select(
                    pl.col("saldo_antes").mean().alias("saldo_promedio_antes"),
                    pl.col("saldo_despues").mean().alias("saldo_promedio_despues"),
                )
            )
