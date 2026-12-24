# QEMU/KVM guest with a virtio disk
{ modulesPath, ... }:
{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

  nixpkgs.hostPlatform = "x86_64-linux";
  my.disk.device = "/dev/vda";
  services.qemuGuest.enable = true;

  # Release first installed with. Do not bump on upgrades.
  system.stateVersion = "26.11";
}
