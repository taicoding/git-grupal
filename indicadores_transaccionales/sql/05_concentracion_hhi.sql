CREATE OR ALTER VIEW dbo.vw_indicador_concentracion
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
    SELECT t.cod_cli, t.tipo_transaccion, t.banco_destino, t.monto_abs
    FROM dbo.vw_trx_normalizada AS t
    CROSS JOIN periodo AS p
    WHERE t.fecha >= p.fecha_inicio AND t.fecha <= p.fecha_corte
),
categorias AS (
    SELECT
        cod_cli,
        N'TIPO' AS dimension,
        COALESCE(CONVERT(nvarchar(200), tipo_transaccion), N'__SIN_TIPO__') AS categoria,
        COUNT_BIG(*) AS trx,
        SUM(COALESCE(monto_abs, 0)) AS monto
    FROM ventana
    GROUP BY cod_cli, COALESCE(CONVERT(nvarchar(200), tipo_transaccion), N'__SIN_TIPO__')
    UNION ALL
    SELECT
        cod_cli,
        N'BANCO' AS dimension,
        COALESCE(CONVERT(nvarchar(200), banco_destino), N'__SIN_BANCO__') AS categoria,
        COUNT_BIG(*) AS trx,
        SUM(COALESCE(monto_abs, 0)) AS monto
    FROM ventana
    GROUP BY cod_cli, COALESCE(CONVERT(nvarchar(200), banco_destino), N'__SIN_BANCO__')
),
totales AS (
    SELECT cod_cli, dimension, SUM(trx) AS trx_total, SUM(monto) AS monto_total
    FROM categorias
    GROUP BY cod_cli, dimension
),
hhi AS (
    SELECT
        c.cod_cli,
        c.dimension,
        COUNT(*) AS categorias_distintas,
        SUM(POWER(CONVERT(float, c.trx) / NULLIF(t.trx_total, 0), 2)) AS hhi_trx,
        SUM(POWER(CONVERT(float, c.monto) / NULLIF(t.monto_total, 0), 2)) AS hhi_monto
    FROM categorias AS c
    INNER JOIN totales AS t ON t.cod_cli = c.cod_cli AND t.dimension = c.dimension
    GROUP BY c.cod_cli, c.dimension
)
SELECT
    u.cod_cli,
    COALESCE(MAX(CASE WHEN h.dimension = N'TIPO' THEN h.categorias_distintas END), 0)
        AS tipos_concentracion_distintos,
    COALESCE(MAX(CASE WHEN h.dimension = N'TIPO' THEN h.hhi_trx END), 0)
        AS hhi_trx_tipo,
    COALESCE(MAX(CASE WHEN h.dimension = N'TIPO' THEN h.hhi_monto END), 0)
        AS hhi_monto_tipo,
    COALESCE(MAX(CASE WHEN h.dimension = N'BANCO' THEN h.categorias_distintas END), 0)
        AS bancos_concentracion_distintos,
    COALESCE(MAX(CASE WHEN h.dimension = N'BANCO' THEN h.hhi_trx END), 0)
        AS hhi_trx_banco,
    COALESCE(MAX(CASE WHEN h.dimension = N'BANCO' THEN h.hhi_monto END), 0)
        AS hhi_monto_banco
FROM cohorte AS u
LEFT JOIN hhi AS h ON h.cod_cli = u.cod_cli
GROUP BY u.cod_cli;
GO
