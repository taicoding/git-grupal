CREATE OR ALTER VIEW dbo.vw_indicador_recencia
AS
WITH periodo AS (
    SELECT fecha_corte FROM dbo.vw_periodo_analisis
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM dbo.vw_trx_normalizada
    WHERE cod_cli IS NOT NULL
),
historial AS (
    SELECT
        t.cod_cli,
        MIN(t.fecha) AS primera_fecha,
        MAX(t.fecha) AS ultima_fecha
    FROM dbo.vw_trx_normalizada AS t
    CROSS JOIN periodo AS p
    WHERE t.cod_cli IS NOT NULL AND t.fecha <= p.fecha_corte
    GROUP BY t.cod_cli
)
SELECT
    c.cod_cli,
    DATEDIFF(day, h.ultima_fecha, p.fecha_corte) AS dias_desde_ultima_trx,
    DATEDIFF(day, h.primera_fecha, p.fecha_corte) AS antiguedad_observable_dias,
    DATEDIFF(day, h.primera_fecha, h.ultima_fecha) AS intervalo_actividad_dias,
    CONVERT(float, DATEDIFF(day, h.ultima_fecha, p.fecha_corte))
        / NULLIF(DATEDIFF(day, h.primera_fecha, p.fecha_corte) + 1, 0)
        AS proporcion_inactividad
FROM cohorte AS c
CROSS JOIN periodo AS p
LEFT JOIN historial AS h ON h.cod_cli = c.cod_cli;
GO
