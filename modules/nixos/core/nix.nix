{
  nix = {
    settings = {
      # 2 parallel builds x 8 cores = 16 threads total. "auto" + cores=0 ran
      # one build per thread that each grabbed all of them, starving the desktop.
      max-jobs = 2;
      cores = 8;
      auto-optimise-store = false;
      experimental-features = [
        "nix-command"
        "flakes"
      ];

      build-dir = "/nix/var/nix/builds";

      # extra-* append to the cache.nixos.org default instead of replacing it.
      extra-substituters = [
        "https://nix-community.cachix.org"
        "https://cache.numtide.com"
        "https://mirdukkkkk.cachix.org"
      ];
      extra-trusted-public-keys = [
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        "mirdukkkkk.cachix.org-1:DWyywfS24EqoOutAfzL+oL1SdrdBrG7SAtpNkG+xuvs="
      ];

      #trusted-users = [ "root" "mirdukkkkk" ];
    };

    # Builds only get CPU/IO time the desktop isn't using.
    daemonCPUSchedPolicy = "idle";
    daemonIOSchedClass = "idle";

    optimise = {
      automatic = true;
      persistent = true;
      dates = "weekly";
    };
  };

  # nh wraps nixos-rebuild (build tree, package diff, confirm prompt) and
  # replaces nix.gc: `nh clean` keeps a fixed number of generations and also
  # drops stale gcroots (old `result` links, direnv shells).
  programs.nh = {
    enable = true;
    clean = {
      enable = false;
      dates = "weekly";
      extraArgs = "--keep 5 --keep-since 3d";
    };
  };
}
