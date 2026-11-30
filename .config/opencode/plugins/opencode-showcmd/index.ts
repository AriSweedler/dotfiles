import { Plugin } from "@opencode/plugin"

// Empty on purpose. This part exists only so the plugin registers and appears in
// `opencode plugin list`; the indicator lives in tui.tsx, because the pending key
// sequence is client state: it belongs to the TUI's own keymap, not to the shared
// server process.
export default Plugin.define({
  id: "opencode.showcmd",
  setup() {},
})
