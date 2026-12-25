# Desktop PC
{ pkgs, ... }:
{
  nixpkgs.hostPlatform = "x86_64-linux";

  # TODO: Replace with the /dev/disk/by-id/ path
  my.disk.device = "/dev/disk/by-id/CHANGE-ME";

  boot.kernelPackages = pkgs.linuxPackages_latest;

  # TODO: Compare with nixos-generate-config on the real machine
  boot.initrd.availableKernelModules = [
    "xhci_pci" "ahci" "nvme" "usbhid" "usb_storage" "sd_mod"
  ];

  # TODO: GPU driver and CPU microcode
  hardware.enableRedistributableFirmware = true;

  # Release first installed with. Do not bump on upgrades.
  system.stateVersion = "26.11";
}
