# double_cd's entries: one file, ~/.config/double_cd/entries.json, merged here by the module system
# from every tier. The shared entries below are every machine's; a local flake adds its own, or
# replaces a shared one by name:
#
#   programs.doubleCd.entries.homelab = { dir = "~/Desktop/workspace/homelab"; text = "…"; aliases = [ "lab" ]; };
#
# Each entry name and alias x becomes the shell commands c<x> and cc<x>, and a row in `cc`'s menu
# (~/.config/zsh/plugins/double_cd.zsh). Keep a leading ~ in a dir: the plugin expands only that,
# so `repo`, outside the interactive shell, reads the same path. A `dirs` entry
# ({ dirs = [ … ]; label = "…"; default = true; }) is a set of checkouts for `repo` and passes
# through as written. A clash with a command on PATH is invisible here; the plugin refuses it at
# load with a warning.
{ config, lib, pkgs, ... }:
let
  cfg = config.programs.doubleCd;
  entries = lib.mapAttrsToList (name: e: { inherit name; aliases = [ ]; } // e)
    (lib.filterAttrs (_: e: e != null) cfg.entries);
  words = lib.concatMap (e: [ e.name ] ++ e.aliases) entries;
  badWords = lib.filter (w: builtins.match "[A-Za-z0-9_-]+" w == null || w == "c") words;
  repeated = lib.unique (lib.filter (w: lib.count (x: x == w) words > 1) words);
in
{
  options.programs.doubleCd.entries = lib.mkOption {
    type = lib.types.attrsOf lib.types.anything;
    default = { };
    description = "double_cd entries by name: { dir; text; aliases; }; a definition replaces a shared entry of the same name, and null removes it.";
  };

  config = {
    programs.doubleCd.entries = lib.mapAttrs (_: lib.mkDefault) {
      # /tmp: ~/Desktop/workspace, where ctmp used to go, is cwork's now.
      tmp = { dir = "/tmp"; text = "scratch, gone at reboot"; };
      desk = { dir = "~/Desktop"; text = "the desktop"; };
      down = { dir = "~/Downloads"; text = "downloads"; };
      work = { dir = "~/Desktop/workspace"; text = "checkouts"; };    };

    assertions = [
      {
        assertion = badWords == [ ];
        message = "double_cd: an entry name or alias is not [A-Za-z0-9_-]+, or is c (cc<x> would be cc): ${lib.concatStringsSep ", " badWords}";
      }
      {
        assertion = repeated == [ ];
        message = "double_cd: a name or alias is used more than once: ${lib.concatStringsSep ", " repeated}";
      }
    ];

    xdg.configFile."double_cd/entries.json".source =
      (pkgs.formats.json { }).generate "double-cd-entries.json" entries;
  };
}
