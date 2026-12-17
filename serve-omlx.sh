#!/bin/bash
# oMLX 0.8.6rc2 (with config/omlx-6015.patch) + Qwen4 35B oQ2.5h, localhost only. API: http://127.0.0.1:8000/v1 (key: local)
cd "$(dirname "$0")" || exit 1
grep -q _QSA_QUANTIZED_CACHE_TYPES omlx-venv/lib/python3.12/site-packages/omlx/cache/paged_ssd_cache.py || { echo "oMLX is missing config/omlx-6015.patch, so long contexts will not fit: run ./setup.sh"; exit 1; }
exec omlx-venv/bin/omlx serve --base-path "$PWD/omlx-base" --model-dir "$PWD/models" \
 --host 127.0.0.1 --port 8000 --max-concurrent-requests 1 --api-key local \
 --paged-ssd-cache-dir "$PWD/omlx-base/kv" --paged-ssd-cache-max-size 20GB --memory-guard-gb 18.7 --headless
