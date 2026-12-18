#!/bin/bash
# Compiles src/ and test/ and runs the main() of every test/*Test.kt. Exit code 0 only if all pass.
cd "$(dirname "$0")" || exit 1; rm -rf build; mkdir -p build
kotlinc src test -include-runtime -nowarn -d build/test.jar 2>&1 | grep -v "jansi" || true
[ -f build/test.jar ] || { echo "compilation failed"; exit 1; }
s=0; for f in test/*Test.kt; do java -cp build/test.jar "$(basename "$f" .kt)Kt" || s=1; done; exit $s
