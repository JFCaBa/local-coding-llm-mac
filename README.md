# Programar con un modelo local en un MacBook Air M4 de 24 GB

Pruebas hechas del 15 al 17 de diciembre de 2026 para encontrar la mejor forma de programar con un modelo local en este equipo, y los scripts para repetirlas.

**Resultado:** [oMLX](https://github.com/jundot/omlx) como servidor, [Pi](https://www.npmjs.com/package/@earendil-works/pi-coding-agent) como agente y [Qwen4 35B A3B oQ2.5h](https://huggingface.co/Jundot/Qwen4-35B-A3B-oQ2.5h-mtp) sin la parte de imágenes, con razonamiento `low`. Escribe a unos 35 tokens/s, hace un Tetris en HTML en minuto y medio y aguanta conversaciones de unos 40.000 tokens.

## Equipo

| | |
|---|---|
| Ordenador | MacBook Air (Mac16,12), Apple M4 de 10 núcleos, sin ventilador |
| Memoria | 24 GB compartidos entre CPU y GPU; Metal permite usar 17,8 GB |
| Sistema | macOS 27.2.1 |

## Instalar y usar

Hacen falta un Mac con Apple Silicon y 24 GB, unos 34 GB libres durante la instalación, Google Chrome, y `brew install uv node`.

```bash
./setup.sh                      # instala todo dentro de esta carpeta y descarga el modelo
cd ~/mi-proyecto
/ruta/a/este/repo/qwen-local    # abre Pi con el modelo local
```

```bash
qwen-local --net                          # con internet: npm, git y páginas web
qwen-local --loop "npm test" "tarea"      # repite hasta que la comprobación pase (4 intentos; --max lo cambia)
qwen-local --loop "probar-html --juego" "haz un tetris en un solo html"
```

Pi ejecuta órdenes sin preguntar, así que trabaja encerrado con `sandbox-exec`: solo puede escribir en la carpeta del proyecto, en archivos temporales y en sus propias sesiones, y sin `--net`, no tiene internet. Al salir se cierra el servidor y se libera la memoria.

El modelo necesita `trust_remote_code`: su repositorio incluye código Python que se ejecuta al cargarlo. Los archivos de su tokenizador son idénticos a los oficiales de Qwen, y `setup.sh` fija la versión exacta que revisé.

## Configuración final

| Parámetro | Valor | Motivo |
|---|---|---|
| Razonamiento | `low` | Con más, gasta el tiempo pensando y llega a no entregar nada |
| Temperatura / top_p / top_k | 0,6 / 0,95 / 20 | Con la otra versión de Qwen4, 0,6 sacó 75/76 y 1,0 sacó 71/76 |
| Contexto | 40.960 tokens | Por encima de unos 42.000 se acaba la memoria |
| Resumen automático de Pi | a partir de 28.672 tokens | Deja sitio para la respuesta |
| Respuesta máxima | 12.288 tokens | |
| Límite de memoria de oMLX | 18 GB | Con el límite dinámico cortaba peticiones según lo que hubiera abierto |
| Tabla de n-gramas | en el SSD | Son 12,8 GB que no caben en memoria |
| Tokens por adelantado | DFlash, con un [modelo borrador](https://huggingface.co/incoai/Qwen4-35B-A3B-DFlash2) de 0,8 GB | Alrededor de un 5% más rápido que MTP; ver la prueba 5 |

Quitar los datos de imagen del modelo (`tools/strip_vision.py`) ahorra 0,89 GB de memoria. Parece poco, pero la mayor conversación sin cortes pasó de unos 32.000 tokens, con algún rechazo ya a los 25.000, a unos 41.000.

## Modelos probados

Todos con oMLX y Pi, salvo donde se indica.

| Modelo | Escritura (tokens/s) | Lectura (tokens/s) | Veredicto |
|---|---|---|---|
| **Qwen4 35B A3B oQ2.5h** (Jundot) | 37–41 | 275–320 | **Elegido** |
| Qwen4 35B A3B omko 24 GB | 31 | 230–256 | Buena; más lenta y ocupa más |
| Inkling 2 Mini oQ3.5e | 21–23 | 190–196 | La mejor en pruebas de código, la peor en HTML; se quedó sin memoria hacia los 23.000 tokens |
| gpt-oss 20B | 32–37 | ~334 | Muy rápido, pero se rinde o no termina en tareas largas |
| Qwen3 Coder 30B A3B, 4 bits | 29–39 | 185 | Solo Tetris en HTML: más fallos que Qwen4 |
| Qwen4 35B A3B 2 bits (VisualInference, en LM Studio) | 25,5 | 210 | Solo 1 de 16 llamadas a herramientas llegó bien |

La velocidad se mide con conversaciones cortas (hasta 11.000 tokens); con 20.000–40.000, la elegida escribe a 26–35 tokens/s. La primera lectura de una conversación de 30.000 tokens tarda unos dos minutos; los mensajes siguientes, 10–20 segundos, porque oMLX guarda lo ya leído.

## Prueba 1: código con pruebas ocultas

Tres tareas que el modelo resuelve solo, con un máximo de 15 minutos cada una. Después se puntúan con pruebas que el modelo no ve: un fallo que arreglar en un carrito (9), un motor de Tetris (16) y un analizador de expresiones cron (13). Dos vueltas por configuración, 76 puntos posibles.

| Configuración | Puntos | Tiempo total | Cortes por tiempo |
|---|---|---|---|
| Inkling `low` | **76/76** | 46 min | 0 |
| Qwen4 omko `high`, temp. 0,6 | 75/76 | 50 min | 1 |
| **Qwen4 oQ2.5h `low`, temp. 0,6** | 74/76 | 42 min | 1 |
| **La misma, con la configuración final (DFlash)** | 73/76 | **38 min** | 1 |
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

La configuración final es la misma sin la parte de imágenes, con los límites nuevos y con DFlash; en los datos se llama `final`, y `final-mtp` es la anterior, con MTP. En esta prueba la elegida no es la primera: gana por velocidad, por la memoria que deja libre y por el resto de pruebas.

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

## Prueba 5: ajustes de velocidad

Con las mismas preguntas y temperatura 0, hasta 600 tokens por respuesta. Cada ajuste se compara con la configuración con MTP medida en rondas cercanas, porque el Mac se va frenando.

| Ajuste | Escritura (tokens/s) | Con MTP, cerca | Resultado |
|---|---|---|---|
| **DFlash** | 53–54 | 50–51 | **Elegido.** Con el Mac caliente casi no se nota: 49,3 frente a 48,7 |
| MTP con máximo de 2, 4 o 5 tokens | 43–49 | 43–51 | Sin mejora |
| Memoria de conversación a 8 bits | 43,3 | 43,1 | Sin mejora |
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

## Motores y agentes

- **LM Studio:** el modelo se quedaba parado porque casi ninguna llamada a herramientas llegaba bien (1 de 16). Con oMLX llegaron todas.
- **Disco externo:** leer el modelo desde un disco USB baja la lectura de 210 a 144 tokens/s y la escritura de 25,5 a 22. Mejor en el disco interno.
- **Pi frente a otros agentes:** Pi usa instrucciones cortas, y aquí cada token leído cuesta tiempo. Le faltaba internet y una forma de comprobar su trabajo; de ahí `--net` y `--loop`.

## Errores de mis pruebas que cambiaron resultados

- **gpt-oss:** oMLX descartaba en silencio sus llamadas mal formadas. Lo corregí con un adaptador y repetí las pruebas; las notas de arriba son las corregidas.
- **Memoria:** primero di por bueno un contexto de 49.152 tokens que nunca había llenado. La prueba específica (`tools/context_test.py`) demostró que no cabía.

## Limitaciones

- Son muy pocas repeticiones: una diferencia de uno o dos puntos no significa nada.
- Solo hay tareas pequeñas en JavaScript y Python. No dice cómo iría en un proyecto grande.
- El Air no tiene ventilador y pierde velocidad con el uso continuado (prueba 5); no medí la temperatura ni sesiones de horas.
- Las versiones de Qwen4 usaron versiones distintas de oMLX (0.8.5 y 0.8.6rc2, que la elegida necesita). Parte de la diferencia de velocidad puede venir de ahí.

## Repetir las pruebas

```bash
bench/batch.sh 2 qwen4-oq25-low       # 2 vueltas; las configuraciones están en bench/configs/
bench/batch.sh 1 final                # lo que usa qwen-local
./serve-omlx.sh                       # servidor suelto, para lo de abajo
python3 tools/bench_api.py http://127.0.0.1:8000/v1 Qwen4-35B-A3B-oQ2.5h prueba   # velocidad
python3 tools/toolprobe.py 4 http://127.0.0.1:8000/v1 Qwen4-35B-A3B-oQ2.5h        # llamadas a herramientas
python3 tools/context_test.py                                                     # memoria
```

Para probar otro modelo, ponlo en `models/`, añade su entrada en `omlx-base/model_settings.json` y su configuración en `bench/configs/`. Para usarlo con `qwen-local`, añádelo también a `pi-home/models.json` y pon `QL_MODEL=nombre-de-la-carpeta`.

Si ya lo tenías instalado, `setup.sh` descarga el modelo borrador pero no toca tu configuración. Para activar DFlash, copia las tres líneas `mtp_enabled`, `dflash_enabled` y `dflash_draft_model` de `config/model_settings.json` a la entrada del modelo en `omlx-base/model_settings.json`.

## Licencia

MIT para el código de este repositorio. Los modelos y programas que descarga tienen las suyas.
