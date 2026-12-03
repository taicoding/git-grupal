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
    SELECT @FechaFin AS fecha_corte, @FechaInicio AS fecha_inicio
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM trx
    WHERE cod_cli IS NOT NULL AND fecha <= @FechaFin
),
ventana AS (
    SELECT t.cod_cli, t.monto, t.monto_abs, t.tipo_movimiento
    FROM trx AS t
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
