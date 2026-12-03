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
    SELECT @FechaFin AS fecha_corte
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM trx
    WHERE cod_cli IS NOT NULL AND fecha <= @FechaFin
),
historial AS (
    SELECT
        t.cod_cli,
        MIN(t.fecha) AS primera_fecha,
        MAX(t.fecha) AS ultima_fecha
    FROM trx AS t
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
