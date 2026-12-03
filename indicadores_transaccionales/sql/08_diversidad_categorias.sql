CREATE OR ALTER VIEW dbo.vw_indicador_diversidad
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
    SELECT t.cod_cli, t.tipo_transaccion
    FROM dbo.vw_trx_normalizada AS t
    CROSS JOIN periodo AS p
    WHERE t.fecha >= p.fecha_inicio AND t.fecha <= p.fecha_corte
),
por_tipo AS (
    SELECT
        cod_cli,
        COALESCE(CONVERT(nvarchar(200), tipo_transaccion), N'__SIN_TIPO__') AS tipo,
        COUNT_BIG(*) AS trx_tipo
    FROM ventana
    GROUP BY cod_cli, COALESCE(CONVERT(nvarchar(200), tipo_transaccion), N'__SIN_TIPO__')
),
totales AS (
    SELECT
        cod_cli,
        COUNT(*) AS tipos_distintos,
        SUM(trx_tipo) AS trx_total
    FROM por_tipo
    GROUP BY cod_cli
),
componentes AS (
    SELECT
        p.cod_cli,
        CASE WHEN p.trx_tipo > 1 THEN p.trx_tipo ELSE 0 END AS trx_en_tipos_recurrentes,
        -1.0 * (CONVERT(float, p.trx_tipo) / NULLIF(t.trx_total, 0))
            * LOG(CONVERT(float, p.trx_tipo) / NULLIF(t.trx_total, 0)) AS entropia_tipo
    FROM por_tipo AS p
    INNER JOIN totales AS t ON t.cod_cli = p.cod_cli
),
cliente AS (
    SELECT
        t.cod_cli,
        t.tipos_distintos,
        t.trx_total,
        SUM(c.trx_en_tipos_recurrentes) AS trx_en_tipos_recurrentes,
        SUM(c.entropia_tipo) AS entropia_tipo
    FROM totales AS t
    INNER JOIN componentes AS c ON c.cod_cli = t.cod_cli
    GROUP BY t.cod_cli, t.tipos_distintos, t.trx_total
)
SELECT
    c.cod_cli,
    COALESCE(r.tipos_distintos, 0) AS tipos_transaccion_distintos,
    COALESCE(r.entropia_tipo, 0) AS entropia_transaccion,
    CASE
        WHEN r.tipos_distintos > 1
            THEN r.entropia_tipo / NULLIF(LOG(CONVERT(float, r.tipos_distintos)), 0)
        ELSE 0
    END AS entropia_transaccion_normalizada,
    COALESCE(CONVERT(float, r.trx_en_tipos_recurrentes) / NULLIF(r.trx_total, 0), 0)
        AS proporcion_trx_en_tipos_recurrentes
FROM cohorte AS c
LEFT JOIN cliente AS r ON r.cod_cli = c.cod_cli;
GO
