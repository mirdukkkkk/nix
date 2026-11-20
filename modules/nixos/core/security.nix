{
  security = {
    sudo.enable = false;

    sudo-rs = {
      enable = true;
      execWheelOnly = true;
    };

    pam = {
      # The global switch turns pam_u2f on for every PAM service (login, the
      # screen locker, su, passwd, ...). Keep it off and opt in per service;
      # control and settings still apply to the services enabled below.
      u2f = {
        enable = false;
        control = "sufficient";
        settings.cue = true;
      };
      services = {
        sudo.u2f.enable = true;
        polkit-1.u2f.enable = true;
      };
    };
  };
}
