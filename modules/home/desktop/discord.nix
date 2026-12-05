{ pkgs, ... }:
let
  # Discord 1.0.171 (unstable) ships a new updater that reads
  # `localModulesRoot` from resources/build_info.json; without it the app dies
  # with "Cannot find module 'discord_desktop_core'". Fixed in nixpkgs PR
  # #596428, which is not in nixos-unstable yet (2026-12-05). Drop this
  # override once it lands; re-applying it afterwards is harmless.
  discord = pkgs.unstable.discord.override {
    unwrappedDiscord = pkgs.unstable.discord.unwrappedDiscord.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.unstable.jq ];
      postInstall = (old.postInstall or "") + ''
        for app in $out/opt/*/; do
          jq --arg root "''${app}modules" '. + { disableUpdater: true, localModulesRoot: $root }' \
            "$app/resources/build_info.json" > build_info.json
          install -m444 build_info.json "$app/resources/build_info.json"
        done
      '';
    });
  };
in
{
  home.packages = [ discord ];
}
