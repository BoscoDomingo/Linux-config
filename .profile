# Non-interactive environment setup for all shells.
# Sourced by .zprofile (zsh login) and the rc files.
# Interactive config lives in .shellrc; shell-specific config in .zshrc/.bashrc.

# the default umask is set in /etc/profile; for setting the umask
# for ssh logins, install and configure the libpam-umask package.
#umask 022

export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_CACHE_HOME="$HOME/.cache"

# Repo path for ad-hoc commands from any directory.
# Scripts also default to $HOME/dotfiles if this is unset (fresh-machine bootstrap).
export DOTFILES_REPO="${DOTFILES_REPO:-$HOME/dotfiles}"

# OpenCode reads its jj approval rules from the repo-managed opencode.jsonc, so
# no activation step can skip them. When agent_guards is opted out on this
# machine, merge a config that allows jj. See Documentation/machine-overrides.md.
# When the key is removed, clear our value if a parent process (tmux, an IDE)
# passed it down, so the guard comes back. A user-supplied path is kept.
_oc_disabled="$DOTFILES_REPO/AI/agent-guards/opencode-disabled.json"
if grep -qxE '[[:space:]]*agent_guards[[:space:]]*' "$DOTFILES_REPO/overrides/activation/disabled" 2>/dev/null; then
	[ -z "${OPENCODE_CONFIG:-}" ] && export OPENCODE_CONFIG="$_oc_disabled"
elif [ "${OPENCODE_CONFIG:-}" = "$_oc_disabled" ]; then
	unset OPENCODE_CONFIG
fi
unset _oc_disabled

export VISUAL=micro
export EDITOR=nvim

if [ -f ~/.profile_secret ]; then
	source ~/.profile_secret
fi

# GPG signing (disabled; using SSH signing instead)
# export GPG_TTY=$(tty)
# GPG SSH support
# export SSH_AUTH_SOCK=$(gpgconf --list-dirs agent-ssh-socket)
# gpgconf --launch gpg-agent

# Prefer OpenSSH agent for Git/JJ SSH commit signing.
# Use a fixed socket path so the agent survives shell reloads.
if command -v ssh-add >/dev/null 2>&1; then
	_ssh_agent_sock="$HOME/.ssh/agent/agent.sock"
	export SSH_AUTH_SOCK="$_ssh_agent_sock"

	ssh-add -l >/dev/null 2>&1
	_ssh_add_rc=$?
	if [ "$_ssh_add_rc" -eq 2 ]; then
		# No reachable agent at our socket; start one.
		mkdir -p "$HOME/.ssh/agent"
		/usr/bin/rm -f "$_ssh_agent_sock"
		eval "$(ssh-agent -a "$_ssh_agent_sock" -s)" >/dev/null
		unset SSH_AGENT_PID
	fi
	unset _ssh_add_rc

	unset _ssh_agent_sock
fi

# SSH signing. Ubuntu 24.04 OpenSSH 9.6 rejects mlkem768x25519-sha256 in
# .ssh/config, and /usr/bin/ssh reads that file. Put the hybrid only on the
# Nix client command line, in front of that client's own default list.
if [ -x "$HOME/.nix-profile/bin/ssh" ]; then
	export GIT_SSH_COMMAND="$HOME/.nix-profile/bin/ssh -o UserKnownHostsFile=~/.ssh/known_hosts -o IdentitiesOnly=yes -o KexAlgorithms=^mlkem768x25519-sha256"
else
	export GIT_SSH_COMMAND="ssh -o UserKnownHostsFile=~/.ssh/known_hosts -o IdentitiesOnly=yes"
fi

# WSL config
if [ -f "/etc/wsl.conf" ] || [ -n "$WSL_DISTRO_NAME" ]; then
	BROWSER=wslview

	# ---- WSL: DBus session + GNOME keyring (secrets manager service) ----
	# Start a user DBus session if not present
	if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
		eval "$(dbus-launch --sh-syntax 2>/dev/null)"
	fi

	# Start GNOME keyring (provides org.freedesktop.secrets via DBus)
	if command -v gnome-keyring-daemon >/dev/null; then
		eval "$(gnome-keyring-daemon --start --components=secrets 2>/dev/null)"
	fi
fi

# MARK: Add user bin directories to PATH if not already present.
_path_prepend_if_missing() {
	local argpath="$1"
	case ":$PATH:" in
	*":$argpath:"*) ;;
	*) [ -d "$argpath" ] && PATH="$argpath:$PATH" ;;
	esac
}

_path_prepend_if_missing "$HOME/bin"

_path_prepend_if_missing "$HOME/.local/bin"

# Use the real repo path, not a symlink under ~/.local/bin: the Copilot sandbox
# bind-mounts each PATH dir, and bwrap cannot mount onto a symlink inside the
# already-mounted ~/.local/bin ("Can't mount on symlink destination").
_path_prepend_if_missing "$DOTFILES_REPO/scripts"

_path_prepend_if_missing "$HOME/.cache/.bun/bin"

# Homebrew uses different prefixes on Linux and macOS; initialize the first
# available one while tolerating machines where Homebrew is intentionally absent.
for _brew_bin in /home/linuxbrew/.linuxbrew/bin/brew /opt/homebrew/bin/brew /usr/local/bin/brew; do
	if [ -x "$_brew_bin" ]; then
		eval "$("$_brew_bin" shellenv)"
		break
	fi
done
unset _brew_bin

# This is needed since mise is instantiated after VS Code is started,
# and the VS Code extension for Go and C# don't work properly otherwise.
_path_prepend_if_missing "$HOME/.local/share/mise/shims"

# Update the $GOPATH/bin links at each shell start. `mise upgrade` breaks them,
# and the Go extension then asks you to recompile the linter.
# See scripts/link-go-tools.
if [ -x "$DOTFILES_REPO/scripts/link-go-tools" ]; then
	"$DOTFILES_REPO/scripts/link-go-tools" >/dev/null
fi

# pnpm
export PNPM_HOME="$XDG_DATA_HOME/pnpm"
# pnpm only accepts enablePrePostScripts globally through env, not config.yaml.
export PNPM_CONFIG_ENABLE_PRE_POST_SCRIPTS=false
case ":$PATH:" in
*":$PNPM_HOME/bin:"*) ;;
*) export PATH="$PNPM_HOME/bin:$PATH" ;;
esac
# pnpm end

# Nix owns the stable global toolbox, so its profile must precede mise shims
# that may remain for tools no longer declared in mise.
_path_prepend_if_missing "$HOME/.nix-profile/bin"

# opencode comes from its own installer, not Nix (the nixpkgs Bun standalone
# segfaults on WSL2). Prepended after the Nix profile so it wins if a stale
# Nix-owned opencode is still present in an older generation's profile.
_path_prepend_if_missing "$HOME/.opencode/bin"

# rip2
export RIP_GRAVEYARD="$HOME/.local/share/rip2/graveyard"
if ! [ -d "$RIP_GRAVEYARD" ]; then
	mkdir -p "$RIP_GRAVEYARD"
fi

# bat
export BAT_CONFIG_PATH="$XDG_CONFIG_HOME/bat/bat.conf"

# Source .bashrc for interactive bash login shells
# VS Code and Grok Build (Cursor) start non-login shells and handle this in .bashrc instead.
if [ -n "$BASH_VERSION" ] && [ -e "$HOME/.bashrc" ] && [ -z "${VSCODE_IPC_HOOK_CLI}" ] && [ "$TERM_PROGRAM" != "Cursor" ] && [ "$TERM_PROGRAM" != "vscode" ]; then
	. "$HOME/.bashrc"
fi

[ -f "$HOME/.moon/bin/env" ] && . "$HOME/.moon/bin/env"

# Normalize PATH for shells inheriting duplicated entries from parent sessions.
_path_dedupe() {
	local old_ifs="$IFS"
	local entry
	local deduped_path=""

	IFS=:
	for entry in $PATH; do
		[ -n "$entry" ] || continue
		case ":$deduped_path:" in
		*":$entry:"*) ;;
		*) deduped_path="${deduped_path:+$deduped_path:}$entry" ;;
		esac
	done
	IFS="$old_ifs"

	PATH="$deduped_path"
	export PATH
}

_path_dedupe
