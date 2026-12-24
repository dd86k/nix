# ThinkPad T430, Intel graphics
{ pkgs, ... }:
{
  nixpkgs.hostPlatform = "x86_64-linux";

  # TODO: Replace with the /dev/disk/by-id/ path
  my.disk.device = "/dev/disk/by-id/CHANGE-ME";
  my.disk.encrypt = true;

  # TODO: Compare with nixos-generate-config on the real machine
  boot.initrd.availableKernelModules = [
    "xhci_pci" "ehci_pci" "ahci" "usb_storage" "sd_mod" "sdhci_pci"
  ];
  boot.kernelModules = [ "kvm-intel" ];

  hardware.enableRedistributableFirmware = true;
  hardware.cpu.intel.updateMicrocode = true;

  # Older i965 driver, this GPU is too old for intel-media-driver
  hardware.graphics.extraPackages = [ pkgs.intel-vaapi-driver ];

  hardware.bluetooth.enable = true;
  services.thermald.enable = true;
  services.tlp = {
    enable = true;
    settings = {
      START_CHARGE_THRESH_BAT0 = 75;
      STOP_CHARGE_THRESH_BAT0 = 85;
    };
  };

  # Release first installed with. Do not bump on upgrades.
  system.stateVersion = "26.11";
}
