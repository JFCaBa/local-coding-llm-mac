#!/bin/bash
# Tiny test helpers: mkrepo, assert_eq, and a runner (run_tests) that prints "N passed, M failed".
PASS=0; FAIL=0
# Every "mktemp -d" of the tests goes inside TEST_ROOT, removed when the suite ends. macOS mktemp ignores TMPDIR, hence the function.
TEST_ROOT="$(command mktemp -d)" && TEST_ROOT="$(cd "$TEST_ROOT" && pwd -P)" || exit 1
readonly TEST_ROOT # it is the argument of an rm -rf
trap 'chmod -R u+rwX "${TEST_ROOT:?}" 2>/dev/null; rm -rf "${TEST_ROOT:?}"' EXIT
mktemp(){ if [ "$*" = -d ]; then command mktemp -d "$TEST_ROOT/tmp.XXXXXX"; else command mktemp "$@"; fi; }
mkrepo(){ # mkrepo [NAME]: prints the path of a temp git repo with one commit (in a subfolder NAME if given)
  local d; d="$(mktemp -d)"; d="$(cd "$d" && pwd -P)"
  if [ -n "${1:-}" ]; then d="$d/$1"; mkdir -p "$d" || return 1; fi
  git -C "$d" init -q && git -C "$d" config user.email t@t && git -C "$d" config user.name t \
    && echo init > "$d/README" && git -C "$d" add -A && git -C "$d" commit -qm init || return 1
  echo "$d"
}
assert_eq(){ # assert_eq ACTUAL EXPECTED MESSAGE
  [ "$1" = "$2" ] || { echo "    FAIL: $3 (got '$1', expected '$2')"; return 1; }
}
run_tests(){ # run_tests [REGEX]: runs every function named test_* (that matches), each in a subshell, TEST_JOBS at a time (4)
  local jobs="${TEST_JOBS:-4}" d j n=0 t; d="$(mktemp -d)" || return 1
  for t in $(declare -F | awk -v r="${1:-.}" '$3 ~ /^test_/ && $3 ~ r {print $3}'); do echo "$t" >> "$d/list.$((n%jobs))"; n=$((n+1)); done
  [ $n != 0 ] || { echo "no tests"; return 1; }
  for ((j=0; j<jobs && j<n; j++)); do
    ( while read -r t; do if ( set +e; "$t" ) < /dev/null; then echo "ok   $t"; else echo "FAIL $t"; fi; done < "$d/list.$j" > "$d/out.$j" 2>&1 ) &
  done
  wait; cat "$d"/out.*; PASS="$(cat "$d"/out.* | grep -c '^ok   test_')"; FAIL=$((n-PASS)); rm -r "${d:?}"
  echo "$PASS passed, $FAIL failed"; [ $FAIL = 0 ]
}
