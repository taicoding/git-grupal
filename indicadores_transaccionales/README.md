# Indicadores de comportamiento transaccional

Este paquete contiene nueve consultas de solo lectura para SQL Server, un
notebook por grupo y un notebook de clustering. El periodo inclusivo de
observación se define con `@FechaInicio` y `@FechaFin` en cada script SQL. Los
notebooks pueden sobrescribir esos límites con `MSSQL_FECHA_INICIO` y
`MSSQL_FECHA_FIN`.

## Campos esperados

La tabla fuente debe incluir `cod_cli`, `num_trx`, `tipo_transaccion`, `monto`,
`monto_abs`, `fecha`, `tipo_movimiento`, `banco_destino` y `glosa`. Se asume que
`fecha` está en formato `YYYYMMDD`, `monto` positivo es crédito y `monto`
negativo es débito. `tipo_movimiento` se usa como respaldo cuando el monto es
cero o nulo. `monto_abs` se normaliza con valor absoluto y, si falta, se deriva
de `monto`.

## Instalación SQL

1. En cada script de `02` a `10`, reemplaza `dbo.NOMBRE_TABLA` por el esquema
   y nombre de la tabla de transacciones.
2. Define en cada script los mismos valores inclusivos de `@FechaInicio` y
   `@FechaFin`. Para ejecutar notebooks, usa las variables de entorno
   `MSSQL_FECHA_INICIO` y `MSSQL_FECHA_FIN` en formato `YYYY-MM-DD`.
3. Ejecuta directamente el script del grupo requerido o su notebook. Cada
   consulta devuelve una fila por cliente con datos hasta `@FechaFin`.

Los scripts no crean vistas, tablas, procedimientos ni otros objetos; solo
requieren permiso de lectura en la tabla fuente. No escriben ni modifican datos.
Requieren SQL Server 2012 o posterior.

## Notebooks

Abre y ejecuta los notebooks en `notebooks/` en orden. Configura servidor,
base de datos y autenticación en la primera sección de cada notebook mediante
`MSSQL_SERVER`, `MSSQL_DATABASE`, `MSSQL_FECHA_INICIO` y `MSSQL_FECHA_FIN`
(fechas inclusivas en formato `YYYY-MM-DD`). La autenticación integrada de
Windows está habilitada por defecto. Para SQL Authentication define
`MSSQL_USE_WINDOWS_AUTH=false`, `MSSQL_USER` y `MSSQL_PASSWORD` como variables
de entorno. No incluyas credenciales en el repositorio. La validación del
certificado se mantiene activa; `MSSQL_TRUST_SERVER_CERTIFICATE=yes` se reserva
para desarrollo local con certificado autofirmado.

Cada notebook documenta sus métricas con definición, interpretación, uso y
fórmula; ejecuta su consulta SQL, mide la capacidad de diferenciación mediante
dispersión robusta, filtra redundancia por correlación y muestra distribuciones
y un ranking gráfico interactivo con Plotly. Los DataFrames y la extracción usan
Polars y `mssql-python`. La selección es exploratoria y no supervisada; no
prueba capacidad predictiva ni causalidad.

El notebook de clustering combina los nueve resultados SQL, excluye `cod_cli`,
imputa valores faltantes, limita colas extremas, aplica `log1p` a indicadores
no negativos y escala con `RobustScaler`. Compara K-Means para distintos valores
de *k*, visualiza los grupos con PCA y estima contribución descriptiva mediante
separación entre grupos. La calidad y estabilidad del resultado deben validarse
con conocimiento del negocio antes de usarlo en decisiones.

## Privacidad y supuestos

- Los notebooks no presentan identificadores de cliente ni texto de `glosa`.
- El grupo de glosas produce indicadores agregados de presencia/longitud y
  diversidad de bancos destino; evita imprimir o exportar los textos originales.
- `fecha` no incluye hora, por lo que no se generan indicadores intradía.
- Clientes sin operaciones dentro del periodo conservan fila en las consultas;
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
