/*
  Indicadores por cliente para medir cambios de actividad y flujo. Solo lectura.
  Los datos quedan a nivel cliente; no publicar identificadores individuales.
*/
DECLARE @FechaBaseInicio date = '2026-10-31';
DECLARE @FechaBaseFin date = '2026-11-05';
DECLARE @FechaEventoInicio date = '2026-11-28';
DECLARE @FechaEventoFin date = '2026-12-03';
DECLARE @FechaPreInicio date = '2026-10-29';
DECLARE @FechaPostFin date = '2027-01-02';
DECLARE @FechaDatosHasta date = '2026-12-07';
DECLARE @FechaMaximaDatos date = '2026-12-07';

IF @FechaPreInicio >= @FechaEventoInicio OR @FechaPostFin <= @FechaEventoFin
    THROW 50004, 'Las ventanas previa y posterior deben rodear el incidente.', 1;
IF @FechaDatosHasta < @FechaEventoFin
    THROW 50006, 'Los datos deben cubrir toda la ventana del incidente.', 1;
IF @FechaDatosHasta > @FechaMaximaDatos
    THROW 50007, 'No hay transacciones disponibles despues del 7 de diciembre de 2026.', 1;
IF DATEDIFF(day, @FechaBaseInicio, @FechaBaseFin)
    <> DATEDIFF(day, @FechaEventoInicio, @FechaEventoFin)
    THROW 50005, 'La referencia y el incidente deben tener igual duracion.', 1;

;WITH trx AS (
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
agregado AS (
    SELECT
        cod_cli,
        SUM(CASE WHEN fecha BETWEEN @FechaPreInicio AND DATEADD(day, -1, @FechaEventoInicio)
            THEN 1 ELSE 0 END) AS trx_pre_30d,
        SUM(CASE WHEN fecha BETWEEN @FechaBaseInicio AND @FechaBaseFin
            THEN 1 ELSE 0 END) AS trx_referencia,
        SUM(CASE WHEN fecha BETWEEN @FechaEventoInicio AND @FechaEventoFin
            THEN 1 ELSE 0 END) AS trx_incidente,
        SUM(CASE WHEN fecha BETWEEN DATEADD(day, 1, @FechaEventoFin)
                AND CASE WHEN @FechaDatosHasta < @FechaPostFin THEN @FechaDatosHasta ELSE @FechaPostFin END
            THEN 1 ELSE 0 END) AS trx_post_observado,
        COUNT(DISTINCT CASE
            WHEN fecha BETWEEN @FechaPreInicio AND DATEADD(day, -1, @FechaEventoInicio)
                THEN fecha END) AS dias_activos_pre_30d,
        COUNT(DISTINCT CASE
            WHEN fecha BETWEEN @FechaBaseInicio AND @FechaBaseFin
                THEN fecha END) AS dias_activos_referencia,
        COUNT(DISTINCT CASE
            WHEN fecha BETWEEN @FechaEventoInicio AND @FechaEventoFin
                THEN fecha END) AS dias_activos_incidente,
        COUNT(DISTINCT CASE
            WHEN fecha BETWEEN DATEADD(day, 1, @FechaEventoFin)
                AND CASE WHEN @FechaDatosHasta < @FechaPostFin THEN @FechaDatosHasta ELSE @FechaPostFin END
                THEN fecha END) AS dias_activos_post_observados,
        SUM(CASE WHEN fecha BETWEEN @FechaPreInicio AND DATEADD(day, -1, @FechaEventoInicio)
                AND tipo_movimiento = 'C' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS credito_pre_30d,
        SUM(CASE WHEN fecha BETWEEN @FechaPreInicio AND DATEADD(day, -1, @FechaEventoInicio)
                AND tipo_movimiento = 'D' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS debito_pre_30d,
        SUM(CASE WHEN fecha BETWEEN @FechaBaseInicio AND @FechaBaseFin
                AND tipo_movimiento = 'C' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS credito_referencia,
        SUM(CASE WHEN fecha BETWEEN @FechaBaseInicio AND @FechaBaseFin
                AND tipo_movimiento = 'D' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS debito_referencia,
        SUM(CASE WHEN fecha BETWEEN @FechaEventoInicio AND @FechaEventoFin
                AND tipo_movimiento = 'C' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS credito_incidente,
        SUM(CASE WHEN fecha BETWEEN @FechaEventoInicio AND @FechaEventoFin
                AND tipo_movimiento = 'D' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS debito_incidente,
        SUM(CASE WHEN fecha BETWEEN DATEADD(day, 1, @FechaEventoFin)
                AND CASE WHEN @FechaDatosHasta < @FechaPostFin THEN @FechaDatosHasta ELSE @FechaPostFin END
                AND tipo_movimiento = 'C' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS credito_post_observado,
        SUM(CASE WHEN fecha BETWEEN DATEADD(day, 1, @FechaEventoFin)
                AND CASE WHEN @FechaDatosHasta < @FechaPostFin THEN @FechaDatosHasta ELSE @FechaPostFin END
                AND tipo_movimiento = 'D' THEN COALESCE(monto_abs, 0) ELSE 0 END)
            AS debito_post_observado
    FROM trx
    WHERE cod_cli IS NOT NULL
      AND fecha BETWEEN @FechaPreInicio
          AND CASE WHEN @FechaDatosHasta < @FechaPostFin THEN @FechaDatosHasta ELSE @FechaPostFin END
    GROUP BY cod_cli
)
SELECT
    cod_cli,
    COALESCE(trx_pre_30d, 0) AS trx_pre_30d,
    COALESCE(trx_referencia, 0) AS trx_referencia,
    COALESCE(trx_incidente, 0) AS trx_incidente,
    COALESCE(trx_post_observado, 0) AS trx_post_observado,
    COALESCE(dias_activos_pre_30d, 0) AS dias_activos_pre_30d,
    COALESCE(dias_activos_referencia, 0) AS dias_activos_referencia,
    COALESCE(dias_activos_incidente, 0) AS dias_activos_incidente,
    COALESCE(dias_activos_post_observados, 0) AS dias_activos_post_observados,
    COALESCE(credito_pre_30d, 0) AS credito_pre_30d,
    COALESCE(debito_pre_30d, 0) AS debito_pre_30d,
    COALESCE(credito_referencia, 0) AS credito_referencia,
    COALESCE(debito_referencia, 0) AS debito_referencia,
    COALESCE(credito_incidente, 0) AS credito_incidente,
    COALESCE(debito_incidente, 0) AS debito_incidente,
    COALESCE(credito_post_observado, 0) AS credito_post_observado,
    COALESCE(debito_post_observado, 0) AS debito_post_observado,
    COALESCE(credito_pre_30d, 0) - COALESCE(debito_pre_30d, 0) AS neto_pre_30d,
    COALESCE(credito_referencia, 0) - COALESCE(debito_referencia, 0) AS neto_referencia,
    COALESCE(credito_incidente, 0) - COALESCE(debito_incidente, 0) AS neto_incidente,
    COALESCE(credito_post_observado, 0) - COALESCE(debito_post_observado, 0) AS neto_post_observado
FROM agregado;
