# OpenCode's terminal settings (cli.json): keybinds, leader timing, tabs. A module writes the
# file because the CLI saves it by writing a temp file and renaming it over the path, which
# replaces a bridge link with a real file: a linked copy would silently stop tracking the clone.
# The cost of the store copy is the settings dialog: `ctrl+p` → Open settings rewrites cli.json,
# so its edits live in $HOME until the next switch restores this file. Put a lasting change here.
#
# ONE place for our bindings: `dotfiles.opencode.keybinds`. Never bind a key in a plugin and never
# hand-edit cli.json; a machine-only binding goes in the local flake, and a key set in both tiers
# is a conflict:
#
#   dotfiles.opencode.keybinds."theme.switch" = "<leader>z";
#   dotfiles.opencode.leader = "ctrl+space";
#
# Two healthchecks, in the two places that can see the keymap:
#   - here, at evaluation: no two of our bindings share a key, and none is the bare leader. These
#     are home-manager `assertions`, which nix-darwin folds into the system's and only the
#     `system.build.toplevel` derivation checks: building `home-files` alone never runs them;
#   - in the TUI, at startup and in `/keys`: our bindings against the built-ins and other plugins,
#     which only the running keymap knows (opencode-showcmd).
{ config, lib, ... }:
let
  cfg = config.dotfiles.opencode;
  keysOf = value: if builtins.isList value then value else [ value ];
  ours = lib.concatLists (
    lib.mapAttrsToList (id: value: map (key: { inherit id key; }) (keysOf value)) cfg.keybinds
  );
  byKey = lib.groupBy (pair: pair.key) ours;
  shared = lib.filterAttrs (_: pairs: builtins.length pairs > 1) byKey;
  describe = key: lib.concatMapStringsSep ", " (pair: pair.id) shared.${key};
in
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

    assertions = [
      {
        assertion = shared == { };
        message = "dotfiles.opencode.keybinds: two commands share one key — "
          + lib.concatMapStringsSep "; " (key: "${key} → ${describe key}") (lib.attrNames shared);
      }
      {
        assertion = !(lib.any (pair: pair.key == cfg.leader) ours);
        message = "dotfiles.opencode.keybinds: '${cfg.leader}' is the leader; bind a sequence after it, not the leader alone";
      }
    ];

    xdg.configFile."opencode/cli.json".text = builtins.toJSON {
      "$schema" = "https://opencode.ai/v2/cli.json";
      tabs = {
        mode = "on";
        scope = "cwd";
        layout = "horizontal";
        indicators = "status";
      };
      keybinds = { leader = cfg.leader; } // cfg.keybinds;
      leader = { timeout = cfg.leaderTimeout; };
    } + "\n";
  };
}
