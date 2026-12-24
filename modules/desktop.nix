# Niri session, login screen, audio and fonts
{ lib, pkgs, ... }:
{
  programs.niri.enable = true;
  environment.etc."niri/config.kdl".source = ./niri.kdl;

  # Bar and notifications
  programs.noctalia = {
    enable = true;
    systemd.enable = true;
  };
  # Battery info for Noctalia
  services.upower.enable = true;

  services.greetd = {
    enable = true;
    settings.default_session = {
      command = "${lib.getExe pkgs.tuigreet} --time --remember --cmd niri-session";
      user = "greeter";
    };
  };

  environment.systemPackages = with pkgs; [
    alacritty
    brightnessctl
    fuzzel
    swaylock
    wl-clipboard
    xwayland-satellite
  ];
  security.pam.services.swaylock = { };

  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-color-emoji
    nerd-fonts.jetbrains-mono
  ];

  # Native Wayland for Electron and Chromium apps
  environment.sessionVariables.NIXOS_OZONE_WL = "1";
}
