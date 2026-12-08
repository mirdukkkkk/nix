{
  imports = [
    # shell
    ../../modules/home/shell/direnv.nix
    ../../modules/home/shell/eza.nix
    ../../modules/home/shell/fzf.nix
    ../../modules/home/shell/tmux.nix
    ../../modules/home/shell/utils.nix
    ../../modules/home/shell/zoxide.nix

    # cli
    # ../../modules/home/cli/claude - fuck you, anthropic!
    ../../modules/home/cli
    ../../modules/home/cli/opencode
    ../../modules/home/cli/fetch.nix
    ../../modules/home/cli/git.nix
    ../../modules/home/cli/monitoring.nix
    ../../modules/home/cli/nix.nix
    ../../modules/home/cli/tools.nix

    # dev
    ../../modules/home/dev/binutils.nix
    ../../modules/home/dev/cpp.nix
    ../../modules/home/dev/databases.nix
    ../../modules/home/dev/go.nix
    ../../modules/home/dev/javascript.nix
    ../../modules/home/dev/protobuf.nix
    ../../modules/home/dev/python.nix
    ../../modules/home/dev/rust.nix

    # desktop
    ../../modules/home/desktop/chromium.nix
    ../../modules/home/desktop/creality-print.nix
    ../../modules/home/desktop/discord.nix
    ../../modules/home/desktop/firefox
    ../../modules/home/desktop/flameshot.nix
    ../../modules/home/desktop/graphics.nix
    ../../modules/home/desktop/kitty.nix
    ../../modules/home/desktop/obs.nix
    ../../modules/home/desktop/plasma
    ../../modules/home/desktop/qbittorrent.nix
    ../../modules/home/desktop/spotify.nix
    ../../modules/home/desktop/telegram.nix
    ../../modules/home/desktop/tor.nix
    ../../modules/home/desktop/vscode.nix
  ];

  my = {
    cli.nix.flake = "/home/mirdukkkkk/.dotfiles";
    identity.email = "karmulav@gmail.com";

    gaming.enable = true;
  };
}
