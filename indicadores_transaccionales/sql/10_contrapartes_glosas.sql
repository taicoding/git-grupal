CREATE OR ALTER VIEW dbo.vw_indicador_contrapartes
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
    SELECT
        t.cod_cli,
        t.banco_destino,
        t.monto_abs,
        NULLIF(LEN(LTRIM(RTRIM(CONVERT(nvarchar(max), t.glosa)))), 0) AS glosa_largo
    FROM dbo.vw_trx_normalizada AS t
    CROSS JOIN periodo AS p
    WHERE t.fecha >= p.fecha_inicio AND t.fecha <= p.fecha_corte
),
por_banco AS (
    SELECT
        cod_cli,
        COALESCE(CONVERT(nvarchar(200), banco_destino), N'__SIN_BANCO__') AS banco,
        COUNT_BIG(*) AS trx_banco,
        SUM(COALESCE(monto_abs, 0)) AS monto_banco
    FROM ventana
    GROUP BY cod_cli, COALESCE(CONVERT(nvarchar(200), banco_destino), N'__SIN_BANCO__')
),
totales_banco AS (
    SELECT
        cod_cli,
        SUM(trx_banco) AS trx_total,
        SUM(monto_banco) AS monto_total
    FROM por_banco
    GROUP BY cod_cli
),
componentes_banco AS (
    SELECT
        b.cod_cli,
        COUNT(*) OVER (PARTITION BY b.cod_cli) AS bancos_distintos,
        POWER(CONVERT(float, b.trx_banco) / NULLIF(t.trx_total, 0), 2) AS hhi_trx_componente,
        POWER(CONVERT(float, b.monto_banco) / NULLIF(t.monto_total, 0), 2) AS hhi_monto_componente
    FROM por_banco AS b
    INNER JOIN totales_banco AS t ON t.cod_cli = b.cod_cli
),
resumen_banco AS (
    SELECT
        cod_cli,
        MAX(bancos_distintos) AS bancos_distintos,
        SUM(hhi_trx_componente) AS hhi_trx_banco,
        SUM(hhi_monto_componente) AS hhi_monto_banco
    FROM componentes_banco
    GROUP BY cod_cli
),
glosas AS (
    SELECT
        cod_cli,
        COUNT_BIG(*) AS trx_total,
        COUNT(glosa_largo) AS trx_con_glosa,
        AVG(CONVERT(float, glosa_largo)) AS longitud_glosa_promedio,
        MAX(glosa_largo) AS longitud_glosa_maxima,
        STDEV(CONVERT(float, glosa_largo)) AS longitud_glosa_desviacion
    FROM ventana
    GROUP BY cod_cli
),
resumen_glosa AS (
    SELECT
        cod_cli,
        MAX(trx_total) AS trx_total,
        MAX(trx_con_glosa) AS trx_con_glosa,
        MAX(longitud_glosa_promedio) AS longitud_glosa_promedio,
        MAX(longitud_glosa_maxima) AS longitud_glosa_maxima,
        MAX(longitud_glosa_desviacion) AS longitud_glosa_desviacion
    FROM glosas
    GROUP BY cod_cli
)
SELECT
    c.cod_cli,
    COALESCE(b.bancos_distintos, 0) AS bancos_destino_distintos,
    COALESCE(b.hhi_trx_banco, 0) AS hhi_trx_banco,
    COALESCE(b.hhi_monto_banco, 0) AS hhi_monto_banco,
    COALESCE(CONVERT(float, g.trx_con_glosa) / NULLIF(g.trx_total, 0), 0)
        AS proporcion_trx_con_glosa,
    g.longitud_glosa_promedio,
    COALESCE(g.longitud_glosa_maxima, 0) AS longitud_glosa_maxima,
    g.longitud_glosa_desviacion
FROM cohorte AS c
LEFT JOIN resumen_banco AS b ON b.cod_cli = c.cod_cli
LEFT JOIN resumen_glosa AS g ON g.cod_cli = c.cod_cli;
GO
