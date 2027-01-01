{ config, lib, ... }:
let
  cfg = config.custom.disko;
  zfs_zpool = {
    type = "zfs";
    pool = "zroot";
  };
  dataset = mountpoint: {
    type = "zfs_fs";
    inherit mountpoint;
    options.mountpoint = "legacy";
  };
  toYesNo = x: if x then "yes" else "no";
in
{
  options.custom.disko = {
    homePartition = lib.mkEnableOption "separate home partition";
    swapSize = lib.mkOption {
      type = lib.types.str;
      default = "16G";
    };
    encryption = lib.mkOption {
      type = lib.types.enum [
        "none"
        "zfs"
        "luks"
      ];
      default = "none";
    };
    yubikey = {
      enable = lib.mkEnableOption "LUKs with yubikey";
      clientPin = lib.mkEnableOption "client pin required for yubikey unlock";
      userPresence = lib.mkEnableOption "touch reuired for yubikey unlock" // {
        default = true;
      };
      userVerification = lib.mkEnableOption "verification reuired for yubikey unlock";
    };
  };

  config = {
    disko.devices = {
      disk.main = {
        type = "disk";
        device =
          let
            # NOTE: builtins.getEnv returns "" in pure evaluation, the env var is only used during install
            disk = builtins.getEnv "DISKO_DEVICE";
          in
          if disk != "" then disk else "/dev/disko-placeholder";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              priority = 1;
              size = "1G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                extraArgs = [
                  "-n"
                  "NIXBOOT"
                ];
                mountpoint = "/boot";
              };
            };
            swap = {
              priority = 2;
              size = cfg.swapSize;
              content = {
                type = "swap";
                # encrypted hosts get a throwaway key each boot
                randomEncryption = cfg.encryption != "none";
              };
            };
            root = {
              priority = 3;
              size = "100%";
              content =
                if cfg.encryption == "luks" then
                  {
                    type = "luks";
                    name = "cryptroot";
                    settings.allowDiscards = true;
                    content = zfs_zpool;
                  }
                  // (lib.optionalAttrs cfg.yubikey.enable {
                    enrollFido2 = true;
                    # Do not wait for recovery displaying and blocking formatting.
                    enrollRecovery = true;
                    extraFido2EnrollArgs = [
                      "--fido2-with-client-pin=${toYesNo cfg.yubikey.clientPin}"
                      "--fido2-with-user-presence=${toYesNo cfg.yubikey.userPresence}"
                      "--fido2-with-user-verification=${toYesNo cfg.yubikey.userVerification}"
                    ];
                  })
                else
                  zfs_zpool;
            };
          };
        };
      };

      zpool.zroot = {
        type = "zpool";
        options = {
          ashift = "12";
          autotrim = "on";
        };
        rootFsOptions = {
          acltype = "posixacl";
          atime = "off";
          compression = "zstd";
          mountpoint = "none";
          xattr = "sa";
        }
        // lib.optionalAttrs (cfg.encryption == "zfs") {
          encryption = "aes-256-gcm";
          keyformat = "passphrase";
          keylocation = "prompt";
        };
        datasets = {
          root = dataset "/";
          home = lib.mkIf cfg.homePartition (dataset "/home");
          nix = dataset "/nix";
          persist = dataset "/persist";
          cache = dataset "/cache";
        };
      };

      nodev."/tmp" = {
        fsType = "tmpfs";
        mountOptions = [
          "size=5G"
          "mode=1777"
        ];
      };
    };

    fileSystems."/persist".neededForBoot = true;
    fileSystems."/cache".neededForBoot = true;
  };
}
