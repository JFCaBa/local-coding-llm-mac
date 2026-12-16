#!/bin/bash
# oMLX 0.8.6rc2 + Qwen4 35B oQ2.5h, localhost only. API: http://127.0.0.1:8000/v1 (key: local)
cd "$(dirname "$0")" && exec omlx-venv/bin/omlx serve --base-path "$PWD/omlx-base" --model-dir "$PWD/models" \
 --host 127.0.0.1 --port 8000 --max-concurrent-requests 1 --api-key local \
 --paged-ssd-cache-dir "$PWD/omlx-base/kv" --paged-ssd-cache-max-size 20GB --memory-guard-gb 18 --headless
