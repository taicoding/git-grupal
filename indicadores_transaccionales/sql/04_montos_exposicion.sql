CREATE OR ALTER VIEW dbo.vw_indicador_montos
AS
WITH periodo AS (
    SELECT fecha_corte, fecha_inicio FROM dbo.vw_periodo_analisis
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM dbo.vw_trx_normalizada
    WHERE cod_cli IS NOT NULL
),
ventana AS (
    SELECT t.cod_cli, t.monto, t.monto_abs, t.tipo_movimiento
    FROM dbo.vw_trx_normalizada AS t
    CROSS JOIN periodo AS p
    WHERE t.fecha >= p.fecha_inicio AND t.fecha <= p.fecha_corte
),
agregado AS (
    SELECT
        cod_cli,
        COUNT_BIG(*) AS trx,
        SUM(CASE WHEN tipo_movimiento = 'C' THEN COALESCE(monto_abs, 0) ELSE 0 END) AS monto_credito,
        SUM(CASE WHEN tipo_movimiento = 'D' THEN COALESCE(monto_abs, 0) ELSE 0 END) AS monto_debito,
        SUM(COALESCE(monto, 0)) AS monto_neto,
        AVG(CONVERT(float, monto_abs)) AS monto_abs_promedio,
        MAX(monto_abs) AS monto_abs_maximo,
        STDEV(CONVERT(float, monto_abs)) AS monto_abs_desviacion
    FROM ventana
    GROUP BY cod_cli
),
medianas AS (
    SELECT DISTINCT
        cod_cli,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY monto_abs)
            OVER (PARTITION BY cod_cli) AS monto_abs_mediano
    FROM ventana
    WHERE monto_abs IS NOT NULL
)
SELECT
    c.cod_cli,
    COALESCE(a.trx, 0) AS trx_montos,
    COALESCE(a.monto_credito, 0) AS monto_credito_total,
    COALESCE(a.monto_debito, 0) AS monto_debito_total,
    COALESCE(a.monto_neto, 0) AS monto_neto,
    a.monto_abs_promedio,
    m.monto_abs_mediano,
    COALESCE(a.monto_abs_maximo, 0) AS monto_abs_maximo,
    a.monto_abs_desviacion,
    CONVERT(float, a.monto_credito) / NULLIF(a.monto_debito, 0) AS razon_credito_debito
FROM cohorte AS c
LEFT JOIN agregado AS a ON a.cod_cli = c.cod_cli
LEFT JOIN medianas AS m ON m.cod_cli = c.cod_cli;
GO
