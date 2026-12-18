# Pi como implementador: diseño

Fecha: 2026-12-18. Estado: pendiente de aprobación del usuario.

## Qué es y por qué

Una forma de ejecutar planes de superpowers en la que **Claude planifica y revisa, y Pi programa**. Pi es `pi-local`: Qwen4-35B-A3B en oMLX, en este Mac, dentro del entorno cerrado. Hoy, en `superpowers:subagent-driven-development`, cada tarea la programa un subagente de Claude. Aquí, esa pieza la hace Pi.

**Por qué:** gastar menos tokens de Claude. Programar, compilar y reintentar es lo que más contexto consume: entre 20.000 y 38.000 tokens por tarea en las pruebas del banco. Eso pasa a hacerse en local y no cuesta tokens de Claude. Claude se queda con lo que hace mejor que Pi: dividir el trabajo, escribir las pruebas que lo definen y juzgar el resultado.

**Para qué proyectos:** uso general, en cualquier proyecto del usuario y no solo en este repositorio.

## Lo que sabemos de cómo rinde Pi (banco de pruebas, 18-12-2026)

| | Arreglar o ampliar (carrito) | Módulo desde cero (Tetris) | Módulo desde cero (cron) | Total |
|---|---|---|---|---|
| Python/JS | casi todo | casi todo | casi todo | 73/76 |
| Swift | 18/18 | 30/32 | 26/26 | 74/76 |
| Kotlin | 18/18 | 0/32 | 19/26 | 37/76 |

- Pi es fiable en tareas acotadas con pruebas que las comprueban.
- Falla sobre todo al escribir un módulo entero de golpe. En el Tetris de Kotlin las dos vueltas pararon en el límite de 12.288 tokens de respuesta (`stopReason: length`): la primera no escribió el fichero y la segunda dejó uno que no compila.
- Las tareas de Swift tardan: hasta 15 minutos, con el límite de `pi-local --loop` en 900 s por intento.
- Solo hay sitio para un Pi a la vez: un servidor oMLX, unos 15 GB de RAM.

## Objetivos

1. Ejecutar un plan de superpowers con Pi como implementador de cada tarea, sin que Claude lea el registro de trabajo de Pi.
2. Que Claude reciba de cada tarea un resumen corto (unos cientos de tokens) que baste para decidir el siguiente paso.
3. Que el resultado sea fiable: lo decide una comprobación que Pi no puede debilitar, no lo que Pi diga.
4. Aplicar la política de fallo elegida por el usuario (opción A, ver abajo).

## Fuera de alcance

- Sustituir la planificación o la revisión de Claude por Pi.
- Ejecutar varios Pi en paralelo.
- Que Pi haga commits, push o cualquier cosa fuera de la carpeta del proyecto.
- Que Pi use consenso. No puede: el entorno cerrado no le deja salir a la red ni leer credenciales.

## Lo que lo convertiría en un fracaso aunque funcione

- Que Claude acabe leyendo los registros de Pi y gaste tantos tokens como antes.
- Que una tarea se dé por buena porque Pi cambió o borró pruebas.
- Que haya que vigilar cada tarea a mano: es un flujo de ejecución continua, como `subagent-driven-development`.
- Que se rompa el aislamiento de `pi-local`: el entorno cerrado se queda como está.

## Formas que se consideraron

1. **Script intermediario `pi-task` más una skill que lo usa en el flujo de superpowers. Es la elegida por el usuario.** El script lanza Pi, pasa la comprobación y devuelve un resumen corto. Lo que se ahorra viene de que Claude solo ve ese resumen. Aprovecha el flujo de superpowers que el usuario ya usa: planes, registro de progreso y revisión final.
2. **Una skill sola que llama a `pi-local` directamente.** Es más simple, pero Claude lee la salida de Pi y se pierde gran parte del ahorro.
3. **Una copia completa de superpowers adaptada a Pi.** Da más control, pero cuesta mucho más y habría que mantenerla al día cada vez que cambie superpowers.

## Decisiones del usuario

- **Uso general**, no ligado a este repositorio.
- **Forma 1:** `pi-task` más la skill.
- **Si Pi falla una tarea (opción A):** Claude la divide en trozos más pequeños y se la vuelve a dar a Pi, como máximo dos veces. Si sigue fallando, la hace Claude, con un subagente de Claude como en `subagent-driven-development`.
- **Consenso** sigue como dice su CLAUDE.md: revisa el plan antes de ejecutarlo y el diff antes de cada `git commit`.
- **Un solo commit al final del plan.** Las tareas no se commitean: `pi-task` guarda fotos del árbol sin commit para el diff de cada tarea y para deshacer. Al acabar el plan, consenso revisa el diff completo y se hace un único commit. Se pierde el historial por tarea, pero la regla de consenso se cumple sin excepciones.
- **Primera versión, solo lo probado:** Python/JS, paquetes Swift (SwiftPM) y Kotlin con `kotlinc`. Xcode y Gradle quedan para una segunda fase, que exige abrir algo el entorno cerrado y probarlo.

## Diseño

### Piezas

**1. `pi-task`**: un script en la raíz de este repositorio, junto a `pi-local`. Se ejecuta fuera del entorno cerrado, desde la carpeta del proyecto, y usa `pi-local --loop` por dentro.

- **Entrada:**
  - Un fichero con la tarea (el brief que ya genera `task-brief` de superpowers).
  - El comando de comprobación.
  - Una lista de rutas protegidas: las pruebas que no puede tocar.
  - Opcionales: `--max`, `--net` y el tiempo límite.
- **Salida:** un informe corto en un fichero y por la salida estándar. El registro completo de Pi, la sesión y el diff completo se guardan en ficheros aparte, que Claude solo abre si hace falta.
- **El informe lleva:**
  - El estado: `PASS`, `FAIL`, `TAMPERED`, `CHECK_BROKEN` o `TIMEOUT`.
  - Los intentos usados y el motivo por el que paró Pi (por ejemplo, `length`).
  - Los ficheros cambiados y `git diff --stat`.
  - Las últimas ~20 líneas de la comprobación.
  - Las rutas a los ficheros completos.
- **`TAMPERED`:** Pi modificó una ruta protegida. Cuenta como fallo aunque la comprobación pase.
- **Commits:** `pi-task` no hace ninguno. Deja los cambios en el árbol de trabajo. Así se evita el problema de que Pi no puede escribir en `.git` desde un git worktree.

**2. La skill `pi-driven-development`**, que vive en este repositorio y se instala en `~/.claude/skills/`. Es una variante de `subagent-driven-development` que reutiliza sus scripts (`task-brief`, `review-package`), su registro de progreso y su revisión final. Por cada tarea:

1. Claude se asegura de que existen las pruebas de la tarea. Las escribe Claude a partir del plan si el plan no las trae, y van protegidas.
2. Ejecuta `pi-task` en segundo plano.
3. Lee solo el informe corto.
4. Si sale `PASS`, revisa la tarea con un subagente de Claude barato, que lee el paquete de revisión desde un fichero, como en superpowers.
5. Si sale cualquier otra cosa, aplica la política A: divide la tarea y la vuelve a dar a Pi, hasta dos veces. Después la hace un subagente de Claude.
6. Anota cada paso en el registro de progreso.

**Cómo elegir qué tareas van a Pi.** La skill trae una guía, sacada de las pruebas, para escribir tareas que Pi resuelva bien:

- Una o dos funciones o un fichero por tarea.
- Las pruebas, escritas de antemano.
- La interfaz exacta, con sus firmas.
- Evitar "escribe el módulo entero".

Las tareas de diseño o que tocan muchos ficheros siguen yendo a Claude.

**Notas por lenguaje.** Swift: `swift test --disable-sandbox`, porque el entorno cerrado no admite otro dentro, y tiempos largos. Kotlin: `kotlinc` y java sin Gradle. Quien construya esto deberá comprobar Xcode y Gradle (ver Restricciones).

### Restricciones

- **Entorno cerrado:** `pi-local` no lee la carpeta personal, no tiene red sin `--net` y solo escribe en el proyecto y en carpetas temporales.
  - Gradle guarda su caché en `~/.gradle`, y xcodebuild usa DerivedData en la carpeta personal. Sin ajustes, ninguno de los dos funciona dentro del entorno cerrado.
  - No se ha probado con proyectos de Xcode ni de Gradle.
- **Un solo servidor oMLX en el puerto 8000.** El usuario no puede usar `pi-local` mientras corre una tarea.
- **Contexto de Pi:** 69.632 tokens. Límite de respuesta por turno: 12.288.
- **Tiempo:** hasta 15 minutos por intento.


### Decisiones de quien diseña (revisables)

Salieron de la revisión del documento; las marco como decisión mía, no del usuario.

- **Fotos del árbol:** antes de cada tarea, `pi-task` hace una foto del árbol de trabajo sin commit (`git write-tree` con un índice temporal). Esa foto sirve de BASE para el diff y para deshacer.
- **Pruebas tocadas (TAMPERED):** al terminar Pi, `pi-task` compara las rutas protegidas con la foto, las restaura si cambiaron y vuelve a pasar la comprobación él mismo. Ese resultado es el que cuenta, no el de `--loop`.
- **Comprobación previa:** antes de llamar a Pi, `pi-task` pasa la comprobación una vez. Si no se puede ejecutar (códigos 125–127 o error de compilación de las pruebas que no venga del código que falta), devuelve `CHECK_BROKEN` sin gastar tiempo de Pi. Para tareas lentas se puede saltar con una opción.
- **Al fallar:** se vuelve a la foto de antes de la tarea. Los trozos de la división empiezan desde limpio, y si al final la hace Claude, también. "Dos veces" cuenta divisiones completas, no los intentos internos de `--max`.
- **`pi-local`** puede recibir un cambio pequeño fuera del entorno cerrado, por ejemplo una opción para conservar la sesión y el registro en una carpeta dada. Así `pi-task` lee el motivo de parada sin analizar la salida de pantalla. `pi-task` llama a `pi-local` por ruta absoluta.
- **Tiempo:** no hay un límite global aparte. El máximo es `--max` × (900 s + 300 s), con `--max` 3 por defecto. La skill lanza `pi-task` en segundo plano y espera el aviso.
- **Instrucciones a Pi:** la skill envuelve el brief en un texto corto pensado para Pi: la interfaz exacta, qué pruebas no puede tocar y "no hagas commits". No usa `implementer-prompt.md`, que está pensado para Claude.
- **Revisión:** si la revisión barata de Claude encuentra problemas tras un `PASS`, se devuelven a Pi una vez como tarea de arreglo. Si no lo resuelve, los arregla un subagente de Claude.
- **Convivencia:** es una skill aparte de `subagent-driven-development`, con su propia descripción. Un fichero de bloqueo impide lanzar dos `pi-task` a la vez y lo explica claramente.
- **Scripts de superpowers:** se localizan al ejecutar, buscando la versión instalada, y no por una ruta fija con número de versión.

### Lo que queda en manos de quien lo construya

- Las opciones exactas de `pi-task` y el formato del informe, respetando los campos de arriba.
- Cómo detectar el motivo de parada leyendo la sesión jsonl de Pi. `bench/run.py` ya lo hace y sirve de ejemplo.
- Cómo se instala la skill: un enlace desde `setup.sh` u otra vía.
- Cuánto se reutiliza de los ficheros de `subagent-driven-development`: copiarlos o referenciarlos por ruta.
- Las pruebas de `pi-task`.
