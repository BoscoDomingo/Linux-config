{ ... }:
# Use base-devel on Arch and WSL. Nix GCC links AUR build helpers against
# the Nix loader, which can't find system libraries such as libalpm.
{
  imports = [ ../home/common.nix ];
}
