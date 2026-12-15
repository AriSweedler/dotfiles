# Phase 4a bridge: every file the shared repo tracks, linked from HOME into the plain clone at
# ~/dotfiles. The clone is the only copy, so an edit there is live without a switch; phase 4 then
# moves one tool at a time from these links to a module or a store copy.
#
# `src` is the repo as the flake input holds it: exactly the tracked files. It is only read for
# their names; each link points at the clone, never at the store. With the `path:` input of the
# nix directory alone (the layout before the clone) it holds no repo, and this module adds nothing.
{ config, lib, src, ... }:
let
  clone = "${config.home.homeDirectory}/dotfiles";

  # Linked as whole directories, not file by file: Claude Code edits skills in place, and the dev
  # repos (../dev-repos) are clones of their own, ignored by this repo.
  wholeDirs = [
    ".config/claude"
    ".config/chrome-exoskeleton"
    ".config/plugged"
    ".config/run-log"
    ".config/tmux-oneshot"
    ".config/tunnel"
    # OpenCode resolves a plugin's entrypoints and refuses a symlinked one, so the
    # plugins directory is linked whole and the .ts files inside stay real files.
    # opencode.json and service.json stay outside it, in $HOME, untracked.
    ".config/opencode/plugins"
  ];
  # Linked whole before, file by file now (karabiner.json became karabiner.nix's).
  formerWholeDirs = [ ".config/karabiner" ];
  # The repo's own files, not config HOME reads, and files a module places from the store.
  skipped = [
    "README.md"
    ".gitignore"
    ".config/karabiner/karabiner.json" # karabiner.nix
    ".config/nvim" # nvim.nix
    ".config/tmux_oneshot" # tmux-oneshot.nix merges these into one entries.json
    ".config/tmuxinator" # tmuxinator.nix
  ];

  # Repo-relative paths of every tracked file (a tracked symlink included) outside wholeDirs.
  walk = rel:
    lib.concatLists (lib.mapAttrsToList
      (name: type:
        let path = if rel == "" then name else "${rel}/${name}";
        in
        if lib.elem path wholeDirs || lib.elem path skipped || lib.elem path config.dotfiles.bridge.skip then [ ]
        else if type == "directory" then walk path
        else [ path ])
      (builtins.readDir "${src}/${rel}"));

  link = path: lib.nameValuePair path {
    source = config.lib.file.mkOutOfStoreSymlink "${clone}/${path}";
  };
in
{
  # Paths another module places from the store (ari-bins.nix: a packaged bin), so the bridge
  # links them no more.
  options.dotfiles.bridge.skip = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Repo-relative paths the bridge leaves to another module.";
  };

  config = lib.mkIf (builtins.pathExists "${src}/.config/dotfiles/nix/bridge.nix") {
    home.file = lib.listToAttrs (map link (walk "" ++ wholeDirs));

    # A directory once linked whole and now filled file by file: home-manager would place the new
    # links through the old directory link, into the clone, replacing its files. Remove that link
    # first so the directory is created for real.
    home.activation.bridgeUnlinkFormerDirs = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
      for dir in ${lib.escapeShellArgs formerWholeDirs}; do
        if [[ -L "${config.home.homeDirectory}/$dir" ]]; then
          run rm "${config.home.homeDirectory}/$dir"
        fi
      done
    '';
  };
}
