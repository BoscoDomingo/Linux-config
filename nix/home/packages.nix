{ pkgs, ... }:
# Stable global CLI tools, managed by Nix. The ownership split (Nix vs mise vs
# Homebrew) is documented in
# [Nix rationale](../../Documentation/Nix_exploration.md#51-tool-ownership).
# Package names are nixpkgs attributes. Search: https://search.nixos.org
let
  # nixpkgs 26.08.03 omits the z-async submodule required by zsh-autocomplete.
  zAsyncSource = pkgs.fetchFromGitHub {
    owner = "marlonrichert";
    repo = "z-async";
    rev = "5370537de80670b4a97e49cd253d15067709c0a6";
    hash = "sha256-tPosFoZSaUShaRpv7ca9BdOMREfmhnzjd/VKHSshhXo=";
  };
  zshAutocomplete = pkgs.zsh-autocomplete.overrideAttrs (old: {
    installPhase = old.installPhase + ''
      # zsh-autocomplete adds this directory to fpath.
      install -Dm644 ${zAsyncSource}/z-async \
        "$out/share/zsh-autocomplete/z-async/z-async"
    '';
  });
  # At least OpenSSH 10.6p2. That build's ssh -Q kex lists
  # mlkem768x25519-sha256. ssh -Q key lists ssh-mldsa44-ed25519.
  # Signing uses that type. Ed25519 is the fallback when ssh -Q key does not.
  opensshMinimum = "10.6p2";
in
{
  assertions = [
    {
      assertion = pkgs.lib.versionAtLeast pkgs.openssh.version opensshMinimum;
      message = "pkgs.openssh ${pkgs.openssh.version} is older than ${opensshMinimum}";
    }
  ];

  home.packages = with pkgs; [
    cheat
    progress
    bottom # `btm`
    btop
    eza
    bfs
    fd
    fx
    fzf
    bat
    ripgrep
    delta
    fastfetch
    onefetch
    duf
    gping
    hyperfine
    trippy # `trip`
    sshs
    rip2
    lazyjj
    witr
    gh
    jq
    lazydocker
    zsh-autosuggestions
    zsh-fast-syntax-highlighting
    zsh-completions
    zshAutocomplete

    jujutsu
    jjui
    # Pinned by nix/flake.lock and opensshMinimum above. Ubuntu 24.04 apt
    # is OpenSSH 9.6p1 and cannot offer these algorithms. .profile prefers
    # this client over /usr/bin/ssh.
    openssh
    libsecret # secret-tool for ssh-unlock
    neovim

    yt-dlp
    act
    tree-sitter
    gdu
    navi
    tlrc
    dotenvx
    herdr
    direnv
    tmux
    socat
    # Some tools (opencode, mise) are deliberately absent. See Nix_exploration for details
  ];
}
