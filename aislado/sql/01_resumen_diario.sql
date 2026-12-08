/*
  Resumen diario de transacciones por periodo. Solo lectura.
  La tabla y las fechas se completan desde el notebook.
*/
DECLARE @FechaBaseInicio date = '2026-10-31';
DECLARE @FechaBaseFin date = '2026-11-05';
DECLARE @FechaEventoInicio date = '2026-11-28';
DECLARE @FechaEventoFin date = '2026-12-03';
DECLARE @FechaPostFin date = '2027-01-02';
DECLARE @FechaDatosHasta date = '2026-12-07';
DECLARE @FechaMaximaDatos date = '2026-12-07';

IF @FechaBaseInicio > @FechaBaseFin OR @FechaEventoInicio > @FechaEventoFin
    THROW 50001, 'Las fechas de inicio deben ser menores o iguales a las fechas de fin.', 1;
IF @FechaDatosHasta < @FechaEventoFin
    THROW 50004, 'Los datos deben cubrir toda la ventana del incidente.', 1;
IF @FechaDatosHasta > @FechaMaximaDatos
    THROW 50005, 'No hay transacciones disponibles despues del 7 de diciembre de 2026.', 1;
IF DATEDIFF(day, @FechaBaseInicio, @FechaBaseFin)
    <> DATEDIFF(day, @FechaEventoInicio, @FechaEventoFin)
    THROW 50002, 'La referencia y el incidente deben tener igual duracion.', 1;
IF @FechaPostFin <= @FechaEventoFin
    THROW 50003, 'La fecha final de seguimiento debe ser posterior al incidente.', 1;

;WITH periodos AS (
    SELECT 'referencia' AS periodo, @FechaBaseInicio AS inicio, @FechaBaseFin AS fin
    UNION ALL
    SELECT 'incidente', @FechaEventoInicio, @FechaEventoFin
    UNION ALL
    SELECT 'seguimiento_observado', DATEADD(day, 1, @FechaEventoFin),
        CASE WHEN @FechaDatosHasta < @FechaPostFin THEN @FechaDatosHasta ELSE @FechaPostFin END
    WHERE @FechaDatosHasta > @FechaEventoFin
),
rango AS (
    SELECT MIN(inicio) AS inicio, MAX(fin) AS fin
    FROM periodos
),
calendario AS (
    SELECT inicio AS fecha FROM rango
    UNION ALL
    SELECT DATEADD(day, 1, fecha)
    FROM calendario
    CROSS JOIN rango
    WHERE fecha < rango.fin
),
trx AS (
    SELECT
        cod_cli,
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
        END AS tipo_movimiento
    FROM dbo.NOMBRE_TABLA_TRANSACCIONES
),
diario AS (
    SELECT
        t.fecha,
        COUNT_BIG(*) AS trx_total,
        COUNT(DISTINCT t.cod_cli) AS clientes_activos,
        SUM(CASE WHEN t.tipo_movimiento = 'C' THEN COALESCE(t.monto_abs, 0) ELSE 0 END)
            AS monto_credito,
        SUM(CASE WHEN t.tipo_movimiento = 'D' THEN COALESCE(t.monto_abs, 0) ELSE 0 END)
            AS monto_debito,
        SUM(COALESCE(t.monto, 0)) AS monto_neto
    FROM trx AS t
    CROSS JOIN rango AS r
    WHERE t.fecha BETWEEN r.inicio AND r.fin
      AND t.fecha <= @FechaDatosHasta
    GROUP BY t.fecha
)
SELECT
    p.periodo,
    c.fecha,
    COALESCE(d.trx_total, 0) AS trx_total,
    COALESCE(d.clientes_activos, 0) AS clientes_activos,
    COALESCE(d.monto_credito, 0) AS monto_credito,
    COALESCE(d.monto_debito, 0) AS monto_debito,
    COALESCE(d.monto_neto, 0) AS monto_neto
FROM calendario AS c
INNER JOIN periodos AS p ON c.fecha BETWEEN p.inicio AND p.fin
LEFT JOIN diario AS d ON d.fecha = c.fecha
ORDER BY c.fecha
OPTION (MAXRECURSION 1000);
