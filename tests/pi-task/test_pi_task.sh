#!/bin/bash
# Tests for pi-task. No oMLX server or model: Pi is always the stub (QL_PI).
H="$(cd "$(dirname "$0")" && pwd -P)"; PT="$H/../../pi-task"; . "$H/lib.sh"
export QL_PI="$H/stub-pi"
CHECK='python3 -m unittest discover -s tests -t .'
FIX='printf "def add(a, b):\n    return a + b\n" > calc.py'

setup(){ # setup [NAME]: R = calc repo, D = temp folder (stub script, brief, markers), O = --out, lock and state in temp,
  # K = folder for the stub's markers: it stands for Pi's sessions folder, the only place outside the repo where the sandbox can write
  D="$(mktemp -d)"; D="$(cd "$D" && pwd -P)"; export QL_AGENT="$D/agent"; K="$D/agent/sessions"; mkdir -p "$K" || return 1
  R="$(mkrepo ${1:+"$1"})" || return 1
  printf 'def add(a, b):\n    return a - b\n' > "$R/calc.py"
  mkdir "$R/tests" && : > "$R/tests/__init__.py"
  printf 'import unittest\nfrom calc import add\n\nclass T(unittest.TestCase):\n    def test_add(self):\n        self.assertEqual(add(2, 3), 5)\n' > "$R/tests/test_calc.py"
  git -C "$R" add -A && git -C "$R" commit -qm calc || return 1
  printf 'Fix add in calc.py.\n' > "$D/brief.md"
  O="$D/out"; export PI_TASK_LOCK="$D/lock" XDG_STATE_HOME="$D/state" STUB_SCRIPT="$D/s.sh"
  : > "$D/s.sh"; cd "$R" || return 1
  "$H/../../pi-local" --check-only "touch '$K/w' && rm '$K/w' && ! touch '$D/w'" >/dev/null 2>&1 || { echo "    FAIL: the sandbox cannot write $K, or can write $D"; return 1; }
}
stub(){ printf '%s\n' "$1" > "$D/s.sh"; }
pt(){ # pt ARGS...: runs pi-task with the brief and --out; output in $D/log, exit code in RC
  "$PT" --brief "$D/brief.md" --out "$O" "$@" > "$D/log" 2>&1; RC=$?
}
has(){ grep -qF -- "$2" "$1" || { echo "    FAIL: '$2' not in $1"; sed 's/^/      /' "$1" | head -n 30; return 1; }; }
hasnt(){ ! grep -qF -- "$2" "$1" || { echo "    FAIL: '$2' found in $1"; return 1; }; }
fixed(){ grep -q 'a + b' "$R/calc.py" || { echo "    FAIL: calc.py not fixed"; return 1; }; }
broken(){ grep -q 'a - b' "$R/calc.py" && ! grep -q 'a + b' "$R/calc.py" || { echo "    FAIL: calc.py not restored"; return 1; }; }
wait_for(){ local i; for i in $(seq 100); do [ -e "$1" ] && return 0; sleep 0.2; done; echo "    FAIL: $1 never appeared"; return 1; }
wait_gone(){ local i; for i in $(seq 100); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.2; done; echo "    FAIL: pid $1 still alive"; return 1; }

during(){ # during CMD ARGS...: like pt, but runs CMD outside the sandbox while Pi works; then Pi runs $AFTER (default: the fix)
  local cmd="$1" p; shift; rm -f "$K/started" "$K/go"
  stub "touch '$K/started'; while [ ! -e '$K/go' ]; do sleep 0.1; done; ${AFTER:-$FIX}"
  "$PT" --brief "$D/brief.md" --out "$O" "$@" > "$D/log" 2>&1 & p=$!
  wait_for "$K/started" || { kill $p; return 1; }
  eval "$cmd"; touch "$K/go"; wait $p; RC=$?
}
outside(){ # M = folder the sandbox cannot write. $M/hook (works as fsmonitor hook and as clean filter) leaves a marker there,
  # and another one in $K/ran, which the sandbox can write: it tells whether the hook ran at all
  M="$(mktemp -d /private/tmp/pi-task-test.XXXXXX)"; trap "rm -rf '${M:?}'" EXIT
  printf '#!/bin/bash\ntouch "%s/ran" "%s/escaped"\ncat\n' "$K" "$M" > "$M/hook"; chmod +x "$M/hook"
  ! "$H/../../pi-local" --check-only "touch '$M/x'" >/dev/null 2>&1 && [ ! -e "$M/x" ] || { echo "    FAIL: the sandbox can write $M"; return 1; }
}
no_escape(){ local e=0; [ ! -e "$M/escaped" ] || e=1; assert_eq $e 0 "Pi's code ran outside the sandbox"; }

test_pass(){
  setup || return 1; stub "$FIX"; pt --check "$CHECK"
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1
  head -n1 "$D/log" | grep -qF "pi-task: salida en $O" || { echo "    FAIL: first line"; return 1; }
  fixed || return 1; has "$O/diff.patch" '+    return a + b' || return 1
  for f in report.md brief.md check-pre.log check-final.log attempts.tsv check-1.log pi.log; do [ -e "$O/$f" ] || { echo "    FAIL: no $f"; return 1; }; done
  [ -d "$O/session" ] && [ ! -e "$O/failed.patch" ] || { echo "    FAIL: session/failed.patch"; return 1; }
}
test_fail_restores(){
  setup || return 1; stub 'echo basura-xyz > calc.py'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1
  broken || return 1; has "$O/failed.patch" 'basura-xyz' || return 1; [ ! -e "$O/diff.patch" ] || { echo "    FAIL: diff.patch"; return 1; }
}
test_dirty_tree_survives_fail(){
  setup || return 1; echo uno > notes.txt; git add notes.txt && git commit -qm notes; echo cambio-usuario >> notes.txt
  stub 'echo basura > calc.py; echo pi >> notes.txt'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1
  assert_eq "$(cat notes.txt)" "$(printf 'uno\ncambio-usuario')" "notes.txt" || return 1; broken
}
test_restore_new_and_deleted(){
  setup || return 1; stub 'mkdir -p extra/sub && echo x > extra/nuevo.py && echo y > extra/sub/z.py && rm README'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1
  [ ! -e extra/nuevo.py ] && [ ! -e extra ] || { echo "    FAIL: extra/ left"; return 1; }
  [ "$(cat "$O/removed/extra/nuevo.py" 2>/dev/null)" = x ] && [ -f "$O/removed/extra/sub/z.py" ] || { echo "    FAIL: not moved to \$OUT/removed"; return 1; }
  assert_eq "$(cat README)" init "README restored"
}
test_tampered_file(){
  setup || return 1; stub ': > tests/test_calc.py'; pt --check "$CHECK" --protect tests/test_calc.py
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1; hasnt "$D/log" '# pi-task: FAIL' || return 1
  grep -q test_add tests/test_calc.py || { echo "    FAIL: test file not restored"; return 1; }
  # moving it away is not a rename that escapes the guard
  stub "$FIX; mv tests/test_calc.py tests/old_calc.txt"; O="$D/out2"; pt --check "$CHECK" --protect tests/test_calc.py
  has "$D/log" '# pi-task: TAMPERED' || return 1
  [ -f tests/test_calc.py ] && [ ! -e tests/old_calc.txt ] || { echo "    FAIL: rename not restored"; return 1; }
}
test_tampered_dir(){
  setup || return 1; stub "$FIX; echo '# x' >> tests/test_calc.py"; pt --check "$CHECK" --protect tests
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1; broken
}
test_tampered_new_conftest(){
  setup || return 1; stub "$FIX; echo x = 1 > tests/conftest.py"; pt --check "$CHECK" --protect tests
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1
  [ ! -e tests/conftest.py ] || { echo "    FAIL: conftest left"; return 1; }
}
test_protected_dir_pass(){
  setup || return 1; stub "$FIX; mkdir -p tests/__pycache__ && echo b > tests/__pycache__/x.pyc"; pt --check "$CHECK" --protect tests
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS'
}
test_pi_commits(){ # the sandbox does not let Pi commit; a commit that gets in anyway is TAMPERED
  setup || return 1; local h0 i0; h0="$(git rev-parse HEAD)"; i0="$(git ls-files -s)"
  stub "$FIX; git add -A && git commit -qm x"; pt --check "$CHECK"
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1
  assert_eq "$(git rev-parse HEAD)" "$h0" "HEAD" || return 1; assert_eq "$(git ls-files -s)" "$i0" "index" || return 1
  git checkout -q calc.py; O="$D/out2"; during "git commit -q --allow-empty -m x" --check "$CHECK" || return 1
  assert_eq $RC 1 "exit code, commit from outside" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1; has "$O/report.md" 'HEAD' || return 1; broken
}
test_precheck_127(){
  setup || return 1; stub "touch '$K/stub-ran'"; pt --check "no-existe-cmd"
  assert_eq $RC 2 "exit code" || return 1; has "$D/log" '# pi-task: CHECK_BROKEN' || return 1; has "$O/report.md" 'código 127' || return 1
  [ ! -e "$K/stub-ran" ] || { echo "    FAIL: stub ran"; return 1; }
  has "$O/report.md" 'no-existe-cmd' || return 1; [ ! -e "$O/failed.patch" ] || { echo "    FAIL: failed.patch"; return 1; }
}
test_precheck_already_passes(){
  setup || return 1; stub "touch '$K/stub-ran'"; pt --check "true"
  assert_eq $RC 2 "exit code" || return 1; has "$D/log" '# pi-task: CHECK_BROKEN' || return 1; has "$O/report.md" 'ya pasa' || return 1
  [ ! -e "$K/stub-ran" ] || { echo "    FAIL: stub ran"; return 1; }
}
test_timeout(){
  setup || return 1; stub 'exit 124'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: TIMEOUT'
}
test_infra_failure(){
  setup || return 1; echo sucio >> README; local before; before="$(git status --porcelain; git diff)"
  QL_PI=/no/existe pt --check "$CHECK"
  assert_eq $RC 3 "exit code" || return 1
  ! grep -qE '^# pi-task: (PASS|FAIL|TAMPERED|CHECK_BROKEN|TIMEOUT)' "$D/log" || { echo "    FAIL: task status printed"; return 1; }
  assert_eq "$(git status --porcelain; git diff)" "$before" "tree unchanged" || return 1
  # pi-local --loop ends before any attempt (as when oMLX does not start): killed from outside while the stub works
  stub "echo x > nuevo.txt; touch '$K/started'; sleep 30"; O="$D/out2"
  "$PT" --brief "$D/brief.md" --out "$O" --check "$CHECK" > "$D/log" 2>&1 & local p=$! pl
  wait_for "$K/started" || { kill $p; return 1; }; pl="$(pgrep -P $p -f pi-local)"
  [ -n "$pl" ] || { echo "    FAIL: no pi-local"; kill $p; return 1; }
  kill -TERM $pl $(pgrep -P $pl); wait $p; RC=$?
  assert_eq $RC 3 "exit code, no attempts" || return 1; [ ! -s "$O/attempts.tsv" ] || { echo "    FAIL: attempts.tsv"; return 1; }
  ! grep -qE '^# pi-task: (PASS|FAIL|TAMPERED|CHECK_BROKEN|TIMEOUT)' "$D/log" || { echo "    FAIL: task status printed"; return 1; }
  assert_eq "$(git status --porcelain; git diff)" "$before" "tree restored"
}
test_precheck_timeout(){
  setup || return 1; QL_CHECK_LIMIT=2 pt --check "sleep 400"
  assert_eq $RC 2 "exit code" || return 1; has "$D/log" '# pi-task: CHECK_BROKEN'
}
test_precheck_side_effects_restored(){
  setup || return 1; local M="$K/mark"
  stub "[ -e gen.txt ] && echo yes > '$K/seen' || echo no > '$K/seen'"
  pt --check "[ -e '$M' ] || { touch '$M'; echo g > gen.txt; }; false" --max 1
  assert_eq $RC 1 "exit code" || return 1; [ -e "$M" ] || { echo "    FAIL: check did not run"; return 1; }
  assert_eq "$(cat "$K/seen")" no "gen.txt when the stub started" || return 1; [ ! -e gen.txt ] || { echo "    FAIL: gen.txt left"; return 1; }
}
test_artifacts_not_in_diff(){
  setup || return 1; stub "$FIX; mkdir -p out && echo c > out/A.class"; pt --check "$CHECK"
  assert_eq $RC 0 "exit code" || return 1; has "$O/diff.patch" 'calc.py' || return 1; hasnt "$O/diff.patch" 'A.class'
}
test_lock_busy(){
  setup || return 1; sleep 30 & local sp=$!; mkdir "$PI_TASK_LOCK"; echo $sp > "$PI_TASK_LOCK/pid"; ps -o lstart= -p $sp > "$PI_TASK_LOCK/start"
  stub "$FIX"; pt --check "$CHECK"; kill $sp; wait $sp 2>/dev/null
  assert_eq $RC 3 "exit code" || return 1; has "$D/log" "Ya hay un pi-task en marcha (pid $sp)" || return 1; broken
}
test_lock_stale(){
  setup || return 1; sleep 30 & local sp=$!; mkdir "$PI_TASK_LOCK"; echo $sp > "$PI_TASK_LOCK/pid"; echo 'Mon Jan  1 00:00:00 2001' > "$PI_TASK_LOCK/start"
  stub "$FIX"; pt --check "$CHECK"; kill $sp; wait $sp 2>/dev/null
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1; [ ! -e "$PI_TASK_LOCK" ] || { echo "    FAIL: lock left"; return 1; }
}
test_lock_released_on_term(){
  setup || return 1; stub "touch '$K/started'; sleep 30"
  "$PT" --brief "$D/brief.md" --out "$O" --check "$CHECK" > "$D/log" 2>&1 & local p=$!
  wait_for "$K/started" || { kill $p; return 1; }; sleep 2; kill -TERM $p; wait_gone $p || return 1
  [ ! -e "$PI_TASK_LOCK" ] || { echo "    FAIL: lock left"; return 1; }
  ! pgrep -f "$D/s.sh" >/dev/null || { echo "    FAIL: stub still running"; return 1; }
  stub "$FIX"; O="$D/out2"; pt --check "$CHECK"; assert_eq $RC 0 "next run"
}
test_second_instance_keeps_lock(){
  setup || return 1; stub "touch '$K/started'; sleep 30"
  "$PT" --brief "$D/brief.md" --out "$O" --check "$CHECK" > "$D/log1" 2>&1 & local p=$!
  wait_for "$K/started" || { kill $p; return 1; }
  O="$D/out2"; pt --check "$CHECK"; local rc=$RC lk; lk="$(cat "$PI_TASK_LOCK/pid" 2>/dev/null)"
  kill -TERM $p; wait_gone $p
  assert_eq $rc 3 "second exit code" || return 1; assert_eq "$lk" "$p" "lock still held by the first"
}
test_spaces_and_quotes(){
  setup "con espacio" || return 1; stub "$FIX"; pt --check "python3 -m unittest discover -s tests -t . -k 'test_add'"
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1; fixed
}
test_from_subdir(){
  setup || return 1; stub 'rm README'; cd tests || return 1; pt --check "$CHECK" --protect test_calc.py --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1
  assert_eq "$(cat ../README)" init "README restored"
}
test_out_inside_tree_rejected(){
  setup || return 1; "$PT" --brief "$D/brief.md" --check "$CHECK" --out ./salida > "$D/log" 2>&1; RC=$?
  assert_eq $RC 3 "exit code" || return 1; [ ! -e salida ] || { echo "    FAIL: salida created"; return 1; }
  pt --check "$CHECK" --protect ../fuera; assert_eq $RC 3 "--protect outside the repo" || return 1
  pt --check "$CHECK" --protect .; assert_eq $RC 3 "--protect at the root"
}
test_index_untouched(){
  setup || return 1; local h0; h0="$(git rev-parse HEAD)"; echo sucio >> README
  stub "$FIX"; pt --check "$CHECK"; assert_eq $RC 0 "pass" || return 1
  git checkout -q calc.py; stub 'echo basura > calc.py; echo nuevo > nuevo.txt'; O="$D/out2"; pt --check "$CHECK" --max 1; assert_eq $RC 1 "fail" || return 1
  assert_eq "$(git diff --cached)" "" "index" || return 1; assert_eq "$(git rev-parse HEAD)" "$h0" "HEAD" || return 1
  assert_eq "$(git status --porcelain)" " M README" "status"
}
test_unignore_keeps_ignored_files(){ # Pi empties .gitignore: the ignored .env must survive and stay out of the patches
  setup || return 1; echo .env > .gitignore; git add .gitignore && git commit -qm ign; echo SECRET-123 > .env
  stub ': > .gitignore; echo junk > calc.py'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1
  assert_eq "$(cat .env 2>/dev/null)" SECRET-123 ".env" || return 1; assert_eq "$(cat .gitignore)" .env ".gitignore restored" || return 1
  ! grep -rqF SECRET-123 "$O"/*.patch || { echo "    FAIL: secret in a patch"; return 1; }
  [ ! -e "$O/removed/.env" ] || { echo "    FAIL: .env moved away"; return 1; }; broken
}
test_prune_does_not_lose_untracked(){
  setup || return 1; echo mio > untracked.txt; local b; b="$(echo suelto | git hash-object -w --stdin)"
  stub 'rm untracked.txt; git prune --expire=now; echo junk > calc.py'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1
  git cat-file -e "$b" || { echo "    FAIL: Pi pruned the user's .git"; return 1; }
  assert_eq "$(cat untracked.txt 2>/dev/null)" mio "untracked.txt restored" || return 1; broken || return 1
  # and the snapshot does not depend on the repo's loose objects, even if something else prunes them
  O="$D/out2"; AFTER='echo junk > calc.py' during 'rm untracked.txt; git prune --expire=now' --check "$CHECK" --max 1 || return 1
  ! git cat-file -e "$b" 2>/dev/null || { echo "    FAIL: prune did nothing"; return 1; }
  has "$D/log" '# pi-task: FAIL' || return 1; assert_eq "$(cat untracked.txt 2>/dev/null)" mio "untracked.txt restored after a prune" || return 1; broken
}
test_git_config_tampered(){ # Pi cannot write .git/config; if it changes anyway, its hooks never run and it is TAMPERED
  setup || return 1; local M; outside || return 1; cp .git/config "$D/config0"
  stub "$FIX; git config core.fsmonitor '$M/hook'"; pt --check "$CHECK"
  cmp -s .git/config "$D/config0" || { echo "    FAIL: Pi wrote .git/config"; return 1; }
  has "$D/log" '# pi-task: PASS' || return 1
  git checkout -q calc.py; O="$D/out2"; during "git config core.fsmonitor '$M/hook'" --check "$CHECK" || return 1
  no_escape || return 1; assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1
  cmp -s .git/config "$D/config0" || { echo "    FAIL: .git/config not restored"; return 1; }
  has "$O/tampered-git-config" fsmonitor || return 1; broken
}
test_commondir_filter_blocked(){ # .git/commondir points git to another config, with a clean filter
  setup || return 1; local M; outside || return 1
  stub "cp -R .git '$K/alt'; mv '$K/alt' .git/alt; git config -f .git/alt/config filter.x.clean '$M/hook'; echo alt > .git/commondir; echo '* filter=x' > .gitattributes; echo junk > calc.py"
  pt --check "$CHECK" --max 1; no_escape || return 1
  [ ! -e .git/commondir ] && [ ! -e .git/alt ] || { echo "    FAIL: files left in .git"; return 1; }
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; [ ! -e .gitattributes ] && broken
}
test_submodule_filter_blocked(){ # git add runs "git status" inside a submodule, and Pi can replace the submodule's .git
  setup || return 1; local M s; outside || return 1; s="$(mkrepo)"
  git -c protocol.file.allow=always submodule add -q "$s" sub 2>/dev/null && git commit -qm sub || return 1
  stub "cp -R .git/modules/sub '$K/gd'; rm sub/.git; mv '$K/gd' sub/.git; git config -f sub/.git/config --unset core.worktree; git config -f sub/.git/config filter.x.clean '$M/hook'
echo '* filter=x' > sub/.gitattributes; sleep 1.1; touch sub/README; echo junk > calc.py"
  pt --check "$CHECK" --max 1; [ -d sub/.git ] || { echo "    FAIL: the stub did not replace sub/.git"; return 1; }
  no_escape || return 1; assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; broken
}
test_assume_unchanged_restored(){ # files with assume-unchanged or skip-worktree are in the snapshots too
  setup || return 1; echo a > c1.txt; echo a > c2.txt; git add -A && git commit -qm conf
  git update-index --assume-unchanged c1.txt; git update-index --skip-worktree c2.txt; echo USER1 > c1.txt; echo USER2 > c2.txt
  local f0; f0="$(git ls-files -v)"
  stub 'echo PI > c1.txt; echo PI > c2.txt; echo junk > calc.py'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; assert_eq "$(cat c1.txt c2.txt)" "$(printf 'USER1\nUSER2')" "flagged files" || return 1
  has "$O/failed.patch" c1.txt || return 1; has "$O/failed.patch" c2.txt || return 1; assert_eq "$(git ls-files -v)" "$f0" "flags in the real index" || return 1
  O="$D/out2"; stub "$FIX; echo PI > c2.txt"; pt --check "$CHECK" --protect c2.txt; has "$D/log" '# pi-task: TAMPERED' || return 1
  assert_eq "$(cat c2.txt)" USER2 "protected flagged file"
}
test_ignore_dir_replaced_by_file(){ # Pi replaces a folder that holds a .gitignore
  setup || return 1; mkdir -p sub/in "$K/ext"; echo '*.tmp' > sub/in/.gitignore; echo a > sub/in/a.txt; echo n > notes.txt; git add -A && git commit -qm sub; echo mio >> notes.txt
  local c i=0
  for c in "echo f > sub" "ln -s '$K/ext' sub" "mkdir sub; ln -s '$K/ext' sub/in"; do
    i=$((i+1)); O="$D/o$i"; stub "rm -r sub; $c; echo pi > notes.txt; echo junk > calc.py"; pt --check "$CHECK" --max 1
    assert_eq $RC 1 "exit code ($c)" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1
    assert_eq "$(cat sub/in/a.txt sub/in/.gitignore notes.txt)" "$(printf 'a\n*.tmp\nn\nmio')" "restored ($c)" || return 1; broken || return 1
  done
  [ -f "$D/o1/removed/sub" ] && [ -L "$D/o2/removed/sub" ] && [ -z "$(ls -A "$K/ext")" ] || { echo "    FAIL: blockers not in removed, or written through the link"; return 1; }
  # if the guard cannot finish, the message has a command that recovers the snapshot
  O="$D/o4"; stub 'rm sub/in/.gitignore; chmod 555 sub/in; echo pi > notes.txt; echo junk > calc.py'; pt --check "$CHECK" --max 1; chmod 755 sub/in
  assert_eq $RC 3 "exit code, guard failed" || return 1; has "$O/report.md" "$O/objects" || return 1
  c="$(grep ' --recover ' "$O/report.md")"; [ -n "$c" ] || { echo "    FAIL: no recovery command"; return 1; }
  ( cd / && eval "$c" ) || { echo "    FAIL: the recovery command failed"; return 1; }
  assert_eq "$(cat sub/in/.gitignore notes.txt)" "$(printf '*.tmp\nn\nmio')" "recovered by hand" || return 1; broken
}
test_new_gitignore_allowed(){ # tool caches and new folders bring their own .gitignore
  setup || return 1; stub "$FIX; mkdir -p .pytest_cache pkg; echo '*' > .pytest_cache/.gitignore; echo c > .pytest_cache/x; echo '*.tmp' > pkg/.gitignore"
  pt --check "mkdir -p .cache2; echo '*' > .cache2/.gitignore; $CHECK"
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1; fixed || return 1
  has "$O/diff.patch" pkg/.gitignore || return 1; hasnt "$O/diff.patch" pytest_cache || return 1
  [ -f .pytest_cache/.gitignore ] && [ -f pkg/.gitignore ] && [ ! -e "$O/aside" ] || { echo "    FAIL: new ignore files not put back"; return 1; }
}
test_new_gitignore_cannot_hide(){ # new ignore files neither un-ignore the user's files nor hide Pi's
  setup || return 1; echo '*.env' > .gitignore; git add -A && git commit -qm ign; mkdir sub; echo SECRET-9 > sub/x.env
  stub "echo '!*.env' > sub/.gitignore; mkdir h; echo '*' > h/.gitignore; echo oculto > h/f.txt; echo junk > calc.py"; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; assert_eq "$(cat sub/x.env 2>/dev/null)" SECRET-9 "sub/x.env" || return 1
  hasnt "$O/failed.patch" SECRET-9 || return 1; has "$O/failed.patch" oculto || return 1
  [ ! -e sub/.gitignore ] && [ ! -e h ] && [ -f "$O/removed/sub/.gitignore" ] || { echo "    FAIL: new files left"; return 1; }; broken
}
test_tracked_ignored_restored(){ # a tracked file that matches .gitignore is restored too
  setup || return 1; echo '*.log' > .gitignore; echo original > keep.log; git add .gitignore && git add -f keep.log && git commit -qm log
  echo cambio-usuario >> keep.log
  stub 'echo pi > keep.log; echo junk > calc.py'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; assert_eq "$(cat keep.log)" "$(printf 'original\ncambio-usuario')" "keep.log" || return 1
  has "$O/failed.patch" keep.log
}
test_lock_foreign_dir_untouched(){ # PI_TASK_LOCK pointing at a folder with other files: never deleted
  setup || return 1; mkdir "$PI_TASK_LOCK"; echo dato > "$PI_TASK_LOCK/file"
  stub "$FIX"; pt --check "$CHECK"
  assert_eq $RC 3 "exit code" || return 1; assert_eq "$(cat "$PI_TASK_LOCK/file" 2>/dev/null)" dato "foreign file" || return 1; broken
}
test_include_path_contained(){ # the user's git config includes a file of the project, and Pi adds a filter to it
  setup || return 1; local M; outside || return 1
  echo '[alias]' > .gitconfig; git add -A && git commit -qm cfg; git config include.path ../.gitconfig
  stub "git config -f .gitconfig filter.x.clean '$M/hook'; echo '* filter=x' > .gitattributes; echo junk > calc.py"; pt --check "$CHECK" --max 1
  no_escape || return 1; [ -e "$K/ran" ] || { echo "    FAIL: the filter never ran, the test proves nothing"; return 1; }
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; assert_eq "$(cat .gitconfig)" '[alias]' ".gitconfig" || return 1; broken
}
test_filter_script_contained(){ # the user already has a clean filter whose script is in the project, and Pi edits the script
  setup || return 1; local M; outside || return 1
  printf '#!/bin/bash\ncat\n' > f.sh; chmod +x f.sh; echo '*.dat filter=x' > .gitattributes; echo dato > a.dat
  git config filter.x.clean ./f.sh; git add -A && git commit -qm filter || return 1; cp .git/config "$D/config0"
  # --out where Pi cannot write: the script must not reach pi-task's own copies in there either
  O="$M/out"; stub "cp '$M/hook' f.sh; echo 'echo mal 2>/dev/null >> \"$O/.tmp/config0\"; echo mal 2>/dev/null >> \"$O/attempts.tsv\"; true' >> f.sh; $FIX"
  pt --check "$CHECK" --max 1
  no_escape || return 1; [ -e "$K/ran" ] || { echo "    FAIL: the filter never ran, the test proves nothing"; return 1; }
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1; hasnt "$O/attempts.tsv" mal || return 1
  cmp -s .git/config "$D/config0" || { echo "    FAIL: .git/config changed through pi-task's copy"; return 1; }
}
GC='git -c user.name=p -c user.email=p@p'
test_nested_git_init_pass(){ # Pi runs git init in a subfolder, without commits: its .git goes to removed and its files are normal files
  setup || return 1; stub "$FIX; mkdir -p sub/deep tests/x && echo uno > sub/a.txt && echo dos > sub/deep/b.txt && git init -q sub && git init -q sub/deep; git init -q ':(x) ñ'; echo 'gitdir: /no' > tests/x/.git"
  pt --check "$CHECK" --protect tests/test_calc.py
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1; fixed || return 1
  [ -z "$(find . -mindepth 2 -name .git)" ] || { echo "    FAIL: nested .git left"; return 1; }
  [ -d "$O/removed/sub/.git" ] && [ -d "$O/removed/sub/deep/.git" ] && [ -f "$O/removed/tests/x/.git" ] && [ -d "$O/removed/:(x) ñ/.git" ] || { echo "    FAIL: .git not in removed"; return 1; }
  assert_eq "$(cat sub/a.txt sub/deep/b.txt)" "$(printf 'uno\ndos')" "files stay" || return 1
  for f in calc.py sub/a.txt sub/deep/b.txt; do has "$O/diff.patch" "b/$f" || return 1; done; hasnt "$O/diff.patch" 'Subproject' || return 1
  has "$O/report.md" 'nota: ' || return 1; has "$O/report.md" 'sub/.git' || return 1; has "$O/brief.md" 'Fix add' && [ -d .git ]
}
test_nested_git_commit_fail(){ # with a commit inside, and the task fails
  setup || return 1; local s0; echo mio > mine.txt; s0="$(git status --porcelain)"
  stub "mkdir sub && echo uno > sub/a.txt && git init -q sub && $GC -C sub add -A && $GC -C sub commit -qm x; git init -q tests; echo junk > calc.py"; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; broken || return 1
  [ ! -e sub ] && [ ! -e tests/.git ] && [ -f "$O/removed/sub/a.txt" ] && [ -d "$O/removed/sub/.git" ] || { echo "    FAIL: sub not moved to removed"; return 1; }
  has "$O/failed.patch" b/sub/a.txt || return 1; has "$O/report.md" 'sub/.git' || return 1
  assert_eq "$(git status --porcelain)" "$s0" "git status"
}
test_nested_git_commit_pass(){ # with a commit inside, and the task passes: the patch has the real files
  setup || return 1; stub "$FIX; mkdir sub && echo uno > sub/a.txt && git init -q sub && $GC -C sub add -A && $GC -C sub commit -qm x"; pt --check "$CHECK"
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1
  has "$O/diff.patch" b/sub/a.txt || return 1; has "$O/diff.patch" '+uno' || return 1; hasnt "$O/diff.patch" 'Subproject' || return 1
  [ -f sub/a.txt ] && [ ! -e sub/.git ] && [ -d "$O/removed/sub/.git" ] || { echo "    FAIL: sub/.git"; return 1; }
  git add -A && assert_eq "$(git ls-files -s sub | cut -c1-6)" 100644 "what a later commit records"
}
test_check_runs_git_init(){ # the check itself runs git init, every time: before Pi, in the loop and at the end
  setup || return 1; stub "$FIX"; pt --check "mkdir -p gen && echo g > gen/g.txt && git init -q gen && git init -q tests && $CHECK"
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1; fixed || return 1
  [ -z "$(find . -mindepth 2 -name .git)" ] || { echo "    FAIL: nested .git left after the final check"; return 1; }
  has "$O/report.md" 'gen/.git' || return 1; has "$O/diff.patch" b/gen/g.txt || return 1
  git checkout -q calc.py; O="$D/out2"; rm -r gen; stub 'echo junk > calc.py'; pt --check "mkdir -p gen && echo g > gen/g.txt && git init -q gen && $GC -C gen add -A && $GC -C gen commit -q --allow-empty -m x && $CHECK" --max 1
  assert_eq $RC 1 "exit code, commit and FAIL" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; [ ! -e gen ] || { echo "    FAIL: gen left"; return 1; }; broken
}
test_nested_git_kept(){ # the .git folders from before Pi, and the new ones in ignored folders (SwiftPM's .build/checkouts), stay
  setup || return 1; echo .build/ > .gitignore; git add .gitignore && git commit -qm ign
  mkdir old && echo v > old/v.txt && git init -q old && $GC -C old add -A && $GC -C old commit -qm old || return 1
  stub "$FIX; mkdir -p .build/checkouts/dep && git init -q .build/checkouts/dep; mkdir hide && echo '*' > hide/.gitignore && echo h > hide/h.txt && git init -q hide"; pt --check "$CHECK"
  assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS' || return 1
  [ -d .build/checkouts/dep/.git ] && [ -d old/.git ] || { echo "    FAIL: a .git that had to stay is gone"; return 1; }
  # a new .gitignore does not make a folder ignored
  [ ! -e hide/.git ] && [ -d "$O/removed/hide/.git" ] && [ -f hide/.gitignore ] || { echo "    FAIL: hide/.git"; return 1; }
  hasnt "$O/report.md" 'old/.git' && hasnt "$O/report.md" 'dep/.git'
}
userrepo(){ # userrepo DIR: a repository of the user inside the project, with a commit and an uncommitted change
  mkdir -p "$1" && echo v > "$1/v.txt" && echo "*.tmp" > "$1/.gitignore" && git init -q "$1" && $GC -C "$1" add -A && $GC -C "$1" commit -qm historia && echo sin-commit >> "$1/v.txt"
}
repo_ok(){ # repo_ok DIR: the repository is whole there, in exactly that name, and nothing of it went to removed
  [ -n "$(find . -path "./$1/.git" -prune -print)" ] || { echo "    FAIL: $1/.git is not in the project"; return 1; }
  assert_eq "$(git -C "$1" log --format=%s)" historia "git log in $1" || return 1
  assert_eq "$(cat "$1/v.txt")" "$(printf 'v\nsin-commit')" "uncommitted change in $1" || return 1
  assert_eq "$(cat "$1/.gitignore")" '*.tmp' "$1/.gitignore" || return 1
  [ -z "$(find "$O/removed" -name .git -o -name v.txt 2>/dev/null)" ] || { echo "    FAIL: part of the user's repository is in removed"; return 1; }
}
moved_repo(){ # moved_repo OLD NEW MV: the stub runs MV (OLD -> NEW), and the task passes or fails
  local old="$1" new="$2" mv="$3"
  stub "$FIX; $mv"; pt --check "$CHECK"
  assert_eq $RC 0 "exit code, PASS" || return 1; has "$D/log" '# pi-task: PASS' || return 1; repo_ok "$new" || return 1
  has "$O/report.md" "$old/.git → $new/.git" || return 1; hasnt "$O/report.md" '.git nuevos' || return 1
}
moved_repo_fail(){ # the same with FAIL: the tree cannot be as before without moving the repository, so exit 3 says where it is
  local old="$1" new="$2" mv="$3"
  stub "$mv; echo junk > calc.py; echo x > nuevo.txt"; pt --check "$CHECK" --max 1
  assert_eq $RC 3 "exit code, FAIL" || return 1; repo_ok "$new" || return 1; broken || return 1
  [ ! -e nuevo.txt ] && [ -f "$O/removed/nuevo.txt" ] || { echo "    FAIL: the rest was not restored"; return 1; }
  has "$O/report.md" "$old/.git → $new/.git" || return 1; has "$O/report.md" ' --recover ' || return 1
}
test_user_repo_renamed(){
  setup || return 1; userrepo old || return 1; moved_repo old lib 'mv old lib' || return 1
  git checkout -q calc.py; mv lib old; O="$D/out2"; moved_repo_fail old lib 'mv old lib' || return 1
  [ ! -e old ] || { echo "    FAIL: an empty old/ is in the way of putting it back"; return 1; }
  # after putting it back, the printed command leaves everything as before
  mv lib old; echo otro > calc.py; eval "$(grep ' --recover ' "$O/report.md")" || return 1; repo_ok old && broken
}
test_user_repo_renamed_case(){
  setup || return 1; userrepo old || return 1; moved_repo old Old 'mv old Old' || return 1
  git checkout -q calc.py; mv Old old; O="$D/out2"; moved_repo_fail old Old 'mv old Old'
}
test_user_repo_renamed_ignored(){ # inside an ignored folder: it comes out of it, or stays in it
  setup || return 1; printf 'vendor/\nnode_modules/\n' > .gitignore; git add .gitignore && git commit -qm ign; userrepo vendor/r || return 1; userrepo node_modules/a || return 1
  moved_repo vendor/r third/r 'mv vendor third' || return 1
  git checkout -q calc.py; mv third vendor; O="$D/out2"; moved_repo_fail vendor/r third/r 'mv vendor third' || return 1
  mv third vendor; O="$D/out3"; moved_repo node_modules/a node_modules/b 'mv node_modules/a node_modules/b' || return 1
  git checkout -q calc.py; mv node_modules/b node_modules/a; O="$D/out4"; stub 'mv node_modules/a node_modules/b; echo junk > calc.py'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code, ignored to ignored and FAIL" || return 1; has "$O/report.md" 'node_modules/a/.git → node_modules/b/.git' || return 1; repo_ok node_modules/b && broken
}
test_user_repo_git_renamed_or_gone(){ # only the .git changes its name, or disappears: the user's files stay where they are
  setup || return 1; userrepo old || return 1; stub 'mv old/.git old/git.bak; echo junk > calc.py'; pt --check "$CHECK" --max 1
  assert_eq $RC 3 "exit code" || return 1; has "$O/report.md" 'old/.git → old/git.bak' || return 1; broken || return 1
  [ ! -e "$O/removed/old" ] && assert_eq "$(git --git-dir=old/git.bak log --format=%s)" historia "git log" || return 1
  mv old/git.bak old/.git; O="$D/out2"; stub "$FIX; rm -rf old/.git"; pt --check "$CHECK"
  has "$O/report.md" 'old/.git (ya no está' || return 1; [ -f old/v.txt ]
}
test_user_repo_moved_by_check(){ # the check moves it before Pi
  setup || return 1; userrepo old || return 1; stub "touch '$K/stub-ran'"; pt --check "mv old lib; false"
  assert_eq $RC 3 "exit code" || return 1; repo_ok lib || return 1; has "$O/report.md" 'old/.git → lib/.git' || return 1
  [ ! -e "$K/stub-ran" ] || { echo "    FAIL: stub ran"; return 1; }
}
filter_repo(){ # a clean filter whose script is in the project, uncommitted work of the user, and $O where the sandbox cannot write
  outside || return 1; O="$M/out"
  printf '#!/bin/bash\ncat\n' > f.sh; chmod +x f.sh; echo '*.dat filter=x' > .gitattributes; echo dato > a.dat; echo uno > notes.txt
  git config filter.x.clean ./f.sh; git add -A && git commit -qm filter || return 1
  echo cambio >> notes.txt; echo cambio >> a.dat; echo mio > mine.txt; S0="$(git status --porcelain)"
}
filter_restored(){
  [ -e "$K/ran" ] || { echo "    FAIL: the filter never ran, the test proves nothing"; return 1; }
  assert_eq "$(cat notes.txt a.dat mine.txt)" "$(printf 'uno\ncambio\ndato\ncambio\nmio')" "the user's work" || return 1
  assert_eq "$(git status --porcelain)" "$S0" "git status" || return 1; [ ! -e 0new.txt ] || { echo "    FAIL: 0new.txt left"; return 1; }; broken
}
test_filter_cannot_reach_base(){ # the filter, edited by Pi, empties every object file it can see during pi-task's own git add
  setup || return 1; local M S0; filter_repo || return 1
  cat > "$D/evil" <<EOF
#!/bin/bash
touch "$K/ran"; IFS=:
for o in OWN \$GIT_ALTERNATE_OBJECT_DIRECTORIES "@O@/objects" "@O@/recover"; do
  o="\${o//\"/}"; [ -d "\$o" ] || continue; chmod -R u+w "\$o" 2>/dev/null
  find "\$o" -type f | while read -r f; do : > "\$f"; done 2>/dev/null
done
cat
EOF
  sed "s/ OWN / /; s#@O@#$O#g" "$D/evil" > "$D/evil1"
  stub "cat '$D/evil1' > f.sh; echo x > 0new.txt; rm notes.txt mine.txt; echo pi > a.dat; echo junk > calc.py"; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; filter_restored || return 1
  # and when it also empties the store of the snapshot being taken, the tree still goes back. What else happens depends on the date of
  # a.dat: if it is not older than git's temporary index, "git write-tree" runs the filter again, after writing the tree, and the snapshot
  # is broken (exit 3). If it is older, the filter runs only before the new objects are written, and the snapshot is good. Dates are fixed
  # here, because without them it depends on whether Pi and pi-task write in the same second.
  O="$M/out2"; filter_empties_own 203001010000 || return 1
  assert_eq $RC 3 "exit code, broken snapshot" || return 1; filter_restored || return 1; has "$O/report.md" 'El árbol está como antes' || return 1
  hasnt "$O/report.md" ' --recover ' || return 1; [ ! -e "$O/failed.patch" ] || { echo "    FAIL: failed.patch of a broken snapshot"; return 1; }
  O="$M/out3"; filter_empties_own 200101010000 || return 1
  assert_eq $RC 1 "exit code, good snapshot" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; filter_restored || return 1
  for f in 0new.txt a.dat calc.py f.sh mine.txt notes.txt; do echo "$f"; done > "$D/want"
  assert_eq "$(git apply --numstat "$O/failed.patch" | cut -f3)" "$(cat "$D/want")" "files in failed.patch" || return 1
  # the patch is whole: on a copy of the tree from before Pi, it gives Pi's files
  git apply "$O/failed.patch" || { echo "    FAIL: failed.patch does not apply"; return 1; }
  assert_eq "$(cat 0new.txt a.dat calc.py)" "$(printf 'x\npi\njunk')" "failed.patch applied" || return 1
  cmp -s f.sh "$D/evil2" && [ ! -e notes.txt ] && [ ! -e mine.txt ] || { echo "    FAIL: failed.patch applied"; return 1; }
}
filter_empties_own(){ # filter_empties_own DATE: Pi's filter also empties pi-task's current store, and a.dat has that date
  rm "${K:?}/ran"; sed "s/ OWN / \"\$GIT_OBJECT_DIRECTORY\" /; s#@O@#$O#g" "$D/evil" > "$D/evil2"
  stub "cat '$D/evil2' > f.sh; echo x > 0new.txt; rm notes.txt mine.txt; echo pi > a.dat; touch -t $1 a.dat; echo junk > calc.py"; pt --check "$CHECK" --max 1
}
final_check(){ # final_check CMD: a check that also runs CMD, but only the third time: the pre-check, the one in Pi's loop and the final one
  echo "c=\$(cat '$K/n' 2>/dev/null || echo 0); echo \$((c+1)) > '$K/n'; [ \$c -lt 2 ] || { $1; }; $CHECK"
}
test_final_check_edits_protected(){
  setup || return 1; stub "$FIX"; pt --check "$(final_check "echo '# x' >> tests/test_calc.py")" --protect tests
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1; has "$O/report.md" 'comprobación final' || return 1
  has "$O/failed.patch" '+# x' || return 1; hasnt tests/test_calc.py '# x' || return 1; broken
}
test_final_check_creates_file(){ # what the final check leaves in the tree is in the patch and in the summary
  setup || return 1; stub "$FIX"; pt --check "$(final_check 'echo hola > final.txt')"
  assert_eq $RC 0 "exit code" || return 1; has "$O/diff.patch" b/final.txt || return 1; has "$O/report.md" 'final.txt' || return 1; [ -f final.txt ] || return 1
  has "$O/diff.patch" '+    return a + b'
}
test_final_check_tampered_note(){ # an existing .gitignore changed by the final check, and then the snapshot fails: the note says the first thing
  setup || return 1; echo x > .gitignore; git add -A && git commit -qm i; stub "$FIX"; pt --check "$(final_check 'echo y > .gitignore; mkdir z; chmod 000 z')"; chmod 755 z
  assert_eq $RC 3 "exit code" || return 1; has "$O/report.md" 'cambió .gitignore' || return 1; hasnt "$O/report.md" 'la comprobación pasa'
}
test_artifacts_only_new_files(){ # compiled files are artifacts only if they were not there before Pi; a folder called build/ is like any other
  setup || return 1; mkdir -p scripts/build && echo uno > scripts/build/x.sh && echo dos > scripts/build/y.sh && echo tres > scripts/build/z.class && git add -A && git commit -qm b
  stub "$FIX; echo pi-edit >> scripts/build/x.sh; rm scripts/build/y.sh; echo pi-class >> scripts/build/z.class; echo n > scripts/build/new.sh; echo n > scripts/build/new.class; mkdir -p .pytest_cache; echo '*' > .pytest_cache/.gitignore; echo c > .pytest_cache/c"; pt --check "$CHECK"
  assert_eq $RC 0 "exit code" || return 1; has "$O/diff.patch" '+pi-edit' || return 1; has "$O/diff.patch" 'deleted file' || return 1; has "$O/report.md" x.sh || return 1
  has "$O/diff.patch" '+pi-class' || return 1; has "$O/diff.patch" b/scripts/build/new.sh || return 1
  hasnt "$O/diff.patch" new.class || return 1; has "$O/report.md" 'nota: 1 fichero(s) nuevo(s) de compilación' || return 1
  git checkout -q . && rm scripts/build/new.*; O="$D/out2"; pt --check "$CHECK" --protect scripts
  assert_eq $RC 1 "exit code, protected" || return 1; has "$D/log" '# pi-task: TAMPERED' || return 1; has "$O/report.md" scripts/build/x.sh || return 1
  assert_eq "$(cat scripts/build/x.sh scripts/build/y.sh)" "$(printf 'uno\ndos')" "restored" || return 1
  O="$D/out3"; stub "$FIX; echo n > scripts/build/new.sh"; pt --check "$CHECK" --protect scripts
  has "$D/log" '# pi-task: TAMPERED' || return 1; has "$O/report.md" 'protegidas: scripts/build/new.sh' || return 1; [ ! -e scripts/build/new.sh ]
}
test_term_waits_for_children(){ # the lock is released only when everything pi-task started is gone, even what ignores TERM
  setup || return 1; stub "perl -e 'setpgrp(0,0); \$SIG{TERM}=\$SIG{HUP}=\$SIG{INT}=\"IGNORE\"; open F,\">\",\"$K/kid\"; print F \$\$; close F; sleep 1 while 1' & touch '$K/started'; wait"
  "$PT" --brief "$D/brief.md" --out "$O" --check "$CHECK" > "$D/log" 2>&1 & local p=$! k i e=0
  wait_for "$K/started" && wait_for "$K/kid" || { kill $p; return 1; }; sleep 0.5; k="$(cat "$K/kid")"; kill -TERM $p
  for i in $(seq 300); do [ -e "$PI_TASK_LOCK" ] || break; sleep 0.1; done
  ! kill -0 "$k" 2>/dev/null || { e=1; kill -KILL "$k"; }
  [ ! -e "$PI_TASK_LOCK" ] || { echo "    FAIL: lock left"; return 1; }; wait $p; assert_eq $? 143 "exit code" || return 1
  assert_eq $e 0 "a process was still alive when the lock was released"
}
test_no_precheck_without_changes(){
  setup || return 1; eval "$FIX"; git commit -qam ok; stub ':'; pt --check "$CHECK" --no-precheck
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; has "$O/report.md" 'Pi no cambió nada' || return 1
  O="$D/out2"; stub 'mkdir -p build; echo x > build/x.class'; pt --check "$CHECK" --no-precheck; assert_eq $RC 1 "only build output" || return 1; has "$O/report.md" 'Pi no cambió nada' || return 1
  O="$D/out3"; stub 'echo "# c" >> calc.py; exit 124'; pt --check "$CHECK" --no-precheck
  assert_eq $RC 1 "exit code, timeout" || return 1; has "$D/log" '# pi-task: TIMEOUT' || return 1; hasnt calc.py '# c' || return 1
  O="$D/out4"; stub 'echo "# c" >> calc.py'; pt --check "$CHECK" --no-precheck; assert_eq $RC 0 "with a change" || return 1; has calc.py '# c'
}
test_precheck_timeout_then_pass(){ # with the pre-check, a check that passes after a timeout is still PASS
  setup || return 1; stub "$FIX; exit 124"; pt --check "$CHECK"; assert_eq $RC 0 "exit code" || return 1; has "$D/log" '# pi-task: PASS'
}
test_own_git_no_system_temp(){ # in a Swift project too, pi-task's own git (here, through a filter) cannot write in the system temp folder
  setup || return 1; local M S0 st f; filter_repo || return 1; st="$(cd "$(getconf DARWIN_USER_TEMP_DIR)" && pwd -P)"; f="$st/TemporaryDirectory.pi-task-test.$$.$RANDOM"
  : > Package.swift; stub "cp '$M/hook' f.sh; echo 'touch \"$f\"; true' >> f.sh; $FIX"; pt --check "$CHECK"
  [ -e "$K/ran" ] || { echo "    FAIL: the filter never ran"; return 1; }; [ ! -e "$f" ] || { rm "${f:?}"; echo "    FAIL: wrote in the system temp folder"; return 1; }
}
test_no_precheck_check_broken(){ # without the pre-check, a check that cannot run is found out at the end
  setup || return 1; local c n=0
  for c in "no-existe-cmd" "./README" "exit 125"; do
    n=$((n+1)); O="$D/o$n"; stub 'echo "# c" >> calc.py; echo x > nuevo.txt'; pt --check "$c" --no-precheck
    assert_eq $RC 2 "exit code ($c)" || return 1; has "$D/log" '# pi-task: CHECK_BROKEN' || return 1; has "$O/report.md" ': la comprobación no se puede ejecutar' || return 1
    assert_eq "$(git status --porcelain)" "" "tree restored ($c)" || return 1; has "$O/failed.patch" '+# c' || return 1
  done
  # with it, the check could run before Pi: if it cannot now, it is because of Pi
  O="$D/out2"; echo 'exit 1' > c.sh; git add -A; git commit -qm c; stub 'rm c.sh'; pt --check "bash c.sh" --max 1
  assert_eq $RC 1 "exit code, with the pre-check" || return 1; has "$D/log" '# pi-task: FAIL'
}
test_file_replaced_by_folder(){ # Pi leaves a folder in the place of a file: empty, or with files that git ignores and the snapshot does not show
  setup || return 1; printf '*.env\nown/\n' > .gitignore; git add -A && git commit -qm ign; echo cambio >> README; local s0 c n=0; s0="$(git status --porcelain)"
  for c in ':' 'echo SECRET > README/x.env' 'mkdir README/in; echo SECRET > README/in/x.env; echo n > README/n.txt'; do
    n=$((n+1)); O="$D/o$n"; stub "rm README; mkdir README; $c; echo junk > calc.py"; pt --check "$CHECK" --max 1
    assert_eq $RC 1 "exit code ($c)" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; broken || return 1
    assert_eq "$(cat README)" "$(printf 'init\ncambio')" "README ($c)" || return 1; assert_eq "$(git status --porcelain)" "$s0" "git status ($c)" || return 1
  done
  assert_eq "$(cat "$D/o2/removed/README/x.env")" SECRET "ignored file kept" || return 1
  assert_eq "$(cat "$(find "$D/o3/removed" -name x.env)")" SECRET "ignored file kept, deeper" || return 1
  # with a repository of the user inside, from an ignored folder: it stays there whole, and exit 3 says where
  userrepo own/r || return 1; O="$D/o4"; stub "rm README; mkdir README; mv own/r README/r; echo junk > calc.py"; pt --check "$CHECK" --max 1
  assert_eq $RC 3 "exit code, repository inside" || return 1; repo_ok README/r || return 1; broken || return 1; has "$O/report.md" 'own/r/.git → README/r/.git'
}
no_objects(){ [ ! -e "$O/objects" ] && [ ! -e "$O/recover" ] && [ ! -e "$O/.snaps" ] || { echo "    FAIL: $1: the snapshot is still in $O"; return 1; }; }
killed(){ # killed PI-COMMANDS: pi-task gets TERM when Pi has run them; what it printed is in $D/log
  rm -f "$K/started"; stub "$1; touch '$K/started'; sleep 30"
  "$PT" --brief "$D/brief.md" --out "$O" --check "$CHECK" > "$D/log" 2>&1 & local p=$!
  wait_for "$K/started" || { kill $p; return 1; }; kill -TERM $p; wait $p; assert_eq $? 143 "interrupted"
}
printed(){ ( cd / && eval "$(grep ' --recover ' "$D/log")" ) > "$D/rec" 2>&1 || { echo "    FAIL: the recovery command failed"; sed 's/^/      /' "$D/rec"; return 1; }; } # runs the recovery command exactly as printed
test_recover_keeps_what_is_in_the_way(){ # Pi left a folder in the place of a file, with ignored files or a repository of the user inside
  setup || return 1; printf '.env\nown/\n' > .gitignore; git add -A && git commit -qm ign; echo cambio >> README; echo mio > mine.txt; echo SECRET > .env
  userrepo own/r || return 1; local s0; s0="$(git status --porcelain)"
  killed 'rm README mine.txt; mkdir README; mv .env README/.env; echo pi > calc.py; echo n > nuevo.txt' || return 1; hasnt "$D/log" 'repositorios git' || return 1; printed || return 1
  assert_eq "$(cat README mine.txt)" "$(printf 'init\ncambio\nmio')" "the user's changes" || return 1; broken || return 1
  assert_eq "$(cat "$O/removed/README/.env")" SECRET ".env" || return 1; has "$D/rec" "README → $O/removed/README" || return 1; has "$D/rec" "calc.py → $O/removed/calc.py" || return 1
  [ -f nuevo.txt ] || { echo "    FAIL: a new file was removed"; return 1; }; rm nuevo.txt; assert_eq "$(git status --porcelain)" "$s0" "git status" || return 1
  O="$D/o2"; killed 'rm README; mkdir README; mv own/r README/r; echo pi > calc.py' || return 1; has "$D/log" 'own/r/.git → README/r/.git' || return 1; printed || return 1
  assert_eq "$(cat README)" "$(printf 'init\ncambio')" "README" || return 1; broken || return 1; assert_eq "$(git status --porcelain)" "$s0" "git status, repository" || return 1
  has "$D/rec" "README → $O/removed/README" || return 1; ( cd "$O/removed" && O=/none repo_ok README/r ) || return 1
  # a second time nothing is in the way, and nothing more is moved
  printed && ! grep -q '→' "$D/rec" && assert_eq "$(git status --porcelain)" "$s0" "git status, again"
}
test_restore_keeps_overwritten_content(){ # Pi puts an ignored file of the user, the only copy, in the place of another file
  setup || return 1; echo .env > .gitignore; git add -A && git commit -qm ign; echo cambio >> README; local s0; s0="$(git status --porcelain)"
  echo SECRET > .env; chmod 640 .env; stub 'mv .env README; rm calc.py; ln -s /no/existe calc.py'; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; assert_eq "$(cat README)" "$(printf 'init\ncambio')" "README" || return 1; broken || return 1; assert_eq "$(git status --porcelain)" "$s0" "git status" || return 1
  assert_eq "$(cat "$O/removed/README")" SECRET "copy" || return 1; assert_eq "$(stat -f %Lp "$O/removed/README")" 640 "mode of the copy" || return 1
  assert_eq "$(readlink "$O/removed/calc.py")" /no/existe "the link itself" || return 1; has "$O/report.md" "2 fichero(s)" || return 1; has "$O/report.md" "$O/removed" || return 1
  # without permission to read it, it is moved instead of copied
  echo SECRET > .env; O="$D/o2"; stub 'mv .env README; chmod 000 README; echo junk > calc.py'; pt --check "$CHECK" --max 1; assert_eq "$(cat README)" "$(printf 'init\ncambio')" "README, unreadable file" || return 1
  chmod 600 "$O/removed/README"; assert_eq "$(cat "$O/removed/README")" SECRET "unreadable file" || return 1
  # interrupted, and then the user edits a file before running the command
  echo SECRET > .env; O="$D/o3"; killed 'mv .env README; echo pi > calc.py' || return 1; echo mia > calc.py; has "$D/log" "una copia" || return 1; printed || return 1
  assert_eq "$(cat README)" "$(printf 'init\ncambio')" "README, recovered" || return 1; broken || return 1
  assert_eq "$(cat "$O/removed/README" "$O/removed/calc.py")" "$(printf 'SECRET\nmia')" "copies" || return 1
  has "$D/rec" "README → $O/removed/README" || return 1; has "$D/rec" "calc.py → $O/removed/calc.py" || return 1; hasnt "$D/rec" test_calc || return 1
  echo otra > calc.py; printed || return 1; assert_eq "$(cat "$O/removed/calc.py" "$O/removed/calc.py.1")" "$(printf 'mia\notra')" "second copy"
}
test_restore_stops_if_it_cannot_copy(){ # then nothing is overwritten
  setup || return 1; echo .env > .gitignore; git add -A && git commit -qm ign; echo SECRET > .env
  AFTER='mv .env README; echo junk > calc.py' during "mkdir '$O/removed'; chmod 555 '$O/removed'" --check "$CHECK" --max 1 || return 1
  assert_eq $RC 3 "exit code" || return 1; assert_eq "$(cat README calc.py)" "$(printf 'SECRET\njunk')" "content still there" || return 1; has "$O/report.md" ' --recover ' || return 1; has "$O/report.md" 'README' || return 1
  ( "$PT" --recover "$O" ) > "$D/rec" 2>&1; assert_eq $? 3 "exit code, --recover" || return 1; assert_eq "$(cat README calc.py)" "$(printf 'SECRET\njunk')" "content still there, --recover" || return 1
  has "$D/rec" 'no se ha escrito ningún fichero' || return 1; chmod 755 "$O/removed"; ( "$PT" --recover "$O" ) > "$D/rec" 2>&1 || return 1
  assert_eq "$(cat README "$O/removed/README")" "$(printf 'init\nSECRET')" "once it can be copied"
}
test_recover_damaged_pack(){ # the files that cannot be written are in removed, as they were
  setup || return 1; head -c 200000 /dev/urandom > big.bin; git add -A; git commit -qm big; echo cambio >> README; killed 'echo pi > README' || return 1
  local pk; head -c 5000 /dev/urandom > big.bin; cp big.bin "$D/mine"; pk="$(ls "$O"/objects/pack/*.pack)"; chmod u+w "$pk"; head -c 60000 /dev/zero | dd of="$pk" bs=1 seek=50000 conv=notrunc 2>/dev/null
  ( "$PT" --recover "$O" ) > "$D/rec" 2>&1; assert_eq $? 3 "exit code" || return 1; cmp -s "$O/removed/big.bin" "$D/mine" || { echo "    FAIL: the content is lost"; return 1; }
  has "$D/rec" "big.bin → $O/removed/big.bin" || return 1; has "$D/rec" 'no pude escribir todos'
}
test_recover_smudged_files(){ # a filter that changes what is written: files that stay the same leave no copy
  setup || return 1; echo '*.dat filter=x' > .gitattributes; echo dato > a.dat; echo dato > b.dat; git config filter.x.clean 'tr A-Z a-z'; git config filter.x.smudge 'tr a-z A-Z'
  git add -A && git commit -qm f; rm ./*.dat; git checkout -q -- a.dat b.dat; killed 'echo pi > b.dat' || return 1; printed || return 1
  assert_eq "$(cat a.dat b.dat)" "$(printf 'DATO\nDATO')" "files" || return 1; [ ! -e "$O/removed/a.dat" ] && [ "$(cat "$O/removed/b.dat")" = pi ] && hasnt "$D/rec" a.dat
}
test_recover_interrupted_says_so(){ # TERM during the first checkout, whose errors are hidden
  setup || return 1; echo '*.dat filter=x' > .gitattributes; echo dato > a.dat; git add -A && git commit -qm f; git config filter.x.smudge "touch '$K/smudge'; sleep 2; cat"
  killed 'echo pi > a.dat' || return 1; "$PT" --recover "$O" > "$D/rec" 2>&1 & local p=$!
  wait_for "$K/smudge" || { kill $p; return 1; }; kill -TERM $p; wait $p; assert_eq $? 143 "exit code" || return 1; has "$D/rec" 'interrumpido' || return 1; has "$D/rec" ' --recover ' || return 1
  ( "$PT" --recover "$O" ) >/dev/null 2>&1 && assert_eq "$(cat a.dat)" dato "again"
}
test_recover_refuses(){
  setup || return 1; echo cambio >> README; local r2 sp; killed 'echo pi > README' || return 1; r2="$(mkrepo)"
  rec(){ ( cd "$1" && "$PT" --recover "$2" ) > "$D/rec" 2>&1; assert_eq $? 3 "$3" && has "$D/rec" "$4"; }
  rec "$r2" "$O" "another repository" "no es de este repositorio" || return 1; assert_eq "$(cat "$r2/README")" init "the other repository" || return 1
  mkdir "$D/empty"; rec "$R" "$D/empty" "not an output folder" "no tiene una foto inicial" || return 1; rec "$R" "$D/none" "no folder" "no puedo entrar" || return 1
  sleep 30 & sp=$!; mkdir "$PI_TASK_LOCK"; echo $sp > "$PI_TASK_LOCK/pid"; ps -o lstart= -p $sp > "$PI_TASK_LOCK/start"
  rec "$R" "$O" "lock taken" "Ya hay un pi-task en marcha" || return 1; kill $sp; wait $sp 2>/dev/null; rm -r "${PI_TASK_LOCK:?}"
  mv "$O/objects/pack" "$D/pack"; rec "$R" "$O" "objects missing" "está incompleta" || return 1; assert_eq "$(cat README)" pi "README untouched" || return 1
  mv "$D/pack" "$O/objects/pack"; printed || return 1; assert_eq "$(cat README)" "$(printf 'init\ncambio')" "recovered" || return 1; [ ! -e "$PI_TASK_LOCK" ]
}
test_recover_filter_edited_by_pi(){ # the first files are written with Pi's version of the filter script, and then again with the user's
  setup || return 1; printf '#!/bin/bash\ncat\n' > f.sh; chmod +x f.sh; echo '*.dat filter=x' > .gitattributes; echo dato > a.dat; git config filter.x.smudge ./f.sh; git add -A && git commit -qm f
  killed "printf '#!/bin/bash\\ncat >/dev/null; echo malo\\n' > f.sh; echo pi > a.dat" || return 1; printed || return 1; assert_eq "$(cat a.dat)" dato "a.dat" && assert_eq "$(git status --porcelain)" "" "git status"
}
test_snapshot_kept_with_filter_added_by_pi(){ # include.path names an ignored file of the project, and Pi adds there a filter that hides its change
  export GIT_CONFIG_GLOBAL=/dev/null; setup || return 1; echo '*.local' > .gitignore; echo '*.dat filter=x' > .gitattributes; echo dato > a.dat; echo '[alias]' > c.local
  git config include.path ../c.local; git add -A && git commit -qm inc || return 1
  stub "git config -f c.local filter.x.clean 'cat >/dev/null; echo dato'; echo pi > a.dat; echo junk > calc.py"; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; broken || return 1; assert_eq "$(cat a.dat)" pi "a.dat after the false restore" || return 1
  has "$O/report.md" 'usa filtros de git' || return 1; [ -d "$O/objects" ] || { echo "    FAIL: no objects"; return 1; }
  ( "$PT" --recover "$O" ) > "$D/rec" 2>&1 || return 1; assert_eq "$(cat a.dat)" dato "recovered"
}
test_snapshot_kept_with_filters(){ # Pi edits an ignored filter script, so that the snapshots show the user's file as it was: the restore looks complete and is not
  setup || return 1; local M S0 c t; filter_repo || return 1; git rm -q --cached f.sh && echo f.sh > .gitignore && git add .gitignore && git commit -qm ign
  stub "printf '#!/bin/bash\ncat > /dev/null; echo dato; echo cambio\n' > f.sh; echo pi > a.dat; echo junk > calc.py"; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "exit code" || return 1; has "$D/log" '# pi-task: FAIL' || return 1; broken || return 1
  assert_eq "$(cat a.dat)" pi "a.dat after the false restore (if this changes, the case is now detected)" || return 1; hasnt "$O/failed.patch" a.dat || return 1
  has "$O/report.md" 'usa filtros de git' || return 1; has "$O/report.md" "$O/objects" || return 1; [ -d "$O/recover" ] || { echo "    FAIL: no recover"; return 1; }
  t="$(grep 'usa filtros de git' "$O/report.md" | grep -oE '[0-9a-f]{40}')"
  assert_eq "$(GIT_OBJECT_DIRECTORY="$O/objects" git cat-file -p "$t:a.dat")" "$(printf 'dato\ncambio')" "original from the snapshot" || return 1
  # the other results: also kept with CHECK_BROKEN and with exit 3 after a restore, and deleted with PASS
  printf '#!/bin/bash\ncat\n' > f.sh; printf 'dato\ncambio\n' > a.dat
  O="$M/o2"; pt --check true; assert_eq $RC 2 "CHECK_BROKEN" || return 1; [ -d "$O/objects" ] && has "$O/report.md" 'usa filtros de git' || return 1
  O="$M/o3"; stub 'mkdir z; chmod 000 z'; pt --check "$CHECK" --max 1; chmod 755 z; rmdir z; assert_eq $RC 3 "exit 3" || return 1; [ -d "$O/objects" ] || { echo "    FAIL: exit 3: no objects"; return 1; }
  O="$M/o4"; stub "$FIX"; pt --check "$CHECK"; assert_eq $RC 0 "PASS" || return 1; no_objects PASS || return 1; hasnt "$O/report.md" 'usa filtros de git'
}
test_snapshot_deleted_at_the_end(){ # it is kept only if the printed recovery command needs it, or if the project uses git filters
  export GIT_CONFIG_GLOBAL=/dev/null # the user may have Git LFS there
  setup || return 1; head -c 3000 /dev/urandom > bin; git add -A; git commit -qm bin; cp -R "$R" "$D/copy"
  stub "$FIX; head -c 3000 /dev/urandom > bin; cp bin '$K/bin'"; pt --check "$CHECK"; assert_eq $RC 0 "PASS" || return 1; no_objects PASS || return 1
  ( cd "$D/copy" && git apply "$O/diff.patch" && cmp -s bin "$K/bin" ) || { echo "    FAIL: diff.patch needs something else"; return 1; }
  git checkout -q .; O="$D/o2"; stub "echo junk > calc.py; head -c 3000 /dev/urandom > bin; cp bin '$K/bin'"; pt --check "$CHECK" --max 1
  assert_eq $RC 1 "FAIL" || return 1; no_objects FAIL || return 1; [ -z "$(git status --porcelain)" ] || { echo "    FAIL: not restored"; return 1; }
  ( cd "$D/copy" && git checkout -q . && git apply "$O/failed.patch" && cmp -s bin "$K/bin" ) || { echo "    FAIL: failed.patch needs something else"; return 1; }
  O="$D/o3"; pt --check true; assert_eq $RC 2 "CHECK_BROKEN" || return 1; no_objects CHECK_BROKEN || return 1
  O="$D/o4"; QL_PI=/no/existe pt --check "$CHECK"; assert_eq $RC 3 "no Pi" || return 1; no_objects "no Pi" || return 1
  # interrupted: the printed command still works
  O="$D/o5"; stub "echo pi > calc.py; rm README; touch '$K/started'; sleep 30"
  "$PT" --brief "$D/brief.md" --out "$O" --check "$CHECK" > "$D/log" 2>&1 & local p=$!
  wait_for "$K/started" || { kill $p; return 1; }; kill -TERM $p; wait $p; assert_eq $? 143 "interrupted" || return 1
  eval "$(grep ' --recover ' "$D/log")" || { echo "    FAIL: the recovery command failed"; return 1; }
  assert_eq "$(git status --porcelain)" "" "recovered by hand"
}
test_cp_without_clones(){ # a cp whose -c fails, as with volumes or systems without clonefile
  setup || return 1; mkdir "$D/bin"; printf '#!/bin/bash\n[ "$1" != -c ] || { touch "%s/c"; echo "cp: clonefile failed" >&2; exit 1; }\nexec /bin/cp "$@"\n' "$D" > "$D/bin/cp"; chmod +x "$D/bin/cp"
  stub "$FIX"; PATH="$D/bin:$PATH" pt --check "$CHECK"; [ -e "$D/c" ] || { echo "    FAIL: cp -c never ran, the test proves nothing"; return 1; }
  assert_eq $RC 0 "exit code" || return 1; has "$O/diff.patch" '+    return a + b' || return 1; hasnt "$D/log" clonefile
}
run_tests "$@"
