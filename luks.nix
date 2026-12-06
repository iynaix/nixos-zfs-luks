{ lib, ... }: {
  boot.initrd.luks.devices = {
    cryptroot = {
      device = "/dev/disk/by-label/NIXLUKS";
      crypttabExtraOpts = [
        "fido2-device=auto"
        "token-timeout=300s"
      ];
    };
  };

  boot.zfs.devNodes = lib.mkForce "/dev/mapper";

  # boot.plymouth.enable = true;
}
