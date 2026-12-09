# double_cd's entries: one file, ~/.config/double_cd/entries.json, merged here by the module system
# from every tier. The shared entries below are every machine's; a local flake adds its own, and
# sets any field of a shared one without restating the rest (each shared field is mkDefault):
#
#   programs.doubleCd.entries.homelab = {
#     dir = "~/Desktop/workspace/homelab"; text = "the homelab repo";
#     aliases = [ "lab" ];
#     picker = false;                    # clab goes straight in; never a picker
#     windowName = "cc: lab";            # tmux window name on arrival, by cwork homelab or clab alike
#   };
#   programs.doubleCd.entries.work.ignore = [ "homelab resources" ];   # left out of cwork's picker
#   programs.doubleCd.entries.desk.enable = false;                     # drop a shared entry here
#
# Each entry name and alias x becomes the shell commands c<x> and cc<x>, and a row in `cc`'s menu
# (~/.config/zsh/plugins/double_cd.zsh). Keep a leading ~ in a dir: the plugin expands only that,
# so `repo`, outside the interactive shell, reads the same path. A `dirs` entry
# ({ dirs = [ … ]; label = "…"; default = true; }) is a set of checkouts for `repo`; its keys
# pass through as written. A clash with a command on PATH is invisible here; the plugin refuses it
# at load with a warning.
{ config, lib, pkgs, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.programs.doubleCd;
  json = pkgs.formats.json { };

  entry = types.submodule {
    freeformType = json.type;
    options = {
      enable = mkOption { type = types.bool; default = true; description = "false leaves the entry out on this machine."; };
      dir = mkOption { type = types.nullOr types.str; default = null; description = "The directory; a leading ~ is expanded by the plugin. null for a dirs entry."; };
      text = mkOption { type = types.str; default = ""; description = "What lives there, shown by cc."; };
      aliases = mkOption { type = types.listOf types.str; default = [ ]; description = "More names, each with its own c<x> and cc<x>."; };
      picker = mkOption { type = types.bool; default = true; description = "false: bare c<x> goes straight to dir, and c<x> never opens fzf."; };
      ignore = mkOption { type = types.listOf types.str; default = [ ]; description = "Subdir names left out of the picker and completion."; };
      windowName = mkOption { type = types.nullOr types.str; default = null; description = "The tmux window's name after any jump that lands in dir, by whichever command."; };
    };
  };

  enabled = lib.filterAttrs (_: e: e.enable) cfg.entries;
  entries = lib.mapAttrsToList
    (name: e: { inherit name; } // removeAttrs (lib.filterAttrs (_: v: v != null) e) [ "_module" "enable" ])
    enabled;
  words = lib.concatMap (e: [ e.name ] ++ e.aliases) entries;
  badWords = lib.filter (w: builtins.match "[A-Za-z0-9_-]+" w == null || w == "c") words;
  repeated = lib.unique (lib.filter (w: lib.count (x: x == w) words > 1) words);
  shared = lib.mapAttrs (_: lib.mapAttrs (_: lib.mkDefault));
in
{
  options.programs.doubleCd.entries = mkOption {
    type = types.attrsOf entry;
    default = { };
    description = "double_cd entries by name; every tier sets fields of the same entry, and a shared field is mkDefault.";
  };

  config = {
    programs.doubleCd.entries = shared {
      # /tmp: ~/Desktop/workspace, where ctmp used to go, is cwork's now.
      tmp = { dir = "/tmp"; text = "scratch, gone at reboot"; };
      desk = { dir = "~/Desktop"; text = "the desktop"; };
      down = { dir = "~/Downloads"; text = "downloads"; };
      work = { dir = "~/Desktop/workspace"; text = "checkouts"; };
    };

    assertions = [
      {
        assertion = badWords == [ ];
        message = "double_cd: an entry name or alias is not [A-Za-z0-9_-]+, or is c (cc<x> would be cc): ${lib.concatStringsSep ", " badWords}";
      }
      {
        assertion = repeated == [ ];
        message = "double_cd: a name or alias is used more than once: ${lib.concatStringsSep ", " repeated}";
      }
      {
        assertion = lib.all (e: e ? dir || e ? dirs) entries;
        message = "double_cd: an entry has neither dir nor dirs: ${lib.concatStringsSep ", " (map (e: e.name) (lib.filter (e: !(e ? dir || e ? dirs)) entries))}";
      }
    ];

    xdg.configFile."double_cd/entries.json".source = json.generate "double-cd-entries.json" entries;
  };
}
