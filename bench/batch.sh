#!/bin/bash
# bench/batch.sh <reps> <config,...> [first_rep]   starts oMLX, runs the benchmark and stops oMLX
# TASKS=cart,tetris,cron selects tasks. Each configuration names its model, which must be a folder in models/.
# Finished rows in bench/results.tsv are skipped, so an interrupted batch can be relaunched as is.
cd "$(dirname "$0")/.." || exit 1
lsof -nP -iTCP:8000 -sTCP:LISTEN && { echo "port 8000 is busy"; exit 1; }
[ -f bench/results.tsv ] || printf 'hora\trep\ttarea\tconfig\tocultos\tseg\tsalida\tpasos\ttok_out\tctx_max\tfin\tnota\n' > bench/results.tsv
./serve-omlx.sh > omlx.log 2>&1 & SRV=$!; trap 'kill $SRV 2>/dev/null; wait $SRV 2>/dev/null' EXIT; trap 'exit 143' TERM HUP
for _ in $(seq 60); do kill -0 $SRV 2>/dev/null || break; curl -sf -o /dev/null -m 2 -H 'Authorization: Bearer local' http://127.0.0.1:8000/v1/models && UP=1 && break; sleep 1; done
[ -n "$UP" ] || { echo "oMLX did not start; see omlx.log"; exit 1; }
caffeinate -i python3 bench/run.py "$@"
