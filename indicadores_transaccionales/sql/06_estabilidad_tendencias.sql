/*
  Sustituye dbo.NOMBRE_TABLA por la tabla fuente. Los limites son inclusivos.
  Ajusta @FechaInicio y @FechaFin antes de ejecutar este script en SQL Server.
  No crea objetos: devuelve el resultado agregado de este grupo.
*/
DECLARE @FechaInicio date = '2025-01-01';
DECLARE @FechaFin date = '2025-03-31';
IF @FechaInicio > @FechaFin
    THROW 50001, 'FechaInicio debe ser menor o igual que FechaFin.', 1;

;WITH trx AS (
    SELECT
        cod_cli,
        num_trx,
        tipo_transaccion,
        TRY_CONVERT(decimal(19, 4), monto) AS monto,
        ABS(COALESCE(
            TRY_CONVERT(decimal(19, 4), monto_abs),
            TRY_CONVERT(decimal(19, 4), monto)
        )) AS monto_abs,
        TRY_CONVERT(date, CONVERT(varchar(8), fecha, 112), 112) AS fecha,
        CASE
            WHEN TRY_CONVERT(decimal(19, 4), monto) > 0 THEN 'C'
            WHEN TRY_CONVERT(decimal(19, 4), monto) < 0 THEN 'D'
            WHEN UPPER(LTRIM(RTRIM(tipo_movimiento))) IN ('C', 'D')
                THEN UPPER(LTRIM(RTRIM(tipo_movimiento)))
            ELSE NULL
        END AS tipo_movimiento,
        banco_destino,
        glosa
    FROM dbo.NOMBRE_TABLA
),
periodo AS (
    SELECT
        @FechaFin AS fecha_corte,
        @FechaInicio AS fecha_inicio,
        DATEDIFF(day, @FechaInicio, @FechaFin) + 1 AS dias_ventana
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM trx
    WHERE cod_cli IS NOT NULL AND fecha <= @FechaFin
),
bins AS (
    SELECT
        v.bin,
        DATEADD(day, (p.dias_ventana * v.bin) / 3, p.fecha_inicio) AS inicio_bin,
        CASE
            WHEN v.bin = 2 THEN DATEADD(day, p.dias_ventana, p.fecha_inicio)
            ELSE DATEADD(day, (p.dias_ventana * (v.bin + 1)) / 3, p.fecha_inicio)
        END AS fin_bin
    FROM periodo AS p
    CROSS JOIN (VALUES (0), (1), (2)) AS v(bin)
),
cliente_bin AS (
    SELECT
        c.cod_cli,
        b.bin,
        COUNT(t.cod_cli) AS trx,
        SUM(COALESCE(t.monto_abs, 0)) AS monto_abs
    FROM cohorte AS c
    CROSS JOIN bins AS b
    LEFT JOIN trx AS t
        ON t.cod_cli = c.cod_cli
        AND t.fecha >= b.inicio_bin
        AND t.fecha < b.fin_bin
    GROUP BY c.cod_cli, b.bin
),
resumen AS (
    SELECT
        cod_cli,
        AVG(CONVERT(float, trx)) AS trx_promedio_bin,
        STDEV(CONVERT(float, trx)) AS trx_desviacion_bin,
        AVG(CONVERT(float, monto_abs)) AS monto_promedio_bin,
        STDEV(CONVERT(float, monto_abs)) AS monto_desviacion_bin,
        SUM(CONVERT(float, bin - 1) * trx) / 2.0 AS pendiente_trx_por_mes,
        SUM(CONVERT(float, bin - 1) * monto_abs) / 2.0 AS pendiente_monto_por_mes
    FROM cliente_bin
    GROUP BY cod_cli
)
SELECT
    c.cod_cli,
    COALESCE(r.trx_promedio_bin, 0) AS trx_promedio_bin,
    COALESCE(r.trx_desviacion_bin, 0) AS trx_desviacion_bin,
    COALESCE(r.trx_desviacion_bin / NULLIF(r.trx_promedio_bin, 0), 0) AS trx_cv_bin,
    COALESCE(r.monto_promedio_bin, 0) AS monto_promedio_bin,
    COALESCE(r.monto_desviacion_bin, 0) AS monto_desviacion_bin,
    COALESCE(r.monto_desviacion_bin / NULLIF(r.monto_promedio_bin, 0), 0) AS monto_cv_bin,
    COALESCE(r.pendiente_trx_por_mes, 0) AS tendencia_trx_por_bin,
    COALESCE(r.pendiente_monto_por_mes, 0) AS tendencia_monto_por_bin
FROM cohorte AS c
LEFT JOIN resumen AS r ON r.cod_cli = c.cod_cli;
