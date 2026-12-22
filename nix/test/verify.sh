#!/usr/bin/env bash
# Post-switch sanity checks for the Home Manager config.
# Run after activating `homeConfigurations.<host>.activationPackage`.
#
#   bash ~/dotfiles/nix/test/verify.sh
#
# Exits non-zero if any hard check fails. Git/jj-identity checks are informational
# (they depend on the gitignored overrides/ tree — see Documentation/machine-overrides.md).
set -u

REPO="${DOTFILES_REPO:-$HOME/dotfiles}"
pass=0
fail=0
ok() {
	printf '  \033[32mPASS\033[0m  %s\n' "$1"
	pass=$((pass + 1))
}
no() {
	printf '  \033[31mFAIL\033[0m  %s\n' "$1"
	fail=$((fail + 1))
}
header() {
	printf '\033[35m%s\033[0m\n' "$1"
}
email_color() {
	local email=$1 checksum color
	checksum=$(printf '%s' "$email" | cksum)
	checksum=${checksum%% *}
	color=$((16 + checksum % 216))
	printf '\033[38;5;%sm%s\033[0m' "$color" "$email"
}
identity() {
	local label=$1 path=$2 email=$3
	printf '  %s (\033[34m%s\033[0m): %s\n' "$label" "$path" "$(email_color "$email")"
}

header "== packages owned by Home Manager (from ~/.nix-profile) =="
for bin in rg bat eza fd fzf delta fastfetch duf gping hyperfine trip ssh sshs cheat rip \
	jj nvim direnv tmux herdr; do
	p=$(type -P "$bin" 2>/dev/null || true)
	case "$p" in
	*"/.nix-profile/"*) ok "$bin -> $p" ;;
	"") no "$bin missing" ;;
	*) no "$bin -> $p (expected ~/.nix-profile)" ;;
	esac
done

header "== openssh algorithms =="
# .profile adds KexAlgorithms only on this binary.
# Do not require ssh-mldsa44-ed25519 here. ssh-sign checks `ssh -Q key`
# and falls back to Ed25519 when that name is absent.
ssh_bin="$HOME/.nix-profile/bin/ssh"
if [ ! -x "$ssh_bin" ]; then
	no "nix ssh missing for -Q ($ssh_bin)"
elif "$ssh_bin" -Q kex 2>/dev/null | grep -qx mlkem768x25519-sha256; then
	ok "ssh -Q kex includes mlkem768x25519-sha256"
else
	no "ssh -Q kex missing mlkem768x25519-sha256 ($ssh_bin)"
fi

# CachyOS package builds must use its system toolchain, not Nix wrappers.
if [ "${HOST:-}" = "cachyos" ] || grep -q '^ID=cachyos' /etc/os-release 2>/dev/null; then
	for bin in gcc cc ld; do
		p=$(type -P "$bin" 2>/dev/null || true)
		resolved=$(readlink -f "$p" 2>/dev/null || true)
		case "$resolved" in
		/usr/bin/*) ok "$bin -> $resolved (CachyOS)" ;;
		"") no "$bin missing (expected /usr/bin/$bin)" ;;
		*) no "$bin -> $resolved (expected the CachyOS system toolchain)" ;;
		esac
	done
fi

# mise comes from its own installer, not Nix
# `type -P` ignores the shell function created by `mise activate`.
mise_path=$(type -P mise 2>/dev/null || true)
case "$mise_path" in
"$HOME/.local/bin/mise")
	if [ -L "$mise_path" ]; then
		no "mise -> $mise_path is a symlink to $(readlink -f "$mise_path") (expected a self-managed regular file)"
	elif mise --version >/dev/null 2>&1; then
		ok "mise -> $mise_path (self-managed, $(mise --version 2>/dev/null | head -1))"
	else
		no "mise -> $mise_path but fails to run"
	fi
	;;
"") no "mise missing (expected $HOME/.local/bin/mise)" ;;
*) no "mise -> $mise_path (expected $HOME/.local/bin/mise, not Nix)" ;;
esac

# opencode comes from its own installer, not Nix: the nixpkgs Bun standalone
# segfaults in ld-linux on WSL2. See nix/home/tools.nix.
opencode_path=$(type -P opencode 2>/dev/null || true)
case "$opencode_path" in
"$HOME/.opencode/bin/opencode")
	if opencode --version >/dev/null 2>&1; then
		ok "opencode -> $opencode_path (upstream installer)"
	else
		no "opencode -> $opencode_path but fails to run"
	fi
	;;
"") no "opencode missing (expected $HOME/.opencode/bin/opencode)" ;;
*) no "opencode -> $opencode_path (expected $HOME/.opencode/bin/opencode, not Nix)" ;;
esac

# diffnav is mise-owned (.config/mise/config.toml).
diffnav_path=$(type -P diffnav 2>/dev/null || true)
# Outside a `mise activate`d shell PATH resolves to the shim, which points at
# the mise binary rather than the tool; ask mise where it actually lives.
if [ "$diffnav_path" = "$HOME/.local/share/mise/shims/diffnav" ]; then
	diffnav_path=$(mise which diffnav 2>/dev/null || true)
fi
case "$diffnav_path" in
"$HOME/.local/share/mise/installs/"*diffnav*/diffnav) ok "diffnav -> $diffnav_path (mise)" ;;
"")
	if [ "${SKIP_MISE:-0}" = 1 ]; then
		echo "  (skipped) diffnav not installed (SKIP_MISE=1)"
	else
		no "diffnav missing (expected mise-owned)"
	fi
	;;
*) no "diffnav -> $diffnav_path (expected mise-owned)" ;;
esac

# $GOPATH/bin must match mise. If it does not, the Go extension asks you to
# recompile the tools.
golangci_link="${GOPATH:-$HOME/go}/bin/golangci-lint"
golangci_build=$(mise which golangci-lint 2>/dev/null || true)
if [ -z "$golangci_build" ]; then
	echo "  (optional) golangci-lint not installed by mise yet"
elif [ -e "$golangci_link" ] && [ ! -L "$golangci_link" ]; then
	no "$golangci_link is a real file. It hides $golangci_build. Delete it, then run scripts/link-go-tools"
elif [ ! -L "$golangci_link" ]; then
	# Use -L, not -e. A broken symlink is stale, not missing.
	no "$golangci_link missing (run scripts/link-go-tools)"
elif [ "$golangci_link" -ef "$golangci_build" ]; then
	ok "golangci-lint -> $golangci_build (\$GOPATH/bin link for the Go extension)"
else
	no "$golangci_link -> $(readlink "$golangci_link") (stale; expected $golangci_build)"
fi

# GitHub Copilot local sandboxing (Copilot CLI `/sandbox enable`, VS Code
# `chat.agent.sandbox.enabled`) needs root-owned distro packages that Nix does
# not own. Existing machines never re-run the distro scripts, so report gaps
# here. Warnings only: containers (nix/test/container-test.sh) lack namespaces.
# Requirements: https://code.visualstudio.com/docs/agents/run/agent-sandboxing
if [ "$(uname -s)" = "Linux" ]; then
	header "== Copilot local sandbox prerequisites (warnings only) =="
	sandbox_warn=0
	warn() {
		printf '  \033[33mWARN\033[0m  %s\n' "$1"
		sandbox_warn=1
	}
	bwrap_version=$(bwrap --version 2>/dev/null | awk '{print $2}')
	if [ -z "$bwrap_version" ]; then
		warn "bwrap missing (need bubblewrap >= 0.5.0)"
	elif [ "$(printf '%s\n0.5.0\n' "$bwrap_version" | sort -V | head -1)" != "0.5.0" ]; then
		warn "bwrap $bwrap_version is too old (need >= 0.5.0)"
	else
		ok "bwrap $bwrap_version -> $(type -P bwrap)"
	fi
	for bin in slirp4netns nsenter iptables ip6tables iptables-restore ip6tables-restore; do
		p=$(type -P "$bin" 2>/dev/null || true)
		if [ -n "$p" ]; then ok "$bin -> $p"; else warn "$bin missing"; fi
	done
	# util-linux >= 2.35 adds these unshare flags.
	if unshare --help 2>/dev/null | grep -q -- '--map-current-user' &&
		unshare --help 2>/dev/null | grep -q -- '--keep-caps'; then
		ok "unshare supports --map-current-user/--keep-caps"
	else
		warn "unshare lacks --map-current-user/--keep-caps (need util-linux >= 2.35)"
	fi
	case "$(iptables --version 2>/dev/null)" in
	*nf_tables*) ok "iptables uses the nf_tables backend" ;;
	"") ;; # Already reported missing above.
	*) warn "iptables uses the legacy backend (works only if /run/xtables.lock is writable)" ;;
	esac
	if [ -r /dev/net/tun ] && [ -w /dev/net/tun ]; then
		ok "/dev/net/tun is read/write"
	else
		warn "/dev/net/tun is not read/write for $(id -un)"
	fi
	if unshare --user --map-current-user --net true 2>/dev/null; then
		ok "unprivileged user + network namespaces work"
	else
		warn "unprivileged user/network namespaces are blocked (WSL1, sysctl, or AppArmor)"
	fi
	if [ "$sandbox_warn" = "1" ]; then
		if grep -q '^ID=ubuntu' /etc/os-release 2>/dev/null; then
			echo "  fix: sudo apt-get install -y bubblewrap slirp4netns util-linux iptables"
		elif grep -q '^ID=arch' /etc/os-release 2>/dev/null; then
			echo "  fix: sudo pacman -S --needed bubblewrap slirp4netns util-linux iptables"
		fi
	fi
fi

header "== dotfiles symlinked to the live repo (out-of-store) =="
for f in .bash_profile .zshrc .profile .aliases .gitconfig .ssh/allowed_signers \
	.config/starship.toml .config/biome .config/nvim .config/jj/config.toml; do
	tgt=$(readlink -f "$HOME/$f" 2>/dev/null || true)
	case "$tgt" in
	"$REPO"/*) ok "$f -> $tgt" ;;
	*) no "$f resolves to '$tgt' (expected under $REPO)" ;;
	esac
done
if [ "$(uname -s)" = "Darwin" ]; then
	biome_mac=$(readlink -f "$HOME/Library/Application Support/biome" 2>/dev/null || true)
	case "$biome_mac" in
	"$REPO"/.config/biome) ok "Library/Application Support/biome -> $biome_mac" ;;
	*) no "Library/Application Support/biome resolves to '$biome_mac' (expected $REPO/.config/biome)" ;;
	esac
fi
# conf.d must point at overrides/jj; repos/ stays under the real ~/.config/jj.
if [ -d "$HOME/.config/jj" ] && [ ! -L "$HOME/.config/jj" ]; then
	ok "~/.config/jj is a real directory"
else
	no "~/.config/jj should be a real directory, not a symlink ($(readlink "$HOME/.config/jj" 2>/dev/null || echo '?'))"
fi
jj_confd=$(readlink -f "$HOME/.config/jj/conf.d" 2>/dev/null || true)
case "$jj_confd" in
"$REPO/overrides/jj") ok "~/.config/jj/conf.d -> overrides/jj" ;;
*) no "~/.config/jj/conf.d resolves to '$jj_confd' (expected $REPO/overrides/jj)" ;;
esac
mise_ov=$(readlink -f "$HOME/.mise/config.toml" 2>/dev/null || true)
case "$mise_ov" in
"$REPO/overrides/mise/config.toml") ok "~/.mise/config.toml -> overrides/mise/config.toml" ;;
"") echo "  (optional) ~/.mise/config.toml not linked yet" ;;
*) no "~/.mise/config.toml resolves to '$mise_ov' (expected $REPO/overrides/mise/config.toml)" ;;
esac

header "== utils checkout, agents and skills =="
utils_disabled() {
	grep -qxE "[[:space:]]*utils_$1[[:space:]]*" "$REPO/overrides/activation/disabled" 2>/dev/null
}
# Match override_var in tools.nix.
utils_dir=$(sed -nE 's/^[[:space:]]*UTILS_DIR[[:space:]]*=[[:space:]]*//p' "$REPO/overrides/vars.env" 2>/dev/null |
	tail -n 1 | sed -E 's/[[:space:]]+$//; s/^"(.*)"$/\1/')
case "$utils_dir" in
"") utils_dir="$HOME/repos/utils" ;;
"~") utils_dir="$HOME" ;;
"~/"*) utils_dir="$HOME/${utils_dir#"~/"}" ;;
esac
if ! utils_disabled checkout; then
	if [ -d "$utils_dir/.jj" ] || [ -d "$utils_dir/.git" ]; then
		ok "utils clone at $utils_dir"
	else
		no "no utils clone at $utils_dir (UTILS_DIR in overrides/vars.env, default ~/repos/utils)"
	fi
fi
if ! utils_disabled agents; then
	agent="$HOME/.config/opencode/agents/collaborative.md"
	if [ "$agent" -ef "$utils_dir/ai_llm/agents/collaborative.md" ]; then
		ok "collaborative agent linked from $utils_dir"
	else
		no "$agent does not resolve to the utils agent"
	fi
fi
if ! utils_disabled skills; then
	excluded="$REPO/overrides/activation/disabled-utils-skills"
	count=0
	for target in "$utils_dir/ai_llm/skills"/*; do
		[ -f "$target/SKILL.md" ] || continue
		count=$((count + 1))
		skill=${target##*/}
		for dest in "$HOME"/{.agents,.claude}/skills; do
			link="$dest/$skill"
			if grep -Fxq -- "$skill" "$excluded" 2>/dev/null; then
				[ "$(readlink "$link")" != "$target" ] || no "excluded skill still linked: $link"
			elif [ "$(readlink "$link")" = "$target" ]; then
				ok "$link -> $target"
			else
				no "$link does not point to $target"
			fi
		done
	done
	[ "$count" -gt 0 ] || no "no skills found in $utils_dir/ai_llm/skills"
fi

header "== git / jj identity (overrides/ tree) =="
identity "baseline git" "$REPO/.gitconfig" "$(git -C "$REPO" config --file "$REPO/.gitconfig" user.email 2>/dev/null || echo '?')"
identity "baseline jj" "$REPO/.config/jj/config.toml" "$(sed -n 's/^email = \"\(.*\)\"/\1/p' "$REPO/.config/jj/config.toml" 2>/dev/null | head -1)"
if [ -f "$REPO/overrides/git/local.gitconfig" ]; then
	identity "git effective" "$HOME" "$(cd "$HOME" && git config user.email)"
fi
if [ -f "$REPO/overrides/jj/local.toml" ]; then
	identity "jj effective" "$HOME" "$(cd "$HOME" && jj config get user.email 2>/dev/null || echo '?')"
fi
# includeIf / --when.repositories only trigger inside a repo under that path.
email_in_git_repo() { # $1 = base dir
	local repo
	repo=$(find "$1" -maxdepth 2 \( -name .git -o -name .jj \) 2>/dev/null | head -1)
	[ -n "$repo" ] || return 1
	local dir
	dir=$(dirname "$repo")
	(cd "$dir" && git config user.email 2>/dev/null)
}
email_in_jj_repo() {
	local repo
	# Only .jj: in a plain git repo, jj ignores --when.repositories and reports
	# the machine default, which would look like a wrong identity.
	repo=$(find "$1" -maxdepth 2 -name .jj 2>/dev/null | head -1)
	[ -n "$repo" ] || return 1
	local dir
	dir=$(dirname "$repo")
	(cd "$dir" && jj config get user.email 2>/dev/null)
}
[ -d "$HOME/repos" ] && identity "git in repos" "$HOME/repos" "$(email_in_git_repo "$HOME/repos" || echo 'n/a (no repo)')"
[ -d "$HOME/repos" ] && identity "jj in repos" "$HOME/repos" "$(email_in_jj_repo "$HOME/repos" || echo 'n/a (no repo)')"
# Personal repos nested in the work tree (.gitconfig includeIf after ~/repos/,
# overrides/jj/zz-repos-personal.toml). Expect the personal email here.
[ -d "$HOME/repos/personal" ] && identity "git in repos/personal" "$HOME/repos/personal" "$(email_in_git_repo "$HOME/repos/personal" || echo 'n/a (no repo)')"
[ -d "$HOME/repos/personal" ] && identity "jj in repos/personal" "$HOME/repos/personal" "$(email_in_jj_repo "$HOME/repos/personal" || echo 'n/a (no repo)')"
[ -d "$HOME/dotfiles" ] && identity "git in dotfiles" "$HOME/dotfiles" "$(cd "$HOME/dotfiles" && git config user.email 2>/dev/null || echo 'n/a')"
[ -d "$HOME/dotfiles" ] && identity "jj in dotfiles" "$HOME/dotfiles" "$(cd "$HOME/dotfiles" && jj config get user.email 2>/dev/null || echo 'n/a')"
[ -d "$HOME/personal" ] && identity "git in personal" "$HOME/personal" "$(email_in_git_repo "$HOME/personal" || echo 'n/a (no repo)')"
[ -d "$HOME/personal" ] && identity "jj in personal" "$HOME/personal" "$(email_in_jj_repo "$HOME/personal" || echo 'n/a (no repo)')"

echo
header "== home-manager generations (rollback targets) =="
mapfile -t generations < <(home-manager generations 2>/dev/null || true)
generation_count=${#generations[@]}
first_visible=$((generation_count > 5 ? generation_count - 5 : 0))
if [ "$generation_count" -eq 0 ]; then
	echo "  (none found)"
else
	for ((index = first_visible; index < generation_count; index++)); do
		printf '  %s\n' "${generations[$index]}"
	done
	printf '  %d additional generation(s) available\n' "$first_visible"
fi

echo
printf 'result: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
