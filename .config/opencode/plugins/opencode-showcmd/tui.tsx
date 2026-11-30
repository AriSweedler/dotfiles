import { Plugin } from "@opencode/plugin/tui"
import { For, Show, createMemo } from "solid-js"
import { readFileSync } from "node:fs"

// Three things about keys, in one place.
//
// 1. vim's 'showcmd': a prefix key leaves the TUI with nothing on screen that says the next key
//    will be read as part of a sequence, so print the keys already pressed where the eye is.
//    The keys come from the keymap's pending sequence, not from the leader binding, so every
//    prefix the TUI knows is covered (the diff viewer's "gg" included).
//
// 2. `/keys`: every reachable command by key, grouped, with a key claimed by two commands marked.
//    It reads `commands()` and `shortcuts()`, so it sees built-ins, our plugins and every other
//    plugin's commands, and it reports the user's own overrides because those are what the keymap
//    resolved.
//
// 3. A startup report: a key of *ours* that another command also claims. Ours are the ids in
//    cli.json's `keybinds`, which the Nix module owns (`dotfiles.opencode.keybinds`), so this
//    plugin never keeps a second list. What it cannot judge is whether a duplicate is a real
//    clash or two different scopes (a dialog's `enter` and the composer's), so it reports the key
//    and both commands and leaves the call to the reader.
//
// No `truncate` on the indicator: OpenTUI truncates it to nothing when the slot gives it no
// width, which is how this first shipped and rendered blank.
const CLI = `${process.env.HOME}/.config/opencode/cli.json`

type Row = { id: string; title: string; key: string; group: string; mine: boolean }
type Group = { key: string; rows: Row[]; collision: boolean }

/** The ids we bind, from the file the Nix module writes: `leader` is not a command. */
function ourIds(): Set<string> {
  try {
    const config = JSON.parse(readFileSync(CLI, "utf8")) as { keybinds?: Record<string, unknown> }
    return new Set(Object.keys(config.keybinds ?? {}).filter((id) => id !== "leader"))
  } catch {
    return new Set()
  }
}

export default Plugin.define({
  id: "opencode.showcmd.tui",
  setup(context) {
    const ours = ourIds()

    function rows(): Row[] {
      return context.keymap.commands().flatMap((command) => {
        const keys = context.keymap.shortcuts(command.id)
        return keys.map((key) => ({
          id: command.id,
          title: command.title ?? command.id,
          key,
          group: command.group ?? "other",
          mine: ours.has(command.id),
        }))
      })
    }

    function grouped(): Group[] {
      const byKey = new Map<string, Row[]>()
      for (const row of rows()) {
        const seen = byKey.get(row.key) ?? []
        if (!seen.some((item) => item.id === row.id)) seen.push(row)
        byKey.set(row.key, seen)
      }
      return [...byKey.entries()]
        .map(([key, items]) => ({ key, rows: items, collision: items.length > 1 }))
        .sort((left, right) => left.key.localeCompare(right.key))
    }

    function ShowCmd() {
      const theme = context.theme
      const pending = createMemo(() => context.keymap.pending().map((item) => item.key).filter(Boolean))

      return (
        <Show when={pending().length > 0}>
          <text fg={theme.text.base}>
            <b>{pending().join(" ")}</b>
            <span style={{ fg: theme.text.muted }}>…</span>
          </text>
        </Show>
      )
    }

    function Keys(props: { groups: Group[] }) {
      const theme = context.theme
      return (
        <box flexDirection="column">
          <text fg={theme.text.base}>
            <b>Keys</b>
            <span style={{ fg: theme.text.muted }}>
              {"  every reachable command by key; ! marks a key two commands claim; (ours) is bound in cli.json"}
            </span>
          </text>
          <scrollbox maxHeight={20}>
            <For each={props.groups}>
              {(group) => (
                <text fg={group.collision ? theme.text.feedback.error.base : theme.text.base}>
                  {(group.collision ? "! " : "  ") + group.key.padEnd(14)}
                  <span style={{ fg: theme.text.muted }}>
                    {group.rows.map((row) => `${row.title}${row.mine ? " (ours)" : ""}`).join(" · ")}
                  </span>
                </text>
              )}
            </For>
          </scrollbox>
        </box>
      )
    }

    // Two rows to reach: the composer's footer in a session, the footer on the home screen.
    // A slot this release does not mount must not take the TUI down.
    for (const slot of ["prompt.footer.status", "home.footer.status"] as const) {
      try {
        context.ui.slot({ append: slot, render: () => <ShowCmd /> })
      } catch {}
    }

    try {
      context.keymap.layer(() => ({
        mode: "global",
        commands: [
          {
            id: "opencode.keys",
            title: "Keys: every command by key, collisions marked",
            group: "Keys",
            palette: true,
            slash: { name: "keys" },
            bind: false,
            run: () => {
              const groups = grouped()
              context.ui.dialog.show(() => <Keys groups={groups} />, () => context.ui.dialog.clear())
              context.ui.dialog.set({ size: "large", centered: true })
            },
          },
        ],
      }))
    } catch {
      // A keymap this release refuses must not take the TUI down; the indicator still renders.
    }

    // Other plugins register their commands after us, so wait before judging the keymap.
    const timer = setTimeout(() => {
      const clashes = grouped().filter((group) => group.collision && group.rows.some((row) => row.mine))
      if (clashes.length === 0) return
      const first = clashes[0]
      context.ui.toast.show({
        title: "opencode keys",
        message:
          `${first.key}: ` +
          first.rows.map((row) => `${row.title}${row.mine ? " (ours)" : ""}`).join(" · ") +
          (clashes.length > 1 ? ` (+${clashes.length - 1} more, see /keys)` : ""),
        variant: "warning",
        duration: 8000,
      })
    }, 2000)

    return () => clearTimeout(timer)
  },
})
