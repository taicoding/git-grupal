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
    SELECT @FechaFin AS fecha_corte, @FechaInicio AS fecha_inicio, DATEDIFF(day, @FechaInicio, @FechaFin) + 1 AS dias_ventana
),
cohorte AS (
    SELECT DISTINCT cod_cli
    FROM trx
    WHERE cod_cli IS NOT NULL AND fecha <= @FechaFin
),
ventana AS (
    SELECT t.cod_cli, t.fecha, t.num_trx, t.tipo_transaccion
    FROM trx AS t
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
