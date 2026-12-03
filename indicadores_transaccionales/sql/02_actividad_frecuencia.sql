CREATE OR ALTER VIEW dbo.vw_indicador_actividad
AS
WITH periodo AS (
    SELECT fecha_corte, fecha_inicio, dias_ventana
    FROM dbo.vw_periodo_analisis
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM dbo.vw_trx_normalizada
    WHERE cod_cli IS NOT NULL
),
ventana AS (
    SELECT t.cod_cli, t.fecha, t.num_trx, t.tipo_transaccion
    FROM dbo.vw_trx_normalizada AS t
    CROSS JOIN periodo AS p
    WHERE t.fecha >= p.fecha_inicio AND t.fecha <= p.fecha_corte
),
ordenadas AS (
    SELECT
        cod_cli,
        fecha,
        LAG(fecha) OVER (PARTITION BY cod_cli ORDER BY fecha, num_trx) AS fecha_anterior
    FROM ventana
),
intervalos AS (
    SELECT cod_cli, AVG(CONVERT(float, DATEDIFF(day, fecha_anterior, fecha))) AS intervalo_promedio_dias
    FROM ordenadas
    WHERE fecha_anterior IS NOT NULL
    GROUP BY cod_cli
),
agregado AS (
    SELECT
        cod_cli,
        COUNT_BIG(*) AS trx_ventana,
        COUNT(DISTINCT fecha) AS dias_activos,
        COUNT(DISTINCT tipo_transaccion) AS tipos_transaccion_distintos
    FROM ventana
    GROUP BY cod_cli
)
SELECT
    c.cod_cli,
    COALESCE(a.trx_ventana, 0) AS trx_ventana,
    COALESCE(a.dias_activos, 0) AS dias_activos,
    COALESCE(a.tipos_transaccion_distintos, 0) AS tipos_transaccion_distintos,
    COALESCE(CONVERT(float, a.trx_ventana) / NULLIF(a.dias_activos, 0), 0)
        AS trx_por_dia_activo,
    COALESCE(CONVERT(float, a.trx_ventana) * 30 / NULLIF(p.dias_ventana, 0), 0)
        AS trx_por_30_dias,
    i.intervalo_promedio_dias
FROM cohorte AS c
CROSS JOIN periodo AS p
LEFT JOIN agregado AS a ON a.cod_cli = c.cod_cli
LEFT JOIN intervalos AS i ON i.cod_cli = c.cod_cli;
GO
