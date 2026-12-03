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
    SELECT
        t.cod_cli,
        t.fecha,
        DATEDIFF(day, CONVERT(date, '19000101', 112), t.fecha) % 7 AS dia_semana
    FROM trx AS t
    CROSS JOIN periodo AS p
    WHERE t.fecha >= p.fecha_inicio AND t.fecha <= p.fecha_corte
),
agregado AS (
    SELECT
        cod_cli,
        COUNT_BIG(*) AS trx_total,
        SUM(CASE WHEN dia_semana >= 5 THEN 1 ELSE 0 END) AS trx_fin_semana,
        COUNT(DISTINCT CASE WHEN dia_semana < 5 THEN dia_semana END) AS dias_semana_activos
    FROM ventana
    GROUP BY cod_cli
),
por_dia AS (
    SELECT cod_cli, dia_semana, COUNT_BIG(*) AS trx_dia
    FROM ventana
    GROUP BY cod_cli, dia_semana
),
totales_dia AS (
    SELECT cod_cli, SUM(trx_dia) AS trx_total
    FROM por_dia
    GROUP BY cod_cli
),
entropia AS (
    SELECT
        d.cod_cli,
        -1.0 * (CONVERT(float, d.trx_dia) / NULLIF(t.trx_total, 0))
            * LOG(CONVERT(float, d.trx_dia) / NULLIF(t.trx_total, 0)) AS componente
    FROM por_dia AS d
    INNER JOIN totales_dia AS t ON t.cod_cli = d.cod_cli
),
por_mes AS (
    SELECT cod_cli, DATEFROMPARTS(YEAR(fecha), MONTH(fecha), 1) AS mes, COUNT_BIG(*) AS trx_mes
    FROM ventana
    GROUP BY cod_cli, DATEFROMPARTS(YEAR(fecha), MONTH(fecha), 1)
),
totales_mes AS (
    SELECT cod_cli, SUM(trx_mes) AS trx_total
    FROM por_mes
    GROUP BY cod_cli
),
hhi_componentes AS (
    SELECT
        m.cod_cli,
        POWER(CONVERT(float, m.trx_mes) / NULLIF(t.trx_total, 0), 2) AS componente
    FROM por_mes AS m
    INNER JOIN totales_mes AS t ON t.cod_cli = m.cod_cli
),
resumen_entropia AS (
    SELECT cod_cli, SUM(componente) AS entropia_dia_semana
    FROM entropia
    GROUP BY cod_cli
),
resumen_hhi AS (
    SELECT cod_cli, SUM(componente) AS hhi_conteo_mensual
    FROM hhi_componentes
    GROUP BY cod_cli
)
SELECT
    c.cod_cli,
    COALESCE(a.trx_total, 0) AS trx_total,
    COALESCE(CONVERT(float, a.trx_fin_semana) / NULLIF(a.trx_total, 0), 0)
        AS proporcion_trx_fin_semana,
    COALESCE(a.dias_semana_activos, 0) AS dias_semana_activos,
    COALESCE(e.entropia_dia_semana, 0) AS entropia_dia_semana,
    COALESCE(h.hhi_conteo_mensual, 0) AS hhi_conteo_mensual
FROM cohorte AS c
LEFT JOIN agregado AS a ON a.cod_cli = c.cod_cli
LEFT JOIN resumen_entropia AS e ON e.cod_cli = c.cod_cli
LEFT JOIN resumen_hhi AS h ON h.cod_cli = c.cod_cli;
