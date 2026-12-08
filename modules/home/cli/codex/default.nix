{
  config,
  lib,
  pkgs,
  ...
}:
let
  codex = pkgs.llm-agents.codex;

  codexExtension =
    pkgs.nix-vscode-extensions.vscode-marketplace-release.openai.chatgpt.overrideAttrs
      (old: {
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.autoPatchelfHook ];
        preFixup = lib.concatLines [
          (old.preFixup or "")
          ''
            addAutoPatchelfSearchPath "$out/$installPrefix/bin/linux-x86_64/codex-resources/voice/lib"
          ''
        ];
      });

  # Shells started before activation may not have Home Manager's CODEX_HOME.
  codexWithXdgHome = pkgs.symlinkJoin {
    name = "codex-xdg-${codex.version}";
    inherit (codex) meta version;
    paths = [ codex ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/codex" \
        --set-default CODEX_HOME ${lib.escapeShellArg "${config.xdg.configHome}/codex"}
    '';
  };

  security-audit-src = pkgs.fetchFromGitHub {
    owner = "cloudflare";
    repo = "security-audit-skill";
    rev = "c1c8a8c1471069fb0e188eeaff69b8e8db6564a8";
    hash = "sha256-oVVACjotkHvllQGxEP8yWaEt4c3GxT0d909TUM5P3NM=";
  };

  ascii-art-src = pkgs.fetchFromGitHub {
    owner = "mirdukkkkk";
    repo = "ascii-art";
    rev = "403a76f0f67660902eae6552bd8afbabe32d34ad";
    hash = "sha256-Nb5nmdN4mjTMRhWhFFHUtR3unE4rSmixkvZnu9qDDeI=";
  };

  formatPatch = pkgs.writeShellApplication {
    name = "codex-format-patch";
    runtimeInputs = [
      pkgs.nixfmt
      pkgs.python3
    ];
    text = ''
      exec python3 ${./format-hook.py}
    '';
  };
in
{
  # Share the CLI's Codex home with apps launched from the graphical session.
  systemd.user.sessionVariables = lib.mkIf config.home.preferXdgDirectories {
    inherit (config.home.sessionVariables) CODEX_HOME;
  };

  programs.vscode.profiles.default = {
    extensions = [ codexExtension ];
  };

  programs.codex = {
    enable = true;
    package = if config.home.preferXdgDirectories then codexWithXdgHome else codex;

    # Keep project trust and other choices saved by the CLI writable.
    mutableSettings = true;

    context = lib.concatStringsSep "\n" [
      (builtins.readFile ./rules/communication.md)
      ''
        # Environment

        - OS: NixOS (host `miniature`), configured declaratively with Home Manager in `~/.dotfiles`.
        - For NixOS and Home Manager configuration, use `~/.dotfiles` as the reference for host settings, module layout, and conventions.
        - Edit `modules/home/cli/codex/` for persistent Codex defaults; Home Manager reapplies them on activation.
      ''
      (builtins.readFile ./rules/commits.md)
    ];

    skills = {
      ascii-art = "${ascii-art-src}";
      security-audit = "${security-audit-src}/skills/security-audit";
    };

    hooks.PostToolUse = [
      {
        matcher = "^apply_patch$";
        hooks = [
          {
            type = "command";
            command = lib.getExe formatPatch;
            timeout = 30;
            statusMessage = "Formatting modified files";
          }
        ];
      }
    ];

    profiles = {
      quick = {
        model_reasoning_effort = "medium";
        model_reasoning_summary = "concise";
      };

      deep = {
        model_reasoning_effort = "xhigh";
        model_reasoning_summary = "detailed";
      };

      review = {
        model_reasoning_effort = "high";
        sandbox_mode = "read-only";
        approval_policy = "never";
        web_search = "cached";
      };
    };

    settings = {
      model = "gpt-6.2-sol";
      model_reasoning_effort = "high";
      model_reasoning_summary = "detailed";
      plan_mode_reasoning_effort = "xhigh";
      check_for_update_on_startup = false;
      cli_auth_credentials_store = "keyring";
      analytics.enabled = false;
      feedback.enabled = false;

      approval_policy = "on-request";
      approvals_reviewer = "auto_review";
      sandbox_mode = "workspace-write";
      web_search = "cached";
      features.hooks = true;

      project_doc_fallback_filenames = [ "CLAUDE.md" ];

      agents = {
        enabled = true;
        max_concurrent_threads_per_session = 4;
        default_subagent_reasoning_effort = "medium";
      };

      history = {
        persistence = "save-all";
        max_bytes = 104857600;
      };

      mcp_servers = {
        openaiDeveloperDocs = {
          url = "https://developers.openai.com/mcp";
        };
      };

      tui = {
        alternate_screen = "always";
        fullscreen_transcript = true;
        auto_recap = false;
        notifications = true;
        notification_condition = "unfocused";
        show_tooltips = false;
        collapse_turn_details = false;
        copy_on_select = "never";
        status_line_use_colors = true;

        effects = {
          starfield = true;
          welcome = false;
          shimmer = true;
          progress = true;
          effort = true;
          title = true;
        };

        terminal_title = [
          "activity"
          "project-name"
          "thread-name"
        ];

        status_line = [
          "model-with-reasoning"
          "five-hour-limit"
          "weekly-limit"
          "context-used"
          "current-dir"
          "git-branch"
          "branch-changes"
        ];
      };
    };
  };
}
