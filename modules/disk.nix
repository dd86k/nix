# GPT layout and GRUB, bootable from both legacy BIOS and UEFI
{ config, lib, ... }:
let
  cfg = config.my.disk;
  root = {
    type = "filesystem";
    format = "ext4";
    mountpoint = "/";
  };
in {
  options.my.disk = {
    device = lib.mkOption {
      type = lib.types.str;
      description = "Disk to WIPE and install to.";
    };
    encrypt = lib.mkEnableOption "LUKS on the root partition";
  };

  config = {
    disko.devices.disk.main = {
      type = "disk";
      device = cfg.device;
      content = {
        type = "gpt";
        partitions = {
          # GRUB core image for legacy BIOS
          bios = {
            size = "1M";
            type = "EF02";
          };
          boot = {
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          root = {
            size = "100%";
            content = if cfg.encrypt then {
              type = "luks";
              name = "cryptroot";
              # Only read when installing, written by install.sh
              passwordFile = "/run/luks-password";
              settings.allowDiscards = true;
              content = root;
            } else root;
          };
        };
      };
    };

    # disko sets boot.loader.grub.devices from the EF02 partition
    boot.loader.grub = {
      enable = true;
      efiSupport = true;
      # Fallback path, leaves the firmware boot entries alone
      efiInstallAsRemovable = true;
      # /boot also holds kernels, keep it from filling up
      configurationLimit = 10;
    };

    zramSwap.enable = true;
  };
}
