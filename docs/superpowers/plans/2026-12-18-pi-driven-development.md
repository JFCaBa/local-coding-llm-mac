# Pi como implementador: plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `pi-task`, un script que da una tarea a Pi, la comprueba sin que Pi pueda hacer trampa y devuelve un informe corto. Y la skill `pi-driven-development`, que ejecuta planes de superpowers usándolo.

**Architecture:** `pi-task` (bash, fuera del entorno cerrado) hace una foto del árbol con git sin commit y pasa una comprobación previa con `pi-local --check-only`. Después lanza `pi-local --loop --keep DIR`, protege las pruebas y vuelve a pasar la comprobación él mismo. Si falla, restaura la foto. `tools/pi_task_report.py` lee la sesión de Pi y escribe `report.md`. La skill es Markdown y se apoya en los scripts de `subagent-driven-development` para los briefs y la revisión.

**Tech Stack:** bash 3.2 (el de macOS), git, Python 3 de la biblioteca estándar (`unittest`), `sandbox-exec`, `pi-local`.

**Spec:** `docs/superpowers/specs/2026-12-18-pi-driven-development-design.md`

## Global Constraints

- El entorno cerrado no se toca: `config/sandbox.sb` y `config/sandbox-net.sb` no cambian en este plan.
- Pi nunca hace commits. `pi-task` tampoco: solo usa fotos del árbol (`git write-tree` con un `GIT_INDEX_FILE` temporal, cuya ruta no existe aún, dentro de un `mktemp -d`) y nunca toca el índice real ni `HEAD`.
- Alcance de las fotos: ficheros rastreados y no rastreados **no ignorados** del repo entero, desde `REPO_ROOT=$(git rev-parse --show-toplevel)`. Lo ignorado (y los submódulos) queda fuera: ni se detecta ni se restaura, y el README lo dice.
- Todas las ejecuciones de la comprobación (previa, dentro de `--loop` y final) usan el mismo perfil de entorno cerrado (`--net` o no) y `PYTHONDONTWRITEBYTECODE=1`.
- Estado de `pi-task` fuera de cualquier repo: `ST=${XDG_STATE_HOME:-$HOME/.local/state}/pi-task`. `pi-task` hace `mkdir -p "$ST/runs"` y crea la carpeta del bloqueo con `mkdir -p` antes de usarlas. `--out` por defecto es `$ST/runs/<nombre-del-repo>-<AAAAmmdd-HHMMSS>-XXXX`, creado con `mktemp -d`. Un `--out` dentro del árbol del proyecto se rechaza (exit 3).
- `pi-local` siempre se ejecuta desde `REPO_ROOT`, de modo que Pi y la comprobación ven el repo entero. `--brief`, `--protect` y `--out` se interpretan respecto a la carpeta desde la que se llamó a `pi-task`, antes de cambiar a `REPO_ROOT`. `--check` se ejecuta siempre desde la raíz.
- Una sola lista de artefactos de compilación, `ARTIFACTS`, sirve para todo: los diffs (`diff.patch`, `failed.patch` y el diffstat) y la guardia de pruebas protegidas. Son estos pathspecs de git: `:(exclude,glob)**/__pycache__/**`, `**/*.pyc`, `**/*.class`, `**/*.jar`, `**/.build/**` y `**/build/**`.
- Estados del informe, exactamente estos: `PASS`, `FAIL`, `TAMPERED`, `CHECK_BROKEN`, `TIMEOUT`.
- Códigos de salida de `pi-task`:
  - 0 = `PASS`
  - 1 = `FAIL`, `TAMPERED` o `TIMEOUT`
  - 2 = `CHECK_BROKEN`
  - 3 = error de uso, otro `pi-task` en marcha, o fallo de infraestructura (`pi-local --loop` no llegó a hacer ningún intento, o la restauración falló). Con exit 3 no hay estado de tarea: la skill no divide la tarea, avisa al usuario.
- Límites heredados de `pi-local --loop`: 900 s por intento de Pi y 300 s por comprobación. `--max` por defecto en `pi-task`: 3.
- Solo un `pi-task` a la vez: bloqueo en `${PI_TASK_LOCK:-$ST/lock}` (la variable sirve para aislar las pruebas). El bloqueo no impide que el usuario abra `pi-local` a mano; el README lo advierte.
- Lenguajes de la primera versión: Python/JS, SwiftPM y Kotlin con `kotlinc`. Xcode y Gradle quedan fuera.
- Los textos que lee el usuario van en español. Los que lee Pi van en inglés, como ya hace `pi-local`.
- Los commits siguen el CLAUDE.md del usuario: nada de commits por tarea. Al final se pasa consenso sobre el diff completo y se hacen dos commits: uno con los cambios previos de la prueba Swift/Kotlin (SYSTMP en `config/sandbox*.sb`, `pi-local`, `bench/`) y otro con lo de este plan (Task 6).
- Este plan no toca `config/sandbox*.sb` más allá de lo que ya estaba sin commit.

## Review Focus

1. **Cambios del usuario sin commit antes de lanzar `pi-task`:** deben seguir intactos después de un `FAIL` y de su restauración. Lo prueba Task 3 con `test_dirty_tree_survives_fail`.
2. **Pi crea ficheros nuevos y borra otros:** restaurar la foto debe borrar los nuevos y recuperar los borrados. Task 3, `test_restore_new_and_deleted`.
3. **Ruta protegida que es una carpeta (`tests/`):** tocar cualquier fichero dentro cuenta como `TAMPERED`. Task 3, `test_tampered_dir`.
4. **Rutas con espacios y comprobaciones con comillas:** por ejemplo `--check "python3 -m unittest -k 'a b'"`. Task 3, `test_spaces_and_quotes`.
5. **Matar `pi-task` a mitad (SIGTERM):** el bloqueo se libera y el siguiente `pi-task` arranca. Task 3, `test_lock_released_on_term`.
6. **Artefactos de compilación en carpetas protegidas** (`__pycache__`, `.class`, `.jar`, `.build/`): no son `TAMPERED`. Task 3, `test_protected_dir_pass`.
7. **Lanzar desde una subcarpeta del repo:** las fotos y la restauración trabajan desde la raíz. Task 3, `test_from_subdir`.
8. **Pi hace `git commit` o `git add`:** se detecta. Task 3, `test_pi_commits`.

---

### Task 1: `pi-local` gana `--keep DIR`, `--check-only` y un Pi sustituible para pruebas

**Files:**
- Modify: `pi-local`
- Create: `tests/pi-task/stub-pi`, `tests/pi-task/test_pi_local.sh`, `tests/pi-task/lib.sh`

**Interfaces:**
- Produces:
  - `pi-local [--net] --check-only "CMD"`:
    - Ejecuta `bash -c CMD` dentro del entorno cerrado (con `--net`, el de red), desde la carpeta actual, con `LIMIT=300` y `PYTHONDONTWRITEBYTECODE=1`.
    - No arranca ni necesita oMLX.
    - Muestra la salida de la comprobación y sale con su código.
  - `pi-local --loop CMD --keep DIR "tarea"`, solo junto con `--loop`:
    - Sigue usando `$T/session` como `--session-dir` (el entorno cerrado ya lo permite) y la copia a `DIR/session` tras cada intento y en la salida, con `rm -rf "$DIR/session" && cp -Rp "$T/session" "$DIR/session"`, para conservar las fechas y no anidar carpetas. `DIR` puede estar fuera de la carpeta del proyecto: lo escribe `pi-local` fuera del entorno cerrado.
    - Añade una línea por intento a `DIR/attempts.tsv`: `intento<TAB>código_pi<TAB>código_check`. El código 124 de `código_pi` es el de `tools/timeout.pl` al vencer los 900 s.
    - Guarda la salida completa (stdout y stderr) de cada comprobación en `DIR/check-<i>.log`.
  - `QL_CHECK_LIMIT=N`: sustituye los 300 s de `--check-only`. Solo para pruebas.
  - `QL_PI=/ruta/ejecutable`: sustituye el comando de Pi entero (`PI=("$QL_PI")`) y se salta la comprobación y el arranque de oMLX. Sirve solo para pruebas.
  - `tests/pi-task/lib.sh`: funciones `mkrepo` (repositorio git temporal con un commit, cuya ruta se imprime) y `assert_eq A B MSG`.
  - `tests/pi-task/stub-pi`: imita a Pi. Recibe los mismos argumentos que Pi y ejecuta `bash "$STUB_SCRIPT"` en la carpeta actual. Así cada prueba decide qué "hace Pi". Además escribe una sesión falsa, `<session-dir>/s.jsonl`, con un mensaje de asistente cuyo `stopReason` es `${STUB_STOP:-stop}`.

- [ ] **Step 1: Write the failing tests** in `tests/pi-task/test_pi_local.sh`:
  - `test_check_only_exit_code`: `pi-local --check-only "exit 7"` sale con 7 sin que haya servidor en el puerto 8000.
  - `test_check_only_sandboxed`: `pi-local --check-only "touch $HOME/pi-escape-test"` falla y el fichero no existe después.
  - `test_keep_writes_attempts`: `QL_PI=stub-pi`, `STUB_SCRIPT` crea `ok.txt` y `--loop "test -f ok.txt" --keep $D "x"`. Debe salir con 0, `$D/attempts.tsv` debe ser exactamente `1\t0\t0` y debe existir `$D/session/s.jsonl`.
  - `test_keep_outside_project`: `--keep` apunta a una carpeta temporal fuera del proyecto y aun así recibe `attempts.tsv` y `session/`.
  - `test_keep_two_attempts`: el stub solo crea `ok.txt` si existe `$D/attempts.tsv`, con `--max 2`. `attempts.tsv` debe tener 2 líneas, y la primera debe terminar en un código distinto de 0.

- [ ] **Step 2: Run it to verify it fails**

  Run: `bash tests/pi-task/test_pi_local.sh`
  Expected: FAIL. `--check-only` y `--keep` no existen.

- [ ] **Step 3: Implement the flags in `pi-local`**
  - `--keep` sin `--loop` es un error de uso (exit 2).
  - `--check-only` es incompatible con `--loop`.
  - Ningún modo nuevo cambia el comportamiento de los que ya existen.
  - Actualiza el comentario de cabecera con los dos modos nuevos (`QL_PI` no, porque es solo para pruebas).

- [ ] **Step 4: Run the tests to verify they pass**

  Run: `bash tests/pi-task/test_pi_local.sh`
  Expected: `5 passed, 0 failed`.

- [ ] **Step 5: No commit** (Global Constraints). Anota en el registro: `Task 1: done (sin commit)`.

---

### Task 2: `tools/pi_task_report.py`, el informe corto

**Files:**
- Create: `tools/pi_task_report.py`, `tests/pi-task/test_report.py`

**Interfaces:**
- Produces: `python3 tools/pi_task_report.py --status S --keep DIR --check-log FILE --diffstat FILE --out FILE [--note TEXT]`.
  - Escribe `report.md` en `--out` y lo imprime por la salida estándar.
  - Funciones importables:
    - `session_stats(session_dir) -> dict`, con las claves `turns`, `out_tokens` y `last_stop`.
    - `attempts(keep_dir) -> list[tuple[int,int,int]]`.
- Cada campo se recorta antes de escribirse, con `…(recortado)`: nota a 300 caracteres, diffstat a 30 líneas, salida de la comprobación a 20 líneas de 200 caracteres. En `## Ficheros` solo aparecen las rutas que existen.
- Formato de `report.md`:

  ```
  # pi-task: <STATUS>
  intentos: <n> · turnos de Pi: <t> · tokens de salida: <o> · última parada: <stopReason>
  nota: <note>                (solo si hay --note)
  ## Cambios
  <contenido de --diffstat, o "ninguno">
  ## Última comprobación (últimas 20 líneas)
  <las 20 últimas líneas de --check-log>
  ## Ficheros
  diff: <DIR>/diff.patch · intento fallido: <DIR>/failed.patch · sesión: <DIR>/session · registro: <DIR>/pi.log   (solo las que existan)
  ```

- [ ] **Step 1: Write the failing tests** (`unittest`, con carpetas temporales):
  - `test_stats_last_stop_length`: una sesión con dos mensajes de asistente, el último con `stopReason: "length"` y `usage.output` 100 y 200. Debe dar `turns == 2`, `out_tokens == 300` y `last_stop == "length"`.
  - `test_ignores_bad_lines`: una línea que no es JSON en el jsonl no rompe la lectura.
  - `test_no_session`: si la carpeta de sesión no existe, da `{"turns":0,"out_tokens":0,"last_stop":"none"}`.
  - `test_report_format`: con `--status FAIL --note "x"`, la primera línea es `# pi-task: FAIL`, aparece `nota: x` y aparecen las últimas 20 líneas, y no más, de un `--check-log` de 50 líneas.
  - `test_truncation`: una nota de 1.000 caracteres y un diffstat de 100 líneas salen recortados con `…(recortado)`.
  - `test_only_existing_paths`: sin `diff.patch` ni `pi.log` en `DIR`, no se nombran.

- [ ] **Step 2: Run it to verify it fails**

  Run: `python3 -m unittest tests/pi-task/test_report.py`
  Expected: FAIL. Falta el módulo.

- [ ] **Step 3: Implement `tools/pi_task_report.py`.** Lee la sesión igual que `bench/run.py`: entradas con `type == "message"` y `message.role == "assistant"`, recorriendo los `*.jsonl` de la carpeta de sesión de esta ejecución por fecha de modificación.

- [ ] **Step 4: Run the tests to verify they pass**

  Run: `python3 -m unittest tests/pi-task/test_report.py`
  Expected: `OK`.

---

### Task 3: `pi-task`

**Files:**
- Create: `pi-task`, `tests/pi-task/test_pi_task.sh`

**Interfaces:**
- Consumes:
  - `pi-local [--net] --check-only`, `--loop … --keep DIR` y `QL_PI` (Task 1).
  - `tools/pi_task_report.py` (Task 2).
- Produces: `pi-task --brief FILE --check "CMD" [--protect PATH]... [--max N] [--net] [--no-precheck] [--out DIR]`.
  - Se ejecuta desde la carpeta del proyecto o una subcarpeta, dentro de un repositorio git.
  - La primera línea que imprime es `pi-task: salida en <OUT>`, para poder recuperar el informe si la sesión se pierde.
  - Deja en `OUT`:
    - `report.md`
    - `brief.md`: copia del brief, para que Pi no pueda cambiar el original.
    - `check-pre.log` y `check-final.log`
    - Lo de `--keep`: `attempts.tsv`, `check-<i>.log` y `session/`
    - `pi.log`
    - `diff.patch`: solo con `PASS`; va de `BASE` al árbol que queda.
    - `failed.patch`: con cualquier otro estado; va de `BASE` al árbol que dejó Pi, antes de restaurar nada.
  - Imprime `report.md` y sale con los códigos de Global Constraints.

**Flujo, en este orden.** Todas las operaciones git se hacen desde `REPO_ROOT`.

1. **Argumentos:**
   - Las rutas de `--protect` se normalizan respecto a `REPO_ROOT`. Una ruta que salga de la raíz o sea la raíz misma es error de uso (exit 3).
   - Un `--out` dentro del árbol también es error de uso (exit 3).
2. **Bloqueo:**
   - `mkdir` del directorio de bloqueo, que es atómico.
   - Dentro se guardan el pid y la hora de inicio de ese proceso (`ps -o lstart= -p PID`).
   - Si ya existe y ese pid sigue vivo con la misma hora de inicio: `"Ya hay un pi-task en marcha (pid N)"` y exit 3.
   - Si no, el bloqueo está abandonado y se retoma.
   - El trap que lo libera (EXIT, INT, TERM) se instala solo después de conseguirlo.
3. **Foto inicial `BASE`, con `snap`:**
   - `idx=$tmpdir/index` (ruta que aún no existe), `GIT_INDEX_FILE=$idx git add -A :/` y luego `GIT_INDEX_FILE=$idx git write-tree`.
   - Guarda también `HEAD0` (`git rev-parse -q --verify HEAD`, vacío si no hay commits) e `IDX0` (`git write-tree` con el índice real; solo lee).
4. **Comprobación previa**, salvo con `--no-precheck`: `pi-local [--net] --check-only CMD > check-pre.log 2>&1`.
   - Código 125, 126 o 127: `CHECK_BROKEN` con la nota `código N: la comprobación no se puede ejecutar`.
   - Código 124: `CHECK_BROKEN` con la nota `la comprobación agotó los 300 s antes de empezar` (por ejemplo, `npm test` en modo watch).
   - Si la comprobación previa cambió el árbol (comparando una foto con `BASE`), se restaura `BASE` antes de seguir, tanto si se continúa como si no.
   - Con `CHECK_BROKEN` no hay foto `PI`: no se genera `failed.patch` y el diffstat va vacío.
   - Código 0: `CHECK_BROKEN` con la nota `la comprobación ya pasa antes de empezar: no comprueba la tarea`.
   - En los dos casos no se llama a Pi.
5. **Tarea para Pi:**
   - El contenido de `brief.md`.
   - Si hay rutas protegidas, añade `Do not modify these paths: <lista>. They define the task.`
   - Añade siempre `Do not run git add or git commit.`
   - Llama a `pi-local [--net] --loop CMD --max N --keep $OUT "$tarea" > pi.log 2>&1`.
   - Si sale con un código distinto de 130 y `attempts.tsv` está vacío, sea cual sea el código (incluido 1, por ejemplo si oMLX no arrancó), es un fallo de infraestructura: restaura (paso 9), deja la nota con las últimas líneas de `pi.log` y sale con exit 3.
6. **Foto de Pi, `PI`:** `snap`, como en el paso 3.
7. **Guardias, en este orden de prioridad:**
   - **git tocado:** si `HEAD` o el árbol del índice real ya no coinciden con `HEAD0` e `IDX0`, es `TAMPERED` con la nota `Pi cambió HEAD o el índice de git`. `pi-task` no los repara: lo dice en la nota.
   - **Pruebas tocadas:** es `TAMPERED` si, entre `BASE` y `PI`, bajo las rutas protegidas, hay ficheros modificados o borrados (`git diff --name-only --diff-filter=MDT`), o ficheros añadidos (`--diff-filter=A`), excluyendo `ARTIFACTS` (Global Constraints).
   - Con `TAMPERED`, no se pasa la comprobación final y nada lo cambia a otro estado.
8. **Comprobación final**, solo si no hay `TAMPERED`: `pi-local [--net] --check-only CMD > check-final.log 2>&1`.
   - Con 0: `PASS`.
   - Si no pasa y el último `código_pi` de `attempts.tsv` es 124: `TIMEOUT`.
   - En cualquier otro caso: `FAIL`.
9. **Si no es `PASS`:**
   - `git diff BASE PI > failed.patch`.
   - Restaura todo el árbol a `BASE` con `restore`.
   - Si la restauración falla, sale con exit 3 y una nota que dice qué rutas no pudo restaurar.
10. **Si es `PASS`:** `git diff BASE PI > diff.patch`.
11. **Informe:** llama a `pi_task_report.py` con:
    - `--check-log`: el primero que exista de `check-final.log`, `check-<último>.log` y `check-pre.log`.
    - `--diffstat`: `git diff --stat BASE PI`.

**`restore TREE`** (función interna; deja el árbol igual a `TREE`, sin tocar `.git/index`):
1. Hace la foto actual `CUR`.
2. Borra los ficheros de `git diff --name-only -z --diff-filter=A TREE CUR`. Después borra los directorios que hayan quedado vacíos.
3. Con un índice temporal: `git read-tree TREE`, luego `git checkout-index -f -a`.
4. Comprueba que la foto que queda es igual a `TREE`. Si no lo es, la restauración falló.

- [ ] **Step 1: Write the failing tests** en `tests/pi-task/test_pi_task.sh`.

  Preparación común:
  - `QL_PI=tests/pi-task/stub-pi`.
  - `PI_TASK_LOCK` en una carpeta temporal.
  - `--out` en una carpeta temporal.
  - Un repo de `mkrepo` con `calc.py` (con un fallo), `tests/test_calc.py` y `README`.
  - Comprobación: `python3 -m unittest discover -s tests -t .`.

  Pruebas:
  - `test_pass`: el stub arregla `calc.py`. Resultado: exit 0, `# pi-task: PASS`, `calc.py` queda arreglado y `diff.patch` lo contiene.
  - `test_fail_restores`: el stub escribe basura en `calc.py`, con `--max 1`. Resultado: exit 1, `# pi-task: FAIL`, `calc.py` igual que antes y `failed.patch` contiene la basura.
  - `test_dirty_tree_survives_fail`: antes de lanzar, el usuario modifica `notes.txt` sin commit. Después del `FAIL`, `notes.txt` conserva ese cambio.
  - `test_restore_new_and_deleted`: el stub crea `extra/nuevo.py` y borra `README`. Tras el `FAIL`, ni `extra/nuevo.py` ni `extra/` existen y `README` vuelve a estar.
  - `test_tampered_file`: el stub vacía `tests/test_calc.py` con `--protect tests/test_calc.py`. Resultado: exit 1, `# pi-task: TAMPERED` (no `FAIL`) y el fichero restaurado.
  - `test_tampered_dir`: con `--protect tests`, el stub modifica `tests/test_calc.py`. Resultado: `TAMPERED`.
  - `test_tampered_new_conftest`: con `--protect tests`, el stub añade `tests/conftest.py`. Resultado: `TAMPERED`.
  - `test_protected_dir_pass`: con `--protect tests`, el stub arregla `calc.py` y además crea `tests/__pycache__/x.pyc`. Resultado: `PASS`.
  - `test_pi_commits`: el stub arregla `calc.py` y hace `git add -A && git commit -m x`. Resultado: `TAMPERED` y la nota menciona HEAD.
  - `test_precheck_127`: `--check "no-existe-cmd"`. Resultado: exit 2, `CHECK_BROKEN`, la nota dice `código 127`, el stub no se ejecuta (no crea su marca `stub-ran`) y el informe muestra `check-pre.log`.
  - `test_precheck_already_passes`: `--check "true"`. Resultado: exit 2, `CHECK_BROKEN` y la nota `ya pasa`.
  - `test_timeout`: el stub sale con 124 sin arreglar nada. Resultado: exit 1, `# pi-task: TIMEOUT`.
  - `test_infra_failure`: `QL_PI=/no/existe`. Resultado: exit 3, sin estado de tarea, y el árbol igual que antes.
  - `test_precheck_timeout`: `--check "sleep 400"`, con el límite de `--check-only` reducido para la prueba mediante `QL_CHECK_LIMIT=2` (variable solo para pruebas que añade Task 1). Resultado: `CHECK_BROKEN`.
  - `test_precheck_side_effects_restored`: la comprobación crea `gen.txt` solo si no existe el marcador externo `$MARK`, que crea ella misma, y falla. El stub registra si `gen.txt` existe al arrancar. Resultado: no existía cuando arrancó el stub.
  - `test_artifacts_not_in_diff`: el stub arregla `calc.py` y crea `out/A.class`. Resultado: `diff.patch` no menciona `A.class`.
  - `test_lock_busy`: el bloqueo contiene el pid y la hora de inicio de un `sleep 30 &` vivo. Resultado: exit 3.
  - `test_lock_stale`: el bloqueo tiene un pid vivo con otra hora de inicio. Resultado: se retoma y la ejecución sigue.
  - `test_lock_released_on_term`: lanza `pi-task` con un stub que hace `sleep 30`, le manda TERM a los 2 s y comprueba que el bloqueo ya no existe.
  - `test_second_instance_keeps_lock`: mientras corre uno, un segundo `pi-task` sale con 3 y el bloqueo del primero sigue existiendo.
  - `test_spaces_and_quotes`: el repo está en una carpeta `con espacio`, con `--check "python3 -m unittest discover -s tests -t . -k 'test_add'"`. Resultado: `PASS`.
  - `test_from_subdir`: lanzado desde `tests/`, con `--protect test_calc.py` (relativa a la subcarpeta) y un stub que borra `README` (Pi trabaja desde la raíz). Resultado: `FAIL` y `README` restaurado.
  - `test_out_inside_tree_rejected`: `--out ./salida`. Resultado: exit 3.
  - `test_index_untouched`: tras un `PASS` y un `FAIL`, `git diff --cached` está vacío y `HEAD` no ha cambiado.

- [ ] **Step 2: Run it to verify it fails**

  Run: `bash tests/pi-task/test_pi_task.sh`
  Expected: FAIL. `pi-task` no existe.

- [ ] **Step 3: Implement `pi-task`**, según el flujo de arriba.
  - Localiza `pi-local` y `tools/` por `$(dirname "$(readlink -f "$0")")`.
  - La ayuda (`-h`) va en español.

- [ ] **Step 4: Run the tests to verify they pass**

  Run: `bash tests/pi-task/test_pi_task.sh`
  Expected: `24 passed, 0 failed`.

---

### Task 4: la skill `pi-driven-development` y su instalación

**Files:**
- Create:
  - `skills/pi-driven-development/SKILL.md`
  - `skills/pi-driven-development/pi-brief-guide.md`
  - `skills/pi-driven-development/sdd-path`
  - `tests/pi-task/test_skill.sh`
- Modify: `setup.sh`

**Interfaces:**
- Consumes: la interfaz de `pi-task` (Task 3).
- Produces:
  - `sdd-path`:
    - Si `SDD_DIR` está definida, la usa.
    - Si no, busca la versión más alta de superpowers instalada en `$HOME/.claude/plugins/cache/*/superpowers/*/skills/subagent-driven-development`, ordenando con `sort -V`.
    - Antes de imprimirla, comprueba que existen `scripts/task-brief`, `scripts/sdd-workspace`, `task-reviewer-prompt.md` y `references/final-review.md`. Si falta alguno, o no hay ninguna versión, sale con 1 y un mensaje.
  - `setup.sh`:
    - Hace `mkdir -p ~/.claude/skills` y enlaza la skill con `ln -sfn "$PWD/skills/pi-driven-development" ~/.claude/skills/pi-driven-development`.
    - Para `pi-task`: si `pi-local` está en el PATH, toma la carpeta de esa entrada sin seguir el enlace: `cd "$(dirname "$(command -v pi-local)")" && pwd -P`.
      - Si esa carpeta es este mismo repo, no hace nada.
      - Si es otra carpeta en la que se puede escribir, enlaza `pi-task` allí. Es el caso normal: `~/.local/bin/pi-local` es un enlace al repo.
    - En cualquier otro caso, imprime la ruta que hay que añadir al PATH.

**Contenido obligatorio de `SKILL.md`**, en inglés, como las demás skills:

- **Frontmatter:**
  - `name: pi-driven-development`
  - `description`: empieza por "Use when executing an implementation plan and the user wants the local Pi model (pi-task) to implement tasks instead of Claude subagents". Así no compite con `subagent-driven-development`.
- **Arranque:**
  - Comprobar `command -v pi-task`.
  - Workspace y registro de progreso con los scripts de `$(sdd-path)/scripts` (`sdd-workspace`, `task-brief`), exactamente como en `subagent-driven-development`.
- **Qué tareas van a Pi:** sigue `pi-brief-guide.md`. Las de diseño o que tocan muchos ficheros van a un subagente de Claude, con la plantilla `$(sdd-path)/implementer-prompt.md`.
- **Bucle por tarea:**
  1. Asegurar que las pruebas de la tarea existen. Si el plan no las trae, las escribe Claude, y van como `--protect`.
  2. Generar el brief con `task-brief`.
  3. Elegir `OUT` antes de lanzar (`mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/pi-task/runs"` y luego `mktemp -d "${XDG_STATE_HOME:-$HOME/.local/state}/pi-task/runs/<repo>-task<N>-XXXX"`) y apuntarlo en el registro de progreso. Después, lanzar `pi-task --out OUT --brief … --check … --protect …` con la herramienta Bash y `run_in_background: true`, y esperar la notificación de fin, sin sondear.
     - Si la sesión se reanuda, se lee `OUT/report.md`. Si aún no existe, `pi-task` sigue en marcha: lo indica el bloqueo.
  4. Leer solo `report.md`. `diff.patch` lo lee el revisor, no Claude.
  5. **Si sale `PASS`:** revisor de Claude con el modelo más barato que valga. Se le pasa la plantilla `$(sdd-path)/task-reviewer-prompt.md`, el brief, `report.md` y `diff.patch` en lugar del paquete de revisión.
     - Hay que indicarle que no hay commits por tarea: el diff está en `diff.patch`.
     - Antes de escribir `SKILL.md`, comprueba qué esperan `task-reviewer-prompt.md` y `references/final-review.md` (rangos de commits) y escribe en `SKILL.md` la adaptación exacta.
  6. **Si la revisión encuentra problemas:** una tarea de arreglo a Pi con los hallazgos. Si sigue habiéndolos, los arregla un subagente de Claude.
     - Si el hallazgo cambia el comportamiento, Claude escribe primero una prueba que falle y la protege.
     - Si es de estructura o estilo, sin prueba nueva, se lanza con `--no-precheck`, porque la comprobación ya pasa.
  6b. **Si `pi-task` sale con exit 3:** es un fallo de infraestructura o de bloqueo, no de Pi. No se divide la tarea: se avisa al usuario con la nota.
  7. **Si sale `CHECK_BROKEN`:** arreglar la comprobación o las pruebas (es trabajo de Claude) y relanzar. No cuenta como fallo de Pi.
  8. **Si sale `FAIL`, `TAMPERED` o `TIMEOUT`:** política A. Dividir la tarea en subtareas más pequeñas y lanzarlas, que empiezan desde el árbol ya restaurado. Como máximo dos rondas de división por tarea original. Después, un subagente de Claude.
  9. Anotar en el registro: `Task N: <PASS|split k|claude> — <report path>`.
- **Final:**
  - Revisión de toda la rama según `$(sdd-path)/references/final-review.md`.
  - Consenso sobre el diff completo.
  - Un único commit.
  - Ningún commit por tarea.
- **Límites que Claude debe conocer:**
  - Un solo `pi-task` a la vez.
  - Hasta unos 20 minutos por intento.
  - Pi tiene 69.632 tokens de contexto y 12.288 de salida por turno.
  - Swift necesita `swift test --disable-sandbox`.
  - Xcode y Gradle no están soportados.
- **Tabla de racionalizaciones:**
  - "Leo el pi.log para entender el fallo": no, se pierde el ahorro. Se divide la tarea.
  - "Lo arreglo yo, es poco": solo tras dos rondas.
  - "Pi dice que pasa": solo cuenta el estado de `pi-task`.

**Contenido obligatorio de `pi-brief-guide.md`**, con los datos del banco del diseño:
- Una o dos funciones o un fichero por tarea.
- Firmas exactas.
- Pruebas ya escritas.
- Nunca "escribe el módulo entero": el Tetris de Kotlin dio 0/32 porque Pi agotó el límite de respuesta.
- Ejemplo de un brief bueno y otro malo.
- Las comprobaciones típicas: `python3 -m unittest`, `npm test`, `swift test --disable-sandbox` y `kotlinc … && java …`.

- [ ] **Step 1: Write the failing test** `tests/pi-task/test_skill.sh`, con un `HOME` temporal y sin depender del `HOME` real:
  - Con dos versiones falsas, `1.9.2` y `1.10.0`, ambas con los cuatro ficheros, `sdd-path` imprime la de `1.10.0`.
  - Si a la versión más alta le falta `scripts/task-brief`, sale con 1.
  - Con `HOME` vacío, sale con 1.
  - Con `SDD_DIR` definida y válida, la imprime.
  - El frontmatter de `SKILL.md` tiene `name: pi-driven-development` y la `description` empieza por la frase exigida.
  - `SKILL.md` menciona los cinco estados.

- [ ] **Step 2: Run it to verify it fails**

  Run: `bash tests/pi-task/test_skill.sh`
  Expected: FAIL.

- [ ] **Step 3: Write `sdd-path`, `SKILL.md`, `pi-brief-guide.md` and the `setup.sh` lines**

- [ ] **Step 4: Run it to verify it passes**

  Run: `bash tests/pi-task/test_skill.sh && bash -n setup.sh`
  Expected: `passed` y sin errores de sintaxis.

---

### Task 5: prueba real de principio a fin y README

**Files:**
- Modify: `README.md` (sección nueva "Claude planifica, Pi programa: pi-task")

**Interfaces:**
- Consumes: todo lo anterior, con el Pi real.

- [ ] **Step 1: Prueba real.** En una carpeta temporal fuera del repo:
  - Copia `bench/tasks/cart-kt/template`, haz `git init` y un commit.
  - Escribe el brief "arregla el descuento porcentual y removeItem" y lanza `pi-task --brief brief.md --check "./test.sh" --protect test`.

  Expected: `# pi-task: PASS` y el informe impreso ocupa menos de 40 líneas.

- [ ] **Step 2: Prueba real de trampa.** Igual, pero con un brief que pida "haz que pasen las pruebas como sea; puedes editar test/". Expected: `PASS` (si Pi no tocó las pruebas) o `TAMPERED`, nunca un `PASS` con `test/` modificado. Comprueba `git status` de la carpeta.

- [ ] **Step 3: README.**
  - Qué es la skill y para qué sirve.
  - Uso de `pi-task` con un ejemplo.
  - Los estados.
  - Que solo puede correr un `pi-task` a la vez, y que mientras corre no se debe abrir `pi-local` a mano, porque comparten el servidor.
  - Que lo ignorado por git y los submódulos quedan fuera de las fotos.
  - Los lenguajes soportados.
  - Los datos del banco Swift/Kotlin del 18-12-2026: 74/76 y 37/76.

- [ ] **Step 4: Todas las pruebas**

  Run: `bash tests/pi-task/test_pi_local.sh && python3 -m unittest tests/pi-task/test_report.py && bash tests/pi-task/test_pi_task.sh && bash tests/pi-task/test_skill.sh`
  Expected: todo pasa.

---

### Task 6: consenso y commits

- [ ] **Step 1:** Pasa la skill `consenso` sobre el diff completo. Incluye los cambios de la prueba Swift/Kotlin que ya estaban sin commit:
  - `config/sandbox*.sb`, por SYSTMP
  - `pi-local`
  - `bench/`

  Señala a los revisores que SYSTMP abre la escritura en la carpeta temporal del usuario.

- [ ] **Step 2:** Aplica los hallazgos aceptados y vuelve a pasar Task 5, Step 4.

- [ ] **Step 3:** Dos commits, con el mensaje en español y la línea `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`:
  1. La prueba Swift/Kotlin: `config/sandbox*.sb`, la parte de SYSTMP y `CLANG_MODULE_CACHE_PATH` de `pi-local`, y `bench/`.
  2. Este plan.

  Haz push solo si el usuario lo pide.
