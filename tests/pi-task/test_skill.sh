#!/bin/bash
# Tests for skills/pi-driven-development and its installation in setup.sh. Never uses the real HOME.
H="$(cd "$(dirname "$0")" && pwd -P)"; . "$H/lib.sh"
ROOT="$(cd "$H/../.." && pwd -P)"; SK="$ROOT/skills/pi-driven-development"; MD="$SK/SKILL.md"
unset SDD_DIR

tmp(){ local d; d="$(mktemp -d)" && cd "$d" && pwd -P; }
sddfiles(){ grep -oE '\$SDD/[A-Za-z0-9_./-]+[A-Za-z0-9]' "$MD" | sed 's#^\$SDD/##' | sort -u; } # the files of $SDD that SKILL.md refers to
mksdd(){ # mksdd DIR: a fake subagent-driven-development with all of them
  local f; for f in $(sddfiles); do mkdir -p "$(dirname "$1/$f")" && touch "$1/$f" || return 1; done
}
sdd(){ echo "$1/.claude/plugins/cache/${3:-market}/superpowers/$2/skills/subagent-driven-development"; }
block(){ # block TEXT: the fenced bash block of SKILL.md that contains TEXT, without the list indentation
  awk -v want="$1" '/^ *```bash$/ {on=1; b=""; match($0,/^ */); ind=RLENGTH; next}
    /^ *```$/ {if (on && index(b,want)) {printf "%s", b; exit}; on=0; next}
    on {b = b substr($0, ind+1) "\n"}' "$MD"
}
fails(){ # fails MESSAGE COMMAND...: the command must exit 1 and say something on stderr
  local m="$1" e x; shift; e="$("$@" 2>&1 >/dev/null)"; x=$?
  assert_eq $x 1 "$m: exit code" && { [ -n "$e" ] || { echo "    FAIL: $m: no message"; return 1; }; }
}

test_sdd_path_highest_version(){
  local h; h="$(tmp)"; mksdd "$(sdd "$h" 1.9.2)"; mksdd "$(sdd "$h" 1.10.0)"
  assert_eq "$(HOME="$h" bash "$SK/sdd-path")" "$(sdd "$h" 1.10.0)" "path"
}
test_sdd_path_highest_version_across_marketplaces(){
  local h; h="$(tmp)"; mksdd "$(sdd "$h" 1.9.2 zzz)"; mksdd "$(sdd "$h" 1.10.0 aaa)"
  assert_eq "$(HOME="$h" bash "$SK/sdd-path")" "$(sdd "$h" 1.10.0 aaa)" "path"
}
test_sdd_path_home_with_spaces(){
  local h; h="$(tmp)/a b"; mksdd "$(sdd "$h" 1.10.0)"
  assert_eq "$(HOME="$h" bash "$SK/sdd-path")" "$(sdd "$h" 1.10.0)" "path"
}
test_sdd_path_incomplete(){
  local h; h="$(tmp)"; mksdd "$(sdd "$h" 1.9.2)"; mksdd "$(sdd "$h" 1.10.0)"; rm "$(sdd "$h" 1.10.0)/scripts/task-brief"
  HOME="$h" fails "missing task-brief" bash "$SK/sdd-path"
}
test_sdd_path_checks_every_file(){
  local h f n=0; h="$(tmp)"; mksdd "$h/sdd"; assert_eq "$(SDD_DIR="$h/sdd" bash "$SK/sdd-path")" "$h/sdd" "complete" || return 1
  for f in $(sddfiles); do
    n=$((n+1)); mv "$h/sdd/$f" "$h/aside"; SDD_DIR="$h/sdd" fails "missing $f" bash "$SK/sdd-path" || return 1; mv "$h/aside" "$h/sdd/$f"
  done
  sddfiles | grep -q 'requesting-code-review/code-reviewer.md$' || { echo "    FAIL: code-reviewer.md is not among them"; return 1; }
  [ $n -ge 11 ] || { echo "    FAIL: only $n files found in SKILL.md"; return 1; }
}
test_sdd_path_empty_home(){ local h; h="$(tmp)"; HOME="$h" fails "empty HOME" bash "$SK/sdd-path"; }
test_sdd_path_env(){
  local h; h="$(tmp)"; mksdd "$h/mine"; mksdd "$(sdd "$h" 1.10.0)"
  assert_eq "$(HOME="$h" SDD_DIR="$h/mine" bash "$SK/sdd-path")" "$h/mine" "path" || return 1
  HOME="$h" SDD_DIR="$h/none" fails "bad SDD_DIR" bash "$SK/sdd-path"
}

pt(){ PATH="$2" /bin/bash "$1/pi-task-path"; } # pt SKILL_DIR PATH
skillcopy(){ local r; r="$(fakerepo)"; cp "$SK/pi-task-path" "$r/skills/pi-driven-development/" && echo "$r"; }
test_pi_task_path_on_path(){
  local r b; r="$(skillcopy)" || return 1; b="$(tmp)/a b"; mkdir "$b"; ln -s "$r/pi-task" "$b/pi-task"
  assert_eq "$(pt "$r/skills/pi-driven-development" "$b:/usr/bin:/bin")" "$b/pi-task" "path"
}
test_pi_task_path_symlinked_skill(){
  local r h; r="$(skillcopy)" || return 1; h="$(tmp)"; ln -s "$r/skills/pi-driven-development" "$h/skill"
  assert_eq "$(pt "$h/skill" /usr/bin:/bin)" "$r/pi-task" "path"
}
test_pi_task_path_missing(){
  local r; r="$(skillcopy)" || return 1; chmod -x "$r/pi-task"
  fails "no pi-task" pt "$r/skills/pi-driven-development" /usr/bin:/bin
}
test_skill_never_needs_path(){ # every command in SKILL.md uses the path that pi-task-path printed
  grep -q 'pi-task-path"' "$MD" && grep -q '^ *"$PT" --out' "$MD" || { echo "    FAIL: the skill does not use pi-task-path"; return 1; }
  ! grep -nE 'command -v pi-task|^ *pi-task --' "$MD"
}

test_frontmatter(){
  local f d; f="$(awk 'NR==1 && $0!="---" {exit} NR>1 && $0=="---" {exit} NR>1' "$MD")"
  assert_eq "$(echo "$f" | grep -c '^name: pi-driven-development$')" 1 "name" || return 1
  d="$(echo "$f" | sed -n 's/^description: //p')"
  case "$d" in "Use when executing an implementation plan and the user wants the local Pi model (pi-task) to implement tasks instead of Claude subagents"*) ;;
    *) echo "    FAIL: description: $d"; return 1;; esac
  case "$d" in *": "*) echo "    FAIL: ': ' in the description breaks the YAML"; return 1;; esac
}
test_states(){
  local s; for s in PASS FAIL TAMPERED CHECK_BROKEN TIMEOUT "xit 3"; do grep -q "$s" "$MD" || { echo "    FAIL: $s is missing"; return 1; }; done
}
line(){ grep -n -- "$1" "$MD" | head -n 1 | cut -d: -f1; }
test_plan_base_after_consenso(){ # consenso may edit an untracked plan: done after PLAN_BASE, the final staging would fail
  local c b; c="$(line 'through the `consenso` skill')"; b="$(line 'PLAN_BASE <output')"
  [ -n "$c" ] && [ -n "$b" ] && [ "$c" -lt "$b" ] || { echo "    FAIL: consenso on line '$c', PLAN_BASE on line '$b'"; return 1; }
}
test_stops_without_consenso(){ grep -qE '`consenso` skill is not available.*stop' "$MD" || { echo "    FAIL: Setup does not say it"; return 1; }; }
test_claude_report_file(){ # both the implementer and the reviewer get the path
  local n; n="$(grep -c '\[REPORT_FILE\].*task-N-report.md' "$MD")"; assert_eq "$n" 2 "lines that name the report file"
}
test_small_changes_reviewed_once(){ # deferring a review is only safe if the final one is told about it
  local n; n="$(grep -c 'review deferred to final' "$MD")"; assert_eq "$n" 2 "where it is deferred and where it is picked up" || return 1
  grep -q 'at most 30 changed lines in at most 2 files.*tests aside.*authentication, secrets, permissions, payments, concurrency or data deletion' "$MD" || { echo "    FAIL: limits"; return 1; }
  [ "$(line 'review deferred to final')" -lt "$(line '^## Final')" ] && awk '/^## Final/ {on=1} on' "$MD" | grep -q 'spec verdict per task' || { echo "    FAIL: the final review does not cover them"; return 1; }
}
test_tiny_tasks(){
  grep -q 'Tiny tasks.*guide.*yourself' "$MD" && grep -q '^## Tiny tasks: not for Pi' "$SK/pi-brief-guide.md" && awk '/^## Tiny/ {on=1} /^## Brief/ {on=0} on' "$SK/pi-brief-guide.md" | grep -q 'scripts/task-brief' && [ "$(line 'executing-plans')" -lt "$(line '^## Per task')" ] || { echo "    FAIL: rule or guide missing"; return 1; }
}
test_short_and_portable(){
  local n; n=$(wc -w < "$MD"); [ "$n" -le 2350 ] || { echo "    FAIL: SKILL.md has $n words"; return 1; }
  ! grep -nE '/Users/|local-coding-llm-mac|superpowers/[0-9]' -r "$SK" || { echo "    FAIL: hardcoded path"; return 1; }
}

# The snippets of SKILL.md, run as written
test_snap_and_commit(){
  local r WS b n idx; r="$(mkrepo "my repo")"; WS="$(tmp)"; cd "$r" || return 1
  printf '%s\n' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 > both; echo '*.log' > .gitignore; echo a > kept.log
  git add -A; git add -f kept.log; git commit -qm files
  git config diff.noprefix true; git config color.ui always # user settings that change what "git diff" prints
  eval "$(block 'snap.sh" <<')" || return 1
  [ -s "$WS/snap.sh" ] || { echo "    FAIL: no snap.sh block"; return 1; }
  sed -i '' 's/^2$/user/' both; echo mine > user.txt # the user's own changes
  idx="$(shasum < .git/index)"; b="$(bash "$WS/snap.sh")"; assert_eq "$(git cat-file -t "$b")" tree "tree id" || return 1
  mkdir sub; echo new > "sub/new file"; sed -i '' 's/^19$/plan/' both; echo b > kept.log; echo x > ignored.log; rm README # the plan's
  n="$(cd sub && bash "$WS/snap.sh" "$b" "$WS/d.diff")"
  assert_eq "$(shasum < .git/index)" "$idx" "real index" || return 1
  assert_eq "$(git diff --name-only "$b" "$n" | tr '\n' ' ')" "README both kept.log sub/new file " "files" || return 1
  grep -q '^+plan' "$WS/d.diff" && grep -q '^+new' "$WS/d.diff" || { echo "    FAIL: incomplete diff"; return 1; }
  ! grep -qE '^\+(user|mine)' "$WS/d.diff" || { echo "    FAIL: the user's changes are in the diff"; return 1; }
  eval "$(block 'git apply --cached' | sed "s/PLAN_BASE/$b/g; s/NOW/$n/g")" >/dev/null || { echo "    FAIL: staging"; return 1; }
  git commit -qm plan
  assert_eq "$(git show --name-only --format= | tr '\n' ' ')" "README both kept.log sub/new file " "committed files" || return 1
  assert_eq "$(git show HEAD:both | sed -n 2p)/$(git show HEAD:both | sed -n 19p)" "2/plan" "only the plan's hunk" || return 1
  assert_eq "$(git -c color.ui=false status --short | tr '\n' ' ')" " M both ?? user.txt " "the user's changes stay uncommitted"
}
test_staging_refuses_user_staged(){
  local r b; r="$(mkrepo)"; cd "$r" || return 1; b="$(git rev-parse 'HEAD^{tree}')"; echo x > staged; git add staged
  ( eval "$(block 'git apply --cached' | sed "s/PLAN_BASE/$b/g; s/NOW/$b/g")" ) >/dev/null 2>&1 && { echo "    FAIL: went on with staged changes"; return 1; }
  return 0
}
test_bash_blocks_parse(){
  local f; f="$(tmp)/b.sh"
  awk '/^ *```bash$/ {on=1; next} /^ *```$/ {on=0} on {sub(/^   /,""); print}' "$MD" | sed 's/<[a-zA-Z][^>]*>/X/g' > "$f"
  [ -s "$f" ] && bash -n "$f"
}

# setup.sh: only the function that links things, with a fake repo, HOME and PATH
link(){ # link REPO HOME PATH
  ( cd "$1" && export HOME="$2" PATH="$3" && set -e && eval "$(sed -n '/^link_skills(){/,/^}/p' "$ROOT/setup.sh")" && link_skills )
}
fakerepo(){ local d; d="$(tmp)/re po"; mkdir -p "$d/skills/pi-driven-development" "$d/skills/pi-local" && touch "$d/pi-task" "$d/pi-local" && chmod +x "$d/pi-task" "$d/pi-local" && echo "$d"; }
test_pi_local_path(){
  local r h; r="$(tmp)/re po"; h="$(tmp)"; mkdir -p "$r/skills" "$h/bin" "$h/skills"; cp -R "$ROOT/skills/pi-local" "$r/skills/"
  ln -s "$r/skills/pi-local" "$h/skills/pi-local"; printf '#!/bin/sh\n' > "$r/pi-local"; chmod +x "$r/pi-local"
  assert_eq "$(PATH=/usr/bin:/bin bash "$h/skills/pi-local/scripts/pi-local-path")" "$(cd "$r" && pwd -P)/pi-local" "through the skill link" || return 1
  cp "$r/pi-local" "$h/bin/pi-local"
  assert_eq "$(PATH="$h/bin:/usr/bin:/bin" bash "$h/skills/pi-local/scripts/pi-local-path")" "$h/bin/pi-local" "from PATH" || return 1
  rm "$r/pi-local" "$h/bin/pi-local"
  ! PATH=/usr/bin:/bin bash "$h/skills/pi-local/scripts/pi-local-path" 2>/dev/null || { echo "    FAIL: found a pi-local that does not exist"; return 1; }
}
test_setup_links_next_to_pi_local(){
  local r h; r="$(fakerepo)"; h="$(tmp)"; mkdir -p "$h/bin"; ln -s "$r/pi-local" "$h/bin/pi-local"
  link "$r" "$h" "$h/bin:/usr/bin:/bin" >/dev/null && link "$r" "$h" "$h/bin:/usr/bin:/bin" >/dev/null || { echo "    FAIL: exit code"; return 1; }
  assert_eq "$(readlink "$h/.claude/skills/pi-driven-development")" "$r/skills/pi-driven-development" "skill link" || return 1
  assert_eq "$(readlink "$h/bin/pi-task")" "$r/pi-task" "pi-task link" || return 1
  assert_eq "$(ls "$r/skills/pi-driven-development")" "" "second run leaves no link inside the skill" || return 1
  assert_eq "$(readlink "$h/.claude/skills/pi-local")" "$r/skills/pi-local" "pi-local skill link"
}
test_setup_repo_on_path(){
  local r h o; r="$(fakerepo)"; h="$(tmp)"
  o="$(link "$r" "$h" "$r:/usr/bin:/bin")" || { echo "    FAIL: exit code"; return 1; }
  [ ! -L "$r/pi-task" ] || { echo "    FAIL: pi-task replaced by a link to itself"; return 1; }
  assert_eq "$o" "" "output"
}
test_setup_no_pi_local(){
  local r h o; r="$(fakerepo)"; h="$(tmp)"
  o="$(link "$r" "$h" "/usr/bin:/bin")" || { echo "    FAIL: exit code"; return 1; }
  case "$o" in *"funcionan igualmente"*"a mano"*PATH*"$r"*) ;; *) echo "    FAIL: message: $o"; return 1;; esac
}
test_setup_keeps_real_files(){
  local r h o; r="$(fakerepo)"; h="$(tmp)"; mkdir -p "$h/bin" "$h/.claude/skills/pi-driven-development"; ln -s "$r/pi-local" "$h/bin/pi-local"; echo mine > "$h/bin/pi-task"
  o="$(link "$r" "$h" "$h/bin:/usr/bin:/bin")" || { echo "    FAIL: exit code"; return 1; }
  assert_eq "$(cat "$h/bin/pi-task")" mine "the user's pi-task" || return 1
  assert_eq "$(ls "$h/.claude/skills/pi-driven-development")" "" "the user's skill folder" || return 1
  case "$o" in *skills/pi-driven-development*) ;; *) echo "    FAIL: no message: $o"; return 1;; esac
}
test_suite_removes_its_temp_folders(){
  local out root d
  out="$(bash -c '. "$1"; test_x(){ local d; d="$(mktemp -d)"; echo "$d" > "$TEST_ROOT/made"; mkdir "$d/ro"; : > "$d/ro/f"; chmod 500 "$d/ro"; }; run_tests >/dev/null || exit 1; echo "$TEST_ROOT"; cat "$TEST_ROOT/made"' _ "$ROOT/tests/pi-task/lib.sh")" || { echo "    FAIL: run_tests failed"; return 1; }
  root="$(head -n1 <<<"$out")"; d="$(tail -n1 <<<"$out")"
  case "$d" in "$root"/*) ;; *) echo "    FAIL: '$d' was made outside '$root'"; return 1;; esac
  [ ! -e "$root" ] || { echo "    FAIL: $root is still there"; return 1; }
}
run_tests "$@"
