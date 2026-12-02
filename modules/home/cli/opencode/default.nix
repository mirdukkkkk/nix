{ pkgs, ... }:
let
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
in
{
  programs.opencode = {
    enable = true;

    settings = {
      # Migrated from Claude Code's `model = "opus"`.
      model = "openrouter/deepseek/deepseek-v4.1-flash";

      # Cheap model for titles and summaries.
      small_model = "openrouter/qwen/qwen3.7-flash";

      username = "mirdukkkkk";

      # opencode is managed by nix, so the self-update notice is noise.
      autoupdate = false;

      # Never upload sessions to the share service.
      share = "disabled";

      # Replaces the Claude Code PostToolUse hook: nixfmt for .nix, and a
      # project-local prettier for everything else.
      formatter = true;

      # Claude Code's rules/ directory, kept as separate instruction files.
      instructions = [
        "${./rules/communication.md}"
        "${./rules/environment.md}"
        "${./rules/commits.md}"
      ];

      # Drop stale tool output during compaction to save context.
      compaction.prune = true;

      # Exposed in @-autocomplete as @dotfiles.
      references.dotfiles = {
        path = "~/.dotfiles";
        description = "The user's NixOS and home-manager flake: host config, module layout, and conventions.";
      };
    };

    # opencode scans these sources recursively for SKILL.md, so the repo
    # roots can be used directly (security-audit's lives in skills/).
    skills = {
      security-audit = "${security-audit-src}";
      ascii-art = "${ascii-art-src}";
    };
  };
}
