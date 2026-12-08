# Analisis del impacto de la caida transaccional

Pipeline de solo lectura para comparar la actividad antes, durante y despues de
la interrupcion del 28 de noviembre al 3 de diciembre de 2026. El periodo
afectado tiene seis dias inclusivos. Por defecto, la referencia es del 31 de
octubre al 5 de noviembre de 2026: tambien tiene seis dias y la misma mezcla
de dias de la semana. No replica exactamente los dias de fin de mes; se pueden
cambiar las fechas en el notebook.

## Contenido

- `sql/01_resumen_diario.sql`: volumen diario de transacciones y montos por
  periodo, incluyendo dias sin actividad.
- `sql/02_cohortes_clientes.sql`: indicadores por cliente para comparar uso y
  flujos en la ventana de referencia, los 30 dias previos, la interrupcion y
  los 30 dias posteriores.
- `sql/03_saldos_clientes.sql`: consulta opcional para detectar saldos agotados
  entre el dia anterior a la interrupcion y su ultimo dia.
- `notebooks/analisis_impacto_caida.ipynb`: ejecuta las consultas y presenta
  resumenes, cohortes y graficos sin exponer identificadores de clientes.

## Supuestos y definiciones

La fuente transaccional debe tener `cod_cli`, `num_trx`, `tipo_transaccion`,
`monto`, `monto_abs`, `fecha` (entero o texto `YYYYMMDD`), y
`tipo_movimiento`. Se cuenta cada fila como una transaccion. Los montos
positivos son creditos y los negativos debitos; `tipo_movimiento` (`C`/`D`)
sirve de respaldo cuando el monto sea cero o nulo. Configura las tablas fuente
y fechas mediante las variables de entorno indicadas en el notebook.

La consulta compara tasas diarias, no solo totales, para manejar ventanas de
distinta duracion. "Cliente previo" significa al menos una transaccion en los
30 dias anteriores al incidente. "Sin regreso" significa que ese cliente no
registro transacciones en los 30 dias posteriores. La etiqueta de no regreso
solo se calcula cuando `MSSQL_DATA_THROUGH` cubre toda esa ventana; hasta
entonces el resultado se considera seguimiento incompleto, no abandono.

La consulta transaccional no permite conocer el saldo real de una cuenta. Para
medir retiros totales configura tambien la tabla de snapshots de saldo. Esta
debe tener una fila por cliente y fecha de corte con el saldo agregado del
producto, incluido al menos un snapshot durante la ventana del incidente y
otro al dia anterior o antes. Sin snapshots comparables, el pipeline no afirma
que un cliente retiro todo su dinero.

Estas metricas son descriptivas y no demuestran causalidad. Para robustecer la
referencia, revisar otros meses comparables, feriados, dias de pago y cambios
en clientes o producto. El periodo de referencia inicial sugerido por el
usuario (28 de octubre a 3 de noviembre) dura siete dias y no tiene la misma
mezcla de dias de semana que la ventana afectada; el notebook rechaza esa
duracion desigual para mantener la comparacion directa. Para usarla habria que
ajustar la validacion y comparar tasas diarias, no totales.

## Ejecucion

Instala dependencias con `pip install -r aislado/requirements.txt` y abre el
notebook. Configura estas variables de entorno antes de ejecutar:

- `MSSQL_SERVER`, `MSSQL_DATABASE`
- `MSSQL_TRX_TABLE`, por ejemplo `dbo.Transacciones`
- `MSSQL_DATA_THROUGH`, opcional; por defecto y como maximo `2026-12-07`
- `MSSQL_USE_WINDOWS_AUTH` (por defecto `true`); para autenticacion SQL define
  `MSSQL_USER` y `MSSQL_PASSWORD`
- `MSSQL_TRUST_SERVER_CERTIFICATE` (por defecto `no`)
- Opcional: `MSSQL_BALANCE_TABLE`, por ejemplo `dbo.SaldosDiarios`

No escribas credenciales en el notebook ni en el repositorio. La autenticacion
integrada de Windows esta habilitada por defecto. Los nombres de tabla se
validan antes de insertarlos en las consultas; usa identificadores SQL de dos
partes como `dbo.Transacciones`.

Con el corte disponible al 7 de diciembre solo hay cuatro dias posteriores
observables (del 4 al 7 de diciembre). Por eso el pipeline informa clientes con
actividad post-incidente observada, pero no calcula "sin regreso" ni abandono:
la ventana requerida de 30 dias termina el 2 de enero de 2027. El notebook
rechaza cualquier `MSSQL_DATA_THROUGH` posterior al 7 de diciembre y las
consultas SQL tienen la misma proteccion.
