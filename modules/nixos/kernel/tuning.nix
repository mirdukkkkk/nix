{
  # sched_ext scheduler tuned for interactivity; replaces autogroup, which
  # only applies under the in-kernel fair scheduler.
  # --performance turns off core compaction: packing tasks onto fewer cores
  # only saves power on hybrid/laptop CPUs, while on this homogeneous
  # desktop Ryzen (one CCD, 8 equal cores) it just adds wake-up latency when load spikes.
  services.scx-loader = {
    enable = true;
    config = {
      default_sched = "scx_lavd";
      # Reproduce the old `services.scx.extraArgs = [ "--performance" ]`:
      # Auto mode is the default, so give scx_lavd those flags there.
      scheds.scx_lavd.auto_mode = [ "--performance" ];
    };
  };

  boot.kernel.sysctl = {
    "net.core.rmem_max" = 16777216;
    "net.core.wmem_max" = 16777216;

    "vm.min_free_kbytes" = 262144;

    "net.ipv4.tcp_fastopen" = 3;
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.core.default_qdisc" = "fq";
    "net.core.netdev_max_backlog" = 8192;

    "vm.swappiness" = 150;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 50;
    "vm.page-cluster" = 0;
    "vm.vfs_cache_pressure" = 50;

    # The NVMe is a DRAM-less QLC drive (Crucial P3) with a dynamic SLC
    # cache -- smaller, earlier writeback avoids one big burst blowing
    # through that cache and hitting its post-cache write cliff.
    "vm.dirty_background_ratio" = 3;
    "vm.dirty_ratio" = 10;

    # sync (16) + remount read-only (32) + reboot/poweroff (128): enough for
    # REISUB, without memory dumps or killing processes from the keyboard
    "kernel.sysrq" = 176;
  };
}
