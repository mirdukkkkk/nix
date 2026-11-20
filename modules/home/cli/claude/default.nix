{ pkgs, ... }:
let
  security-audit-skill = pkgs.fetchFromGitHub {
    owner = "cloudflare";
    repo = "security-audit-skill";
    rev = "c1c8a8c1471069fb0e188eeaff69b8e8db6564a8";
    hash = "sha256-oVVACjotkHvllQGxEP8yWaEt4c3GxT0d909TUM5P3NM=";
  };

  ascii-art-skill = pkgs.fetchFromGitHub {
    owner = "mirdukkkkk";
    repo = "ascii-art";
    rev = "403a76f0f67660902eae6552bd8afbabe32d34ad";
    hash = "sha256-Nb5nmdN4mjTMRhWhFFHUtR3unE4rSmixkvZnu9qDDeI=";
  };

  ccthemes = pkgs.fetchFromGitHub {
    owner = "livlign";
    repo = "ccthemes";
    rev = "a4f752801f803f422e29076d19702a0420f1a2a0";
    hash = "sha256-K8NWRcvXWtIwVU/4Nnkw7a6ihKJGQN3G+ip6Id78R8g=";
  };

  claude-code-themes = pkgs.applyPatches {
    name = "claude-code-themes";
    src = pkgs.fetchFromGitHub {
      owner = "CodySpooner";
      repo = "ClaudeCodeThemes";
      rev = "396a9668d9a88903bf6f71b7911bcc51c84f3105";
      hash = "sha256-B8AI1CG08osnnoJBtMyRRiRYHs9bwKx+GWa0mwxQDA8=";
    };
    # Upstream draws the Hacker rain and banner under every dark theme.
    patches = [ ./hacker-terminal-only-own-theme.patch ];
  };

  matcra-themes = pkgs.fetchFromGitHub {
    owner = "matcra587";
    repo = "claude-themes";
    rev = "8c3b74f7ec1b3d55cdafc0b18c3d84c21f242745";
    hash = "sha256-AW3brhuC0aI7LWfLXFcS9E+QTqS/IWFQqL2/briJtaM=";
  };

  statusLine = pkgs.writeShellApplication {
    name = "claude-statusline";
    runtimeInputs = [
      pkgs.jq
      pkgs.git
    ];
    text = builtins.readFile ./statusline.sh;
  };

  formatHook = pkgs.writeShellApplication {
    name = "claude-format-hook";
    runtimeInputs = [
      pkgs.jq
      pkgs.nixfmt
    ];
    text = builtins.readFile ./format-hook.sh;
  };
in
{
  programs.vscode.profiles.default = {
    extensions = with pkgs.vscode-extensions; [ anthropic.claude-code ];
  };

  # All ccthemes themes, picked in /theme as custom:<slug>. Recursive links
  # each file, so the directory itself stays writable for /theme.
  home.file.".claude/themes" = {
    source = "${ccthemes}/plugins/theme-gallery/themes";
    recursive = true;
  };

  programs.claude-code = {
    enable = true;

    # Pinned theme plugins, loaded with --plugin-dir by the `claude` wrapper
    # (terminal only; the desktop app and VS Code don't see them). Their
    # themes show up in /theme as custom:<plugin>:<theme>.
    plugins = [
      # Animated: Sakura, Voltage, Royal, Crunch, Xody
      "${claude-code-themes}/theme-pack"
      # Animated: Hacker, with matrix rain
      "${claude-code-themes}/hacker-terminal"
    ]
    # Colour-only theme families with ANSI variants
    ++ map (p: "${matcra-themes}/plugins/${p}") [
      "base16"
      "catppuccin"
      "catppuccin-accents"
      "dracula"
      "everforest"
      "github"
      "gruvbox"
      "monokai"
      "monokai-pro"
      "nord"
      "one-dark"
      "rose-pine"
      "solarized"
      "tokyo-night"
    ];

    settings = {
      model = "opus";
      theme = "custom:theme-pack:sakura";
      tui = "fullscreen";
      effortLevel = "high";
      includeCoAuthoredBy = false;
      awaySummaryEnabled = false;
      agentPushNotifEnabled = true;

      # Not CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC / DISABLE_TELEMETRY:
      # both turn off GrowthBook feature flags, which Remote Control needs
      env = {
        DISABLE_ERROR_REPORTING = "1";
        DISABLE_BUG_COMMAND = "1";
        DISABLE_FEEDBACK_COMMAND = "1";
      };

      permissions = {
        defaultMode = "auto";
      };

      statusLine = {
        type = "command";
        command = "${statusLine}/bin/claude-statusline";
        padding = 0;
        refreshInterval = 30;
      };

      hooks.PostToolUse = [
        {
          matcher = "Edit|MultiEdit|Write";
          hooks = [
            {
              type = "command";
              command = "${formatHook}/bin/claude-format-hook";
            }
          ];
        }
      ];
    };

    skills = {
      security-audit = "${security-audit-skill}/skills/security-audit";
      ascii-art = "${ascii-art-skill}";
    };

    agents.race-hunter = ./agents/race-hunter.md;

    rules = {
      communication = ./rules/communication.md;
      environment = ./rules/environment.md;
      commits = ./rules/commits.md;
    };
  };
}
