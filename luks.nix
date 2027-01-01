{ config, lib, ... }:
lib.mkIf (config.custom.disko.encryption == "luks") {
  boot.initrd = {
    luks.devices = {
      cryptroot = {
        device = "/dev/disk/by-label/NIXLUKS";
        crypttabExtraOpts = [
          "fido2-device=auto"
          "token-timeout=300s"
        ];
      };
    };
  };

  boot.zfs.devNodes = lib.mkForce "/dev/mapper";
}
