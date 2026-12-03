/*
  Cambia la ventana (meses) modificando el valor 3 en DATEADD.
  El corte es la fecha máxima válida presente en la tabla normalizada.
*/
CREATE OR ALTER VIEW dbo.vw_periodo_analisis
AS
WITH fecha_corte AS (
    SELECT MAX(fecha) AS fecha_corte
    FROM dbo.vw_trx_normalizada
)
SELECT
    fecha_corte,
    DATEADD(month, -3, fecha_corte) AS fecha_inicio,
    DATEDIFF(day, DATEADD(month, -3, fecha_corte), fecha_corte) + 1
        AS dias_ventana
FROM fecha_corte;
GO
