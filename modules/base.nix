# User, locale, network and Nix settings
{ pkgs, ... }:
{
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  time.timeZone = "America/Toronto";
  i18n.defaultLocale = "fr_CA.UTF-8";

  # The console and LUKS prompt reuse the xkb layout
  services.xserver.xkb.layout = "ca";
  console.useXkbConfig = true;
  console.earlySetup = true;

  networking.networkmanager.enable = true;

  # NOTE: No password here. Set it with nixos-enter before the first reboot.
  users.users.dd = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" ];
  };

  environment.systemPackages = with pkgs; [ git vim ];
}
