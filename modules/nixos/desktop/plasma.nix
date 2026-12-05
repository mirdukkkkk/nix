{ pkgs, ... }:
{
  services = {
    desktopManager.plasma6.enable = true;
    displayManager = {
      plasma-login-manager.enable = true;
      # The disk is unlocked with the FIDO key at boot, so a second login
      # prompt adds nothing.
      autoLogin = {
        enable = true;
        user = "mirdukkkkk";
      };
    };

    # Plasma turns on the Orca screen reader, and both Orca and the generic
    # graphical-desktop module turn on speech-dispatcher, which brings
    # ~700 MiB of mbrola voices. No text-to-speech is used here.
    orca.enable = false;
    speechd.enable = false;
  };

  # 26.11's Plasma module enables KDE PIM by default (mkDefault true), which
  # drags in Akonadi, KMail, Kontact and friends. None of it is used here.
  programs.kde-pim.enable = false;

  # Only the `optionalPackages` list is excludable (plasma6.nix); core Plasma
  # bits (kwin, plasma-desktop, systemsettings, kinfocenter, ...) are not.
  environment.plasma6.excludePackages = with pkgs.kdePackages; [
    aurorae
    konsole
    elisa
    okular
    khelpcenter
    krdp
    union
    plasma-keyboard
    qtvirtualkeyboard
  ];

  environment.systemPackages = with pkgs.kdePackages; [
    qtsvg
    filelight
    kolourpaint
    kdenlive
  ];

  # accounts-daemon, pulled in by Plasma, keeps per-user avatar and language
  preservation.preserveAt."/persist".directories = [ "/var/lib/AccountsService" ];
}
