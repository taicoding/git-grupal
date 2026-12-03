CREATE OR ALTER VIEW dbo.vw_indicador_flujos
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
    SELECT t.cod_cli, t.tipo_movimiento, t.monto, t.monto_abs
    FROM dbo.vw_trx_normalizada AS t
    CROSS JOIN periodo AS p
    WHERE t.fecha >= p.fecha_inicio AND t.fecha <= p.fecha_corte
),
agregado AS (
    SELECT
        cod_cli,
        COUNT_BIG(*) AS trx_total,
        SUM(CASE WHEN tipo_movimiento = 'C' THEN 1 ELSE 0 END) AS trx_credito,
        SUM(CASE WHEN tipo_movimiento = 'D' THEN 1 ELSE 0 END) AS trx_debito,
        SUM(CASE WHEN tipo_movimiento = 'C' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS monto_credito,
        SUM(CASE WHEN tipo_movimiento = 'D' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS monto_debito,
        SUM(COALESCE(monto, 0)) AS monto_neto
    FROM ventana
    GROUP BY cod_cli
)
SELECT
    c.cod_cli,
    COALESCE(a.trx_total, 0) AS trx_total,
    COALESCE(a.trx_credito, 0) AS trx_credito,
    COALESCE(a.trx_debito, 0) AS trx_debito,
    COALESCE(a.monto_credito, 0) AS monto_credito,
    COALESCE(a.monto_debito, 0) AS monto_debito,
    COALESCE(a.monto_neto, 0) AS monto_neto,
    CONVERT(float, a.trx_credito) / NULLIF(a.trx_debito, 0) AS razon_trx_credito_debito,
    CONVERT(float, a.monto_credito) / NULLIF(a.monto_debito, 0) AS razon_monto_credito_debito,
    CONVERT(float, a.monto_neto) / NULLIF(a.monto_credito + a.monto_debito, 0)
        AS proporcion_neta_flujo
FROM cohorte AS c
LEFT JOIN agregado AS a ON a.cod_cli = c.cod_cli;
GO
