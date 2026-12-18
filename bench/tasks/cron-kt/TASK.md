Crea en esta carpeta `src/Cron.kt` (Kotlin, solo biblioteca estandar de Kotlin y Java, paquete por defecto) con la funcion `nextRun(expr: String, after: java.time.LocalDateTime): java.time.LocalDateTime`: recibe una expresion cron de 5 campos y una fecha sin zona horaria, y devuelve la primera fecha (segundos y nanosegundos a 0) estrictamente posterior a `after` que cumple la expresion.

Campos, separados por uno o mas espacios: minuto (0-59), hora (0-23), dia del mes (1-31), mes (1-12), dia de la semana (0-7, donde 0 y 7 son domingo).

Cada campo es una lista separada por comas de elementos:
- `*`, un numero `a`, o un rango `a-b` (con a <= b).
- Con paso: `*/n`, `a-b/n`, o `a/n` (desde a hasta el maximo del campo, de n en n). n >= 1.
- En mes y dia de la semana se admiten nombres de tres letras en ingles, sin distinguir mayusculas (JAN-DEC, SUN-SAT), tambien en rangos.

Regla de los dias: si ni el dia del mes ni el dia de la semana empiezan por `*`, basta con que se cumpla UNO de los dos. En cualquier otro caso deben cumplirse ambos.

Lanza `IllegalArgumentException` si la expresion no es valida (numero de campos, valores fuera de rango, rangos invertidos, paso 0, texto desconocido, elementos vacios...) o si nunca puede cumplirse (por ejemplo el 31 de febrero). Debe responder en menos de un segundo aunque la fecha este a anos de distancia.

Escribe tambien `test/CronTest.kt` con pruebas (con una funcion `main()` que use los ayudantes de `test/Harness.kt`) y comprueba que pasan con `./test.sh`.
