#!/usr/bin/env bash
# Black-box tests for scripts/dotfiles-upgrade. Package managers and VCS tools
# are fakes.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
UPGRADE="$ROOT/scripts/dotfiles-upgrade"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FIXTURE="$TMP/fixture"
FAKE_BIN="$TMP/bin"
HOME_DIR="$TMP/home"
ARBITRARY_DIR="$TMP/some/arbitrary/directory"
LOG="$TMP/commands.log"
EXPECTED_CONFIG=$'experimental-features = nix-command flakes\ntest-setting = inherited'
HOST=upgrade-test-host
NIX_FAIL=0
BUN_FAIL=0
FLAKE_CHANGED=0

mkdir -p "$FIXTURE/nix" "$FAKE_BIN" "$HOME_DIR/.local/bin" "$HOME_DIR/.bun/install/global" "$ARBITRARY_DIR"
printf '# fixture\n' >"$FIXTURE/nix/flake.nix"
printf '{}\n' >"$FIXTURE/nix/flake.lock"
printf '{}\n' >"$HOME_DIR/.bun/install/global/package.json"
printf '[user]\n\tname = "Bosco Domingo"\n\temail = "boscodomingob@gmail.com"\n' >"$FIXTURE/.gitconfig"

make_logger() {
	local path=$1 name=$2
	cat >"$path" <<EOF
#!/bin/bash
set -eu
printf '%s %s\n' '$name' "\$*" >> "\$UPGRADE_TEST_LOG"
EOF
	chmod +x "$path"
}

cat >"$FAKE_BIN/nix" <<'EOF'
#!/bin/bash
set -eu
printf 'nix %s\n' "$*" >> "$UPGRADE_TEST_LOG"
printf '%s' "${NIX_CONFIG-}" > "$UPGRADE_TEST_NIX_CONFIG"
printf '%s' "${HOST-}" > "$UPGRADE_TEST_HOST"
if [ "${UPGRADE_TEST_NIX_FAIL:-0}" -eq 1 ]; then
	exit 37
fi
EOF

cat >"$FIXTURE/nix/bootstrap.sh" <<'EOF'
#!/bin/bash
set -eu
printf 'bootstrap\n' >> "$UPGRADE_TEST_LOG"
printf '%s' "${NIX_CONFIG-}" > "$UPGRADE_TEST_BOOTSTRAP_CONFIG"
printf '%s' "${HOST-}" > "$UPGRADE_TEST_BOOTSTRAP_HOST"
EOF

cat >"$HOME_DIR/.local/bin/mise" <<'EOF'
#!/bin/bash
set -eu
if [ "$PWD" != "$HOME" ]; then
	printf 'mise ran in %s instead of %s\n' "$PWD" "$HOME" >&2
	exit 1
fi
printf 'mise %s\n' "$*" >> "$UPGRADE_TEST_LOG"
EOF
chmod +x "$HOME_DIR/.local/bin/mise"
make_logger "$FAKE_BIN/brew" "brew"
make_logger "$FAKE_BIN/pnpm" "pnpm"
make_logger "$FAKE_BIN/npm" "npm"
make_logger "$FAKE_BIN/uv" "uv"
make_logger "$FAKE_BIN/pipx" "pipx"
make_logger "$FAKE_BIN/cargo" "cargo"
make_logger "$FAKE_BIN/cargo-install-update" "cargo-install-update"
make_logger "$FAKE_BIN/sudo" "sudo"

cat >"$FAKE_BIN/bun" <<'EOF'
#!/bin/bash
set -eu
printf 'bun %s\n' "$*" >> "$UPGRADE_TEST_LOG"
if [ "${UPGRADE_TEST_BUN_FAIL:-0}" -eq 1 ]; then
	exit 1
fi
EOF

cat >"$FAKE_BIN/jj" <<'EOF'
#!/bin/bash
set -eu
if [ "${1:-}" = "--no-pager" ] && [ "${2:-}" = "diff" ]; then
	if [ "${UPGRADE_TEST_FLAKE_CHANGED:-0}" -eq 1 ]; then
		printf 'M nix/flake.lock\n'
	fi
	exit 0
fi
printf 'jj (%s) %s\n' "$PWD" "$*" >> "$UPGRADE_TEST_LOG"
EOF

cat >"$FAKE_BIN/git" <<'EOF'
#!/bin/bash
set -eu
if [ "${1:-}" = "config" ] && [ "${2:-}" = "--file" ]; then
	case "${4:-}" in
	user.name) printf 'Bosco Domingo\n' ;;
	user.email) printf 'boscodomingob@gmail.com\n' ;;
	esac
	exit 0
fi
if [ "${1:-}" = "status" ]; then
	if [ "$*" != "status --porcelain --untracked-files=no -- nix/flake.lock" ]; then
		printf 'unexpected git status args: %s\n' "$*" >&2
		exit 1
	fi
	if [ "${UPGRADE_TEST_FLAKE_CHANGED:-0}" -eq 1 ]; then
		printf ' M nix/flake.lock\n'
	fi
	exit 0
fi
printf 'git (%s) %s\n' "$PWD" "$*" >> "$UPGRADE_TEST_LOG"
EOF

cat >"$FAKE_BIN/cat" <<'EOF'
#!/bin/bash
set -eu
while IFS= read -r line; do
	printf '%s\n' "$line"
done
EOF

chmod +x "$FAKE_BIN/nix" "$FIXTURE/nix/bootstrap.sh" "$FAKE_BIN/bun" \
	"$FAKE_BIN/jj" "$FAKE_BIN/git" "$FAKE_BIN/cat"
ln -s "$(command -v bash)" "$FAKE_BIN/bash"

SYS_BIN="$TMP/sys-bin"
mkdir -p "$SYS_BIN"
for mgr in paru yay pacman apt-get dnf; do
	make_logger "$SYS_BIN/$mgr" "$mgr"
done

export HOST
export UPGRADE_TEST_LOG="$LOG"
export UPGRADE_TEST_NIX_CONFIG="$TMP/nix-config"
export UPGRADE_TEST_BOOTSTRAP_CONFIG="$TMP/bootstrap-config"
export UPGRADE_TEST_HOST="$TMP/nix-host"
export UPGRADE_TEST_BOOTSTRAP_HOST="$TMP/bootstrap-host"

fail() {
	printf 'FAIL: %s\n' "$1" >&2
	exit 1
}

assert_equal() {
	local actual=$1 expected=$2 message=$3
	[ "$actual" = "$expected" ] || fail "$message (expected '$expected', got '$actual')"
}

assert_contains() {
	local haystack=$1 needle=$2 message=$3
	case "$haystack" in
	*"$needle"*) ;;
	*) fail "$message (expected output to contain '$needle', got '$haystack')" ;;
	esac
}

assert_file() {
	local file=$1 expected=$2 actual
	actual=$(<"$file")
	assert_equal "$actual" "$expected" "$file"
}

reset_case() {
	: >"$LOG"
	: >"$UPGRADE_TEST_NIX_CONFIG"
	: >"$UPGRADE_TEST_BOOTSTRAP_CONFIG"
	: >"$UPGRADE_TEST_HOST"
	: >"$UPGRADE_TEST_BOOTSTRAP_HOST"
	rm -rf "$FIXTURE/.jj" "$FIXTURE/.git"
	for mgr in paru yay pacman apt-get dnf; do
		rm -f "$FAKE_BIN/$mgr"
	done
}

enable_sys_mgr() {
	local mgr
	for mgr in "$@"; do
		ln -sf "$SYS_BIN/$mgr" "$FAKE_BIN/$mgr"
	done
}

run_upgrade() {
	local path=$1
	shift
	(
		cd "$ARBITRARY_DIR"
		HOME="$HOME_DIR" XDG_CACHE_HOME="$HOME_DIR/.cache" BUN_INSTALL="${UPGRADE_TEST_BUN_INSTALL-}" \
			PATH="$path" DOTFILES_REPO="$FIXTURE" \
			NIX_CONFIG='test-setting = inherited' \
			UPGRADE_TEST_NIX_FAIL="$NIX_FAIL" \
			UPGRADE_TEST_BUN_FAIL="$BUN_FAIL" \
			UPGRADE_TEST_FLAKE_CHANGED="$FLAKE_CHANGED" \
			bash "$UPGRADE" "$@"
	)
}

UPDATE="nix flake update --flake $FIXTURE/nix"
ALL_GLOBALS=$'mise self-update --yes\nmise upgrade --yes\nbrew update\nbrew upgrade\npnpm update -g --latest\nbun update -g --latest\nnpm update -g\nuv tool upgrade --all\npipx upgrade-all\ncargo install-update -a'

# Non-interactive default mode (EOF on stdin) updates Nix and bootstraps, and
# safely skips interactive prompts (system, global managers, commit).
reset_case
enable_sys_mgr paru
mkdir -p "$FIXTURE/.jj"
FLAKE_CHANGED=1
run_upgrade "$FAKE_BIN" </dev/null
FLAKE_CHANGED=0
assert_equal "$(<"$LOG")" "$UPDATE"$'\n'"bootstrap" 'non-interactive default command log'
assert_file "$UPGRADE_TEST_NIX_CONFIG" "$EXPECTED_CONFIG"
assert_file "$UPGRADE_TEST_BOOTSTRAP_CONFIG" "$EXPECTED_CONFIG"
assert_file "$UPGRADE_TEST_HOST" "$HOST"
assert_file "$UPGRADE_TEST_BOOTSTRAP_HOST" "$HOST"

JJ_COMMIT="jj ($FIXTURE) config set --repo user.name Bosco Domingo
jj ($FIXTURE) config set --repo user.email boscodomingob@gmail.com
jj ($FIXTURE) metaedit --update-author
jj ($FIXTURE) commit -m chore(nix): update flakes nix/flake.lock"
GIT_COMMIT="git ($FIXTURE) config --local user.name Bosco Domingo"$'\n'"git ($FIXTURE) config --local user.email boscodomingob@gmail.com"$'\n'"git ($FIXTURE) commit --only -m chore(nix): update flakes -- nix/flake.lock"

# Interactive default Y (empty Enter replies) runs system packages, all detected
# global managers, and commits nix/flake.lock via jj when .jj exists.
reset_case
enable_sys_mgr paru pacman
mkdir -p "$FIXTURE/.jj" "$FIXTURE/.git"
FLAKE_CHANGED=1
output="$(printf '\n\n\n' | run_upgrade "$FAKE_BIN")"
FLAKE_CHANGED=0
assert_equal "$(<"$LOG")" \
	"$UPDATE"$'\n'"bootstrap"$'\n'"paru -Syu"$'\n'"$ALL_GLOBALS"$'\n'"$JJ_COMMIT" \
	'interactive default Y command log'
assert_contains "$output" 'Update system packages (paru -Syu)? [Y/n]' 'system prompt'
assert_contains "$output" 'Update global packages (mise, brew, pnpm, bun, npm, uv, pipx, cargo)? [Y/n]' 'global prompt'
assert_contains "$output" 'Commit nix/flake.lock with "chore(nix): update flakes" (jj)? [Y/n]' 'jj commit prompt'

# Declining individual prompts skips only those sections.
reset_case
enable_sys_mgr pacman
mkdir -p "$FIXTURE/.git"
FLAKE_CHANGED=1
printf 'n\ny\nn\n' | run_upgrade "$FAKE_BIN" >/dev/null
FLAKE_CHANGED=0
assert_equal "$(<"$LOG")" "$UPDATE"$'\n'"bootstrap"$'\n'"$ALL_GLOBALS" 'decline system and commit command log'

# Accepting system and git commit while declining globals.
reset_case
enable_sys_mgr pacman
mkdir -p "$FIXTURE/.git"
FLAKE_CHANGED=1
output="$(printf 'y\nn\ny\n' | run_upgrade "$FAKE_BIN")"
FLAKE_CHANGED=0
assert_equal "$(<"$LOG")" \
	"$UPDATE"$'\n'"bootstrap"$'\n'"sudo pacman -Syu"$'\n'"$GIT_COMMIT" \
	'git commit command log'
assert_contains "$output" 'Commit nix/flake.lock with "chore(nix): update flakes" (git)? [Y/n]' 'git commit prompt'

# Unchanged nix/flake.lock does not trigger a commit prompt.
reset_case
mkdir -p "$FIXTURE/.jj"
FLAKE_CHANGED=0
output="$(printf 'n\n' | run_upgrade "$FAKE_BIN")"
case "$output" in
*"Commit nix/flake.lock"*) fail 'commit prompt shown when nix/flake.lock was unchanged' ;;
esac
assert_equal "$(<"$LOG")" "$UPDATE"$'\n'"bootstrap" 'unchanged flake.lock command log'

# Missing baseline identity refuses to commit rather than using an ambient identity.
mv "$FIXTURE/.gitconfig" "$TMP/gitconfig.disabled"
reset_case
mkdir -p "$FIXTURE/.jj"
FLAKE_CHANGED=1
if printf 'n\ny\n' | run_upgrade "$FAKE_BIN" >/dev/null 2>&1; then
	fail 'commit without baseline identity succeeded'
else
	assert_equal "$?" 1 'commit without baseline identity exit status'
fi
FLAKE_CHANGED=0
assert_equal "$(<"$LOG")" "$UPDATE"$'\n'"bootstrap" 'commit without baseline identity command log'
mv "$TMP/gitconfig.disabled" "$FIXTURE/.gitconfig"

# System package manager precedence and commands: yay, apt-get, dnf.
reset_case
enable_sys_mgr yay pacman
printf 'y\nn\n' | run_upgrade "$FAKE_BIN" >/dev/null
assert_equal "$(<"$LOG")" "$UPDATE"$'\n'"bootstrap"$'\n'"yay -Syu" 'yay system command log'

reset_case
enable_sys_mgr apt-get
printf 'y\nn\n' | run_upgrade "$FAKE_BIN" >/dev/null
assert_equal "$(<"$LOG")" "$UPDATE"$'\n'"bootstrap"$'\n'"sudo apt-get update"$'\n'"sudo apt-get upgrade" 'apt-get system command log'

reset_case
enable_sys_mgr dnf
printf 'y\nn\n' | run_upgrade "$FAKE_BIN" >/dev/null
assert_equal "$(<"$LOG")" "$UPDATE"$'\n'"bootstrap"$'\n'"sudo dnf upgrade" 'dnf system command log'

run_all_case() {
	local flag=$1
	reset_case
	enable_sys_mgr paru
	mkdir -p "$FIXTURE/.jj"
	FLAKE_CHANGED=1
	run_upgrade "$FAKE_BIN" "$flag" </dev/null >/dev/null
	FLAKE_CHANGED=0
	assert_equal "$(<"$LOG")" "$UPDATE"$'\n'"bootstrap"$'\n'"paru -Syu"$'\n'"$ALL_GLOBALS" \
		"$flag command log"
}

# Both accepted spellings update system and global managers without prompting,
# and do not auto-commit on EOF.
run_all_case --all
run_all_case -a

# Missing optional managers (e.g. Homebrew, uv, pipx, cargo-install-update) are skipped cleanly.
for tool in brew uv pipx cargo-install-update; do
	mv "$FAKE_BIN/$tool" "$TMP/$tool.disabled"
done
reset_case
run_upgrade "$FAKE_BIN" --all </dev/null >/dev/null
assert_equal "$(<"$LOG")" \
	"$UPDATE"$'\n'"bootstrap"$'\n'"mise self-update --yes"$'\n'"mise upgrade --yes"$'\n'"pnpm update -g --latest"$'\n'"bun update -g --latest"$'\n'"npm update -g" \
	'missing optional managers command log'

# Bun is skipped cleanly when no global package.json exists (fresh setup or empty BUN_INSTALL).
rm -f "$HOME_DIR/.bun/install/global/package.json"
reset_case
run_upgrade "$FAKE_BIN" --all </dev/null >/dev/null
assert_equal "$(<"$LOG")" \
	"$UPDATE"$'\n'"bootstrap"$'\n'"mise self-update --yes"$'\n'"mise upgrade --yes"$'\n'"pnpm update -g --latest"$'\n'"npm update -g" \
	'Bun absent global package.json command log'

# Bun is detected when globals live under XDG_CACHE_HOME/.bun/install/global.
mkdir -p "$HOME_DIR/.cache/.bun/install/global"
printf '{}\n' >"$HOME_DIR/.cache/.bun/install/global/package.json"
reset_case
run_upgrade "$FAKE_BIN" --all </dev/null >/dev/null
assert_equal "$(<"$LOG")" \
	"$UPDATE"$'\n'"bootstrap"$'\n'"mise self-update --yes"$'\n'"mise upgrade --yes"$'\n'"pnpm update -g --latest"$'\n'"bun update -g --latest"$'\n'"npm update -g" \
	'Bun XDG_CACHE_HOME global package.json command log'

# Empty BUN_INSTALL overrides fallback directories and skips Bun cleanly.
reset_case
UPGRADE_TEST_BUN_INSTALL="$TMP/empty-bun" run_upgrade "$FAKE_BIN" --all </dev/null >/dev/null
assert_equal "$(<"$LOG")" \
	"$UPDATE"$'\n'"bootstrap"$'\n'"mise self-update --yes"$'\n'"mise upgrade --yes"$'\n'"pnpm update -g --latest"$'\n'"npm update -g" \
	'empty BUN_INSTALL command log'

rm -rf "$HOME_DIR/.cache/.bun"
printf '{}\n' >"$HOME_DIR/.bun/install/global/package.json"
for tool in brew uv pipx cargo-install-update; do
	mv "$TMP/$tool.disabled" "$FAKE_BIN/$tool"
done

# An optional global manager failure does not block later managers or commit,
# and reports failure at exit.
reset_case
mkdir -p "$FIXTURE/.jj"
BUN_FAIL=1
FLAKE_CHANGED=1
if printf 'y\ny\n' | run_upgrade "$FAKE_BIN" >/dev/null 2>&1; then
	fail 'failed optional manager succeeded'
else
	assert_equal "$?" 1 'failed optional manager exit status'
fi
BUN_FAIL=0
FLAKE_CHANGED=0
assert_equal "$(<"$LOG")" \
	"$UPDATE"$'\n'"bootstrap"$'\n'"$ALL_GLOBALS"$'\n'"$JJ_COMMIT" \
	'failed optional manager continues command log'

# An unknown option fails before any update command runs.
reset_case
if run_upgrade "$FAKE_BIN" --unknown </dev/null >/dev/null 2>&1; then
	fail 'unknown argument succeeded'
else
	assert_equal "$?" 2 'unknown argument exit status'
fi
assert_equal "$(<"$LOG")" '' 'unknown argument command log'

# A failed Nix update status propagates and stops bootstrap and later managers.
reset_case
enable_sys_mgr paru
NIX_FAIL=1
if run_upgrade "$FAKE_BIN" --all </dev/null >/dev/null 2>&1; then
	fail 'failed Nix update succeeded'
else
	assert_equal "$?" 37 'failed Nix update exit status'
fi
NIX_FAIL=0
assert_equal "$(<"$LOG")" "$UPDATE" 'failed Nix command log'

printf 'upgrade-test: PASS\n'
