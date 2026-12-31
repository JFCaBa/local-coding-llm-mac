# Programar con un modelo local en un MacBook Air M4 de 24 GB

Pruebas hechas del 15 al 31 de diciembre de 2026 para encontrar la mejor forma de programar con un modelo local en este equipo, y los scripts para repetirlas.

**Resultado:** [oMLX](https://github.com/jundot/omlx) como servidor, [Pi](https://www.npmjs.com/package/@earendil-works/pi-coding-agent) como agente y [Qwen4 35B A3B oQ2.5h](https://huggingface.co/Jundot/Qwen4-35B-A3B-oQ2.5h-mtp) sin la parte de imágenes, con razonamiento `low`. Escribe a unos 35 tokens/s, hace un Tetris en HTML en minuto y medio y usa una ventana de contexto de 104.000 tokens (ver la prueba 10).

## Equipo

| | |
|---|---|
| Ordenador | MacBook Air (Mac16,12), Apple M4 de 10 núcleos, sin ventilador |
| Memoria | 24 GB compartidos entre CPU y GPU; Metal permite usar 17,8 GB |
| Sistema | macOS 27.2.1 |

## Si lo lee un agente: adaptarlo a otra máquina

Este repositorio está pensado para pasárselo a un agente (Claude Code, Codex...) en otro ordenador. Lo que sigue es lo que debe hacer, en este orden. **Antes de instalar nada, cuéntale al usuario lo que se va a hacer:** `setup.sh` descarga unos 34 GB, el modelo necesita `trust_remote_code` (ejecuta código Python de su repositorio, de una versión fijada) y Pi ejecuta órdenes sin preguntar (el modo interactivo corre suelto; `--loop` y `--check-only` van con `sandbox-exec`, que solo existe en macOS).

**1. Mide la máquina**

```bash
uname -sm                                  # "Darwin arm64" = Mac con Apple Silicon; si no, este repositorio no sirve tal cual (ver abajo). Lo demás de este bloque es solo de macOS
sysctl -n machdep.cpu.brand_string hw.memsize
sw_vers -productVersion                    # aquí, macOS 27.2.1
system_profiler SPHardwareDataType | grep -E "Model Name|Chip|Memory"   # un portátil sin ventilador (Air) se frena con el uso
sysctl iogpu.wired_limit_mb                # 0 = el límite por defecto de Metal; aquí fue 17,8 GB de 24
df -h ~                                    # hacen falta unos 34 GB libres para instalar
```

**2. Elige el escalón**

| Memoria (Apple Silicon) | Qué hacer | Estado |
|---|---|---|
| **24 GB** (como este Mac) | `./setup.sh` tal cual. Es la configuración medida | **Medido** |
| **Menos de 24 GB** | El modelo ocupa unos 15 GB de memoria y una conversación de 80.000 tokens, 2 GB más (la configuración actual llega a 104.000): no cabe con holgura. Baja el contexto y mide con `tools/context_test.py` hasta dónde llega sin rechazos; si aun así no cabe, busca un modelo más pequeño y pásalo por los pasos 3 y 4 | **Sin probar** |
| **Más de 24 GB** | Sube el contexto (límite de memoria de oMLX y `contextWindow` de `pi-home/models.json`) mientras `tools/context_test.py` no rechace nada. Prueba también una cuantización con más bits del mismo Qwen4 (aquí, la versión omko, que ocupa más, sacó 75/76 con `high`, ver la prueba 1). Con más memoria hay sitio para cosas que aquí no caben | **Sin probar** |
| **Intel, Windows o Linux** | oMLX usa Metal: no funciona. `pi-local` solo necesita `sandbox-exec` (exclusivo de macOS) para `--loop`, `--check-only` y `--sandbox`; el modo interactivo iría en otro sistema si tuviera un servidor compatible, pero oMLX no. Se puede reutilizar `tools/toolprobe.py` y `tools/speed_stream.py` con cualquier servidor compatible con OpenAI, pero `bench/` depende de `sandbox-exec`. [Magnitude](#prueba-7-magnitude-un-motor-con-el-modelo-repartido-entre-memoria-y-ssd) dice funcionar en esos sistemas, pero aquí solo lo probé en este Mac; [Basalt](#prueba-8-basalt-un-motor-en-swift-para-mac) solo funciona en macOS 27 con Apple Silicon | **Sin probar** |

**3. Comprueba antes de fiarte** (con oMLX; con otro motor, como Magnitude, cambia la dirección y el modelo, y para `bench/` mira la prueba 7: `batch.sh` arranca oMLX)

```bash
python3 tools/toolprobe.py 4 http://127.0.0.1:8000/v1 <modelo>      # llamadas a herramientas: aquí 16/16
python3 tools/context_test.py                                      # memoria, hasta 80.000; con `99 108` de argumentos, lo que usa la configuración actual (prueba 10)
bench/batch.sh 2 final                                             # tareas con pruebas ocultas: aquí 73-74 de 76
python3 tools/speed_stream.py http://127.0.0.1:8000/v1 <modelo> local README.md   # velocidad con una entrada de ~4.800 tokens
```

**4. Decide si subir o bajar**

- **Aceptable:** llamadas a herramientas 16/16, sin rechazos en `context_test.py` hasta el contexto que vayas a usar, al menos unos 70 de 76 en las pruebas ocultas con dos vueltas y sin cortes por tiempo. Con menos de eso, el modelo se rinde o no termina (le pasó a gpt-oss y a Swift Qwen4).
- **Si todo pasa con holgura** (en oMLX, que `prefill_memory_exceeded` no aparezca y que el margen de memoria sea de al menos 0,5 GB): prueba un escalón superior, con más contexto o más bits, y repite el paso 3.
- **Si algo falla:** primero baja el contexto; después, los bits de la memoria de conversación; y solo si sigue fallando, cambia de modelo. Cambia una cosa cada vez.
- **Cuenta con el ruido:** son dos vueltas, así que una diferencia de uno o dos puntos no significa nada. Guarda lo que midas en `bench/results.tsv` y anótalo en este README con fecha, versión de oMLX y máquina, como las pruebas de abajo.

**Qué no está probado y se puede sugerir** (el usuario decide): versiones de oMLX posteriores a la 0.8.6rc2 (ver la prueba 4); subir el límite de memoria de la GPU de macOS con `sudo sysctl iogpu.wired_limit_mb=…`; y los modelos que descarté sin probar (prueba 6).

## Instalar y usar

Hacen falta un Mac con Apple Silicon y 24 GB, unos 34 GB libres durante la instalación, Google Chrome, y `brew install uv node fd ripgrep`.

```bash
./setup.sh                      # instala todo dentro de esta carpeta y descarga el modelo
cd ~/mi-proyecto
/ruta/a/este/repo/pi-local    # abre Pi con el modelo local
```

```bash
pi-local --sandbox                    # interactivo pero encerrado: solo escribe en esta carpeta, sin internet (la conducta antigua)
pi-local --loop "npm test" "tarea"    # repite hasta que la comprobación pase (4 intentos; --max lo cambia). Siempre sandboxed.
pi-local --net --loop "probar-html --juego" "haz un tetris en un solo html"   # --net solo hace falta aquí: el sandbox del --loop corta la red sin él
```

Por defecto, **el modo interactivo no está encerrado**: Pi escribe donde quiera, tiene internet y puede leer tu carpeta personal, y puedes lanzarlo desde cualquier carpeta. Pi ejecuta órdenes sin preguntar, así que eso significa que un modelo desbocado puede cambiar o borrar cualquier cosa de tu cuenta: por eso `--loop` y `--check-only` (que corren sin nadie mirando) **siempre** van con `sandbox-exec` (solo escriben en la carpeta del proyecto, archivos temporales y sus sesiones), y puedes recuperar ese encierro en el modo interactivo con `--sandbox`. Al salir se cierra el servidor y se libera la memoria.

### Buscar en internet (opcional)

Pi interactivo ya tiene internet (con `--loop` hace falta `--net`). Lee páginas con `leer-web URL`. Para que también pueda buscar, con `buscar-web "texto" [idioma]`, hace falta una clave de [Serper](https://serper.dev/), que da resultados de Google. Cada búsqueda gasta créditos de esa cuenta. Copia la clave y, desde esta carpeta:

```bash
(umask 077; pbpaste > pi-home/serper-key)
```

Git ignora ese archivo. Pi puede leer la clave, así que es mejor usar una solo para esto. Como el modo interactivo tiene internet y no está encerrado, Pi puede leer tu carpeta personal y enviar fuera lo que encuentre: no lo uses donde haya un `.env`, llaves o datos privados (o hazlo con `--sandbox`).

El modelo necesita `trust_remote_code`: su repositorio incluye código Python que se ejecuta al cargarlo. Los archivos de su tokenizador son idénticos a los oficiales de Qwen, y `setup.sh` fija la versión exacta que revisé.

## Claude planifica, Pi programa: pi-task

La idea: Claude escribe el plan y revisa; Pi, el modelo local, escribe el código. Así Claude gasta menos tokens. **No he medido ese ahorro en un plan completo**; lo que sigue describe cómo funciona y qué probé.

### La skill

Tras `./setup.sh`, pídele a Claude Code que ejecute un plan con la skill `pi-driven-development`. `setup.sh` la enlaza en `~/.claude/skills/` (si ya hay allí algo que no es un enlace, no lo toca) y enlaza `pi-task` junto a `pi-local` si ese directorio es escribible. Necesita el plugin superpowers, porque reutiliza sus skills `subagent-driven-development`, `requesting-code-review` y `using-git-worktrees` (y `executing-plans` si casi todas las tareas son muy pequeñas), y aparte la skill `consenso`. Si falta alguno de los dos, se para y lo dice.

Funciona como esa skill, pero con Pi como programador y un solo commit al final. Los cambios de unas 10 líneas o menos los hace Claude directamente, porque encargarlos y revisarlos cuesta más tokens que hacerlos. En las demás tareas, Claude escribe antes las pruebas y las protege, le da a Pi el encargo y lee solo el informe de `pi-task`, que ocupa pocas líneas. Si Pi falla, Claude divide la tarea como mucho dos veces; si sigue fallando, la hace un subagente de Claude. Los cambios pequeños y sin riesgo (hasta 30 líneas en 2 ficheros) no se revisan uno a uno, sino todos juntos en la revisión final. Además, `consenso` hace que Claude lea una vez el diff completo, y eso reduce el ahorro.

### La skill `pi-local` (tareas sueltas)

Para una sola tarea concreta, sin plan ni repositorio git de por medio, está la skill `pi-local` (`setup.sh` también la enlaza). Le pides explícitamente a Claude que use el modelo local para algo acotado y comprobable («usa pi-local para añadir esta función», «arregla este test con el modelo de casa») y Claude lanza `pi-local --loop "COMPROBACIÓN" "TAREA"` en segundo plano dentro de tu carpeta de proyecto: Pi trabaja, corre la comprobación y se corrige solo hasta pasar, sin gastar apenas tokens de Claude. A diferencia de `pi-task`, no protege ficheros ni deja informe: Claude te avisa de que fue el modelo local quien escribió el código, vuelve a correr la comprobación por su cuenta y revisa el diff antes de dártelo por bueno. No sustituye a `pi-driven-development`: esa es para un plan completo con revisión por tarea.

### `pi-task` a mano

Se lanza desde la raíz de un repositorio git:

```bash
pi-task --brief tarea.md --check "./test.sh" --protect test
```

`--brief` es la tarea, `--check` la comprobación (debe fallar antes y pasar después) y `--protect` lo que Pi no puede cambiar, normalmente las pruebas. Nunca hace commits ni toca el índice de git.

| Estado | Salida | Significa |
|---|---|---|
| `PASS` | 0 | la comprobación pasa y nada protegido cambió |
| `FAIL` | 1 | tras todos los intentos no pasa, o con `--no-precheck` Pi no cambió nada |
| `TAMPERED` | 1 | Pi tocó algo protegido, cambió o borró un `.gitignore` que ya existía, o cambió HEAD o el índice de git |
| `TIMEOUT` | 1 | se acabó el tiempo en el último intento de Pi y la comprobación no pasa; con `--no-precheck`, aunque pase |
| `CHECK_BROKEN` | 2 | la comprobación está mal (por ejemplo, ya pasaba antes, o no se puede ejecutar) |
| (sin estado) | 3 | error de uso, otro `pi-task` en marcha o fallo de infraestructura |

### Seguridad

- Si el resultado no es `PASS`, el árbol vuelve a como estaba, salvo con la salida 3: si entonces no puede restaurarlo del todo, `pi-task` lo dice e imprime la orden para recuperarlo: `pi-task --recover <salida>`, desde el mismo repositorio. Esa orden sobrescribe los ficheros con los de antes, también lo que hayas cambiado después. `pi-task` no borra nada al restaurar: los ficheros nuevos de Pi y lo que estorbe se mueven a `<salida>/removed`, y allí queda una copia de lo que se sobrescribe. Si no puede hacer esa copia, no sobrescribe nada.
- Pi no puede escribir en el `.git` del proyecto, y el git que ejecuta `pi-task` también va encerrado. La foto de cómo estaba el proyecto queda fuera del alcance de ese git, que puede ejecutar filtros del propio proyecto.
- Lo que se protege y lo que sale en `diff.patch` se mira después de la comprobación final, que también ejecuta código de Pi: el parche es lo que queda en el disco. La única excepción son los ficheros nuevos de compilación (`__pycache__`, `.build/`, `*.class`, `*.jar`...): no salen, y si git no los ignora el informe dice cuántos son. Una carpeta `build/` cuenta como código: si es de compilación, ponla en `.gitignore`.
- Solo está protegido el `.git` de la raíz: Pi puede escribir en los que ya hubiera en subcarpetas (submódulos, worktrees dentro del proyecto). Los `.git` nuevos (`git init`, `git clone`) se mueven a `<salida>/removed`, y el informe lo dice; los ficheros de al lado se quedan. Los que ya tenías no se mueven nunca: si Pi cambia de sitio uno de esos repositorios, el informe dice dónde está, y si la tarea falla puede que `pi-task` salga con 3 para que lo devuelvas tú.
- Cada ejecución se guarda en `~/.local/state/pi-task/runs/` y nada las borra. La foto del proyecto (unos 4 MB en uno de prueba de 5.000 ficheros y 20 MB) sí se borra al terminar, salvo si `pi-task` se interrumpe o no puede restaurar el árbol, porque entonces hace falta para recuperarlo. También se conserva si el proyecto usa filtros de git (Git LFS incluido) y el resultado no es `PASS`: el informe dice dónde está, y `--recover` también sirve.
- Esa carpeta `runs/` puede contener secretos, porque guarda parches y copias de ficheros del proyecto.

### Qué probé

- **Con Pi real (18-12-2026):** el carrito en Kotlin del banco, con dos errores que arreglar. `PASS` a la primera, en 80 s, con un informe de 613 bytes. Una segunda vez, con una tarea que permitía editar las pruebas, también dio `PASS` en 64 s y Pi no las tocó. Así que **la detección de trampas solo la he probado con un Pi simulado**.
- **Banco Swift y Kotlin (18-12-2026, dos vueltas, pruebas ocultas):** Swift 74/76 y Kotlin 37/76, frente a 73/76 en Python y JavaScript. El carrito (arreglar y ampliar) sacó 9/9 todas las veces en ambos lenguajes. El Tetris en Kotlin desde cero sacó 0/16 las dos veces, y las dos se pararon en el límite de 12.288 tokens de respuesta: la primera sin escribir el fichero, la segunda con uno que no compila. Las pruebas ocultas del Tetris en Swift se saltan una comprobación que las de Kotlin sí hacen, así que es algo más fácil. Dos vueltas son pocas.
- Para Swift hubo que aflojar una cosa: en la carpeta temporal del sistema del usuario (`DARWIN_USER_TEMP_DIR`), Pi puede escribir en `TemporaryItems`, `swbuild.tmp.*` y `TemporaryDirectory.*`, y solo en proyectos Swift: los que tienen un `Package.swift` a 3 niveles como mucho cuando arranca `pi-local`. Si creas un paquete Swift desde cero, vuelve a abrir `pi-local` después. El resto sigue cerrado, porque lo usan otros programas. Java no lo necesita.

### Límites

- Soporta Python/JS, SwiftPM (`swift test --disable-sandbox`) y Kotlin con `kotlinc`. No soporta proyectos de Xcode ni de Gradle.
- Para Kotlin, `kotlinc` y `java` tienen que estar en el PATH. Sirve el compilador que trae Android Studio si añades su carpeta (`/Applications/Android Studio.app/Contents/plugins/Kotlin/kotlinc/bin`). Con `--net` no se usa tu PATH: añádela dentro de la propia comprobación.
- Un solo `pi-task` a la vez, y mientras corre no abras `pi-local`: comparten el servidor.
- Por defecto, hasta 3 intentos de unos 20 minutos cada uno.
- Lo ignorado por git y los submódulos no se comprueban ni se restauran.
- Git LFS probablemente no funciona (lo simulé, no lo probé con LFS real).
- Si matas `pi-task`, el árbol no se restaura; imprime la orden para hacerlo (`--recover`). Antes de salir espera a que paren Pi y la comprobación, y a los 10 s los mata.
- En un worktree de git cuyo repositorio está en tu carpeta personal, con `--net` las órdenes de git de Pi y de la comprobación fallan: no pueden leer los datos del repositorio.
- Una fusión con conflictos sin resolver hace que salga con 3 antes de empezar.
- Si el proyecto tiene un filtro de git que es un script del propio proyecto, Pi podría usarlo para esconder un cambio en una prueba protegida, o hacer que un fichero parezca restaurado sin estarlo.
- No funciona dentro del repositorio que contiene `pi-task`.

## Configuración final

| Parámetro | Valor | Motivo |
|---|---|---|
| Razonamiento | `low` | Con más, gasta el tiempo pensando y llega a no entregar nada |
| Temperatura / top_p / top_k | 0,6 / 0,95 / 20 | Con la otra versión de Qwen4, 0,6 sacó 75/76 y 1,0 sacó 71/76 |
| Contexto | 104.000 tokens | Pasó con 113.000 y se rechazó con 121.000; ver la prueba 10. Si aparece `prefill_memory_exceeded`, vuelve a 80.000 |
| Memoria de conversación | comprimida a 4 bits | Sin comprimir se acaba hacia los 42.000 tokens; a 8 bits es fiable solo hasta unos 56.000. Necesita un [arreglo de oMLX](#arreglo-de-omlx) |
| Resumen automático de Pi | a partir de 91.712 tokens | Reserva 12.288 tokens. No subí la reserva a 32.768 para no resumir ya hacia los 71.000 |
| Respuesta máxima | 32.768 tokens | Lo medido en la prueba 10. Con conversaciones de más de unos 67.000 tokens, Pi la recorta para que quepa en el contexto: hasta unos 8.000 justo antes del resumen |
| Límite de memoria de oMLX | 18,7 GB | Con el límite dinámico cortaba peticiones según lo que hubiera abierto; las mediciones de margen de la prueba 4 se hicieron con 18,7 GB; con 18 GB el tope baja y se pierde ese margen |
| Tabla de n-gramas | en el SSD | Son 12,8 GB que no caben en memoria |
| Tokens por adelantado | DFlash, con un [modelo borrador](https://huggingface.co/incoai/Qwen4-35B-A3B-DFlash2) de 0,8 GB | Alrededor de un 5% más rápido que MTP; ver la prueba 5 |

Quitar los datos de imagen del modelo (`tools/strip_vision.py`) ahorra 0,89 GB de memoria. Parece poco, pero la mayor conversación sin cortes pasó de unos 32.000 tokens, con algún rechazo ya a los 25.000, a unos 41.000.

### Arreglo de oMLX

oMLX 0.8.6rc2 acepta la opción de comprimir la memoria de conversación, pero con Qwen4 no la aplica ([#5986](https://github.com/jundot/omlx/issues/5986)). Está arreglado en su rama principal ([#6015](https://github.com/jundot/omlx/pull/6015)), y a 17 de diciembre no había salido en ninguna versión. `setup.sh` aplica ese arreglo a la copia de oMLX de esta carpeta ([`config/omlx-6015.patch`](config/omlx-6015.patch)), que es el commit [28ac72e4](https://github.com/jundot/omlx/commit/28ac72e4eb92eee28991362a3fa13b118d7c35d1) sin cambios. Si falta, `serve-omlx.sh` no arranca. Cuando salga una versión que lo incluya, hay que quitar el parche de `setup.sh`.

## Modelos probados

Todos con oMLX y Pi, salvo donde se indica.

| Modelo | Escritura (tokens/s) | Lectura (tokens/s) | Veredicto |
|---|---|---|---|
| **Qwen4 35B A3B oQ2.5h** (Jundot) | 37–41 | 275–320 | **Elegido** |
| Qwen4 35B A3B omko 24 GB | 31 | 230–256 | Buena; más lenta y ocupa más |
| Inkling 2 Mini oQ3.5e | 21–23 | 190–196 | La mejor en pruebas de código, la peor en HTML; se quedó sin memoria hacia los 23.000 tokens |
| gpt-oss 20B | 32–37 | ~334 | Muy rápido, pero se rinde o no termina en tareas largas |
| Qwen4 35B A3B NVFP4 (Magnitude, 45 GB) | 15–20 | 350 | Misma calidad en una vuelta (38/38), pero escribe a la mitad de velocidad; ver la prueba 7 |
| Qwen4 35B A3B 3 bits (Basalt, 27 GB) | 24,7 | 279 | Se pasó 15 minutos razonando sin escribir en 2 de 3 tareas; ver la prueba 8 |
| Qwen3 Coder 30B A3B, 4 bits | 29–39 | 185 | Solo Tetris en HTML: más fallos que Qwen4 |
| Qwen4 35B A3B 2 bits (VisualInference, en LM Studio) | 25,5 | 210 | Solo 1 de 16 llamadas a herramientas llegó bien |
| MiniCPM5 15B A2.5B, 4 bits (mlx-vlm, 25-12) | 41 | 364–369 | Más ligero y rápido, pero no resolvió el cron en ningún intento; ver la prueba 9 |
| Muse Glimmer 1.5, compresión comunitaria de 9 GB (20-12) | 10–14 | 40–47 | Demasiado lento y falla la tarea difícil; ver la prueba 6 |
| Swift Qwen4 35B A3B oQ2e (20-12) | 35–42 | ~370 | Gasta la respuesta pensando; ver la prueba 6 |
| Inkling 2 Mini oQ3h (31-12) | 15–17 | 80–145 | Casi empata en código (75/76); alternativa. Ver la prueba 10 |
| Qwen3.8 27B oQ3h (31-12) | 7–10 | 40 | Demasiado lento; ver la prueba 10 |
| Nemotron Cascade 3 30B, MLX 24 GB (31-12) | 18–33 | 120–300 | Con razonamiento no termina el Tetris ni el cron; ver la prueba 10 |

La velocidad se mide con conversaciones cortas (hasta 11.000 tokens); con 20.000–40.000, la elegida escribe a 26–35 tokens/s. La primera lectura de una conversación de 30.000 tokens tarda unos dos minutos; los mensajes siguientes, 10–20 segundos, porque oMLX guarda lo ya leído.

## Prueba 1: código con pruebas ocultas

Tres tareas que el modelo resuelve solo, con un máximo de 15 minutos cada una. Después se puntúan con pruebas que el modelo no ve: un fallo que arreglar en un carrito (9), un motor de Tetris (16) y un analizador de expresiones cron (13). Dos vueltas por configuración, 76 puntos posibles.

| Configuración | Puntos | Tiempo total | Cortes por tiempo |
|---|---|---|---|
| Inkling `low` | **76/76** | 46 min | 0 |
| Qwen4 omko `high`, temp. 0,6 | 75/76 | 50 min | 1 |
| **Qwen4 oQ2.5h `low`, temp. 0,6** | 74/76 | 42 min | 1 |
| DFlash y conversación a 8 bits | **76/76** | 43 min | 0 |
| **Configuración final: DFlash y conversación a 4 bits** | 73/76 | 40 min | 1 |
| DFlash, sin comprimir (la final anterior) | 73/76 | **38 min** | 1 |
| La misma, con MTP en vez de DFlash | 72/76 | 42 min | 1 |
| Qwen4 omko `low`, temp. 1 | 72/76 | 53 min | 1 |
| Qwen4 omko `high`, temp. 1 | 71/76 | 56 min | 2 |
| Qwen4 oQ2.5h `high`, temp. 0,6 | 61/76 | 61 min | 3 |

Descartadas antes de completar las dos vueltas (resultado de la primera, sobre 38):

| Configuración | Carrito | Tetris | Cron | Qué pasó |
|---|---|---|---|---|
| gpt-oss `low` | 9/9 | 16/16 | 0/13 | Abandonó el cron a los 56 s |
| gpt-oss `medium` | 9/9 | 13/16 | 3/13 | Agotó los 15 minutos |
| gpt-oss `high` | 9/9 | 0/16 | 0/13 | Gastó toda la respuesta pensando |
| Inkling `medium` y `high` | 9/9 | 0/16 | 0/13 | Agotaron el tiempo |
| Qwen4 omko `xhigh` | 9/9 | 0/16 | – | Gastó toda la respuesta pensando |

Las tres con DFlash son la misma sin la parte de imágenes y con los límites nuevos. En los datos, `final-4bits` es la configuración actual, `final-8bits` la de 8 bits, `final` la anterior sin comprimir y `final-mtp` la de MTP. Las de 8 y 4 bits usaron contextos de 81.920 y 98.304 tokens, que luego resultaron demasiado grandes (prueba 4); con tareas tan cortas no cambia nada. Que 8 bits saque tres puntos más puede ser azar: solo indica que comprimir no empeora el código de forma visible. Elegí 4 bits porque deja más memoria libre (prueba 4). Estas tareas no pasaron de unos 37.000 tokens, así que no miden la calidad con conversaciones más largas.

**Punto débil de la elegida:** en 3 de sus 6 primeros motores de Tetris (antes de DFlash) cometió el mismo error. El enunciado pide girar la pieza y desplazarla solo si no cabe, y ella la desplaza siempre. En una, sus propias pruebas pasaban y dio el trabajo por terminado; en las otras dos se acabó el tiempo con pruebas suyas aún fallando. La versión omko no lo cometió en ninguno de los seis que escribió con `low` o `high`. Con DFlash, uno de dos motores también falló pruebas de giro.

Datos completos: [`bench/results.tsv`](bench/results.tsv).

## Prueba 2: Tetris en HTML

La petición es «crea un tetris en html 5 usando un solo fichero». El modelo no puede ejecutar nada. Cada resultado se revisó leyendo el código y jugando en Chrome.

| Modelo | Buenos | Con fallos | Rotos | Tiempo |
|---|---|---|---|---|
| **Qwen4 oQ2.5h `low`** | 3 | 3 | 0 | **91–104 s** |
| Qwen4 omko (varios niveles) | 3 | 2 | 1 | 93–370 s |
| Qwen3 Coder 30B | 1 | 3 | 2 | 111–146 s |
| Inkling `low` | 0 | 3 | 1 | 285–334 s |

## Prueba 3: reparar con `--loop`

Se le dan Tetris rotos hechos por otros modelos y tiene que arreglarlos hasta que pase `probar-html --juego`.

| Fallo inicial | Qwen4 oQ2.5h | Inkling |
|---|---|---|
| Las piezas no caen | 2 min 24 s | 20 min, al segundo intento |
| Error al arrancar | 6 min 4 s | – |
| Error al dibujar | 3 min 39 s | – |

## Prueba 4: conversaciones largas

| Conversación | Con la parte de imágenes | Sin ella |
|---|---|---|
| ~20.000–28.000 tokens | a veces rechazada (a los 25.000) | bien |
| ~31.000 | bien | bien |
| ~35.000–41.000 | cortada a los 40.000 | bien |
| ~45.000 | rechazada | rechazada |

También comprobé el resumen automático de Pi: leyó nueve ficheros de código (144 KB), resumió la conversación a mitad de la tarea, terminó los nueve y conservó una palabra clave que le di al principio.

### Comprimiendo la memoria de conversación

Con el arreglo de oMLX, código Swift real y cinco datos escondidos en el texto. Cada tamaño se probó una vez, con una segunda pregunta después. El límite de memoria era de 18,7 GB, salvo en las filas de 40.000 y 64.000, con 18 GB.

| Conversación | Sin comprimir | 8 bits | 4 bits | Primera lectura |
|---|---|---|---|---|
| ~40.000 tokens | bien | bien | bien | 2 min |
| ~64.000 | cortada a los 61.500 | bien | bien | 3,5 min |
| ~80.000 | – | **bien** | bien | 4–4,5 min |
| ~96.000 | – | bien | bien | 6 min |
| ~112.000 | – | cortada a los 99.000 | bien | 7 min |
| ~128.000 | – | – | rechazada | – |

En todas las que terminaron encontró los cinco datos, escribió a 30–42 tokens/s y empezó a responder a la segunda pregunta en 1–3 segundos. Encontrar datos sueltos no demuestra que entienda igual de bien un proyecto entero. Tampoco probé estos tamaños con Xcode u otros programas pesados abiertos.

Esa tabla engaña: con 8 bits, una conversación de 71.900 tokens (código Python, con `tools/context_test.py 70`) fue rechazada en las dos sesiones en que la probé, aunque las de 80.000 y 96.000 pasaron. Antes de leer el final de cada mensaje, oMLX reserva unos 1,5 GB, y si no caben bajo su tope de 17,7 GB, rechaza la conversación entera. Añadí un registro para medir cuánto sobraba en cada paso (el margen mínimo por tramo, una conversación por tamaño):

| Conversación | 8 bits | 4 bits |
|---|---|---|
| hasta ~55.000 tokens | 0,55 GB o más | 0,75 GB o más |
| ~60.000 | 0,27 | 0,75 |
| ~65.000 | 0,02 | 0,75 |
| ~72.000 | **−0,10: rechazada** | 0,52 |
| ~75.000–80.000 | 0,41 | 0,03 |
| ~93.000 | – | 0,70 |

El margen depende del contenido, no solo del tamaño, así que el límite quedó con holgura: 4 bits hasta 69.632 tokens. Con 8 bits haría falta bajar a unos 56.000.

Con esta configuración, la instalación de `setup.sh` leyó 67.800 tokens y los 71.900 que fallaban a 8 bits, y `pi-local` completó una tarea de leer seis archivos hasta unos 66.000 tokens.

**19-12-2026: límite subido a 80.000.** Cada tamaño, una vez, con una segunda pregunta; 4 bits y 18,7 GB:

| Conversación | Contenido | oMLX 0.8.6rc2 | oMLX 0.8.7 |
|---|---|---|---|
| 80.000 | Python | bien | rechazada |
| 80.000 | TypeScript, Astro y documentación | bien | – |
| 80.000 | JavaScript y Markdown | bien | – |
| 96.000 | Python | bien | rechazada |
| 112.000 | Python | rechazada | leída; rechazada la pregunta siguiente |
| 128.000 | Python | – | rechazada |

En una medición anterior, a 75.000–80.000 quedaba solo 0,03 GB de margen: si aparece `prefill_memory_exceeded`, hay que volver a 69.632.

**oMLX 0.8.7, descartada por ahora.** Incluye el arreglo de abajo y [#6600](https://github.com/jundot/omlx/pull/6600), que deja de contar sin comprimir la conversación comprimida. Al admitir la petición había mucho más margen (2,78 GB con 80.000 tokens), pero la protección que actúa durante la lectura la cortaba. No investigué por qué. Para instalarla hay que cambiar en `config/constraints.txt` la versión de `mlx-audio`. Queda sin probar subir el límite de memoria de la GPU de macOS (`sudo sysctl iogpu.wired_limit_mb=…`), que oMLX sugiere en sus rechazos.

## Prueba 5: ajustes de velocidad

Con las mismas preguntas y temperatura 0, hasta 600 tokens por respuesta. Cada ajuste se compara con la configuración con MTP medida en rondas cercanas, porque el Mac se va frenando.

| Ajuste | Escritura (tokens/s) | Con MTP, cerca | Resultado |
|---|---|---|---|
| **DFlash** | 53–54 | 50–51 | **Elegido.** Con el Mac caliente casi no se nota: 49,3 frente a 48,7 |
| MTP con máximo de 2, 4 o 5 tokens | 43–49 | 43–51 | Sin mejora |
| Memoria de conversación a 8 bits | 43,3 | 43,1 | No vale: por el fallo de oMLX, casi seguro que no llegó a comprimir. Repetida en la prueba 4 |
| Neural Engine para leer | – | – | oMLX no lo activa con el formato oQh |
| [Splash](https://github.com/incoai/splash) 1.8.2 | 34–41 | 49 | Más lento con este modelo; con otra versión, ver abajo |

### Splash con otra versión del modelo

Splash va lento con el formato oQh, así que lo probé también con [GSQ-RCO IQ3_XXS](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF) (GGUF) y el mismo modelo borrador. **Es más rápido, pero peor en las pruebas de código, así que sigue oMLX.**

| | oMLX + DFlash | Splash + GSQ-RCO | Con tope de razonamiento |
|---|---|---|---|
| Escritura (tokens/s) | 56 | 61 | – |
| Lectura (tokens/s) | 355 | 403 | – |
| Escritura tras leer 35.000–40.000 tokens | 34–44 | 63–71 | – |
| Llamadas a herramientas | 16/16 | 16/16 | – |
| Pruebas ocultas, 2 vueltas | **73/76** | 59/76 | 64/76 |
| Tiempo de esas pruebas | 38 min | 34 min | 46 min |

- Esta versión a veces razona de más: en un Tetris gastó los 12.288 tokens de la respuesta sin escribir ningún archivo (0/16), y en las dos tareas de cron agotó así la primera respuesta.
- Repetí las pruebas una vez con un tope de 4.096 tokens de razonamiento por respuesta, y fijé antes el mínimo para cambiar: 71/76. Un Tetris se quedó en 8/16 y un cron en 9/13, porque se colgó un script que el modelo había escrito. Aun con ese cron completo no habría llegado.
- Splash usó `--strict-thinking auto`, y en las pruebas de código, un contexto de 49.152 tokens. Solo el 77% de los expertos del modelo cabía en memoria. Las cifras de oMLX con conversaciones largas y con pruebas ocultas son de una sesión anterior.
- Son dos vueltas por configuración: no permiten saber si la diferencia viene de la versión del modelo, de Splash o en parte del azar. En los datos son `splash-gsq` y `splash-gsq-b4k`; `bench/batch.sh` no las repite, porque arranca oMLX.

### Otras observaciones

- **Hilos:** el modelo se ejecuta en la GPU, así que no hay hilos de CPU que ajustar. La tabla de n-gramas se lee del SSD con 48 hilos, y a partir de 32 la velocidad ya no sube.
- **Uso continuado:** tras nueve rondas seguidas, la misma configuración pasó de 51 a 43 tokens/s (un 16% menos). Lo más probable es que sea el calor, pero no medí la temperatura, y el Mac iba con batería.
- **Memoria y contexto:** el modelo borrador ocupa 0,3 GB de memoria, porque oMLX lo carga a 4 bits. DFlash completó también las conversaciones de 35.000 y 40.000 tokens, y las 16 llamadas a herramientas de prueba llegaron bien.

## Prueba 6: modelos salidos después

Búsqueda del 19-12-2026.

**Muse Glimmer 1.5** (Meta). La versión de 4 bits (16 GB o más) no cabe con conversaciones largas, así que probé [PokeBench/…-oQe-9.2G-MLX](https://huggingface.co/PokeBench/Muse-Glimmer-1.5-30B-oQe-9.2G-MLX) (revisión `82b6c27`), comunitaria y muy comprimida, con su [borrador DFlash](https://huggingface.co/PokeBench/Muse-Glimmer-1.5-30B-DFlash2-Mix2-MLX) (`dfbfea9`), oMLX 0.8.6rc2, razonamiento `low`, temperatura 1,0, top_p 0,95 y top_k 64. Cargó y las 16 llamadas a herramientas de prueba llegaron bien, pero escribe a 10–14 tokens/s y lee a 40–47; fijar el bloque del borrador en 8, como recomienda su ficha para un M2 Pro, no lo mejoró.

Una vuelta, con un máximo de 15 minutos por tarea (`glimmer-9g-low`; las cifras de Qwen4 son las de `final`, dos vueltas):

| Tarea | Glimmer 9 GB | Qwen4 oQ2.5h |
|---|---|---|
| Carrito en Python | 9/9 en 244 s | 9/9 en 57–71 s (`qwen4-oq25-low`) |
| Carrito en Swift | 9/9 en 448 s | 9/9 en 71–94 s |
| Carrito en Kotlin | 9/9 en 327 s | 9/9 en 60–81 s |
| Cron en Kotlin | **3/13**, cortado a los 900 s | 12/13 y 7/13 en 378–558 s |

No dice nada de Muse Glimmer con menos compresión.

[Nemotron Cascade 3](https://huggingface.co/nvidia/Nemotron-Labs-Cascade-3-30B-A3B) lo descarté entonces sin probar, porque en la tabla de NVIDIA queda igual o por debajo de Qwen4 en casi todo lo comparable. Lo probé el 30 y 31-12 (prueba 10).

**Swift Qwen4** (UkisAI), un Qwen4 reentrenado para razonar menos («Swift» es por rapidez, no por el lenguaje). Las versiones MLX oficiales no caben, así que probé la comunitaria [AdamLangePL/…-oQ2e-mtp](https://huggingface.co/AdamLangePL/Swift-Qwen4-35B-A3B-oQ2e-mtp) (revisión `0e0fc85`), sin la parte de imágenes y con el mismo borrador DFlash, compresión y ajustes que la elegida (`swift-qwen4-oq2e-low`). Las 16 llamadas a herramientas de prueba llegaron bien y va a una velocidad parecida (35–42 tokens/s de escritura y unos 370 de lectura en una medición corta). Dos vueltas:

| Tareas | Swift Qwen4 | Qwen4 oQ2.5h |
|---|---|---|
| Python/JS | **18/76** | 74/76 |
| Swift | **30/76** | 74/76 |
| Kotlin | **23/76** | 37/76 |

Resolvió los tres carritos en las dos vueltas. En 10 de las 12 tareas de Tetris y cron la última respuesta se cortó por longitud; en las que miré, había gastado sus 12.288 tokens pensando, sin llegar a escribir código.

Sus autores lo evaluaron con temperatura 1,0 y razonamiento `xhigh`. Repetí a 1,0 tres tareas, una vez (`…-low-t1`): Tetris y cron en Python/JS volvieron a cortarse igual, y el cron en Swift se quedó en 7/13 al agotar los 15 minutos. No probé `xhigh`, que pide razonar más, ni salidas de más de 12.288 tokens, ni versiones menos comprimidas: el resultado no dice nada del modelo original en esas condiciones.

**Caché en un disco externo.** La memoria de conversación que oMLX guarda en disco (`omlx-base/kv`, hasta 20 GB) se dejó en el disco interno: medido el 19-12, el interno escribe a 4.257 MB/s y lee a 2.902; el externo USB, a 241 y 369. No medí cuánto se notaría al usar Pi.

## Prueba 7: Magnitude, un motor con el modelo repartido entre memoria y SSD

20-12-2026. [Magnitude](https://github.com/magnitudedev/magnitude) (Apache 2.0, versión 0.3.44) es un motor que reparte los expertos del modelo entre la memoria, el SSD y la GPU, para correr modelos que no caben. Sirve una API compatible con OpenAI y Pi puede usarla. Dice funcionar en macOS (Apple Silicon, con Metal), Windows y Linux; yo solo lo probé en este Mac. Sus cifras de velocidad publicadas son suyas y no las comprobé.

**Instalación** (sin `sudo`, todo en `~/.magnitude`): `curl -fsSL https://magnitude.dev/install.sh | sh`. Leí el script antes: en la vía de terminal solo escribe en `~/.magnitude` y añade esa carpeta al PATH. Después, `magnitude serve` (lo deja en primer plano), `magnitude models recommend` y `magnitude models pull|load <id>`. No usé `magnitude connections connect pi`, porque escribe en tu `~/.pi`: en su lugar, [`tools/pi-magnitude`](tools/pi-magnitude) con la variable `QL_PI`.

**Qué hay que saber para usarlo:**
- Solo lee GGUF: mi modelo (MLX) no sirve. El que más se parece es el [Qwen4 35B A3B NVFP4](https://huggingface.co/magnitudedev/Qwen4-35B-A3B-GGUF) de 45 GB (4 bits).
- Cabe el 71–74% de los expertos en memoria (13 GB) y el resto se lee del SSD. Magnitude estima unos 7 tokens/s; **medí 15–20**.
- El contexto solo admite potencias de dos. `pull --context` no cambia un modelo ya instalado: hay que ponerlo en `~/.magnitude/config.json`, en `models.contexts`, con el identificador del modelo y `131072` (con `80000` da error «not a supported context rung»).
- Con el modelo recién cargado la lectura fue mucho más lenta (125 tokens/s) que unos minutos después (350): mide siempre después de calentarlo.

**Velocidad**, con `tools/speed_stream.py` (4.800 tokens de entrada, 512 de salida, razonamiento `low`, enchufado), dos pasadas; en oMLX cuento solo la segunda, porque la primera incluía la carga:

| | Lectura (tokens/s) | Escritura (tokens/s) |
|---|---|---|
| Magnitude, NVFP4 (ya caliente) | 349–364 | 19,7–20,1 |
| Magnitude, NVFP4 (recién cargado) | 122–128 | 14,8–19,0 |
| oMLX, Qwen4 oQ2.5h | 322 | 35 |

**Pruebas ocultas**, una vuelta, con el servidor a 128K de contexto y Pi con su ventana de siempre, 80.000; mismos ajustes de Pi (`bench/configs/magnitude-nvfp4.json`, `magnitude-nvfp4` en los datos); la comparación es con la vuelta 1 de `final-4bits`:

| Tarea | Magnitude NVFP4 | Qwen4 oQ2.5h con oMLX |
|---|---|---|
| Carrito | 9/9 en 80 s | 9/9 en 71 s |
| Tetris | 16/16 en 900 s, cortado por el límite | 16/16 en 865 s |
| Cron | 13/13 en 510 s | 13/13 en 250 s |
| Total | **38/38, 24,8 min** | **38/38, 19,8 min** |

**Resultado: empate en calidad, y oMLX sigue ganando en velocidad al escribir.** Una vuelta no distingue entre configuraciones que ya sacan 73–76 de 76. El Tetris pasó todas las pruebas pero se quedó sin tiempo, así que con estos 15 minutos de margen Magnitude va justo. No comprobé si guarda en disco las conversaciones ya leídas (oMLX sí), que es lo que hace que seguir una conversación larga cueste 10–20 s en vez de minutos; ni qué envía por la red, más allá de las descargas y las actualizaciones automáticas. Lo desinstalé después. Puede merecer otra mirada con modelos que oMLX no pueda correr, o en un Mac con más memoria, donde se reparte menos por el SSD.

## Prueba 8: Basalt, un motor en Swift para Mac

21-12-2026. [Basalt](https://github.com/goodmai/basalt) (MIT, v0.22.0, 40 estrellas) es un servidor de modelos MLX escrito en Swift. Pide macOS 27 y Apple Silicon, y sirve una API compatible con OpenAI. Su orden `basalt launch` lista a Pi entre los agentes que configura; yo no la usé: conecté Pi con `tools/pi-magnitude`, como en la prueba 7. Sus cifras son suyas, de un M4 **Pro** de 24 GB, que tiene más ancho de banda de memoria que este M4; no las comprobé.

**Instalación y precauciones:** binario ya compilado (`curl -fsSL https://github.com/goodmai/basalt/releases/latest/download/basalt-macos-arm64.tar.gz | tar -xz`, sin Xcode ni `sudo`) en una carpeta nueva. Está firmado solo «ad hoc», no notarizado, y la versión 0.22.0 dice autoactualizarse. Por eso lo ejecuté con `--no-update-check`, `--session-log off` (por defecto guarda en `~/.basalt/sessions` todos los mensajes y respuestas) y dentro de `sandbox-exec` ([`config/sandbox-basalt.sb`](config/sandbox-basalt.sb)): solo escribe en sus carpetas y no tiene red saliente, salvo hacia `localhost`. Puede leer toda tu carpeta personal y no limita los enlaces entrantes (escucha en `127.0.0.1` por defecto), igual que el perfil de Pi. La descarga del modelo se hace antes, con red. Arranque: `sandbox-exec -D HOME="$HOME" -f config/sandbox-basalt.sb ./basalt --no-update-check serve --model goodmai/Qwen4-35B-A3B-PV-MACaQ-3bit-Affine-MLX --rest --session-log off --port 8080`; la API queda en `http://127.0.0.1:8080/v1` y el modelo se llama `claude-local/goodmai--Qwen4-35B-A3B-PV-MACaQ-3bit-Affine-MLX`.

**Modelo:** [goodmai/Qwen4-35B-A3B-PV-MACaQ-3bit-Affine-MLX](https://huggingface.co/goodmai/Qwen4-35B-A3B-PV-MACaQ-3bit-Affine-MLX) (3 y 4 bits mezclados, 26,9 GB), `basalt models download <repo>`. Usa 16,1 GB de memoria y arranca en unos 15 s. No es el oQ2.5h de oMLX: es otra compresión del mismo Qwen4.

**Velocidad**, con `tools/speed_stream.py` (unos 4.300 tokens de entrada y 512 de salida, enchufado), dos pasadas iguales. Basalt se midió sin razonamiento (`off`, para que el largo sea fijo); oMLX y Magnitude, con razonamiento `low` (pruebas anteriores): la velocidad por token no debería depender de eso, pero no lo comprobé:

| | Lectura (tokens/s) | Escritura (tokens/s) |
|---|---|---|
| Basalt, 3 bits | 278–280 | 24,7 |
| Magnitude, 4 bits (prueba 7) | 349–364 | 20 |
| oMLX, Qwen4 oQ2.5h | 322 | 35 |

No llega a los 79 tokens/s que anuncia el autor: esa cifra usa un fichero de DFlash (`dflash2-q4_0-sel4.pack`) que no encontré publicado, y sin él el propio autor da 32 tokens/s en su M4 Pro. El servidor avisó de que la velocidad bajó a 17 tokens/s tras ocho peticiones y de presión de memoria (1,1 GB libres).

**Pruebas ocultas**, una vuelta, contexto de 80.000, ajustes de Pi como en la prueba 7 (`bench/configs/basalt-qwen4-3bit.json`):

| Tarea | Basalt 3 bits | Qwen4 oQ2.5h con oMLX |
|---|---|---|
| Carrito | 9/9 en 492 s | 9/9 en 71 s |
| Tetris | **0/16**, cortado a los 900 s | 16/16 en 865 s |
| Cron | **0/13**, cortado a los 900 s | 13/13 en 250 s |

En el Tetris y el cron no llegó a escribir una sola línea: pasó los 15 minutos razonando (17.800 y 25.500 caracteres de razonamiento, ninguno de texto). Una prueba corta me confirmó que Basalt sí hace caso a `reasoning_effort: low`, así que no sé por qué razona sin fin con las tareas de Pi. No repetí la vuelta ni probé a ajustar `--reasoning-effort` o `thinking_budget`, así que **el resultado dice que esta configuración no sirve, no que el motor no pueda**.

**Cosas que hay que saber de Basalt:**
- `max_tokens` limita solo la respuesta final. El razonamiento tiene su propio tope (`thinking_budget`, 8.192 por defecto), así que una petición puede generar hasta unos 20.000 tokens aunque pidas 128. Con `chat_template_kwargs: {"enable_thinking": false}` sí se respeta.
- La primera petición de 4.800 tokens no terminó en 20 minutos (el compilador de shaders de Metal estuvo al 80–90% de CPU todo ese tiempo). La cancelé y las siguientes iban bien; no sé qué la atascó.
- Su ficha anuncia contexto de 1M; no probé nada cerca.
- No comprobé si guarda en disco las conversaciones ya leídas (es opcional: `--prompt-cache-disk-mb`).

**Resultado: descartado.** Más lento que oMLX al escribir y sin terminar dos de las tres tareas con esta configuración. Reconsiderarlo si publican el fichero de DFlash o con un Mac con más ancho de banda.

## Prueba 9: MiniCPM5 15B, un modelo más pequeño

25 y 26-12-2026. La idea: un modelo que ocupe menos que Qwen4 deja más sitio para contexto y respuesta. [MiniCPM5-15B-A2.5B](https://huggingface.co/openbmb/MiniCPM5-15B-A2.5B) (15.000 millones de parámetros, 2.500 activos) compara en su ficha, con cifras suyas, a la altura de Qwen3.6 35B; no lo compara con Qwen4.

**Montaje:** [openbmb/MiniCPM5-15B-A2.5B-MLX](https://huggingface.co/openbmb/MiniCPM5-15B-A2.5B-MLX) (4 bits, 9,2 GB, revisión `233b013`, sin código propio) con [mlx-vlm](https://github.com/Blaizzy/mlx-vlm) 0.8.6 en un entorno aparte, porque el oMLX instalado aquí no tiene esta arquitectura. Todo en `download/minicpm5/`, borrado al terminar. Para repetirlo:

```bash
uv venv -p 3.12 download/minicpm5/venv && uv pip install -p download/minicpm5/venv/bin/python mlx-vlm==0.8.6
patch -d download/minicpm5/venv/lib/python3.12/site-packages -p1 < config/mlx-vlm-minicpm5.patch
# descargar los ficheros del modelo en download/minicpm5/model
APC_ENABLED=1 APC_DISK_ENABLED=0 HF_HUB_OFFLINE=1 sandbox-exec -D HOME="$HOME" -f config/sandbox-basalt.sb \
  download/minicpm5/venv/bin/python -m mlx_vlm.server --host 127.0.0.1 --port 8080 --model download/minicpm5/model --enable-thinking --max-num-seqs 1
```

El perfil `config/sandbox-basalt.sb` se escribió para la prueba 8, pero sirve aquí: solo permite escribir en temporales y cachés, y no deja salir a la red salvo a `localhost`. Con el servidor en marcha, las pruebas se lanzan así (`bench/batch.sh` no sirve, porque arranca oMLX):

```bash
QL_PI="$PWD/tools/pi-magnitude" python3 bench/run.py 1 minicpm5-15b-4bit
```

Sin `APC_ENABLED=1` no guarda lo ya leído y cada paso relee toda la conversación. Sin `--host`, escucha en todas las interfaces.

**El parche:** la plantilla del modelo escribe las llamadas a herramientas en XML. Cuando metía código con `<` o `&` sin protegerlo, el lector de `mlx-vlm` las rechazaba y la tarea se cortaba (un carrito se quedó así en 2/9, `minicpm5-15b-4bit-xml-estricto` en los datos). [`config/mlx-vlm-minicpm5.patch`](config/mlx-vlm-minicpm5.patch) lee esas etiquetas tal cual. Las pruebas se hicieron con una primera versión, que además exigía `CDATA` sin espacios alrededor; la corregí al revisarla y la probé con ejemplos, no con el modelo. La prueba de herramientas no detectó el fallo.

**Medidas:** 16/16 llamadas a herramientas; escribe a 41 tokens/s y lee a 364–369 (`tools/speed_stream.py`); ocupa 9,3 GB en reposo, con un pico de 11,2 GB en una conversación corta.

**Pruebas ocultas**, una vuelta por configuración (`bench/configs/minicpm5-*.json`), 15 minutos por tarea. Los ajustes son los de su ficha: con razonamiento, temperatura 1,0 y top_p 0,95; sin él, 0,7, 0,8, top_k 20 y `presence_penalty` 1,5, que en dos filas bajé a 0 porque el código salía deformado:

| Configuración | Contexto / respuesta máxima | Carrito | Tetris | Cron |
|---|---|---|---|---|
| Qwen4 oQ2.5h (vuelta 1 de `final-4bits`) | 80.000 / 12.288 | 9/9 | 16/16 | 13/13 |
| Con razonamiento | 80.000 / 12.288 | 9/9 | 0/16 | 0/13 |
| Sin razonamiento, ajustes de la ficha | 80.000 / 12.288 | 9/9 | 0/16 | 0/13 |
| Sin razonamiento, `presence_penalty` 0 | 80.000 / 12.288 | 9/9 | 11/16 | 0/13 |
| Con razonamiento | 128.000 / 32.768 | – | 13/16 | 0/13 |
| Sin razonamiento, `presence_penalty` 0 | 128.000 / 32.768 | – | 16/16 | 0/13 |

- No admite razonamiento `low`: solo activado o desactivado. Con razonamiento y 12.288 tokens de respuesta, en el Tetris y el cron los gastó pensando sin escribir ningún fichero.
- Lo que le ayudó fue la respuesta más larga, no el contexto: ninguna tarea pasó de unos 32.000 tokens. Los dos Tetris de 32.768 se cortaron por tiempo.
- Con razonamiento, el último cron seguía pensando cuando se acabó el tiempo. Sin él, no llegó a escribir el fichero.
- Sumando su mejor resultado de cada tarea, que le favorece, son 25/38 frente a 38/38.
- **Sin probar:** más de 15 minutos por tarea, versiones de 8 bits y cuánto contexto aguanta como máximo.

**Resultado: descartado.** Ocupa menos y escribe más rápido, pero gasta muchos tokens en cada tarea y no resolvió el cron.

## Prueba 10: cada modelo a su máximo

30 y 31-12-2026, oMLX 0.8.6rc2, enchufado. En vez de medir todos con los mismos ajustes, busqué el mejor de cada uno. Pruebas ocultas de la prueba 1, con hasta 30 minutos por tarea en algunos (`TASK_LIMIT`, en segundos):

| Modelo y mejor configuración | Puntos | Tiempo | Contexto comprobado |
|---|---|---|---|
| **Qwen4 oQ2.5h** `low`, contexto 104.000, respuesta 32.768 (`qwen4-max`) | **76/76** | 42 min | 113.000 (121.000 rechazado) |
| Inkling 2 Mini oQ3h `low` (`inkling-oq3h-low`) | 75/76 | 52 min | 80.000 (no probé más) |
| Qwen3.8 27B oQ3h sin razonamiento (`qwen38-27b-nothink`) | 26/38, una vuelta | 65 min | sin probar |
| Cascade-3 30B sin razonamiento (`cascade-3-nothink-t06`) | 23/38, una vuelta | 37 min | 81.000 |

`pi-local` usa ahora esa misma configuración: 104.000 de contexto y 32.768 de respuesta máxima. Pi recorta la respuesta a lo que quede libre en la ventana, menos 4.096 tokens. Las tareas no pasaron de 28.000 tokens, así que las respuestas largas con conversaciones largas no están medidas. Los tamaños de contexto se probaron una vez cada uno, y el margen depende del contenido (prueba 4). Detalles, ajustes descartados y límites en [`docs/informe-2026-12-31.md`](docs/informe-2026-12-31.md).

Casi todas estas pruebas corrieron sin `sandbox-exec`, porque el modo interactivo de `pi-local` ya no encierra a Pi. Revisé las llamadas a herramientas y no vi accesos a las pruebas ocultas ni a internet; `bench/run.py` ya pasa `--sandbox`.

## Motores y agentes

- **LM Studio:** el modelo se quedaba parado porque casi ninguna llamada a herramientas llegaba bien (1 de 16). Con oMLX llegaron todas.
- **Magnitude:** funciona con Pi y el mismo modelo en 4 bits, con la misma calidad en una vuelta pero a la mitad de velocidad al escribir (prueba 7).
- **Basalt:** corre con Pi y un Qwen4 de 3 bits, a 24,7 tokens/s al escribir, pero se quedó razonando sin escribir en 2 de 3 tareas (prueba 8).
- **Disco externo:** leer el modelo desde un disco USB baja la lectura de 210 a 144 tokens/s y la escritura de 25,5 a 22. Mejor en el disco interno.
- **Pi frente a otros agentes:** Pi usa instrucciones cortas, y aquí cada token leído cuesta tiempo. Le faltaba internet y una forma de comprobar su trabajo; de ahí `--net` y `--loop`.

## Errores de mis pruebas que cambiaron resultados

- **gpt-oss:** oMLX descartaba en silencio sus llamadas mal formadas. Lo corregí con un adaptador y repetí las pruebas; las notas de arriba son las corregidas.
- **Conversación a 8 bits:** la descarté por no dar mejora, sin ver que oMLX no la estaba aplicando.
- **Contexto comprimido:** di por bueno 80.000 tokens a 8 bits porque las pruebas de 80.000 y 96.000 pasaron. Una de 71.900 falló: pasaban por poco. Medí el margen y bajé a 68.000 con 4 bits.
- **Memoria:** primero di por bueno un contexto de 49.152 tokens que nunca había llenado. La prueba específica (`tools/context_test.py`) demostró que no cabía.

## Limitaciones

- Son muy pocas repeticiones: una diferencia de uno o dos puntos no significa nada.
- Solo hay tareas pequeñas en JavaScript, Python, Swift y Kotlin. No dice cómo iría en un proyecto grande.
- El Air no tiene ventilador y pierde velocidad con el uso continuado (prueba 5); no medí la temperatura ni sesiones de horas.
- Las pruebas 7 (Magnitude) y 8 (Basalt) son de una sola vuelta y de un solo modelo cada una, con compresiones distintas a la elegida; tampoco hay datos de otras memorias.
- Las versiones de Qwen4 usaron versiones distintas de oMLX (0.8.5 y 0.8.6rc2, que la elegida necesita). Parte de la diferencia de velocidad puede venir de ahí.

## Repetir las pruebas

```bash
QL_PI="$PWD/tools/pi-magnitude" python3 bench/run.py 1 magnitude-nvfp4   # prueba 7: con Magnitude en marcha y el modelo cargado; batch.sh no sirve, porque arranca oMLX
bench/batch.sh 2 qwen4-oq25-low       # 2 vueltas; las configuraciones están en bench/configs/
bench/batch.sh 1 final                # lo que usa pi-local (lee pi-home/models.json)
TASK_LIMIT=1800 bench/batch.sh 1 qwen38-27b-nothink   # prueba 10: más tiempo por tarea; el modelo tiene que estar en models/
bash tests/pi-task/test_pi_task.sh    # pruebas de pi-task (con un Pi simulado, sin servidor)
bash tests/pi-task/test_skill.sh      # pruebas de la skill (las de pi-local y el informe están en la misma carpeta)
./serve-omlx.sh                       # servidor suelto, para lo de abajo
python3 tools/bench_api.py http://127.0.0.1:8000/v1 Qwen4-35B-A3B-oQ2.5h prueba   # velocidad
python3 tools/toolprobe.py 4 http://127.0.0.1:8000/v1 Qwen4-35B-A3B-oQ2.5h        # llamadas a herramientas
python3 tools/context_test.py                                                     # memoria
```

Para probar otro modelo, ponlo en `models/`, añade su entrada en `omlx-base/model_settings.json` y su configuración en `bench/configs/`. Para usarlo con `pi-local`, añádelo también a `pi-home/models.json` y pon `QL_MODEL=nombre-de-la-carpeta`.

Si ya lo tenías instalado, `setup.sh` descarga el modelo borrador pero no toca tu configuración, y se para si falta la compresión. Para activar DFlash y la compresión, copia las tres líneas `mtp_enabled`, `dflash_enabled` y `dflash_draft_model` y las cuatro que empiezan por `turboquant` de `config/model_settings.json` a la entrada del modelo en `omlx-base/model_settings.json`.

## Licencia

MIT para el código de este repositorio, salvo `config/omlx-6015.patch`, que es código de oMLX bajo Apache 2.0 ([`config/omlx-LICENSE`](config/omlx-LICENSE), [`config/omlx-NOTICE`](config/omlx-NOTICE)), y `config/mlx-vlm-minicpm5.patch`, que modifica código de [mlx-vlm](https://github.com/Blaizzy/mlx-vlm), bajo MIT ([`config/mlx-vlm-LICENSE`](config/mlx-vlm-LICENSE)). Los modelos y programas que descarga tienen las suyas.
