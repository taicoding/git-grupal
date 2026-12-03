/*
  Sustituye dbo.NOMBRE_TABLA por la tabla fuente. Los l?mites son inclusivos.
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
    SELECT @FechaFin AS fecha_corte, @FechaInicio AS fecha_inicio
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM trx
    WHERE cod_cli IS NOT NULL AND fecha <= @FechaFin
),
ventana AS (
    SELECT t.cod_cli, t.tipo_transaccion, t.banco_destino, t.monto_abs
    FROM trx AS t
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
