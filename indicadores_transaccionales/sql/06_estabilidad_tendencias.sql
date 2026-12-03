CREATE OR ALTER VIEW dbo.vw_indicador_estabilidad
AS
WITH periodo AS (
    SELECT fecha_corte, fecha_inicio FROM dbo.vw_periodo_analisis
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM dbo.vw_trx_normalizada
    WHERE cod_cli IS NOT NULL
),
bins AS (
    SELECT
        v.bin,
        DATEADD(month, v.bin - 3, p.fecha_corte) AS inicio_bin,
        CASE
            WHEN v.bin = 2 THEN DATEADD(day, 1, p.fecha_corte)
            ELSE DATEADD(month, v.bin - 2, p.fecha_corte)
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
    LEFT JOIN dbo.vw_trx_normalizada AS t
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
    COALESCE(r.trx_promedio_bin, 0) AS trx_promedio_mes,
    COALESCE(r.trx_desviacion_bin, 0) AS trx_desviacion_mensual,
    COALESCE(r.trx_desviacion_bin / NULLIF(r.trx_promedio_bin, 0), 0) AS trx_cv_mensual,
    COALESCE(r.monto_promedio_bin, 0) AS monto_promedio_bin,
    COALESCE(r.monto_desviacion_bin, 0) AS monto_desviacion_bin,
    COALESCE(r.monto_desviacion_bin / NULLIF(r.monto_promedio_bin, 0), 0) AS monto_cv_bin,
    COALESCE(r.pendiente_trx_por_mes, 0) AS tendencia_trx_por_mes,
    COALESCE(r.pendiente_monto_por_mes, 0) AS tendencia_monto_por_mes
FROM cohorte AS c
LEFT JOIN resumen AS r ON r.cod_cli = c.cod_cli;
GO
