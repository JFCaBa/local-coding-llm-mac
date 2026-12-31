#!/bin/bash
# Installs everything inside this folder: oMLX, Pi, the web page checker and Qwen4 (about 28 GB; 34 GB while it installs).
# Needs uv, Node, fd and ripgrep (brew install uv node fd ripgrep) and Google Chrome. Pi searches files with fd and rg, and pi-local does not let it download them.
set -e; cd "$(dirname "$0")"
for c in uv node fd rg; do command -v $c >/dev/null || { echo "$c is missing. Install them first: brew install uv node fd ripgrep"; exit 1; }; done
uv venv --allow-existing --python 3.12 omlx-venv
uv pip install --python omlx-venv/bin/python -c config/constraints.txt "omlx[grammar] @ https://github.com/jundot/omlx/releases/download/v0.8.6rc2/omlx-0.8.6rc2-cp312-cp312-macosx_15_0_universal2.whl#sha256=daf8149caeb775827a1c15e617ad13fa6e971ef32e8ca403847dd9ed578febb8"
# Compressing the conversation memory does nothing on Qwen4 without this fix (oMLX #6015, upstream commit 28ac72e4, merged after 0.8.6rc2).
# Remove it, and the check in serve-omlx.sh, when moving to a version that has it.
SP="$PWD/omlx-venv/lib/python3.12/site-packages"; P="$PWD/config/omlx-6015.patch"
if patch -p1 -d "$SP" -f -R --dry-run -i "$P" >/dev/null 2>&1; then echo "oMLX fix already applied."
elif patch -p1 -d "$SP" -f --dry-run -i "$P" >/dev/null 2>&1; then patch -p1 -d "$SP" -f -i "$P" >/dev/null; echo "oMLX fix applied."
else echo "config/omlx-6015.patch does not fit the installed oMLX. Delete omlx-venv and run this again."; exit 1; fi
(cd pi && npm ci); (cd check && npm ci)
mkdir -p omlx-base models; [ -f omlx-base/model_settings.json ] || cp config/model_settings.json omlx-base/
M=Qwen4-35B-A3B-oQ2.5h
if [ ! -d models/$M ]; then
  omlx-venv/bin/hf download Jundot/Qwen4-35B-A3B-oQ2.5h-mtp --revision eef9f15679a025e29e548d878247ffee077db964 --local-dir download/$M
  # without the image part it needs 0.9 GB less RAM, which is what makes long conversations fit
  rm -rf download/$M-text; omlx-venv/bin/python -I tools/strip_vision.py download/$M download/$M-text
  mv download/$M-text models/$M; rm -rf download
fi
# small draft model (0.8 GB) that guesses tokens ahead; the main model checks them (DFlash). Complete files are not downloaded again.
omlx-venv/bin/hf download incoai/Qwen4-35B-A3B-DFlash2 --revision c5a9152602aa9af9165e518f1df3aa09688217fe --local-dir drafts/Qwen4-35B-A3B-DFlash2
grep -q dflash_enabled omlx-base/model_settings.json || echo "Your omlx-base/model_settings.json is from an older install and does not use DFlash: copy the three mtp/dflash lines from config/model_settings.json."
omlx-venv/bin/python -I - "$M" <<'PY' || exit 1
import json, sys
want = {k: v for k, v in json.load(open("config/model_settings.json"))["models"][sys.argv[1]].items() if k.startswith("turboquant")}
have = json.load(open("omlx-base/model_settings.json"))["models"].get(sys.argv[1], {})
if any(have.get(k) != v for k, v in want.items()):
    sys.exit("Your omlx-base/model_settings.json is from an older install and does not compress the conversation, so pi-local's context will not fit.\nCopy the four turboquant lines from config/model_settings.json into its Qwen4 entry, then run setup.sh again.")
PY
# Links the Claude Code skills, and pi-task next to the pi-local that is in the PATH (if there is one). Never replaces real files.
link_skills(){
  local sk d s
  mkdir -p "$HOME/.claude/skills"
  for s in pi-driven-development pi-local; do
    sk="$HOME/.claude/skills/$s"
    if [ -e "$sk" ] && [ ! -L "$sk" ]; then echo "Ya existe $sk y no es un enlace: no lo cambio."
    else ln -sfn "$PWD/skills/$s" "$sk"; fi
  done
  if d="$(command -v pi-local)" && d="$(cd "$(dirname "$d")" && pwd -P)"; then
    [ "$d" != "$(pwd -P)" ] || return 0
    if [ -w "$d" ] && { [ -L "$d/pi-task" ] || [ ! -e "$d/pi-task" ]; }; then ln -sfn "$PWD/pi-task" "$d/pi-task"; return 0; fi
  fi
  echo "Las skills pi-driven-development y pi-local funcionan igualmente. Solo si quieres usar pi-task a mano, añade esta carpeta al PATH: $PWD"
}
link_skills
echo "Done. Go to a project folder and run: $PWD/pi-local"
