from __future__ import annotations

import re
from typing import Iterable

import mssql_python
import numpy as np
import polars as pl


_SQL_VIEW_PATTERN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)?")


def connect_sql_server(
    server: str,
    database: str,
    *,
    windows_auth: bool,
    username: str | None = None,
    password: str | None = None,
    trust_server_certificate: str = "no",
):
    """Create an mssql-python connection without embedding credentials in source."""
    if trust_server_certificate.lower() not in {"yes", "no"}:
        raise ValueError("trust_server_certificate must be 'yes' or 'no'.")

    options = {
        "server": server,
        "database": database,
        "encrypt": "yes",
        "trust_server_certificate": trust_server_certificate.lower(),
    }
    if windows_auth:
        options["trusted_connection"] = "yes"
    else:
        if not username or not password:
            raise ValueError(
                "MSSQL_USER and MSSQL_PASSWORD are required for SQL authentication."
            )
        options["uid"] = username
        options["pwd"] = password
    return mssql_python.connect(**options)


def load_indicator_view(connection, view_name: str) -> pl.DataFrame:
    """Load one customer-level SQL view into Polars."""
    if not _SQL_VIEW_PATTERN.fullmatch(view_name):
        raise ValueError(f"Invalid SQL view name: {view_name!r}")

    with connection.cursor() as cursor:
        cursor.execute(f"SELECT * FROM {view_name}")
        if cursor.description is None:
            raise RuntimeError(f"SQL view {view_name!r} did not return a result set.")
        columns = [description[0] for description in cursor.description]
        rows = cursor.fetchall()

    return pl.DataFrame(rows, schema=columns, orient="row", infer_schema_length=None)


def _finite_values(data: pl.DataFrame, column: str) -> pl.Series:
    values = data.get_column(column).cast(pl.Float64, strict=False).drop_nulls()
    return values.filter(values.is_finite())


def rank_indicators(
    data: pl.DataFrame,
    id_column: str = "cod_cli",
    max_missing: float = 0.5,
    correlation_threshold: float = 0.92,
) -> tuple[pl.DataFrame, list[str]]:
    """Rank usable indicators by robust relative dispersion and prune redundancy."""
    if data.height == 0:
        raise ValueError("Cannot rank indicators for an empty customer population.")

    rows = []
    feature_columns = [column for column in data.columns if column != id_column]
    for column in feature_columns:
        values = _finite_values(data, column)
        missing = 1.0 - len(values) / data.height
        unique = values.n_unique()
        if len(values) == 0 or missing > max_missing or unique < 2:
            continue
        q25 = values.quantile(0.25, interpolation="linear")
        median = values.quantile(0.5, interpolation="linear")
        q75 = values.quantile(0.75, interpolation="linear")
        iqr = float(q75 - q25)
        score = iqr / (abs(float(median)) + 0.1 * iqr + 1e-12)
        rows.append(
            {
                "indicador": column,
                "n_observaciones": len(values),
                "faltantes_pct": 100 * missing,
                "valores_distintos": unique,
                "mediana": float(median),
                "iqr": iqr,
                "score_separacion": float(score),
            }
        )

    if not rows:
        return (
            pl.DataFrame(
                schema={
                    "indicador": pl.String,
                    "n_observaciones": pl.Int64,
                    "faltantes_pct": pl.Float64,
                    "valores_distintos": pl.UInt32,
                    "mediana": pl.Float64,
                    "iqr": pl.Float64,
                    "score_separacion": pl.Float64,
                    "seleccionado": pl.Boolean,
                }
            ),
            [],
        )

    rows.sort(
        key=lambda row: (row["score_separacion"], row["valores_distintos"]),
        reverse=True,
    )
    selected: list[str] = []
    for row in rows:
        column = row["indicador"]
        if not selected:
            selected.append(column)
            continue

        redundant = False
        for selected_column in selected:
            pair = data.select(
                pl.col(selected_column).cast(pl.Float64, strict=False).alias("left"),
                pl.col(column).cast(pl.Float64, strict=False).alias("right"),
            ).drop_nulls()
            pair = pair.filter(
                pl.col("left").is_finite() & pl.col("right").is_finite()
            )
            if pair.height < 2:
                continue
            correlation = float(
                np.corrcoef(pair["left"].to_numpy(), pair["right"].to_numpy())[0, 1]
            )
            if np.isfinite(correlation) and abs(correlation) >= correlation_threshold:
                redundant = True
                break
        if not redundant:
            selected.append(column)

    selected_set = set(selected)
    for row in rows:
        row["seleccionado"] = row["indicador"] in selected_set
    return pl.DataFrame(rows), selected


def plot_indicator_selection(
    data: pl.DataFrame,
    ranking: pl.DataFrame,
    selected: Iterable[str],
    title: str,
) -> None:
    """Create interactive ranking and distribution charts without customer identifiers."""
    import plotly.graph_objects as go
    from plotly.subplots import make_subplots

    selected = list(selected)
    if ranking.is_empty():
        print("No hay indicadores con variación y calidad suficientes para graficar.")
        return

    top = ranking.head(12).sort("score_separacion")
    figure = make_subplots(
        rows=1,
        cols=2,
        subplot_titles=("Dispersión relativa robusta (top 12)", "Distribución de seleccionados"),
    )
    figure.add_trace(
        go.Bar(
            x=top["score_separacion"].to_list(),
            y=top["indicador"].to_list(),
            orientation="h",
            name="Score",
        ),
        row=1,
        col=1,
    )
    for column in selected[:4]:
        values = _finite_values(data, column)
        if len(values):
            figure.add_trace(
                go.Histogram(
                    x=values.to_list(),
                    name=column,
                    opacity=0.55,
                    nbinsx=25,
                ),
                row=1,
                col=2,
            )
    figure.update_layout(
        title=title,
        barmode="overlay",
        height=520,
        xaxis_title="IQR / (|mediana| + 0.1 × IQR)",
        xaxis2_title="Valor del indicador",
        yaxis_title="Indicador",
        yaxis2_title="Clientes",
    )
    figure.show()
