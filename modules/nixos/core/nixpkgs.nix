{ inputs, ... }:
{
  nixpkgs = {
    config = {
      allowUnfree = true;
    };
    overlays = [
      (import ../../../packages)
      inputs.llm-agents.overlays.shared-nixpkgs
      inputs.nix-vscode-extensions.overlays.default
      (final: prev: {
        unstable = import inputs.nixpkgs-unstable {
          system = prev.stdenv.hostPlatform.system;
          config = prev.config;
        };
      })
      (final: prev: {
        mongodb-compass = prev.mongodb-compass.overrideAttrs (old: {
          buildCommand =
            builtins.replaceStrings
              [ "wrapGAppsHook $out/bin/mongodb-compass" ]
              [ "wrapGApp $out/bin/mongodb-compass" ]
              old.buildCommand;
        });
      })
    ];
  };
}
