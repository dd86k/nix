# Applications and dev tools
{ pkgs, ... }:
{
  programs.firefox = {
    enable = true;
    languagePacks = [ "fr" "en-CA" ];
  };

  # Per-project environments, loaded from .envrc
  programs.direnv.enable = true;

  environment.systemPackages = with pkgs; [
    keepassxc
    libreoffice

    # D
    dmd
    dub
    dtools
    ldc
    serve-d
    gcc
    gdb
  ];
}
