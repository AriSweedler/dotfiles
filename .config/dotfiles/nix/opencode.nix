# OpenCode's terminal settings (cli.json): keybinds, leader timing, tabs. A module writes the
# file because the CLI saves it by writing a temp file and renaming it over the path, which
# replaces a bridge link with a real file: a linked copy would silently stop tracking the clone.
# The cost of the store copy is the settings dialog: `ctrl+p` → Open settings rewrites cli.json,
# so its edits live in $HOME until the next switch restores this file. Put a lasting change here.
#
# A machine-only binding goes in the local flake, and a key set in both tiers is a conflict:
#
#   dotfiles.opencode.keybinds."theme.switch" = "<leader>z";
#   dotfiles.opencode.leader = "ctrl+space";
{ config, lib, ... }:
{
  options.dotfiles.opencode = {
    leader = lib.mkOption {
      type = lib.types.str;
      default = "ctrl+x";
      description = "The leader key that <leader> in every other binding refers to.";
    };
    leaderTimeout = lib.mkOption {
      type = lib.types.int;
      default = 2000;
      description = "Milliseconds the leader key waits for the next key.";
    };
    keybinds = lib.mkOption {
      type = lib.types.attrsOf (lib.types.either lib.types.str (lib.types.listOf lib.types.str));
      default = { };
      example = { "theme.switch" = "<leader>z"; };
      description = "Bindings by command ID, added to the shared defaults; a string or a list of alternatives.";
    };
  };

  config = {
    # Bindings every machine gets; a machine adds or overrides one in its local flake.
    dotfiles.opencode.keybinds = {
      "theme.switch" = "<leader>z";
      "mcp.list" = "<leader>k";
    };

    xdg.configFile."opencode/cli.json".text = builtins.toJSON {
      "$schema" = "https://opencode.ai/v2/cli.json";
      tabs = {
        mode = "on";
        scope = "cwd";
        layout = "horizontal";
        indicators = "status";
      };
      keybinds = { leader = config.dotfiles.opencode.leader; } // config.dotfiles.opencode.keybinds;
      leader = { timeout = config.dotfiles.opencode.leaderTimeout; };
    } + "\n";
  };
}
