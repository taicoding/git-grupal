# Indicadores de comportamiento transaccional

Este paquete contiene nueve vistas de indicadores para SQL Server, un notebook
por grupo y un notebook de clustering. Las consultas operan sobre una ventana
rodante de tres meses, cuyo corte es la fecha máxima válida de `fecha` en la
fuente. El periodo se define en `sql/01_periodo_analisis.sql`.

## Campos esperados

La tabla fuente debe incluir `cod_cli`, `num_trx`, `tipo_transaccion`, `monto`,
`monto_abs`, `fecha`, `tipo_movimiento`, `banco_destino` y `glosa`. Se asume que
`fecha` está en formato `YYYYMMDD`, `monto` positivo es crédito y `monto`
negativo es débito. `tipo_movimiento` se usa como respaldo cuando el monto es
cero o nulo. `monto_abs` se normaliza con valor absoluto y, si falta, se deriva
de `monto`.

## Instalación SQL

1. En `sql/00_vw_trx_normalizada.sql`, reemplaza `dbo.NOMBRE_TABLA` por el
   esquema y nombre de la tabla de transacciones.
2. Ejecuta los scripts en orden: `00`, `01` y luego `02` a `10`. Cada grupo
   crea una vista `dbo.vw_indicador_*` con una fila por cliente del histórico.
3. Ajusta el número de meses en `sql/01_periodo_analisis.sql` si cambia la
   ventana. Re-ejecuta las vistas de grupo tras cambiarlo.

Los scripts crean o reemplazan vistas; no modifican ni escriben en la tabla de
origen. Requieren SQL Server 2016 o posterior por el uso de `CREATE OR ALTER`.

## Notebooks

Abre y ejecuta los notebooks en `notebooks/` en orden. Configura servidor,
base de datos y autenticación en la primera sección de cada notebook. No
incluyas credenciales en el repositorio: para SQL Authentication utiliza las
variables de entorno `MSSQL_USER` y `MSSQL_PASSWORD`. La conexión integrada de
Windows está habilitada por defecto.

Cada notebook documenta sus métricas con definición, interpretación, uso y
fórmula; consulta su vista SQL, mide la capacidad de diferenciación mediante
dispersión robusta, filtra redundancia por correlación y muestra distribuciones
y un ranking gráfico. La selección es exploratoria y no supervisada; no prueba
capacidad predictiva ni causalidad.

El notebook de clustering combina las vistas, excluye `cod_cli`, imputa valores
faltantes, limita colas extremas, aplica `log1p` a indicadores no negativos y
escala con `RobustScaler`. Compara K-Means para distintos valores de *k*,
visualiza los grupos con PCA y estima contribución descriptiva mediante
separación entre grupos. La calidad y estabilidad del resultado deben
validarse con conocimiento del negocio antes de usarlo en decisiones.

## Privacidad y supuestos

- Los notebooks no presentan identificadores de cliente ni texto de `glosa`.
- El grupo de glosas produce solo indicadores agregados de presencia, longitud
  y diversidad; evita imprimir o exportar los textos originales.
- `fecha` no incluye hora, por lo que no se generan indicadores intradía.
- Clientes sin operaciones dentro de la ventana conservan fila en las vistas;
  sus montos y frecuencias se expresan como cero, mientras la recencia usa el
  último movimiento disponible hasta la fecha de corte.
- La selección de indicadores es calculada con los datos del usuario al
  ejecutar el notebook. Sin conexión a los datos no se puede afirmar cuáles
  serán los mejores indicadores reales.

## Dependencias Python

El stack de notebooks es Polars, `mssql-python` y Plotly, con NumPy y
scikit-learn para el ranking y clustering. Instálalo con
`pip install -r requirements.txt`. `mssql-python` no requiere instalar un
driver ODBC externo.
