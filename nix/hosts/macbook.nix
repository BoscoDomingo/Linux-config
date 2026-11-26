{ config, pkgs, ... }:
# macOS. Home Manager handles the user environment on macOS just like Linux.
# For system-level macOS defaults (Dock, keyboard, GUI casks) add nix-darwin —
# see the commented darwinConfigurations block in ../flake.nix.
let
  repo = "${config.home.homeDirectory}/dotfiles";
  link = config.lib.file.mkOutOfStoreSymlink;
in
{
  imports = [ ../home/common.nix ];

  # Keep the existing Nix compiler behavior on macOS.
  home.packages = [ pkgs.gcc ];

  # Biome reads ~/Library/Application Support/biome on macOS rather than ~/.config/biome.
  home.file."Library/Application Support/biome".source = link "${repo}/.config/biome";

  # Your MacOS/ dir (ghostty-mac config, DefaultKeyBinding.dict) would be
  # symlinked from a mac-specific block, e.g.:
  # home.file."Library/KeyBindings/DefaultKeyBinding.dict".source =
  #   config.lib.file.mkOutOfStoreSymlink "${repo}/MacOS/DefaultKeyBinding.dict";

  # macOS GUI casks are not managed yet. A future nix-darwin system config can
  # declare them through its Homebrew module:
  #
  #   homebrew = {
  #     enable = true;
  #     onActivation.cleanup = "zap";   # remove casks not listed here
  #     casks = [ "ghostty" "cursor" "firefox" ];
  #   };
}
