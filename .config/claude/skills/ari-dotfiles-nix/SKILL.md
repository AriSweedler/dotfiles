---
name: ari-dotfiles-nix
description: Edit, switch and roll back Ari's dotfiles under the Nix port (nix-darwin + home-manager): how to tell a linked file from a store-placed, a local-tier or an unmanaged one, the shared and local flakes and their tiers, Ari's own packages (`pkgs/`) and the packaged bins placed from the store, how to package another bin, the dev repos the shared flake takes as inputs, where a new tool goes (never a bare brew install), `dotfiles switch` (Claude runs it itself after a commit that needs one: builds with --build, switches, checks the change is live, and never hands Ari the switch; every other sudo command is Ari's) and `dotfiles switch --remote` (deploys a NixOS host from this Mac), what Nix owns (packages, GUI apps only when their code signature verifies, pinned with their self-updaters off and checked at each switch, Capso and its takeover of macOS' ⌘⇧4, Homebrew, the jobs agent, the git, tmux, starship and gh configs home-manager writes, and the ldf-link activation that links ~/.local into the ~/local-dotfiles clone), how to edit and verify a module-written config, how to build a worktree, and the install, first-switch, uninstall and troubleshooting facts. Also debugs a Capso warning report. Use whenever a change touches ~/.config/dotfiles/nix, the local flake (~/.local/share/dotfiles/nix, or its real directory in ~/local-dotfiles), a file linked into /nix/store, dotfiles switch, darwin-rebuild, brew install, or a Nix-managed package. Tiers, commits, review and pushing stay with /ari-dotfiles.
---

# Dotfiles under Nix

Ari's dotfiles run on nix-darwin and home-manager: the local flake takes the shared one from the plain clone `~/dotfiles`, `dotfiles switch` activates the generation they build, and home-manager links the clone's files into `$HOME`, except the bins Ari runs everywhere, which it places from packages built at the clone's HEAD (package what you run, link what you edit). Here: changing a file, a module-written config, a packaged bin or a tool, packaging another bin, verifying and switching, deploying a NixOS host from this Mac (`dotfiles switch --remote`), rolling back, debugging a Capso report, what Nix owns, and installing or removing Nix; `/ari-dotfiles` stays the authority for tiers, commits, review and pushing.

## Rules

- **Claude runs `dotfiles switch` itself**: after a commit that is live only after a switch (each **Change a file** item that ends in **Switch**), run **Switch** through step 4's live check in the same turn; NEVER stop at `--build` and hand Ari the switch. **Ari runs every other command that needs sudo**: a raw `sudo darwin-rebuild …`, `darwin-rebuild --rollback` and `--list-generations`, the installer, the uninstaller, and every edit or move in `/etc`, `/var/db` or fstab. Hand each over per `/ari-driving`. **NEVER run one yourself, even when `dotfiles switch` fails or `darwin-rebuild` is not found**; hand Ari the full path `/run/current-system/sw/bin/darwin-rebuild` instead.
  ```
  BAD:  `dotfiles switch --build` prints the system path → Claude hands Ari `dotfiles switch`
  GOOD: Claude runs `dotfiles switch`, then checks the change is live (Switch step 4)
  BAD:  `dotfiles switch` prints `darwin-rebuild: command not found` → Claude runs `sudo /run/current-system/sw/bin/darwin-rebuild switch …`
  GOOD: Claude hands Ari `sudo /run/current-system/sw/bin/darwin-rebuild switch --flake <$LF expanded>#<host>` per /ari-driving (**Flakes** › `$LF`)
  ```
- **Claude's**: `dotfiles switch` (**Switch** step 4), `dotfiles switch --build`, `dotfiles switch --dry-run` (prints the lock, the commit and the switch it would run, and changes nothing), `dotfiles switch --remote <remote>` (a dry run; `--execute` only when Ari asked for the change on that host: **Switch** › A NixOS host), `nix build`, `nix eval`, `nvd diff` and read-only checks. `--build` is not read-only: it commits **and pushes** a moved `flake.lock` in ldf (a failed push only warns `push failed; run 'git ldf push' when online`: the commit stands, so tell Ari the push is pending and never rebuild for it); `--build --no-commit` moves the lock but leaves it uncommitted (undo: `git ldf checkout -- "$LF/flake.lock"`). A trial build that writes nothing is **Verify a module change**'s or **Build a worktree**'s `nix build`.
- **Prefix EVERY Bash call in this skill with the Nix PATH, with no judgment about which `git`, `tmux`, `nix`, `nvd`, `dotfiles` or `env bash` is meant**: shell state does not carry between calls, and a Claude session started before the last switch lacks it. It is a no-op when the PATH is already right. The Nix dirs must come before `/usr/bin`, or `env bash` finds `/bin/bash` 3.2:
  ```zsh
  [[ "$(command -v bash)" == /etc/profiles/* ]] || export PATH=/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH; command -v nix >/dev/null || echo 'nix not installed: see Install and first switch'; command -v dotfiles >/dev/null || echo 'dotfiles missing: use ~/dotfiles/.config/bin/dotfiles <verb>'
  ```
- **Nix sees only what git committed in the clone.** `dotfiles switch` locks the shared input at the clone's HEAD, so an uncommitted change under `.config/dotfiles/nix` or in a path **The bridge** skips, or an uncommitted new file anywhere in the clone, is not in the switch; a dev repo (**Dev repos**) builds from its checkout's HEAD the same way. A trial `nix build --override-input dotfiles git+file://…` sees uncommitted edits to tracked files; the switch never does.
- **NEVER run `nix flake update`, `nix flake lock --update-input`, or edit `flake.lock` by hand, in the shared or local flake** (a public repo's own flake: **Troubleshooting**). To pick up a new shared commit, run `dotfiles switch --build`. Re-pin nixpkgs, nix-darwin or home-manager only when Ari asks. The header comment of the local `flake.nix` that says otherwise predates `dotfiles switch`.
- **When an edit fails read-only, NEVER `chmod`, `sudo`, `rm` or replace the link**: the file is store-placed; edit its source per **Change a file**.
- **NEVER run `git config --global` or `gh config set`** (nor `gh alias set`): a module writes those files into the store, and the write fails. Set the value where **Change a file** says.
  ```
  BAD:  git config --global pull.rebase true   → error: could not lock config file …/.config/git/config
  GOOD: every machine → the `base` block of git.nix, Verify, commit, Switch
  GOOD: one machine only → git config --file ~/.local/share/git/config pull.rebase true, then commit it in ldf (Change a file, item 1)
  ```
- **NEVER `brew install`, `brew uninstall` or `nix profile install` alone**: a switch uninstalls every undeclared formula and cask. Declare the tool (**Add a tool**).
- **NEVER set `ARI_ZSHLIB` or `ARI_PLUGINS` beyond one command**: not in a shell startup file, a module, a skill, or a package (`wrapProgram --set`, `makeWrapper --set`). A script run from the clone, skill bins included, would read the store's library and stop seeing live edits. A package pins its library with `ari_zshlib.pin` and `pinPlugins` only (**Ari's packages**).
  ```
  BAD:  export ARI_ZSHLIB=/nix/store/…-ari-zshlib-0/lib   in ~/.zshenv
  GOOD: ARI_ZSHLIB=$TMPDIR/fixture-lib $out/bin/<bin> --help   (one command, in a test)
  GOOD: a packaged bin runs a stale library → commit, then Switch (Change a file, item 3)
  ```
- **Keep this skill current, through `/ari-skill-update`, in the same session.**
  - When: a switch adds or removes a `home.packages`, `brews`, `casks`, `home.file` or `xdg.configFile` entry in the shared flake; a `programs.*` module, an import of `home.nix` or a `homeModules.*` tier comes or goes; a package in `pkgs/default.nix`, a `placed` path in `ari-bins.nix`, a file a package copies, or a flake input changes; a harness step shrinks because Nix covers it; a phase bead of the Nix port epic closes.
  - Update: **What Nix owns** (**Ari's packages**, **Dev repos** and **Modules** included), **Open work**, the Flakes table, the frontmatter description, and any step that changed.
  - **When What Nix owns and `readlink -f` disagree**: tell Ari, and propose the fix as a **Change a file** item, naming the item and its source file.
- **This skill holds no machine-specific fact**: no configuration name (write `<host>`), no machine's own packages, brews, casks or `/etc` files. A step that needs one reads it from the local tier at run time.
- **NEVER put a flake or module in `~/.config/nix` or `~/.local/share/nix`.** Nix owns them (user `nix.conf`; repl history and trusted settings). Shared code goes in `~/.config/dotfiles/nix`, machine-only code in the local flake (**Flakes**).

## Layout

### Flakes

`df` is the shared clone (`~/dotfiles`, `git df`); `ldf` is the local tier (`~/.local/share/dotfiles`, `git ldf`).

| Flake | Path | Tier | Holds |
|---|---|---|---|
| Shared | `~/.config/dotfiles/nix` (the clone's `~/dotfiles/.config/dotfiles/nix`) | df | `darwin.nix` (imports `macos.nix`) as `darwinModules.default`, `home.nix` (imports `app-signatures.nix`, `ari-bins.nix`, `capso.nix`, `claude-skills.nix`, `git.nix`, `tmux.nix`, `starship.nix`, `gh.nix`, `karabiner.nix`, `ldf.nix`, `nvim.nix`, `opencode.nix`, `double-cd.nix`, `zsh-plugins.nix`, `machine.nix`, …) as `homeModules.default`, `personal/` as `homeModules.personal`, `bridge.nix`, `pkgs/default.nix` as `packages.aarch64-darwin.<name>` (**Ari's packages**), `lib.darwinSystem { user; modules; homeModules; }` (a Mac) and `lib.nixosHome { user; homeModules; }` (the home-manager layer of a NixOS host's own flake); its `flake.lock` pins nixpkgs (nixpkgs-unstable), nix-darwin, home-manager and the dev repos `plugged`, `chrome-exoskeleton`, `run-log`, `tmux-oneshot` and `tunnel` (**Dev repos**) |
| Local | `$LF` (below): `~/local-dotfiles/local/<machine>/share/dotfiles/nix` in the ldf clone, whose files ldf-link links at `~/.local/share/dotfiles/nix` | ldf | `darwinConfigurations.<host>`, built by the shared `lib.darwinSystem` from the local `darwin.nix` (the machine's own taps, brews, casks, system packages) and `home.nix` (its own packages: where a machine adds its own tools; its zsh plugins, `dotfiles.zsh.plugins`); takes the shared flake as the `git+file:` input `dotfiles`. `dotfiles switch` reads it as a `path:` flake (its `ARI_DOTFILES_NIX_FLAKE`, the same directory, set only inside `dotfiles`), so its own uncommitted edits build |

**Every command that names the local flake MUST first set `$LF`, in the same Bash call, and use `"$LF"`; NEVER type `~/.local/share/dotfiles/nix` into `nix`, `grep -r` or `git ldf`.** Its files are links: a `path:` flake copies a link as a link, `grep -r` skips links, and `git ldf` refuses a path outside the clone. The guard stops when `flake.nix` is missing (never linked, or pruned). A machine without `~/local-dotfiles/.git` has not moved onto the clone: its `~/.local/share/dotfiles/nix` is real, `$LF` resolves to it, and `/ari-dotfiles` says how to read clone paths there.
```zsh
LF=~/.local/share/dotfiles/nix/flake.nix; [[ -e $LF ]] && LF=${LF:A:h} || { echo 'no local flake: ~/.local is not linked (/ari-dotfiles, ldf-link)'; exit 1; }
```
```
BAD:  nix eval "path:$HOME/.local/share/dotfiles/nix#darwinConfigurations"   → error: path '/nix/store/…-source/…/local-dotfiles/local/<machine>/share/dotfiles/nix/flake.nix' does not exist
GOOD: nix eval "path:$LF#darwinConfigurations" --apply builtins.attrNames     → [ "<host>" ]
```

Tiers are `/ari-dotfiles`' (**Tiers, by specificity**). Nix-side tags: purpose, `homeModules.personal` (public, imported only by a personal machine's flake); OS, through the entry point (`lib.darwinSystem` adds `darwin.nix`) and `pkgs.stdenv.hostPlatform.isDarwin` inside shared modules, not as a module of its own. No tag directory holds a Nix module, and for Nix a more specific tier is meant to win over a less specific one; nothing implements that yet (**Modules**, **Open work**).

`<host>` is the local flake's configuration, named per machine: `$ARI_DOTFILES_NIX_HOST` when set, else the one name `nix eval "path:$LF#darwinConfigurations" --apply builtins.attrNames` prints. Fill it in before running a command that names it; it is never a `--remote` name, which is `<remote>`, a NixOS host's name and its recipe's filename. `<machine>` is ldf-link's name for the machine, a line of the clone's `machines` file (`/ari-dotfiles`); it need not equal `<host>`. `~/dotfiles.git` is retired (`~/dotfiles.git.retired`): `$HOME` is not a work tree, and `git df` runs on the clone.

### The bridge

`bridge.nix` links every file the clone tracks into `$HOME` with `mkOutOfStoreSymlink`, except `README.md`, `.gitignore` and each path a module places from the store: the option `dotfiles.bridge.skip` (`ari-bins.nix` adds every packaged bin's repo path) and `bridge.nix`'s own `dotfiles.bridge.skipped` list:

- `.config/nvim` (`nvim.nix`): plugins are start packages pinned in `nvim-pack-lock.json`; `zg` writes to `~/.local/share/nvim/site/spell`.
- `.config/karabiner/karabiner.json` (`karabiner.nix`), `.config/tmux_oneshot` (`tmux-oneshot.nix`), `.config/tmuxinator` (`tmuxinator.nix`).

It links `.config/claude` and the dev-repo checkouts `.config/chrome-exoskeleton`, `.config/plugged`, `.config/run-log`, `.config/tmux-oneshot` and `.config/tunnel` as whole directories (`wholeDirs`): a new file inside one is live at once, with no switch, except a new skill directory, whose `~/.claude/skills/<name>` link `claude-skills.nix` makes at a switch.

**Work on Karabiner in `~/dotfiles/.config/karabiner`, never `~/.config/karabiner`**: that directory is linked file by file, so an untracked file there (`node_modules`, a new source) stays in `$HOME`, while `bin/bake` and `dotfiles raycast link` read the clone.

### Kinds of file

Run `readlink -f` on the `$HOME` path, never the `~/dotfiles/…` one. A Linked file may also be copied into a package (**Ari's packages** › Copied sources): it is then live for scripts run from the clone and stale in the packaged bins until a **Switch**.

| `readlink -f` ends in | Kind | Example |
|---|---|---|
| `~/dotfiles/…` | Linked: the clone's file | `~/.zshenv -> /nix/store/…-home-manager-files/.zshenv -> ~/dotfiles/.zshenv`; `~/.config/plugged/README.md` (no link itself; its directory is one) |
| `~/local-dotfiles/…` | Local tier: a link ldf-link made into the ldf clone (**Change a file**, item 9) | `~/.local/share/git/config -> ~/local-dotfiles/local/<machine>/share/git/config`; classify the file, never its directory: `~/.local/share/dotfiles/nix` is a real directory of links |
| `/nix/store/…` | Store-placed: a read-only copy | `~/.config/git/config -> /nix/store/…-hm_gitconfig`, from `git.nix` (**Modules**); `~/.config/nvim -> /nix/store/…-source/.config/nvim`, from `nvim.nix`; `~/.config/bin/run_log -> /nix/store/…-run-log-0/bin/run_log`, a packaged bin (**Ari's packages**); `~/.local/state/dotfiles/nix-managed`, from `home.file` in the shared `home.nix` |
| anything else | Not managed | a real file under `~/.local` the ldf clone does not hold; one it does hold is a file ldf-link refused (**Troubleshooting**) |

### Backup suffixes

| Suffix | Made by | Where | What to do |
|---|---|---|---|
| `.before-nix` | home-manager, when a file stood where a link goes | `$HOME` | **Troubleshooting** |
| `.before-nix-darwin` | Ari, at the first switch | `/etc` | restore only on **Uninstall** |
| `.backup-before-nix` | the Nix installer | `/etc` | a leftover from a failed install: `diff` it against the live `/etc` file if one exists, and delete it only on Ari's word. A switch never restores it. |

## What Nix owns

- **Packages**: CLI tools from nixpkgs, in `home.packages` of the shared `home.nix` (jq, delta, terminal-notifier, bash 5, zsh, nvd, poppler-utils, …) or the local `home.nix` (a machine's own); git, tmux, starship and gh come from their modules (**Modules**), Ari's own tools from `pkgs/` (**Ari's packages**). `environment.systemPackages` in the local `darwin.nix` is for a tool root or launchd needs.
- **GUI apps**: a GUI app comes from Nix (`home.packages`, or a pin module) only when `/usr/bin/codesign --verify --deep` passes on its built app (`$(nix build nixpkgs#<pkg> --no-link --print-out-paths)/Applications/<App>.app`, or its copy in `~/Applications/Home Manager Apps`); otherwise it is a cask (**Add a tool**), because macOS ties a privacy grant (Screen Recording, Accessibility, Camera, Microphone) to the signature and silently denies a broken one while System Settings shows the grant on. `app-signatures.nix` (Darwin only) re-checks at each switch: `home.activation.appSignatures`, after `copyApps`, runs that `codesign` on each app in `~/Applications/Home Manager Apps` and prints `app-signatures: <App>.app has an invalid code signature; …` to stderr without failing the switch (**Switch** step 4). A Nix GUI app that updates itself gets a module that pins it from a JSON pin file beside it (`version`, `url`, `hash`) and turns its updater off (e.g. Sparkle through `targets.darwin.defaults`), because a switch re-copies the app into `~/Applications/Home Manager Apps` and reverts a self-update; the shared flake's one pin module is `capso.nix` (**Capso**), and a local flake may hold its own. A self-updating cask needs no pin: no switch copies over it. `~/.config/bin/nix-pin-update` (a dry run unless `--execute`) moves a pin to what a flake attribute says upstream, or, for an app whose nixpkgs package lags, with `--github OWNER/REPO --url TEMPLATE` (`{version}`, `{tag}`) to the latest release tag, downloading the asset for its hash only when version or url moved. A machine's weekly pin-update job (local tier) moves the pins it lists, Capso's not among them; it commits a shared-tier pin but never pushes it: the shared tier is public, and push is Ari's (`dotfiles push`). A moved pin is live at the next **Switch**; quit the app first.
- **Capso** (`capso.nix`, active only on a Mac): screenshots and annotation, not in nixpkgs. The package is the author's signed release zip, pinned by `capso-pin.json` and not fixed up, so its signature stays valid; its Sparkle updater is off.
  - **Pin**: nothing moves it automatically. The `nix-pin-update` command is in the module's header; quit Capso first.
  - **Shortcuts**: the module's `shortcuts` table declares Capso's global shortcuts through `targets.darwin.defaults` (⌘⇧4 captures an area and annotates it; ⌘⇧6 is a scrolling capture). An edit is live after a **Switch** and after Ari quits and reopens Capso. A switch overwrites a declared shortcut changed in Capso's own settings.
  - **It changes a macOS system setting.** At each switch, `home.activation.capsoTakeCmdShift4` runs the script `capso-take-cmd-shift-4`, which turns off macOS' own ⌘⇧4 and ⌃⌘⇧4: entries 30 and 31 of `AppleSymbolicHotKeys` in `com.apple.symbolichotkeys`.
    - It does so only when Capso's version, its code signature, every declared setting and its Screen Recording permission all check out. The permission is read from the system `TCC.db`, which needs Full Disk Access.
    - On a miss, or a check it cannot make, it leaves both entries as they are and warns. It never fails the switch.
    - It writes single entries: all macOS shortcuts share one dictionary, which `targets.darwin.defaults` or `defaults import` would replace whole.
    - **It never turns the macOS shortcuts back on.** When Capso breaks after a good run, both stay off and ⌘⇧4 may do nothing. Ari turns them on in System Settings > Keyboard > Keyboard Shortcuts > Screenshots.
  - **Logs**: every run writes `~/.local/state/dotfiles/capso/last.log`; a run that failed or changed something is also appended to `history.log` there. A failed run puts its report at `~/Desktop/capso-cmd-shift-4-warning.log`, which the next good run removes. Reading one: **Debug a Capso report**.
- **PATH order**: a login shell puts `/opt/homebrew/bin` and `/opt/homebrew/sbin` before `~/.nix-profile/bin` and `/etc/profiles/per-user/$USER/bin` (`~/.config/zsh/plugins/brew.zsh` runs `brew shellenv`). A tool that is both a brew and a Nix package runs the brew copy until the brew goes.
- **Homebrew**: nix-darwin's `homebrew` module; shared `brews` and `casks` in the shared `darwin.nix`, a machine's own taps, brews and casks in the local `darwin.nix`, applied from the Brewfile nix-darwin writes to `/etc/dotfiles/Brewfile` (no tier holds a Brewfile). `cleanup = "uninstall"`: **a switch uninstalls every formula and cask not declared.** A switch skips `brew bundle` when the bundle command and the mtimes of Homebrew's `Cellar`, `Caskroom` and `Library/Taps` match `/var/db/dotfiles-brew-bundle.stamp`.
- **Fonts, neovim**: `fonts.packages` in the shared `darwin.nix`; neovim pinned in the shared `home.nix`.
- **The jobs agent**: `launchd.user.agents.dotfiles-jobs` in the shared `darwin.nix` is the only installer of the dotfiles jobs launchd job. `dotfiles jobs install` only removes the legacy per-plugin jobs; a missing or unloaded job is fixed by **Switch**.
- **macOS defaults**: `macos.nix`, one user script in `postActivation`; it writes a default only when it differs, and restarts the Dock or Finder only when one of its keys changed. The ⌘⇧4 shortcuts are `capso.nix`'s (**Capso**).
- **System files**: `/etc/zshenv` runs set-environment, which replaces PATH, only in interactive or login shells; a non-interactive script (a launchd job, a test harness) keeps the PATH it was given. `/etc/nix/machines` is empty, so a switch does not reload nix-daemon.
- **Files**:
  - Linked by the bridge: every file the clone tracks, less what **The bridge** skips.
  - Store-placed: the configs in **Modules**; the packaged bins (**Ari's packages**); what **The bridge** skips (`karabiner.nix` parses `karabiner.json` at evaluation, so invalid JSON fails the switch); `~/.config/tmux/typhon.d` and `~/.config/tmux/typhon-help` (`xdg.configFile` in `tmux.nix`); `~/.config/opencode/cli.json` (`xdg.configFile` in `opencode.nix`, because the CLI rewrites it by rename); `~/.config/zsh/plugins.list.zsh`, the plugins `.zshrc` sources (`xdg.configFile` in `zsh-plugins.nix`; **Change a file**, item 5); `~/.local/share/zsh-vi-mode` and the marker `~/.local/state/dotfiles/nix-managed` (`home.file` in the shared `home.nix`); on a Mac, Chrome's manifest for the Chrome Exoskeleton's native messaging host, `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.sweedler.chrome_exoskeleton.json` (`home.file` in `chrome-exoskeleton.nix`, allowing the extension IDs of the `dist/` and `dist-personal/` builds; nothing is placed while the locked input has no `native-host/`).
  - Local-tier links: `ldf.nix`'s `home.activation.ldfLink` (after `linkGeneration`) runs `~/dotfiles/.config/bin/ldf-link --execute` at each activation when `~/local-dotfiles/.git` exists; it reads the clone then, so the private repo is not a flake input. A refusal or conflict prints `ldf-link: ~/.local not fully assembled` and the switch still succeeds (**Switch** step 4). The links are not in the generation, so a rollback leaves them; **a change in the clone between switches** (a new committed file, a `git ldf pull`), **or a build Switch skips as unchanged, runs no activation: run `ldf-link` per `/ari-dotfiles` yourself.**
  - Skill links: `~/.config/claude/skills/<name>` and each dev repo's `skills/<name>` get one `~/.claude/skills/<name>` link, pointing at the editable directory, from `claude-skills.nix`. A new skill gets its link at the first **Switch** after its commit, not from the registry's `link`; adoption and status stay with `/ari-dotfiles-skill-registry`.
- **Harness steps** (`dotfiles steps`): a step Nix covers keeps only what Nix does not do. `dotfiles_jobs` checks the job and names `dotfiles switch` as the fix; `plugged` sets the checkout's hooks and identity, and the binary on PATH is Nix's; `karabiner` runs only Karabiner's own healthcheck. When Nix takes over more of a step, delete that half in the same change.

### Ari's packages

`pkgs/default.nix` is the package set `{ pkgs, src, devInputs }`, one attribute per package; `home.nix` and `ari-bins.nix` import the same set. **Package what you run, link what you edit.** Names: `<pkg>` is the attribute (the `nix build …#<pkg>` target and the `placed` key); its directory under `pkgs/` and its `pname` match it, except `ari_zshlib` (`pkgs/ari-zshlib`, `pname = "ari-zshlib"`), and `run-log`, `tmux-oneshot` and `chrome-exoskeleton-native-host` (no directory: `pkgs/default.nix` calls the dev repo input's own `package.nix`, the first two given `zshlib = self.ari_zshlib`). A placed bin resolves to `/nix/store/…-<pname>-<version>/bin/<bin>`. The shared flake exports each package as `packages.aarch64-darwin.<pkg>`; build one alone, uncommitted edits to tracked files included:

```zsh
nix build "git+file://$HOME/dotfiles?dir=.config/dotfiles/nix#<pkg>" --no-link --print-out-paths   # → /nix/store/…-notes-0
```

| Package | Holds |
|---|---|
| `ari_zshlib` | The shared shell library in one store `lib/`: `log.zsh` and its icon, `strip_ansi.zsh`, `log_rotate.zsh`, the fzf group pickers `fzf_group.zsh` and `fzf_groups.zsh`, `tmux-pane.sh`, copies of `/ari-skill-shellscripts`'s `lib/` (`logging`, `dry_run`, `await`, `run_with_timeout`, `investigation_folder`; edit them there; the build points `logging.zsh` at the `log.zsh` beside it), bash `log` and `arg`. `dotfiles push` exports that `lib/` to the public mirror `github.com/AriSweedler/ari-zshlib` (**Dev repos**); the dotfiles stay its source |
| `run-log` | `run_log`, `run_log-capture.py`, `irun`, `strip-ansi`, built from the `run-log` input (**Dev repos**; edit them per `/ari-dotfile--submodule-run-log`) |
| `tmux-oneshot` | `tmux-oneshot`, built from the `tmux-oneshot` input (**Dev repos**; edit it per `/ari-dotfile--submodule-tmux-oneshot`); its suite is the checkout's `test/run`. Its menu, `~/.config/tmux_oneshot/entries.json`, is `tmux-oneshot.nix`'s (**The bridge**) |
| `git-kit` | `git-dotfiles` (at `~/.config/git/bin`), `git-health`, `git-ready`, `git-delete-if-merged-all`, `git-delete-if-merged-one`, `git-dedupe-case-refs`, `repo` |
| `notes` | `notes` |
| `mac-utils` | The small macOS bins (`open-link`, `applelink`, `json-sort`, …: the full list is its `placed` entry in `ari-bins.nix`); Swift compiled at build time |
| `dotfiles-cli` | `dotfiles`, with a mirror of the `.config` slice the CLI loads |
| `plugged` | The `plugged` binary, built from the `plugged` input (**Dev repos**); in `home.packages`, not placed |
| `tunnel` | The `tunnel` binary, built from the `tunnel` input (**Dev repos**; edit it per `/ari-dotfile--submodule-tunnel`); in `home.packages`, not placed |
| `chrome-exoskeleton-native-host` | The Chrome Exoskeleton's native messaging host, which writes `~/.local/state/chrome-exoskeleton/installed-version` when the extension starts; built from the `chrome-exoskeleton` input's `native-host/package.nix` (edit it per `/ari-dotfile--submodule-chrome-exoskeleton`); not on PATH and not placed: Chrome runs it from the store path its manifest names (**Files**) |

- **Placement.** `ari-bins.nix` places each packaged bin from the store at the repo path its clone copy was linked at (`placed = { <pkg> = [ repo paths ]; }`, e.g. `.config/bin/run_log`), and puts those paths in `dotfiles.bridge.skip`, so every caller that names the old path keeps working. Editing one: **Change a file**, item 3.
- **Copied sources.** A package also copies linked files into the store, so its bins see an edit to one only after a commit and a **Switch**: `ari_zshlib` copies `zsh/plugins/{log,strip_ansi,log_rotate,fzf_group,fzf_groups}.zsh`, `claude/lib/tmux-pane.sh`, `claude/skills/ari-skill-shellscripts/lib/*.zsh` and `bash/plugins/{log,arg}.bash`; `dotfiles-cli` copies `dotfiles/{cmd,lib,steps,assets}`, every `zsh/plugins/*.zsh` and `new-machine`; `git-kit` and `mac-utils` copy their own plugins; `run-log` and `tmux-oneshot` copy no clone file, only their checkout's `bin/` and `ari_zshlib`. The test for any file: `grep -rn '<path under .config>' ~/dotfiles/.config/dotfiles/nix/pkgs`. A new file in the library goes on the `install` line of `pkgs/ari-zshlib/default.nix` and on the mirror's `watch` list in `~/dotfiles/.config/dotfiles/dev-repos`.
- **Libraries.** A bin sources the shared library as `"${ARI_ZSHLIB:-<live path>}/<file>"` and its own plugin as `"${ARI_PLUGINS:-${HOME}/.config/zsh/plugins}/<plugin>.zsh"`. `<live path>` is one of the three strings `liveDefaults` in `pkgs/ari-zshlib/default.nix` lists, spelled exactly: `${HOME}/.config/zsh/plugins`, `${HOME}/.claude/skills/ari-skill-shellscripts/lib`, `${HOME}/.config/bash/plugins`. The package's build rewrites those defaults to store paths with `ari_zshlib.pin [ "$out/bin/<bin>" … ]` and `ari_zshlib.pinPlugins [ "$out/bin/<bin>" … ]` (the plugin copies go in `$out/share/zsh/plugins`). **Any other spelling (`~/…`, `$HOME/…`, `${SKILLS_DIR}/…`, `${XDG_CONFIG_HOME:-…}`) is not rewritten, and the build does not fail**: the packaged bin keeps reading the live files.
- **`dotfiles-cli`.** `ARI_DOTFILES_SRC` names the editable sources (the edit verbs' targets and the tests); run from the store it defaults to `~/dotfiles/.config/dotfiles`. The job plugins (`dotfiles/jobs`) stay linked files. An edit to the CLI (`cmd/switch.zsh` included) runs from the store only after a **Switch**. **When the edit touches `cmd/switch.zsh`, `lib/` or `steps/`, run the switch from the clone: `~/dotfiles/.config/bin/dotfiles switch`; the `dotfiles` on PATH is the store's build from before the edit.** `dotfiles pull` prints that clone form itself when a pulled change touches the CLI, and `run: dotfiles switch` for any other path Nix places.

### Dev repos

`plugged`, `chrome-exoskeleton`, `run-log`, `tmux-oneshot` and `tunnel` are inputs of the shared flake (`github:AriSweedler/<name>`, `flake = false`), passed to its modules and to `pkgs/` as `devInputs`; they are not git submodules, and no flake URL carries `submodules=1`. `~/dotfiles/.config/dotfiles/dev-repos` lists each checkout, which the clone ignores. The `ari-zshlib` mirror (checkout `~/dotfiles/.config/ari-zshlib`, also ignored) is a `[mirror]` in that manifest, not an input: the shared flake builds `ari_zshlib` from the clone, `dotfiles push` exports its `lib/` into the mirror, and Ari's public repos take the mirror as their library (run-log's own flake does). **NEVER edit `lib/` in the mirror's checkout**; edit the clone's sources (**Ari's packages** › Copied sources). How the export runs: `/ari-dotfile--submodule`. Which repos, their layout, commits, pushes and the `flake.lock` bump `dotfiles push` makes: `/ari-dotfile--submodule` (the name predates the flake inputs); this skill never runs `dotfiles push`.

- **`dotfiles switch`** runs `nix flake lock --override-input dotfiles 'git+file://<clone>?dir=.config/dotfiles/nix&rev=<HEAD>'` plus `--override-input dotfiles/<input> 'git+file://<checkout>?rev=<HEAD>'` per checkout present: each dev repo builds from its checkout's HEAD commit, unpushed commits included; one not checked out builds from the shared `flake.lock`.
- **A trial build** (**Verify a module change**, **Build a worktree**) overrides only `dotfiles`, so it builds the dev repos at the shared lock's commits. **When the change touches `pkgs/plugged` or `pkgs/tunnel`, the `run-log` or `tmux-oneshot` package, or a module that reads `devInputs`, add the override the switch makes, for each checkout present**: `--override-input dotfiles/<input> "git+file://$HOME/dotfiles/.config/<input>?rev=$(git -C ~/dotfiles/.config/<input> rev-parse HEAD)"`. The `?rev=` keeps uncommitted checkout edits out, as the switch does.

### Modules

These `programs.*` modules in the shared flake write their configs into the store. A more specific tier (**/ari-dotfiles** › Tiers, by specificity) adds to one through the same option, e.g. `programs.starship.settings.kubernetes.disabled = false;` in the local `home.nix`; for tmux, `programs.tmux.extraConfig = lib.mkAfter "set -g status-position top";`, because the shared lines come after a plain definition and would win. **Tiers may set the same `settings` table**: sibling keys merge, and a leaf two tiers set to one value is fine. Specificity does not decide a conflict yet: Nix ranks no flake or import above another, and every plain definition has priority 100. Evaluation fails when two tiers give one leaf different values at equal priority (`has conflicting definition values`), or one sets a scalar where the other sets a table (`is not of type`). On a conflict, ask Ari which tier keeps the leaf; to let the more specific one win, use `lib.mkDefault` on that leaf in the less specific tier or `lib.mkForce` in the more specific one, only when he says so. `lib.mkDefault` on a whole table makes a more specific definition replace the table, not merge into it. A list both tiers set is concatenated, local first for starship and git, shared first for gh: use `lib.mkBefore`/`lib.mkAfter` when order matters, `lib.mkForce` to replace it. `programs.tmux.extraConfig` puts the local lines **before** the shared ones, so a repeated `set` in the local tier loses unless its definition uses `lib.mkAfter`.

| Module | Writes | After a switch | Notes |
|---|---|---|---|
| `git.nix` | `~/.config/git/config`, `~/.config/git/ignore` | nothing: read on each run | Includes `~/.local/share/git/config` last, for repos under `$HOME` only (`gitdir:~/`), so that file wins. It is the local tier's (**Kinds of file**), not Nix's. delta is a plain package with `core.pager = delta`, not `programs.delta`, whose integration pages only diff, log, show and blame. `~/.config/git/bin` (less `git-dotfiles`, a packaged bin), the hooks and `git/template` stay linked. |
| `tmux.nix` | `~/.config/tmux/tmux.conf` | `<Prefix>C-s` in each running server | Typed options, then `~/.config/dotfiles/nix/tmux/*.conf` in the order `tmux.nix` lists them, concatenated into `extraConfig`. typhon is pinned from GitHub (`AriSweedler/tmux-typhon`, `mkTmuxPlugin`) and runs last; no TPM. A working copy at `~/.local/share/tmux/local-plugins/tmux-typhon` loads instead of the pin. |
| `double-cd.nix` | `~/.config/double_cd/entries.json` | a new shell: `double_cd.zsh` reads it at load | `programs.doubleCd.entries.<name> = { dir; text; aliases; }`. The shared `tmp`, `desk`, `down` and `work` are `lib.mkDefault`: a local flake adds an entry, replaces one by name, or drops one with `null`. Assertions refuse a malformed or repeated name or alias, and the name `c` (`system` attribute only: `home-files` skips them); the plugin refuses a clash with a PATH command at load. `cc new` writes `~/.local/state/double_cd/entries.json`, outside Nix. |
| `starship.nix` | `~/.config/starship.toml` | nothing: the next prompt reads it | `~/.config/zsh/plugins/starship.zsh` runs `starship init`. |
| `gh.nix` | `~/.config/gh/config.yml` | nothing | `hosts.yml` stays gh's. `gitCredentialHelper` is off: git keeps osxkeychain. |
| `opencode.nix` | `~/.config/opencode/cli.json` | nothing: the TUI watches it | Keybinds, leader timing, tabs. One place for a binding: `dotfiles.opencode.keybinds.<command-id>`, the local tier adding its own; never in a plugin and never by hand in cli.json. Two healthchecks: `config.assertions` fails the system build when two of ours share a key or one binds the bare leader (`home-files` never evaluates them, so test with the `system` attribute), and the `opencode-showcmd` plugin reports, at startup and in `/keys`, a key of ours that the running keymap gives to another command — it reads ours out of cli.json, so there is no second list. | Store-placed because the CLI saves cli.json by writing a temp file and renaming it over the path, which replaces a bridge link with a real file, so `ctrl+p` → Open settings lasts only until the next switch. |

### Open work

Phases 1–5 landed (2026-11-07). The plan and its decisions are the Nix port epic in Ari's beads workspace `~/beads` (title "Mac feels like NixOS without replacing macOS …"); read it per `/ari-bead-driven-development`, and ask Ari when `~/beads` is missing.

- **Phase 6**: `dotfiles switch` landed, the bare repo is retired, and the steps Nix covers shrank (2026-11-10; **What Nix owns** › Harness steps).
- **Packages** (epic "Dotfiles as Nix packages: package what you run, link what you edit", same workspace): the packages, `dotfiles-cli`, the dev-repo inputs, `run-log`'s move to its own repo and the `ari-zshlib` mirror landed (2026-11-10); `tmux-oneshot`'s move to its own repo and the mirror's export by `dotfiles push` landed (2026-11-11). Decided against: moving bins out of skills.
- **Specificity wins** (Ari's intent, not built): a per-leaf priority helper in the shared `lib/`, giving shared leaves `lib.mkDefault` (1000), tag leaves `lib.mkOverride 900` and local leaves a plain definition (100), so the more specific leaf wins with no conflict. Per leaf, never per table, which would replace the table; with differing priorities a more specific list replaces the shared one instead of concatenating. Test it before any module uses it; until then **Modules**' conflict rule holds.

## Workflow

### Change a file

Take the first item that matches:

1. **A git setting for one machine only**: `git config --file ~/.local/share/git/config <key> <value>`. Live at once, no switch, repos under `$HOME` only; the file is the local tier's: commit it per item 9.
2. **A config a module writes** (**Modules**), or a file it reads (`~/dotfiles/.config/dotfiles/nix/tmux/*`): edit the module or that file, **Verify a module change**, commit in df per `/ari-dotfiles`, then **Switch**. A gh setting for one machine only goes in the local `home.nix` (`programs.gh.settings`).
3. **A packaged bin** or a file a package copies: **the edit is NOT live until a Switch — NEVER report it live, done or fixed before Switch step 4 passes.** Classify on the `$HOME` path: `readlink -f ~/.config/bin/<bin>` ends in `/nix/store/…-<pname>-<version>/bin/<bin>`. `readlink -f ~/dotfiles/…` always prints the clone path, so a packaged bin looks Linked if you classify from there. **Ari's packages** › Copied sources has the `grep` that finds a copied source. Edit the clone's copy, `~/dotfiles/<repo path>` (a bin's repo path is its `placed` entry in `ari-bins.nix`: `.config/bin/<bin>`, or `.config/git/bin/git-dotfiles`); a `run-log` or `tmux-oneshot` bin's source is that checkout's `bin/`, edited and committed per `/ari-dotfile--submodule-run-log` or `/ari-dotfile--submodule-tmux-oneshot`. Try it by running that clone copy directly, so its shebang picks the interpreter; a Swift bin runs only once built (the package `nix build`). Commit in df, then **Switch**. An edit to an `ari_zshlib` file reaches every packaged bin: name them to Ari before the commit. A build or `installCheckPhase` failure → handle it as **Switch** step 2's build errors. A new bin stays linked (item 6) unless Ari asks to package it (**Package a bin**).
4. **Anything else under `.config/dotfiles/nix`**, or a store-placed file's source (its source may be linked too, but what you edit is read only at a **Switch**): find the source with `readlink -f <file>` — the `$HOME` path, never the clone path — then, with `$LF` set (**Flakes**), `grep -rn '<path>' ~/dotfiles/.config/dotfiles/nix "$LF"` (grep the clones: `grep -r` skips the symlinks under `~/.config` and `~/.local`). A `home.file` path is relative to `$HOME`, an `xdg.configFile` path to `~/.config`: `~/.config/tmux/typhon.d` → `grep -rn 'tmux/typhon.d'` → `tmux.nix: xdg.configFile."tmux/typhon.d".source = ./tmux/typhon.d;`. Edit, commit in df, **Switch**.
5. **A zsh plugin added or removed, in either tier**: `.zshrc` sources only `~/.config/zsh/plugins.list.zsh`, which `zsh-plugins.nix` writes at a switch, so the plugin loads or stops loading only after **Switch** (an edit to a listed plugin is live in the next shell: item 7 or 9). A shared plugin is any `*.zsh` but `*.test.zsh` in `~/dotfiles/.config/zsh/plugins`: create or delete it there and commit in df. A local plugin in `~/.local/share/zsh/plugins`, and its untracked `<name>.secret.zsh`, loads only when the local flake's `home.nix` declares it under `dotfiles.zsh.plugins`; a key equal to a shared plugin's name replaces that plugin, so local keys take a `local-` prefix. A local flake that declares them from a name list takes the name there; one with no declaration gets the list:
   ```nix
   let pluginDir = "${config.home.homeDirectory}/.local/share/zsh/plugins"; zshPlugins = [ "foo" ]; in {
     dotfiles.zsh.plugins = lib.listToAttrs (lib.concatMap (n: [
       (lib.nameValuePair "local-${n}" "${pluginDir}/${n}.zsh")
       (lib.nameValuePair "local-${n}.secret" "${pluginDir}/${n}.secret.zsh")   # a missing file is skipped at shell start
     ]) zshPlugins);
   }
   ```
   Commit the plugin and the declaration in ldf per `/ari-dotfiles` (**Cutpoints**, zsh row). After **Switch**, check in a clean shell, which no inherited variable can fake, and check only what the plugin provides: a function → `env -i HOME=$HOME TERM=xterm-256color USER=$USER /bin/zsh -lic 'whence -w <fn>'` prints `<fn>: function` (removed: `<fn>: none`); a variable → `env -i HOME=$HOME TERM=xterm-256color USER=$USER /bin/zsh -lic 'print -r -- ${<VAR>-unset}'` prints the value (removed: `unset`).
6. **A new file**: create it at `~/dotfiles/<path>`, NEVER at `$HOME/<path>` (a switch moves that aside to `.before-nix`). Inside a whole directory (**The bridge**) it is live at once: commit, no switch; except a new skill directory, whose `~/.claude/skills/<name>` link comes at the next **Switch** (**What Nix owns** › Files). Elsewhere: commit, then **Switch**.
7. **Linked**, and not a file a package copies (item 3): edit it through `$HOME` or the clone; it is live at once, with no generation to roll back to. After editing a shell startup file, test a clean login: `env -i HOME=$HOME TERM=xterm-256color USER=$USER /bin/zsh -lic true 2>&1` printing nothing and exiting 0 is a pass; anything else → `git df checkout -- <file>`. Commit per `/ari-dotfiles`.
8. **The local flake** (**Flakes**): edit or create the file at `"$LF"/<file>`, **Switch**, then commit and push it in ldf per `/ari-dotfiles`. **A new file MUST be created and committed at its clone path, never under `~/.local`**: there it is a real file the `path:` flake never sees, and the import fails.
   ```
   BAD:  git ldf add ~/.local/share/dotfiles/nix/home.nix   → fatal: … is outside repository at '…/local-dotfiles'
   GOOD: git ldf add "$LF/home.nix"
   ```
9. **Local tier** (`readlink -f` ends in `~/local-dotfiles/…`): edit, create, commit and push it at its clone path per `/ari-dotfiles`, which also runs `ldf-link` for a new file (it links only committed files).
10. **Not managed** (nothing links it and no clone holds it): edit in place, commit nothing. A `~/.local` file is the local tier's (item 9), not this.

### Add a tool

Pick its place in this order, then edit, commit, **Switch**:

1. A GUI app → a cask, unless its built app passes `/usr/bin/codesign --verify --deep` (**What Nix owns** › GUI apps): then `home.packages`, or a pin module (**What Nix owns** › GUI apps) when it updates itself. A browser → a cask. A service or a tap's formula → `brews` or `casks`.
2. `grep -rn '/opt/homebrew/bin/<tool>' ~/dotfiles` finds a brew path the code needs → `brews`, with a comment saying why. A hit is not a need when the code first tries a Nix path or `command -v`: `for p in /etc/profiles/per-user/$USER/bin/tmux … /opt/homebrew/bin/tmux` is a fallback list, and the tool goes in `home.packages`.
3. `nix search nixpkgs#<tool>` finds it at the version Ari needs → `home.packages` (ripgrep). Older than he needs, or not in nixpkgs at all → `brews`, with the reason in a comment (`"tree-sitter" # nixpkgs lags (0.26 vs 0.27)`). A home-manager `programs.<tool>` option exists → still `home.packages`; moving its config from the bridge into a module is Ari's call.

Every machine wants it → the shared module; else the local one. Two candidates tie, or none matches → ask Ari, naming both; otherwise decide and say which of the three places you chose. One of Ari's own scripts is not a tool to declare: it is a linked file (**Change a file**, item 6), packaged only when Ari asks (**Package a bin**).

### Package a bin

**Only when Ari names the bin and asks for it to be packaged**: afterwards an edit to it is live only after a commit and a **Switch**. Otherwise it stays linked. NEVER package a skill's `bin/`: it stays a linked file (**Change a file**, item 7), live at once. `readlink -f ~/<repo path>` already ends in `/nix/store` → it is packaged: **Change a file**, item 3.

1. **Convert its source lines** to the forms in **Ari's packages** › Libraries, with `<live path>` spelled exactly:
   ```
   BEFORE: source "${ZDOTDIR:-${HOME}/.config/zsh}/plugins/open_link.zsh"
   AFTER:  source "${ARI_PLUGINS:-${HOME}/.config/zsh/plugins}/open_link.zsh"
   AFTER:  readonly LOG_LIB="${ARI_ZSHLIB:-${HOME}/.config/zsh/plugins}/log.zsh"
   BAD:    "${ARI_ZSHLIB:-${SKILLS_DIR}/ari-skill-shellscripts/lib}/logging.zsh"   ← never pinned
   ```
2. **Pick its package**: a `git-*` helper or `repo` → `git-kit`; a `run_log` helper → the run-log repo (`/ari-dotfile--submodule-run-log`), not `pkgs/`; any other small macOS utility → `mac-utils`; otherwise a new `pkgs/<pkg>/default.nix`, copied from `pkgs/notes/default.nix` (the smallest; no plugin) or `pkgs/git-kit/default.nix` (a bin with its own plugin):
   - `dontUnpack = true`, and read `${src}/.config/…` in place: the unpacker skips dot directories.
   - `install -Dm755 -t $out/bin`, then `patchShebangs $out/bin`.
   - `${ari_zshlib.pin [ "$out/bin/<bin>" ]}`, and `${ari_zshlib.pinPlugins [ "$out/bin/<bin>" ]}` with the plugin installed to `$out/share/zsh/plugins`.
   - **Every package MUST ship the live-path grep**, whether or not the file you copied has one (`pkgs/notes` does not; `pkgs/mac-utils` does): a `doInstallCheck` whose `installCheckPhase` runs the bin with `HOME=$TMPDIR` and fails on a live path the pin missed: `if grep -lE '\.config/(zsh|bash)/plugins/|ari-skill-shellscripts/lib' $out/bin/<bin>; then exit 1; fi`. A misspelled live path is not a build error: the bin keeps reading the live file, the edit looks live, and the packaging does nothing. A check that makes a git commit first exports `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME` and `GIT_COMMITTER_EMAIL`, as `pkgs/notes` does: the sandbox has no identity, and the commit fails `Author identity unknown`.
   - Swift: compile at build time with `swiftc` (`pkgs/mac-utils`); `swiftc` reads a file without the `.swift` suffix as an object file, so `cp` it to `<bin>.swift` first.
3. **Add it** to `pkgs/default.nix` (a new package) and to `placed` in `ari-bins.nix` (repo paths, no `~/`), never to `home.packages` — unless it has no repo path to place at and must be on PATH, the way `plugged` is: then `home.packages` and no `placed`:
   ```nix
   foo = pkgs.callPackage ./foo { inherit src; inherit (self) ari_zshlib; };   # pkgs/default.nix
   foo = [ ".config/bin/foo" ];                                               # ari-bins.nix, placed
   ```
4. **`git -C ~/dotfiles add`** the new files (Rules), then build the package alone with the `nix build` in **Ari's packages**. Then run the `H=$(nix build … home-files)` line from **Verify a module change** in the same Bash call as the check — `$H` does not cross Bash calls — and check `readlink $H/<repo path>` names `…-<pname>-<version>/bin/<bin>`; **do not commit until it does**. A build or `installCheckPhase` failure → handle it as **Switch** step 2's build errors.
5. Commit in df per `/ari-dotfiles`, then **Switch**; `readlink -f ~/<repo path>` then ends in the package's store path. Then `/ari-skill-update ari-dotfiles-nix` adds the bin to **Ari's packages** (Rules).

### Verify a module change

**Run it on every edit under item 2 of Change a file, before the commit.** It builds the clone's working tree (tracked files, uncommitted edits included) with `--override-input`, because the local `flake.lock` still pins the old shared commit until `dotfiles switch --build` moves it; a build without the override compares the running config with itself. Run it as one Bash call, from `~` so git's `gitdir:~/` include resolves: `$H` does not cross Bash calls.

```zsh
[[ "$(command -v bash)" == /etc/profiles/* ]] || export PATH=/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH; cd ~
LF=~/.local/share/dotfiles/nix/flake.nix; [[ -e $LF ]] && LF=${LF:A:h} || { echo 'no local flake: ~/.local is not linked (/ari-dotfiles, ldf-link)'; exit 1; }
H=$(nix build --no-link --print-out-paths --no-write-lock-file --override-input dotfiles "git+file://$HOME/dotfiles?dir=.config/dotfiles/nix" "path:$LF#darwinConfigurations.<host>.config.home-manager.users.$USER.home-files") && [[ -d $H ]] || exit 1
diff <(git config --global --list --includes) <(GIT_CONFIG_GLOBAL=$H/.config/git/config git config --global --list --includes)
diff ~/.config/git/ignore $H/.config/git/ignore
tmux -L nixold kill-server 2>/dev/null; tmux -L nixtest kill-server 2>/dev/null
tmux -L nixold -f ~/.config/tmux/tmux.conf new-session -d; tmux -L nixtest -f $H/.config/tmux/tmux.conf new-session -d
diff <(tmux -L nixold show -g; tmux -L nixold show -gw) <(tmux -L nixtest show -g; tmux -L nixtest show -gw)
tmux -L nixold kill-server; tmux -L nixtest kill-server
diff ~/.config/starship.toml $H/.config/starship.toml; diff ~/.config/gh/config.yml $H/.config/gh/config.yml
diff ~/.config/opencode/cli.json $H/.config/opencode/cli.json
```

- The script diffs six configs: `git/config`, `git/ignore`, tmux's options, `starship.toml`, `gh/config.yml`, `opencode/cli.json`. A module config it does not diff (`nvim`, `karabiner`, `zsh-plugins`, `tmuxinator`, `tmux-oneshot`, `double-cd`: `jq . $H/.config/double_cd/entries.json`) is verified by that file's own check, and the empty-diff rule below does not apply to it.
- The two test servers keep a running server's runtime `set`s out of the tmux diff; `show -gw` adds the window options tmux 3.8 moved.
- A diff line that changes only quoting, indentation or the position of a line is formatting: ignore it. Anything that adds, removes or changes a key or value is not formatting.
- **A harness failure is not a difference**: `diff` exits 2 when a side cannot be read, and `git config` exits 128 when `$H` lacks the file. Report it verbatim and stop; the build is unverified, not wrong.
- **The build fails** → handle it as Switch step 2's errors do.
- **Every diffed config is empty, but the change touches one of them** → `$H` is not your edit (a file not `git add`ed, the wrong flake): stop; do not report it verified.
- **A difference the change did not intend** → NEVER switch: fix the source and verify again. A fix attempt is one edit plus one re-run of the build; after the second failed attempt, stop and show Ari the error, the two edits and the diff.
- **Only intended differences** → carry them, one line each, into Switch step 3's preview.

### Switch

1. **Check the clone and each dev-repo checkout** (`dotfiles switch` warns only about the nix directory; the clone's status never shows the checkouts):
   ```zsh
   git -C ~/dotfiles status --porcelain
   for d in ${(f)"$(git config -f ~/dotfiles/.config/dotfiles/dev-repos --get-regexp '^repo\..*\.path$' | cut -d' ' -f2)"}; do [[ -d ~/dotfiles/$d/.git ]] && git -C ~/dotfiles/$d status --porcelain | sed "s|^|$d: |"; done
   ```
   - **Default: commit it** per `/ari-dotfiles`. An untracked (`??`) or staged new file, a modified tracked file under `.config/dotfiles/nix`, and a path **The bridge** skips are all absent from this switch; a packaged bin, a copied source (**Change a file**, item 3) or a dev-repo checkout edit keeps running the old code (a checkout per `/ari-dotfile--submodule`).
   - Leave one out only when Ari already said so in this session, and print `left out: <path>` in the preview. Never leave out a packaged bin, a copied source or a dev-repo checkout edit without his word.
   - Any other modified tracked file is live already.
2. **Always build before switching**: `dotfiles switch --build`. It prints one `/nix/store/…-darwin-system-…` path; record it and `git -C ~/dotfiles rev-parse HEAD`.
   - **`--build` is not read-only and it is not the end of Switch.** When the lock moved it commits `nix: lock the shared flake at <rev>` in ldf and pushes it to ldf's remote: say that line in the preview. Steps 3 and 4 follow in this same turn. **NEVER end a turn with a built path and a `dotfiles switch` handed to Ari**: a build path is not a switched machine.
   - **Before the first build of a session, or whenever the clone or the local flake is new to you**, run `dotfiles switch --dry-run` first: it names the host, the clone, the lock and every `--override-input` the switch will use, and changes nothing.
   - **It warns `uncommitted under the nix directory`** → stop: commit those paths, rebuild. NEVER switch a build made with that warning.
   - **Exit 64** → a precondition: no clone, no local flake, or not one host. `0 hosts` can hide an evaluation error: the listing in **Flakes** shows it. Several hosts → ask Ari which one to build, and prefix every later `dotfiles` call with `ARI_DOTFILES_NIX_HOST=<host>`.
   - **`unrelated staged changes`** in ldf → commit or unstage them per `/ari-dotfiles`.
   - **A fetch or substitute error** → say the machine is offline, and stop.
   - **An evaluation or build error** → show the first error with its file:line, fix the source, commit, rebuild. After two failed fix attempts (**Verify a module change** defines one), stop and show Ari the error and what you tried.
   - **The path equals `readlink /run/current-system`** → nothing changed: say so and skip steps 3 and 4. When a change was intended, that instead means the change is not in the build (uncommitted, untracked, bridge-skipped, the wrong flake): do not report success; run **Verify a module change**'s diagnosis and name the reason. Exception: a re-run for Capso's check (**Debug a Capso report**; **Install and first switch**, step 4) skips only the preview and runs step 4, because `dotfiles switch` runs the activation even when the build is unchanged.
3. **Preview**, in one message, then go on to step 4 unless it asks Ari something:
   - `nvd diff /run/current-system <path>`.
   - **Module configs**, when the build changes a module (**Modules**): the intended differences **Verify a module change** found, one line each; not yet run → run it now. No module changed → omit the line.
   - The source diff: the df commits after the running system's lock rev, the newest `nix: lock the shared flake at <rev>` in `git ldf log --format=%s -- "$LF/flake.lock"` older than this build's, plus local-flake edits, plus each checkout's `git -C ~/dotfiles/<path> log --oneline <its rev in the running lock>..HEAD`, marking commits not yet on its upstream; none → `no dev-repo changes`.
   - **Brew removals, which a rollback does not undo**: `export HOMEBREW_NO_AUTO_UPDATE=1; B=<path>/etc/dotfiles/Brewfile; comm -23 <(brew leaves --installed-on-request | sed 's|.*/||' | sort) <(brew bundle list --formula --file=$B | sed 's|.*/||' | sort); comm -23 <(brew list --cask -1 | sort) <(brew bundle list --cask --file=$B | sed 's|.*/||' | sort)`; both sides strip the tap prefix, which `brew leaves` prints (`owner/tap/name`). Each name printed is uninstalled by the switch: ask Ari, per name, to declare it (**Add a tool**, then rebuild) or let it go. None → say `no brew removals`. **If either side fails (a non-zero `brew`, a missing `$B`), `comm` prints nothing: report `could not compute the brew removals: <error>` and hold the switch; never report `none`.**
   - **A tool leaving brew** (a `brews` entry removed, the tool now from `home.packages` or a `programs.*` module): `grep -rn '<tool>' ~/dotfiles/.config/zsh ~/dotfiles/.zshenv | grep -E 'init|eval|/opt/homebrew'`; name each match. Tell Ari to `exec zsh` in every open pane afterwards (or re-run that init, e.g. `eval "$(starship init zsh)"`), and to restart a Claude session started before it with `claude --continue`: each keeps the old `/opt/homebrew/bin` path.
   - Print the preview in this order, one labelled line each: `Switch: <path> (df <sha>)`, `Packages: + <added>, − <removed>`, `Module configs: <one line each | none>`, `Source: <df commits, ldf lock commits, dev-repo commits | no dev-repo changes>`, `Brew removals: <names | no brew removals>`, `Reload: <app + action | none>`.
4. **Claude**: `dotfiles switch`, with the Nix PATH prefix (Rules), never a raw `sudo darwin-rebuild`. Run it before handing anything over: only when this run is refused by the harness, or sudo asks for a password, hand Ari the same `dotfiles switch` per `/ari-driving` and read his result the same way; the permission rule that allows it is Ari's to add, NEVER edit Claude's settings for it. Read the result:
   - **The output holds `ldf-link: ~/.local not fully assembled`** → the system switched but `~/.local` is not fully linked: say so, run `ldf-link` (a dry run), and settle each line it names per `/ari-dotfiles` before you report done.
   - **The output holds a `capso:` line** → `OK` means this run turned off macOS' own ⌘⇧4: tell Ari. `WARNING` or `ERROR` → the switch succeeded, but Capso's check did not pass: **Debug a Capso report**. No line means the check passed and changed nothing.
   - **The output holds an `app-signatures:` line** → for Capso, **Debug a Capso report**; for any other app, the switch succeeded, but macOS silently denies that app's privacy grants: name the app to Ari and propose moving it to a cask (**Add a tool**) as its own change.
   - Exit 0 and `readlink /run/current-system` equals the built path → check the change itself is live, by kind: a script bin → `grep -F '<the line you changed>' "$(readlink -f ~/<repo path>)"`; a compiled bin → `readlink -f ~/<repo path>` names the new `…-<pname>-<version>` and the bin answers its own check (`--version`, or the package's `installCheckPhase`), never a grep of a binary; a module's config → `diff` the live path against the `$H` path from **Verify**; `capso.nix` → `~/.local/state/dotfiles/capso/last.log` starts with `OK` and its `time:` is this switch's, then Ari quits and reopens Capso; a new skill → `readlink ~/.claude/skills/<name>`; a new tool → `command -v <tool>`. A miss → **Troubleshooting**; NEVER report it live unchecked. Then tell Ari: shell config changed → a new shell; a module's config → its **After a switch** cell in **Modules**; another app's config → the app and the action, e.g. `restart Karabiner-Elements`.
   - Exit 0, another path → HEAD moved since the build: show `nvd diff <built path> /run/current-system` and `git -C ~/dotfiles log --oneline <recorded rev>..HEAD`, the part he did not preview.
   - Non-zero → read the last `[ERROR]` line first: when it carries `fix='…'`, do exactly that and quote it, because the flake is not implicated (a pre-push hook, a rejected lock commit, a dead daemon). Otherwise show the first error and route it: **Troubleshooting**, or offer **Roll back**. NEVER re-run the same switch unchanged.
   - Sudo refused or cancelled → nothing activated; say so.

**A NixOS host** builds the shared tier from GitHub as an input of its own flake, so `dotfiles switch` run on it refuses and names the command that deploys it: `dotfiles switch --remote <remote> [--execute]`, run on this Mac, by the recipe the local tier keeps at `$ARI_DOTFILES_REMOTES_DIR/<remote>` (default `~/.local/share/dotfiles/remotes/<remote>`). Without `--execute` it is a dry run, and its banner says so. It refuses while the shared tier has unpushed commits: `dotfiles push` is Ari's (`/ari-dotfiles`), and comes first. Claude runs the dry run freely. `--execute` only when Ari asked for the change on that host in this session: show him the dry run's banner and step list, then ask before running it; it commits and pushes the host flake's lock. The recipe's keys and the steps it runs: `dotfiles switch --help`.

### Roll back

**A rollback reverts the system** (packages, `/etc`, defaults, launchd), **never a linked file**: a broken linked file is fixed in the clone (`git df checkout`, or edit and commit). Claude reads the generations with no sudo:

```zsh
cur=$(readlink /nix/var/nix/profiles/system)                                      # system-<N>-link
prev=$(ls -d /nix/var/nix/profiles/system-*-link | sed 's|.*/||' | sort -V | tail -2 | head -1)
nvd diff "/nix/var/nix/profiles/$prev" "/nix/var/nix/profiles/$cur"
```

`sort -V`, because the glob sorts lexically (`system-10-link` before `system-2-link`), and never a hardcoded pair: old generations stay on disk, so a literal `system-8-link`/`system-9-link` diff succeeds with a real but irrelevant change set. Show that diff, then ask Ari which generation to keep; do not pick for him:

- **Roll back** (Ari): `sudo /run/current-system/sw/bin/darwin-rebuild switch --rollback`. Then fix or revert the source and commit it before the next **Switch**, or the next build rebuilds the broken system.
- **Debug first**: Claude reads the source and the diff; Ari runs `sudo darwin-rebuild --list-generations` only when dates matter.

One generation only → nothing to roll back to: offer to fix forward, with the error and the smallest source fix. Mention **Uninstall** only when Ari says he wants Nix gone, and list what it removes first.

### Debug a Capso report

For `~/Desktop/capso-cmd-shift-4-warning.log`, a `capso:` warning in a switch's output, or a ⌘⇧4 that does the wrong thing. A report holds the result line, the first problem, the time, the macOS version, the script's store path, the shortcuts before and after, and one `ok` or `FAIL` line per check with what it wanted and got.

**NEVER write `com.apple.symbolichotkeys` by hand, and NEVER weaken or remove a check to make a report pass**: macOS' own ⌘⇧4 may go off only when Capso is ready to answer it.

1. **Read the report** Ari gave, else the Desktop one, then `last.log` and the end of `history.log` in `~/.local/state/dotfiles/capso` (no `history.log` means no run has failed or changed anything). A failed report looks like this, shortened:
   ```
   WARNING: macOS' own ⌘⇧4 not checked, left as it is
   first problem: Screen Recording permission (2 is allowed): could not check it; give this terminal Full Disk Access, then run dotfiles switch
   script:  /nix/store/…-capso-take-cmd-shift-4
     before: 30=unset 31=unset
   ok    Capso's version: 1.4.5
   FAIL  Screen Recording permission (2 is allowed): wanted 2, got a failed read: Error: unable to open database …
         fix: could not check it; give this terminal Full Disk Access, then run dotfiles switch
   ```
   - `last.log` has a later `time:` than the report and starts with `OK` → the problem is already fixed; say what it was.
   - The switch printed `warning: capso: could not write <path>` → that file is missing or from an older run: use the other one, and fix the path's permissions too.
   - **`after:` shows `30=false` and a check failed → tell Ari first**: macOS' own ⌘⇧4 is off from an earlier run, so ⌘⇧4 may do nothing until this is fixed. He can turn it on himself (**What Nix owns** › Capso).
2. **Compare the script that wrote it with the one HEAD builds**, because a report may come from an older script. Read the path on the report's `script:` line, then build HEAD's in one Bash call (`<host>`: **Flakes**):
   ```zsh
   [[ "$(command -v bash)" == /etc/profiles/* ]] || export PATH=/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH
   LF=~/.local/share/dotfiles/nix/flake.nix; [[ -e $LF ]] && LF=${LF:A:h} || { echo 'no local flake: ~/.local is not linked (/ari-dotfiles, ldf-link)'; exit 1; }
   A=$(nix build --no-link --print-out-paths --no-write-lock-file --override-input dotfiles "git+file://$HOME/dotfiles?dir=.config/dotfiles/nix&rev=$(git -C ~/dotfiles rev-parse HEAD)" "path:$LF#darwinConfigurations.<host>.config.home-manager.users.$USER.home.activationPackage") || exit 1
   grep -o '/nix/store/[^ ]*-capso-take-cmd-shift-4' $A/activate   # HEAD's script
   nix-store -qR $A | grep -E -- '-capso-[0-9.]+$'                 # HEAD's Capso package
   ```
   - Same path → the report describes the current code.
   - Another path → `diff` the two scripts. Only store paths differ → the same code. A check, a wanted value or a fix differs → in step 3, compare the live value with what HEAD's script wants, and tell Ari what changed.
   - The report's script is gone (garbage-collected) → read `capso.nix` as of the report's time: `git -C ~/dotfiles log -1 --format=%h --before='<time>' -- .config/dotfiles/nix/capso.nix`, then `git -C ~/dotfiles show <sha>:.config/dotfiles/nix/capso.nix`.
3. **Read the live value again for each `FAIL` line**, not only the first problem, and name the cause and the fix. `<app>` is `~/Applications/Home Manager Apps/Capso.app`.

   | Check | Live value | Cause → fix |
   |---|---|---|
   | `Capso's version` | `/usr/bin/defaults read "$HOME/Applications/Home Manager Apps/Capso.app/Contents/Info" CFBundleShortVersionString` | No app there: it was not copied → read the switch's `copyApps` output. Another version: the copy is not the pin's (a self-update, or a copy that failed) → Ari quits Capso, then **Run it again** |
   | `Capso's code signature` | `/usr/bin/codesign --verify --deep` on `<app>`, then on `Applications/Capso.app` in HEAD's Capso package (step 2) | `No such file`: the app is missing, as in the row above. Only `<app>` fails: the copy was changed → **Run it again** copies it again. Both fail: the package is broken → check that `capso.nix` still has `dontFixup = true` and that the pin is a signed release |
   | `setting <key>` | `/usr/bin/defaults read com.awesomemacapps.capso <key>` (the order of the JSON's keys does not matter) | The switch writes it just before the check, so a miss means the write failed (read the switch's output) or a running Capso wrote its own value back → Ari quits Capso, **Run it again**, Ari reopens it |
   | `Screen Recording permission (2 is allowed)`, got a number or nothing | `/usr/bin/sqlite3 -readonly "/Library/Application Support/com.apple.TCC/TCC.db" "select auth_value from access where service = 'kTCCServiceScreenCapture' and client = 'com.awesomemacapps.capso'"` | Not `2`: not granted → Ari opens Capso and grants it in System Settings > Privacy & Security |
   | `Screen Recording permission (2 is allowed)`, got `a failed read: <error>` | The same query | Not checked, which is not "not granted": the app that ran the switch lacks Full Disk Access → Ari grants it and restarts that app (a Claude session in it resumes with `claude --continue`) |
   | `macOS shortcut <id> turned off` (the result is `ERROR`) | `/usr/bin/defaults export com.apple.symbolichotkeys - \| /usr/bin/plutil -extract AppleSymbolicHotKeys.<id>.enabled raw -o - -` | The write did not take: the `fix:` line quotes the error, not a fix → fix the script's `off` function or the `macShortcuts` entry in `capso.nix` |

   - **No `FAIL` line, yet ⌘⇧4 does the wrong thing**: nothing happens → Capso is not running: Ari opens it. macOS takes the screenshot → read entry 30 as in the last row: `false` means the running session has not loaded the change (Ari logs out and in); anything else means it was turned back on, and **Run it again** turns it off.
   - **The live value is right and the check still fails** → the check reads it wrongly, e.g. after a macOS or Capso update: fix how `capso.nix` reads it, never what it requires.
   - Granting a permission in System Settings is Ari's: name the app and the pane.
4. **Run it again** once the cause is fixed. If the fix edited `capso.nix`, commit it in df per `/ari-dotfiles` first; a grant, or quitting Capso, needs no commit. Then **Switch**, even when the build equals the running system. It is fixed when `last.log` has this run's `time:` and starts with `OK`, and the Desktop file is gone; never delete that file by hand. Otherwise start again at step 1 with the new report; after two failed fixes, stop and show Ari the report and what you tried.

### Build a worktree

A trial build of shared changes in a git worktree of the clone, without committing them on `main`. **NEVER switch from it**: a switch builds the clone's HEAD, so merge to `main`, then **Switch**.

1. `git -C <worktree> add` every new file: a `git+file:` input sees only tracked files (uncommitted edits to them included).
2. Build:
   ```zsh
   LF=~/.local/share/dotfiles/nix/flake.nix; [[ -e $LF ]] && LF=${LF:A:h} || { echo 'no local flake: ~/.local is not linked (/ari-dotfiles, ldf-link)'; exit 1; }
   nix build "path:$LF#darwinConfigurations.<host>.system" --override-input dotfiles 'git+file://<worktree>?dir=.config/dotfiles/nix' --no-write-lock-file --no-link --print-out-paths
   ```
   For **Verify a module change** on the worktree, use its build with `$HOME/dotfiles` replaced by `<worktree>`. Nix rejects the worktree URL → stop and show the error; do not commit to `main` to get around it.

## Install and first switch

Claude runs step 1 and the **Switch** in step 4; every other step is Ari's, handed per `/ari-driving`.

1. **Check for leftovers**, only when `/run/current-system` does not exist (else Nix is installed: **Switch**): `grep -s -n -i nix /etc/bashrc /etc/zshrc /etc/zshenv; print -l /etc/*.backup-before-nix(N); grep -s nix /etc/fstab`. Nothing printed is clean. Hand Ari a command per hit: a Nix block in a shell file, a `*.backup-before-nix` file to restore, a `/nix` fstab line (`sudo vifs`). Leave the `nixbld` users and group (UID 351+, GID 350): the installer reuses them.
2. **Install (Ari)** upstream Nix with NixOS's installer, not Determinate's (it installs Determinate Nix): `curl -sSfL -o /tmp/nix-installer https://artifacts.nixos.org/nix-installer && sh /tmp/nix-installer install --enable-flakes`. Check with `/bin/zsh -lic 'nix --version'`.
3. **First switch (Ari)**. It needs the clone at `~/dotfiles` and the local flake, whose `flake.nix` names `$USER` in `user` and the clone's URL: `~/local-dotfiles/local/<machine>/share/dotfiles/nix` in the ldf clone (`/ari-dotfiles` § Bootstrapping a machine), which this switch's activation links into `~/.local`. `dotfiles switch` works from the second switch on; the first is `sudo nix --extra-experimental-features 'nix-command flakes' run nix-darwin/master#darwin-rebuild -- switch --flake <that directory>#<host>` (**Flakes**). nix-darwin refuses unknown `/etc` files: hand Ari `sudo mv /etc/<name> /etc/<name>.before-nix-darwin` for each it names, then the switch again.
4. **Capso, on a Mac (Ari)**: open Capso and grant it Screen Recording; then Claude runs **Switch** again, and only then does macOS' own ⌘⇧4 go off (**What Nix owns** › Capso). The first switch leaves a warning report on the Desktop: that is expected, not a case for **Debug a Capso report**.

## Uninstall

Ari, in order: restore each `/etc/*.before-nix-darwin`; `sudo nix --extra-experimental-features 'nix-command flakes' run nix-darwin#darwin-uninstaller`; then `sudo /nix/nix-installer uninstall`, which refuses while nix-darwin is installed. List what each step removes before handing it over. macOS' own ⌘⇧4 and ⌃⌘⇧4 stay off: Ari turns them on in System Settings > Keyboard > Keyboard Shortcuts > Screenshots.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Editing a file fails: read-only | It is store-placed | **Change a file**, items 2–4 |
| An edit to a bin, or to a library or plugin it reads, has no effect | The bin is packaged, or the file is one a package copies: the bin runs the store copy from the last switch | **Change a file**, item 3 |
| The `dotfiles_jobs` step fails `not_installed` or `not_loaded` | The launchd job is nix-darwin's | **Switch**; `dotfiles jobs install` does not install it |
| A build fails in `karabiner.nix` (a JSON parse error or an assertion) | `karabiner.json` is not a valid JSON object | Re-bake it (`~/dotfiles/.config/karabiner/bin/bake`), commit, rebuild |
| `git config --global` fails (`could not lock config file …/.config/git/config`), or `gh config set` / `gh alias set` fails | A module writes that config into the store | **Change a file**, items 1–2 |
| `git maintenance register` fails to write the config | It writes the global config by default | `git maintenance register --config-file ~/.local/share/git/config` |
| A public repo's flake, updated right after a push to one of its inputs, locks the older commit (run-log's `ari-zshlib` lock did) | Nix caches a GitHub ref for an hour | In that repo, `nix flake update <input> --refresh` |
| A zsh plugin, or its `*.secret.zsh`, does not load in a new shell | `.zshrc` sources only the switched list; a local plugin is on it only when the local flake declares it | **Change a file**, item 5 |
| A shared edit or a new clone file has no effect after a switch | Not committed when the switch locked HEAD | Commit per `/ari-dotfiles`, then **Switch** |
| A `<file>.before-nix` appears in `$HOME` | A file stood where the bridge links; home-manager moved it aside | Show Ari `diff <file>.before-nix ~/dotfiles/<path>`; move into the clone only what he approves, and delete the backup only after he says so |
| A switch fails: a file would be clobbered by backing it up | `<file>.before-nix` already exists | Resolve the old backup as above, then **Switch** |
| A switch prints `Homebrew bundle: nothing changed since the last bundle; skipped`, yet a declared formula or cask is missing | The stamp matched | Ari: `sudo rm /var/db/dotfiles-brew-bundle.stamp`; then Claude runs **Switch** |
| `nix` not found, or `env bash` is 3.2, in a Claude session started before the switch | Its env predates the switch, and `__NIX_DARWIN_SET_ENVIRONMENT_DONE=1` makes `/etc/zshenv` skip Nix setup | The PATH prefix (Rules); test a clean login with `env -i HOME=$HOME TERM=xterm-256color USER=$USER /bin/zsh -lic 'command -v nix'`; Ari restarts the session with `claude --continue` |
| `zsh: no such file or directory: /opt/homebrew/bin/starship` on every prompt | A switch moved starship out of brew; `starship init zsh` baked brew's path into the shell's hooks | `exec zsh` in that pane, or `eval "$(starship init zsh)"` |
| A switch prints `ldf-link: ~/.local not fully assembled` | ldf-link exited 1: a refused real file, a path two tags hold, or no clone, `machines` file or `machines` line for this machine | Run `ldf-link` (a dry run) and settle each line per `/ari-dotfiles`; then `ldf-link --execute` |
| A privacy permission (Screen Recording, Accessibility, Camera, Microphone) is on in System Settings, yet macOS denies the app | The app's code signature is broken: `/usr/bin/codesign --verify --deep <App>.app` fails (a switch prints `app-signatures:` for a Nix app) | Capso: **Debug a Capso report**. Any other app: move it to a cask (**Add a tool**), **Switch**, then check the permission in System Settings |
| `~/Desktop/capso-cmd-shift-4-warning.log` appears, a switch prints `capso: WARNING` or `capso: ERROR`, or ⌘⇧4 does the wrong thing | Capso's check failed or could not be made, so macOS' own ⌘⇧4 was left as it was; or turning it off failed | **Debug a Capso report** |
| A Capso shortcut edited in `capso.nix` has no effect after a switch | Capso loads its shortcuts when it starts | Ari quits and reopens Capso |
| `--list-generations`: `opening lock file "/nix/var/nix/profiles/system.lock": Permission denied` | It needs root | Ari runs it with sudo, or Claude reads the profile links (**Roll back**) |
