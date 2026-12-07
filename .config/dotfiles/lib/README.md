# dotfiles

The program behind `~/.config/bin/dotfiles`, which is only the entrypoint: it sources every
`lib/*.zsh` (the kernel) and `cmd/*.zsh` (the verbs) and calls `main`. Three directories, three
rules:

| Directory | Holds | To add one |
|---|---|---|
| `lib/` | the kernel: `env.zsh` (constants, seams, flags), `logging.zsh`, `run.zsh` (is_dry_run, run_mut, timed, with_timeout, need_lib), `verdict.zsh`, `lock.zsh`, `notify.zsh`, `tiers.zsh` (repo_git, tier::commit), `steps.zsh` (the registry and the one runner), `watch.zsh` (step::watches: which paths each step reads), `cache.zsh` (cache::check: a verdict reused while its inputs' fingerprint holds), `ui.zsh` (how fancy human output is: spinners, colour, boxes, tables), `cli.zsh` (the cli library, `~/.config/zsh/lib/cli`, set up for dotfiles: its `verb.zsh` declares a verb once, its help and its flag parser; `kind.zsh` the type of one value on the command line, and where its values come from; `spec.zsh` the declarations as data and the linter the completion is compiled behind; `emit.zsh` the compiler; plus dotfiles' own `globals` lint rule; any other zsh program may use the same library), `edit.zsh` (one `$EDITOR` session: the check on save, the re-edit, drafts), `plan.zsh` (one `--edit` plan-file shape), `machine_name.zsh` (this machine's everyday name: read, validate, write, a random default), `dispatch.zsh` (main, help, routing `VERB edit`) | a module is one concern; a new global belongs in `env.zsh` |
| `cmd/` | one verb per file: a declaration at the top (`verb::define`, `verb::usage`, `verb::about`, `verb::sub`, `verb::flag`, `verb::arg`, `verb::env`, `verb::edit`; see the cli library's `verb.zsh`; a value is named by its kind from `cmd/kinds.zsh`, and in a verb with a subcommand or an edit every flag says `--for` which take it), from which `dotfiles VERB --help` is printed, then `cmd_<verb>`, which parses with `verb::parse VERB "$@"` (it accepts exactly the declared flags, so none goes undocumented). `verb::edit VERB HANDLER` makes `dotfiles VERB edit …` and `VERB --edit …` reach HANDLER; every verb has one, or `verb::edit VERB --none "<why>"`. An edit is built from `edit::session` (and `edit::draft` + `edit::install` for a live file), a plan file from `plan.zsh` | `dotfiles help --edit VERB` writes the declaration stub into `cmd/VERB.zsh`; the `test_steps_docs` suite fails a verb whose declaration is not whole or that parses a flag outside `verb::parse`, any finding of `dotfiles completion lint`, and a `zsh/completions/_dotfiles` that is not what `dotfiles completion write` compiles |
| `steps/` | one step per file: line 1 `# step <name> — <summary>`, then `step::declare <name> [--group repo\|brew\|tools] [--needs a,b] [--tools t] --desc D [--apply "<what the apply changes>"] [--abort]` (`--apply` exactly when `apply::<name>` exists), then `step::watches <name> <glob>..` (`watch.zsh`: the paths under `$HOME` whose change means the step may need to run; `dotfiles pull` names those steps, after the `dotfiles switch` it names for a path in `WATCH_SWITCH_GLOBS` or one the store places) or `step::watches <name> --none "<why it reads no repo file>"`, then `check::<name>` (pure, one verdict line on stdout) and optionally `apply::<name>` (mutates only through `run_mut`). A vertical's subunits (job plugins, snippets, …) must be documented, and its step fails, by hand only (`verdict fail … -m`), naming the edit that fixes one that is not | `dotfiles steps edit <name> --new`; `steps::load` validates the registry and orders it by group, then --needs, then name; a step that is not documented never stops a load: it fails the `test_steps_docs` suite |

Domain libraries load on demand with `need_lib`: `cmd/verify/report.zsh` (the weekly report), `cmd/run/edit.zsh` (the plans of init, apply
and healthcheck --edit), and each verb's `cmd/<verb>/edit.zsh`. Every `--edit` plan's line 1 is
`# dotfiles-plan: KIND · actions: …`, which Neovim's `dotfilesplan` filetype reads to highlight any
plan, including one added later. Every check and apply runs in a fresh
`zsh -f` (no `~/.zshenv`) that sources `lib/` and the step's file, so only exported environment
reaches a step (`ARI_DOTFILES_DRY_RUN`, `ARI_DOTFILES_MODE`, `STEP`, `RUN_DIR`, the
`ARI_DOTFILES_*` seams). In check mode the checks of a group run side by side, their runner log
lines buffered and replayed in run order, so a run reads as a serial one; a step that uses brew
runs alone, needs are waited for, and setup mode or `ARI_DOTFILES_SERIAL=1` runs one at a time.

Rules that keep the entrypoint trivial:

- **Modules are independent at source time.** A module defines functions, and nothing else runs
  when it is sourced, so a test can source one alone and no file name carries a number to force
  an order. `env.zsh` sets constants from `$HOME` and the environment only; `logging.zsh` loads
  the shared log lib by a path it derives from the checkout.
- **Functions call across modules freely at run time**; by then everything is loaded.
- **A file sourced from inside a function declares its globals with `typeset -g`**: `need_lib`
  sources the domain libraries from a function, where a bare `readonly X=` would be local.
- **Predicates are `is_*`**: `is_dry_run`, `is_repo_present`, `tier::is_no_push`, `step::is_fixable`.
- **gum only through `ui.zsh`.** `ui::is_fancy` decides once per process (both streams ttys,
  `NO_COLOR` empty, not launchd, gum found; the `ARI_DOTFILES_UI=auto|plain|fancy` seam), every
  helper has a plain fallback, and nothing else calls gum: not a check, an apply, a job plugin,
  or `log::*`. Human lines show paths through `ui::paths` (`$XDG_*`, then `$HOME`); `--json`,
  `summary.json`, result files, `run.log`, push logs and `log::*` records keep them raw, for grep.
- **Sourcing the kernel runs nothing.** Every check runs in a fresh zsh that sources `lib/`, so a
  `$(…)` or a command at source time costs every step: use zsh's own parameters (`$HOST`,
  `$USERNAME`, `$commands`, `strftime -s`, `$(<file)`). `tests/test_check_speed.sh` sources the
  kernel under a PATH of tracing shims and fails on any command it runs.
- **A slow check caches, a cache hit says so.** `cache::check <fn> <input>..` reuses the stored
  verdict while every input's mtime, size, inode and mode hold; the hit's detail ends with
  `cached: true | fp=… at=…`, its status never changes. Never in setup mode, never an error,
  never when an input changed in the last two seconds; `ARI_DOTFILES_NO_CACHE=1` turns it off.
  List every file the check reads: a directory input only changes when an entry comes or goes
  (`cache::tree` lists a whole tree). A seam that changes what is read goes in `CACHE_ENV`; a
  seam whose state is off disk (a shim, a bindings command) runs uncached. A step's inputs
  function sits under its `step::watches` line.
- **Never name a variable after one of zsh's own.** `path` is tied to `PATH` (a local by that
  name made `mkdir` vanish), `status` is `$?`; also `argv`, `options`, `fpath`, `cdpath`,
  `manpath`, `prompt`, `reply`, `watch`, `signals`, `histchars`.

Check independence after a change:

```zsh
for f in ~/.config/dotfiles/lib/*.zsh ~/.config/dotfiles/cmd/*.zsh; do zsh -f -c "set -euo pipefail; source '$f'" && echo "ok  ${f:t}"; done
```

The hermetic suite (`dotfiles test`, `tests/`) runs every verb in a fake HOME with
brew/launchctl/curl shims; `dotfiles test <plugin>` runs one zsh plugin suite.
`~/.config/new-machine/` holds only data: the two tier files, the local-dotfiles exclude
template, and `bin/bootstrap.sh` at the URL the README gives a fresh Mac.
