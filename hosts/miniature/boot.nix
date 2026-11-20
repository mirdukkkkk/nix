{
  config,
  lib,
  pkgs,
  ...
}:
{
  boot = {
    initrd = {
      availableKernelModules = [
        "xhci_pci"
        "ahci"
        "nvme"
        "usb_storage"
        "usbhid"
        "sd_mod"
      ];
      kernelModules = [ ];
      systemd.enable = true;

      # btrfs keeps its own UUID inside, so filesystems.nix still mounts it by-uuid
      luks.devices.cryptroot = {
        device = "/dev/disk/by-uuid/551b91fb-3640-4b19-9476-354066c37036";
        crypttabExtraOpts = [ "fido2-device=auto" ];
        # let discard=async reach the NVMe through dm-crypt
        allowDiscards = true;
        # skip dm-crypt's kernel workqueues: lower latency on NVMe with AES-NI
        bypassWorkqueues = true;
      };
    };

    kernelModules = [
      "kvm-amd"
      "nct6687"
    ];
    extraModulePackages = [ config.boot.kernelPackages.nct6687d ];

    kernelParams = [
      "preempt=full"
      "threadirqs"
      "nowatchdog"
      "amd_pstate=active"
      "random.trust_cpu=0"
      "iommu.passthrough=0"
      "sysctl.kernel.kexec_load_disabled=1"
      "usbcore.quirks=046d:c53f:g"
    ];

    loader = {
      timeout = 5;
      efi.canTouchEfiVariables = true;
      # replaced by lanzaboote, which signs systemd-boot and UKIs for Secure Boot
      systemd-boot = {
        enable = lib.mkForce false;
        consoleMode = "max";
      };
    };

    lanzaboote = {
      enable = true;
      pkiBundle = "/var/lib/sbctl";
      configurationLimit = 10;
    };

    tmp = {
      useTmpfs = true;
      cleanOnBoot = true;
      tmpfsHugeMemoryPages = "advise";
      tmpfsSize = "50%";
    };
  };

  security.tpm2.enable = true;

  environment.systemPackages = [ pkgs.sbctl ];
}
