#!/bin/bash
# Installs everything inside this folder: oMLX, Pi, the web page checker and Qwen4 (about 28 GB; 34 GB while it installs).
# Needs uv and Node (brew install uv node) and Google Chrome.
set -e; cd "$(dirname "$0")"
command -v uv >/dev/null && command -v node >/dev/null || { echo "Install them first: brew install uv node"; exit 1; }
uv venv --allow-existing --python 3.12 omlx-venv
uv pip install --python omlx-venv/bin/python -c config/constraints.txt "omlx[grammar] @ https://github.com/jundot/omlx/releases/download/v0.8.6rc2/omlx-0.8.6rc2-cp312-cp312-macosx_15_0_universal2.whl#sha256=daf8149caeb775827a1c15e617ad13fa6e971ef32e8ca403847dd9ed578febb8"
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
echo "Done. Go to a project folder and run: $PWD/qwen-local"
