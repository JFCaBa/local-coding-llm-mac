#!/bin/bash
# Tests for pi-local --check-only / --keep. No oMLX server or model needed.
H="$(cd "$(dirname "$0")" && pwd -P)"; PL="$H/../../pi-local"; . "$H/lib.sh"
export QL_PI="$H/stub-pi"

test_check_only_exit_code(){
  local r; r="$(mkrepo)"; cd "$r" || return 1
  "$PL" --check-only "exit 7" >/dev/null 2>&1; assert_eq $? 7 "exit code of the check"
}
test_check_only_sandboxed(){
  local r; r="$(mkrepo)"; cd "$r" || return 1; rm -f "$HOME/pi-escape-test"
  "$PL" --check-only "touch $HOME/pi-escape-test" >/dev/null 2>&1; [ $? != 0 ] || { echo "    FAIL: touch succeeded"; return 1; }
  [ ! -e "$HOME/pi-escape-test" ] || { rm -f "$HOME/pi-escape-test"; echo "    FAIL: file escaped"; return 1; }
}
test_keep_writes_attempts(){
  local r D; r="$(mkrepo)"; D="$(mktemp -d)"; cd "$r" || return 1
  printf 'touch ok.txt\n' > "$D/s.sh"
  STUB_SCRIPT="$D/s.sh" "$PL" --loop "test -f ok.txt" --keep "$D/k" "x" >/dev/null 2>&1; assert_eq $? 0 "exit code" || return 1
  assert_eq "$(cat "$D/k/attempts.tsv")" "$(printf '1\t0\t0')" "attempts.tsv" || return 1
  [ -f "$D/k/session/s.jsonl" ] || { echo "    FAIL: no session copy"; return 1; }
}
test_keep_outside_project(){
  local r D; r="$(mkrepo)"; D="$(mktemp -d)"; cd "$r" || return 1
  STUB_SCRIPT=/dev/null "$PL" --loop "true" --keep "$D/outside" "x" >/dev/null 2>&1
  [ -f "$D/outside/attempts.tsv" ] && [ -d "$D/outside/session" ] || { echo "    FAIL: keep files missing"; return 1; }
}
test_keep_two_attempts(){
  local r D; r="$(mktemp -d)"; D="$r"; r="$(mkrepo)"; cd "$r" || return 1
  printf '[ -f "%s/k/attempts.tsv" ] && touch ok.txt\n' "$D" > "$D/s.sh"
  STUB_SCRIPT="$D/s.sh" "$PL" --loop "test -f ok.txt" --max 2 --keep "$D/k" "x" >/dev/null 2>&1
  assert_eq "$(wc -l < "$D/k/attempts.tsv" | tr -d ' ')" 2 "two lines" || return 1
  [ "$(head -n1 "$D/k/attempts.tsv" | awk -F'\t' '{print $3}')" != 0 ] || { echo "    FAIL: first check code is 0"; return 1; }
}
test_protect_git(){ # with --protect-git the project is writable but its .git is not; reading git still works
  local r n; r="$(mkrepo)"; cd "$r" || return 1
  for n in "" --net; do
    case "$n:$(command -v node)" in --net:"$HOME"/*) continue;; esac # pi-local --net refuses a Node inside the home folder
    "$PL" $n --check-only "echo x > .git/x" >/dev/null 2>&1; assert_eq $? 0 "$n without the flag" || return 1; rm -f .git/x
    for f in x config commondir index; do
      "$PL" $n --protect-git --check-only "echo x >> .git/$f" >/dev/null 2>&1; [ $? != 0 ] || { echo "    FAIL: $n wrote .git/$f"; return 1; }
    done
    [ ! -e .git/x ] && [ ! -e .git/commondir ] || { echo "    FAIL: files in .git"; return 1; }
    "$PL" $n --protect-git --check-only "mv .git g2 || ln .git/config hl" >/dev/null 2>&1; [ $? != 0 ] || { echo "    FAIL: $n moved or linked .git"; return 1; }
    "$PL" $n --protect-git --check-only "echo hola >> README && git status --porcelain | grep -q README && git diff | grep -q hola" >/dev/null 2>&1
    assert_eq $? 0 "$n git status and git diff" || return 1
  done
  # a worktree: .git is a file
  git worktree add -q "$r-wt" && cd "$r-wt" || return 1
  "$PL" --protect-git --check-only "echo x >> .git" >/dev/null 2>&1; [ $? != 0 ] || { echo "    FAIL: wrote the .git file"; return 1; }
  # and in --loop, for Pi and for the check
  cd "$r" || return 1; local D; D="$(mktemp -d)"; echo 'echo x > .git/pi; touch ok.txt' > "$D/s.sh"
  STUB_SCRIPT="$D/s.sh" "$PL" --protect-git --loop "echo x > .git/check; test -f ok.txt" --max 1 "x" >/dev/null 2>&1; assert_eq $? 0 "loop" || return 1
  [ ! -e .git/pi ] && [ ! -e .git/check ] || { echo "    FAIL: --loop wrote in .git"; return 1; }
  "$PL" --protect-git >/dev/null 2>&1; assert_eq $? 2 "--protect-git alone"
}
test_system_temp_folder(){ # shared with other programs (xcrun_db, for example): closed, except Swift's own names if the project has a Package.swift
  local r st f n g id where=; r="$(mkrepo)"; cd "$r" || return 1; st="$(cd "$(getconf DARWIN_USER_TEMP_DIR)" && pwd -P)" && [ -n "$st" ] || return 1
  id="pi-local-test.$$.$RANDOM"
  w(){ # w NAME: tries to write it (NAME always contains $id); true if it could. Removes it
    "$PL" $n $g --check-only "echo x > '$st/$1'" >/dev/null 2>&1
    [ -e "${st:?}/${1:?}" ] && rm "${st:?}/${1:?}"
  }
  # Package.swift: none, only in folders that do not count or too deep, at the root, 3 levels down
  for where in "" ".build/x/Package.swift node_modules/y/Package.swift .git/Package.swift a/b/c/Package.swift" Package.swift a/b/Package.swift; do
    for f in $where; do mkdir -p "$(dirname "$f")" && : > "$f"; done
    for n in "" --net; do
      case "$n:$(command -v node)" in --net:"$HOME"/*) continue;; esac
      for g in "" --protect-git; do
        for f in "$id" "xcrun_db-$id" "x-swbuild.tmp.$id" "TemporaryItems-$id"; do ! w "$f" || { echo "    FAIL: $n $g [$where] wrote $f"; return 1; }; done
        for f in "TemporaryDirectory.$id" "swbuild.tmp.$id" "TemporaryItems/$id"; do
          case "$where" in Package.swift|a/b/Package.swift) w "$f" || { echo "    FAIL: $n $g [$where] could not write $f"; return 1; };;
            *) ! w "$f" || { echo "    FAIL: $n $g [$where] wrote $f"; return 1; };; esac
        done
      done
    done
    [ "$where" != Package.swift ] || { # and Swift's names cannot be renamed to others
      "$PL" --check-only "echo x > '$st/swbuild.tmp.$id' && ! mv '$st/swbuild.tmp.$id' '$st/$id'" >/dev/null 2>&1; assert_eq $? 0 "rename" || return 1
      rm "${st:?}/swbuild.tmp.${id:?}" && rm Package.swift; }
  done
}
test_system_temp_folder_anchored(){ # the rule follows the real value, not any folder that looks like one
  local r p; r="$(mkrepo)"; cd "$r" || return 1
  for p in sandbox sandbox-net; do
    sandbox-exec -D RUN="$r" -D AGENT="$r" -D TMP="$r" -D HOME="$HOME" -D LAB="$H/../.." -D SYSTMP=/private/var/folders/zz/other/T -f "$H/../../config/$p.sb" \
      /usr/bin/touch "$(cd "$(getconf DARWIN_USER_TEMP_DIR)" && pwd -P)/TemporaryDirectory.pi-local-test.$$" 2>/dev/null
    assert_eq $? 1 "$p with another SYSTMP" || return 1
  done
}
run_tests "$@"
