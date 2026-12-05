_: {
    boot = {
        # always allow booting from usb
        initrd.availableKernelModules = [ "uas" ];
        loader = {
            efi = {
                canTouchEfiVariables = true;
                efiSysMountPoint = "/boot";
            };
            timeout = 3;

            limine = {
                enable = true;
                # hide the ugly semi-transparent box
                extraConfig = ''
                    editor_enabled: yes
                    term_background: FF000000
                    term_background_bright: FF000000
                '';
            };
        };
    };

    services.bootvine.enable = true;
}
