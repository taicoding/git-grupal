/*
  Sustituye dbo.NOMBRE_TABLA por la tabla de origen real antes de ejecutar.
  La vista solo normaliza tipos y convenciones; no persiste datos derivados.
*/
CREATE OR ALTER VIEW dbo.vw_trx_normalizada
AS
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
FROM dbo.NOMBRE_TABLA;
GO
