/*
  Consulta opcional: compara el ultimo saldo disponible antes del incidente
  con el ultimo saldo disponible hasta el fin del incidente. Solo lectura.
  La tabla debe contener saldo total del producto por cliente y fecha de corte.
*/
DECLARE @FechaAntes date = '2026-11-27';
DECLARE @FechaDespues date = '2026-12-03';
DECLARE @FechaPreInicio date = '2026-10-29';
DECLARE @ToleranciaCero decimal(19, 4) = 0.01;

;WITH clientes AS (
    SELECT DISTINCT cod_cli
    FROM dbo.NOMBRE_TABLA_TRANSACCIONES
    WHERE cod_cli IS NOT NULL
      AND TRY_CONVERT(date, CONVERT(varchar(8), fecha, 112), 112)
          BETWEEN @FechaPreInicio AND @FechaAntes
),
saldos AS (
    SELECT
        cod_cli,
        TRY_CONVERT(date, CONVERT(varchar(8), fecha_corte, 112), 112) AS fecha_corte,
        TRY_CONVERT(decimal(19, 4), saldo) AS saldo
    FROM dbo.NOMBRE_TABLA_SALDOS
    WHERE TRY_CONVERT(date, CONVERT(varchar(8), fecha_corte, 112), 112) <= @FechaDespues
),
antes AS (
    SELECT cod_cli, fecha_corte, saldo,
        ROW_NUMBER() OVER (PARTITION BY cod_cli ORDER BY fecha_corte DESC) AS rn
    FROM saldos
    WHERE fecha_corte <= @FechaAntes
),
despues AS (
    SELECT cod_cli, fecha_corte, saldo,
        ROW_NUMBER() OVER (PARTITION BY cod_cli ORDER BY fecha_corte DESC) AS rn
    FROM saldos
    WHERE fecha_corte > @FechaAntes
      AND fecha_corte <= @FechaDespues
)
SELECT
    c.cod_cli,
    a.fecha_corte AS fecha_saldo_antes,
    a.saldo AS saldo_antes,
    d.fecha_corte AS fecha_saldo_despues,
    d.saldo AS saldo_despues,
    CASE
        WHEN a.saldo > @ToleranciaCero AND d.saldo <= @ToleranciaCero THEN 1
        ELSE 0
    END AS saldo_agotado
FROM clientes AS c
LEFT JOIN antes AS a ON a.cod_cli = c.cod_cli AND a.rn = 1
LEFT JOIN despues AS d ON d.cod_cli = c.cod_cli AND d.rn = 1;
