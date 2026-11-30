import { Plugin } from "@opencode/plugin/tui"
import { Show, createMemo } from "solid-js"

// vim's 'showcmd'. A prefix key leaves the TUI with nothing on screen that says the next
// key will be read as part of a sequence: the prompt only dims, which reads as "disabled"
// and is invisible when the eye is on the transcript. So print the keys already pressed
// where the eye already is.
//
// The keys come from the keymap's own pending sequence, not from the leader binding, so
// every prefix the TUI knows is covered (the diff viewer's "gg" included), and rebinding
// `leader` needs no change here.
//
// No `truncate` on the text: OpenTUI truncates it to nothing when the slot gives it no
// width, which is how this first shipped and rendered blank.
export default Plugin.define({
  id: "opencode.showcmd.tui",
  setup(context) {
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

    // Two rows to reach: the composer's footer in a session, the footer on the home
    // screen. A slot this release does not mount must not take the TUI down.
    for (const slot of ["prompt.footer.status", "home.footer.status"] as const) {
      try {
        context.ui.slot({ append: slot, render: () => <ShowCmd /> })
      } catch {}
    }
  },
})
