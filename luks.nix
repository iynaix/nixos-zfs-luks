{ lib, ... }: {
  boot.initrd.luks.devices = {
    cryptroot = {
      device = "/dev/disk/by-label/NIXLUKS";
      crypttabExtraOpts = [ "fido2-device=auto" ];
    };
  };

  boot.zfs.devNodes = lib.mkForce "/dev/mapper";
}
