Esta carpeta es un paquete Swift (`CronKit`). Escribe en `Sources/CronKit/Cron.swift` (solo Foundation) la funcion publica `nextRun(_ expr: String, after: Date) throws -> Date`: recibe una expresion cron de 5 campos y una fecha, y devuelve la primera fecha (segundos y fracciones a 0) estrictamente posterior a `after` que cumple la expresion. Todas las fechas se interpretan en el calendario gregoriano con la zona horaria UTC.

Campos, separados por uno o mas espacios: minuto (0-59), hora (0-23), dia del mes (1-31), mes (1-12), dia de la semana (0-7, donde 0 y 7 son domingo).

Cada campo es una lista separada por comas de elementos:
- `*`, un numero `a`, o un rango `a-b` (con a <= b).
- Con paso: `*/n`, `a-b/n`, o `a/n` (desde a hasta el maximo del campo, de n en n). n >= 1.
- En mes y dia de la semana se admiten nombres de tres letras en ingles, sin distinguir mayusculas (JAN-DEC, SUN-SAT), tambien en rangos.

Regla de los dias: si ni el dia del mes ni el dia de la semana empiezan por `*`, basta con que se cumpla UNO de los dos. En cualquier otro caso deben cumplirse ambos.

Lanza un error si la expresion no es valida (numero de campos, valores fuera de rango, rangos invertidos, paso 0, texto desconocido, elementos vacios...) o si nunca puede cumplirse (por ejemplo el 31 de febrero). Debe responder en menos de un segundo aunque la fecha este a anos de distancia.

Escribe tambien pruebas en `Tests/CronKitTests/CronTests.swift` (XCTest) y comprueba que pasan con `swift test --disable-sandbox`.
