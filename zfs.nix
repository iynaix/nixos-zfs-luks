# NOTE: zfs datasets are created via install.sh
{ config, lib, ... }:
let
  encryptionType = config.custom.disko.encryption;
in
{
  boot = {
    zfs = {
      devNodes = if (lib.hasPrefix "luks" encryptionType) then "/dev/mapper" else "/dev/disk/by-partuuid";

      forceImportRoot = false;

      requestEncryptionCredentials = encryptionType == "zfs";
    };
  };

  # required for zfs
  networking.hostId = lib.mkDefault (
    builtins.substring 0 8 (builtins.hashString "sha256" config.networking.hostName)
  );

  services.zfs = {
    autoScrub.enable = true;
    trim.enable = true;
  };

  # use native zfs encryption
  custom.disko = {
    encryption = "luks";
    yubikey.enable = true;
  };

  /*
    # 16GB swap
    swapDevices = [ { device = "/dev/disk/by-label/SWAP"; } ];

    # standardized filesystem layout
    fileSystems = {
      # NOTE: root and home are on tmpfs
      # root partition, exists only as a fallback, actual root is a tmpfs
      "/" = {
        device = "zroot/root";
        fsType = "zfs";
      };

      # uncomment to use separate home dataset
      # "/home" = {
      #   device = "zroot/home";
      #   fsType = "zfs";
      #   neededForBoot = true;
      # };

      # boot partition
      "/boot" = {
        device = "/dev/disk/by-label/NIXBOOT";
        fsType = "vfat";
      };

      "/nix" = {
        device = "zroot/nix";
        fsType = "zfs";
      };

      # create a 5GB tmpfs for /tmp, separate from "/" to keep root small
      "/tmp" = {
        device = "tmpfs";
        fsType = "tmpfs";
        options = [
          "defaults"
          # NOTE: this is the max, it is not pre-allocated
          "size=5G"
          "mode=755"
        ];
      };

      "/persist" = {
        device = "zroot/persist";
        fsType = "zfs";
        neededForBoot = true;
      };

      # cache are files that should be persisted, but not to snapshot
      # e.g. npm, cargo cache etc, that could always be redownloaded
      "/cache" = {
        device = "zroot/cache";
        fsType = "zfs";
        neededForBoot = true;
      };
    };
  */
}
