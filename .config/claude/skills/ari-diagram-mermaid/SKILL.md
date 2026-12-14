---
name: ari-diagram-mermaid
description: Create, validate, and share Mermaid.js diagrams in a fixed palette that stay legible under any viewer theme and on any canvas, a dark page included. `bake` pins the theme in the source, makes free-standing text follow the viewer's color scheme with a soft glow as fallback, refuses low-contrast text, and mints the image for its destination plus the mermaid.live view link: an SVG for a markdown or web page, the raster mermaid.ink image for a Google Doc.
---

# ari-diagram-mermaid

Create, validate, and share Mermaid.js diagrams with a fixed palette that stay legible whatever theme the viewer's mermaid.live applies and whatever canvas it paints behind the diagram, and on a dark page drawn for. `bake` refuses a source whose text can vanish into its fill or into the page, then prints a ready-to-paste image linked to its mermaid.live view, in the form its destination takes (an SVG for a markdown or web page, a raster for a Google Doc), and writes it to a sidecar file; the clipboard is written only on request.

## Rules

- **Never hand-reproduce the baked link.** `bake` prints the link and writes a `.url` sidecar. You MAY print or relay the link — but only verbatim from `bake`'s output or the sidecar file. NEVER retype, transcribe, reconstruct, or regenerate it yourself: it's a long base64 string, slow and error-prone to reproduce when the script already emitted the exact bytes. Never copy a link from the mermaid.live address bar either: the editor re-encodes its own theme into the URL (a dark-mode tab turns `theme: default` into `redux-dark-color`), so that link renders differently from the baked one. Simplest path: paste `bake`'s printed link into the message as a fenced block.
- **The clipboard is opt-in.** `bake` never touches it unless `--clipboard` is passed (or `MERMAID_CLIPBOARD=1` is in the environment), and then it copies through `/ari-driving-tmux`, which names the displaced entry. Pass it only when the user asked for the link on the clipboard in the current turn; never export `MERMAID_CLIPBOARD` persistently.
- **Pick the format by destination, and ALWAYS pass `--format`.** mermaid.ink serves the same diagram as a vector (`/svg/`) or a raster (`/img/`, JPEG unless `?type=png`); bake's default, `markdown_link`, is the raster, wrong for any page.

  | Destination | Format | Why |
  | --- | --- | --- |
  | A markdown page (a repo doc, a README), a web page, or this chat | `markdown_svg`, or `svg_url` for the bare image | sharp at any zoom |
  | A Google Doc | `ink_url` and `live_url`, joined by the recipe in Workflow step 4 | Docs inserts only PNG and JPEG |
  | A GitHub comment, PR or issue | `--validate-only`, then the `.mmd` (line 1 included) in a fenced ` ```mermaid ` block; no link | GitHub renders it natively |

  No destination named and none implied → ask in one line, recommending `markdown_svg`, and bake nothing before the answer. For the Doc form, mermaid.ink honors `?width=` (and `?height=`, `?scale=`); 620 px is 465 pt, inside a Letter page's 468 pt text width. Drive's markdown import turns that form into an inline image whose link opens the diagram fullscreen on mermaid.live (`/view#`, never `/edit#`: the reader gets the diagram, not the editor).
- **Contrast is pinned in the source, never left to the viewer.** Line 1 of every diagram is the directive for its canvas: the light one at the top of the color theme block, or the dark one (§ A dark page) for a page drawn dark. The light one pins `theme: default`, so it beats whatever theme a viewer's editor writes into the URL config, and sets the sequence fonts (message and actor 18, note 16). Its `themeCSS` handles the canvas in two layers: the Doc image is always white (mermaid.ink), but the view link's canvas follows the viewer, so free-standing text (sequence messages, box titles, loop and title text) flips to light under a dark color scheme, and a soft glow covers the case where the site toggle and the OS scheme disagree. Text on a fill (node labels, actor boxes, notes, flowchart edge labels on the edge-label rect) needs neither, so flowcharts are unaffected by the selectors. Every `classDef` or `style` that sets `fill` also sets `color`, at a contrast ratio of at least 3:1 (WCAG AA for bold text); a subgraph `style` with a light fill takes `color:#333`. `bake` checks the directive and every fill/color pair mechanically and stops on the first source that fails; `--dark-check` saves the renders the canvas does not cover, for your eyes.
- **Fix a gate failure in the source, never around the gate.** Move the node to a palette class, or set `color:` to `#333` (light fill) or `#fff` (saturated fill). NEVER delete the `style` line or set `fill:none`/`transparent` to pass. After three failed bakes on one diagram, stop and show the user the last error.

## Workflow

1. **Set up the session** — creates a fresh temp folder and prints the `.mmd` path to write to. Emit exactly this one Bash call:
   ```zsh
   zsh $HOME/.claude/skills/ari-diagram-mermaid/bin/init.zsh
   ```
   It prints `diagram_dir=` and `diagram_file=`; write the diagram to `diagram_file`. Pass `--name NAME` for a custom basename.
2. **Write** the diagram source to the printed `diagram_file`
   - Start with the color theme block below: line 1 pins the theme, sizes sequence text, and makes free-standing text follow the viewer's color scheme; line 2 is the diagram type; the `classDef` lines follow it. A `sequenceDiagram` takes line 1 and no `classDef` (mermaid.ink refuses one there). For a page drawn dark, line 1 is the dark directive instead (§ A dark page)
   - Apply classes to nodes using `class` directives
   - Style a subgraph as `style ID fill:#F5F5F5,stroke:#666666,color:#333`
3. **Bake** with the format its destination takes (Rules: **Pick the format by destination**): `zsh $HOME/.claude/skills/ari-diagram-mermaid/bin/bake --file <diagram_file> --format <format>`
   - Runs the directive and contrast gates, confirms mermaid.ink renders the image the format names (the SVG for `svg_url` and `markdown_svg`), mints the embed URL, prints it, and writes the `.url` sidecar in one step
   - For a page drawn dark, add `--canvas dark`, and `--canvas-color '#rrggbb'` when the page is not `#1e1e1e`
   - **Pass `--dark-check` whenever the diagram has free-standing text (any `sequenceDiagram`, a `title`, a loop or box label) or is drawn for a dark page, and open every `check_file=` and `shot_file=` path it logs with the Read tool before presenting.** On the light canvas it saves `<name>.dark.jpg` (the diagram on a `#1e1e1e` canvas, where only the glow helps) and, when bake finds Chrome, `<name>.dark-scheme.png` (the view URL under a dark color scheme, where the text flips light); on the dark canvas, `<name>.light.jpg` (the diagram on white)
   - **On `Dark-scheme screenshot skipped; Chrome not found`, look at `.dark.jpg` alone and tell the user the site-dark, OS-dark case went unchecked, naming the paths the warning lists.** NEVER install Chrome, run a browser by hand, or edit `CHROME_CANDIDATES` mid-task: a new Chrome location is a `/ari-skill-update ari-diagram-mermaid`
   - Add `--clipboard` only when the user asked for the link on the clipboard this turn; it copies through `/ari-driving-tmux` and prints where the displaced entry went
   - Act on the exit code:

     | Exit | Meaning | Do |
     | --- | --- | --- |
     | 0 | minted | present it |
     | 1 | a gate failed (the expected line 1, or `line\|directive\|name\|fill\|color\|ratio\|reason` records), or the source does not render (mermaid.ink's parse error follows `Diagram does not render`) | fix the source per Rules and re-run; a fixed line 1 can surface contrast errors next |
     | 3 | `mermaid.ink unavailable; the source was not judged` | leave the `.mmd` alone; re-run once; then tell the user and offer the fenced source |
     | 4 | minted, but a `--dark-check` render failed | present the link; tell the user which case went unchecked |
     | 5 | minted, but the clipboard was not written | present the link; tell the user it is not on the clipboard |
4. **Present** to user:
   - Paste the line `bake` printed into the message in a fenced block, verbatim from its stdout or the `<name>.<format>.url` sidecar — never retype it (see Rules). A sidecar exists only after a bake that minted it. If `--clipboard` ran, repeat its `previous clipboard:` line.
   - For a Google Doc: bake `ink_url` and `live_url` on the same `.mmd`, then join the two sidecars with this one command, which picks `&` when the image URL already carries `?bgColor=`, and paste what it prints:
     ```zsh
     zsh -c 'ink="$(<"$1.ink_url.url")"; sep="?"; [[ "$ink" == *\?* ]] && sep="&"; print -r -- "[![$2](${ink}${sep}width=620)]($(<"$1.live_url.url"))"' _ <diagram_dir>/<name> '<alt text>'
     ```
     `/ari-hemingway--share-gdoc`'s finish step fails an image whose link is not the `mermaid.live/view#` form, or one that is not a `mermaid.ink/img/` raster. For a hand-edited Doc: Insert > Image > By URL with the `ink_url`, then link the image to the `live_url`.

## Color Theme (always include)

```mermaid
%%{init: {'theme':'default', 'sequence': {'messageFontSize': 18, 'actorFontSize': 18, 'noteFontSize': 16}, 'themeCSS': '.messageText, text.text, .loopText, .titleText { filter: drop-shadow(0 0 2px #fff) drop-shadow(0 0 2px #fff) drop-shadow(0 0 3px #fff); } @media (prefers-color-scheme: dark) { .messageText, text.text, .loopText, .titleText, text.actor-man { fill: #eeeeee; } .messageText, text.text, .loopText, .titleText { filter: drop-shadow(0 0 2px #000) drop-shadow(0 0 2px #000) drop-shadow(0 0 3px #000); } }'}}%%
flowchart LR
classDef blue fill:#3B82F6,stroke:#1D4ED8,color:#fff,stroke-width:2px,font-weight:bold
classDef teal fill:#14B8A6,stroke:#0F766E,color:#333,stroke-width:2px,font-weight:bold
classDef green fill:#22C55E,stroke:#15803D,color:#333,stroke-width:2px,font-weight:bold
classDef yellow fill:#EAB308,stroke:#A16207,color:#333,stroke-width:2px,font-weight:bold
classDef orange fill:#F97316,stroke:#C2410C,color:#333,stroke-width:2px,font-weight:bold
classDef red fill:#EF4444,stroke:#B91C1C,color:#fff,stroke-width:2px,font-weight:bold
classDef pink fill:#EC4899,stroke:#BE185D,color:#fff,stroke-width:2px,font-weight:bold
classDef purple fill:#8B5CF6,stroke:#6D28D9,color:#fff,stroke-width:2px,font-weight:bold
classDef gray fill:#666666,stroke:#444444,color:#fff,stroke-width:2px,font-weight:bold

linkStyle default stroke-width:2px
```

Every pair clears 3:1. White on blue 3.7, red 3.8, pink 3.5, purple 4.2, gray 5.7. `#333` on teal 5.1, green 5.5, yellow 6.6, orange 4.5. Line 1 is one fixed string: copy it, never retype it. Replace `flowchart LR` with the diagram's own type.

**A local palette replaces the nine `classDef` lines.** When `~/.local/share/ari-diagram-mermaid/palette.mmd` exists (the local dotfiles tier), copy its `classDef` lines instead of the ones above: same class names, so `class` assignments do not change. `bake` gates whichever lines the diagram carries.

### A dark page

A diagram drawn for a dark page (a web app's dark Docs tab) takes this line 1 in place of the light one, keeps the same `classDef` lines, and bakes with `--canvas dark`:

```mermaid
%%{init: {'theme':'dark', 'sequence': {'messageFontSize': 18, 'actorFontSize': 18, 'noteFontSize': 16}, 'themeVariables': {'textColor': '#eeeeee', 'titleColor': '#eeeeee', 'signalTextColor': '#eeeeee', 'loopTextColor': '#eeeeee', 'lineColor': '#bbbbbb', 'signalColor': '#bbbbbb'}, 'themeCSS': '.messageText, text.text, .loopText, .titleText { filter: drop-shadow(0 0 2px #000) drop-shadow(0 0 2px #000) drop-shadow(0 0 3px #000); }'}}%%
```

It pins `theme: dark`, sets free-standing text and lines light, and gives that text a dark glow for a viewer whose page is light. `bake --canvas dark` refuses the light line 1, checks each of `textColor`, `titleColor`, `signalTextColor`, `loopTextColor`, `lineColor` and `signalColor` at 3:1 against the canvas color (`--canvas-color`, default `#1e1e1e`), and mints every image URL with `?bgColor=<canvas color>`, so the image shows the canvas its text was checked against. Change a color only to another that clears the gate on your page's color.

## Contrast

Two things can swallow text: its own fill, and the canvas the viewer's page paints behind the transparent SVG.

```mermaid
%%{init: {'theme':'default', 'sequence': {'messageFontSize': 18, 'actorFontSize': 18, 'noteFontSize': 16}, 'themeCSS': '.messageText, text.text, .loopText, .titleText { filter: drop-shadow(0 0 2px #fff) drop-shadow(0 0 2px #fff) drop-shadow(0 0 3px #fff); } @media (prefers-color-scheme: dark) { .messageText, text.text, .loopText, .titleText, text.actor-man { fill: #eeeeee; } .messageText, text.text, .loopText, .titleText { filter: drop-shadow(0 0 2px #000) drop-shadow(0 0 2px #000) drop-shadow(0 0 3px #000); } }'}}%%
%% GOOD — line 1 from the theme block; the subgraph's light fill carries a dark text color
flowchart LR
    subgraph OAUTH["OAuth 2.0"]
        AS["Authorization server"]
    end
    style OAUTH fill:#F5F5F5,stroke:#666666,color:#333

%% BAD — no directive and a fill with no color: a dark-mode viewer paints the title
%% light on the light fill (white on #F5F5F5 is 1.1:1) and it disappears
flowchart LR
    subgraph OAUTH["OAuth 2.0"]
        AS["Authorization server"]
    end
    style OAUTH fill:#F5F5F5,stroke:#666666
```

`bake` stops the BAD source at `No init directive on line 1`; with line 1 added, the next run stops at `<line>|style|OAUTH|#F5F5F5|-|-|fill without color`.

```mermaid
%%{init: {'theme':'default', 'sequence': {'messageFontSize': 18, 'actorFontSize': 18, 'noteFontSize': 16}, 'themeCSS': '.messageText, text.text, .loopText, .titleText { filter: drop-shadow(0 0 2px #fff) drop-shadow(0 0 2px #fff) drop-shadow(0 0 3px #fff); } @media (prefers-color-scheme: dark) { .messageText, text.text, .loopText, .titleText, text.actor-man { fill: #eeeeee; } .messageText, text.text, .loopText, .titleText { filter: drop-shadow(0 0 2px #000) drop-shadow(0 0 2px #000) drop-shadow(0 0 3px #000); } }'}}%%
%% GOOD — line 1 from the theme block: under a dark color scheme the message text
%% turns light; on a dark canvas with a light scheme it keeps a soft white glow; on
%% the white Doc image nothing shows
sequenceDiagram
    participant C as Client
    participant AS as Authorization server
    C->>AS: POST token endpoint (code, code_verifier)

%% BAD — theme pinned but no themeCSS: the message sits on nothing, so it is #333 on
%% whatever the viewer's page paints, and a dark-mode tab renders it near-black on black
%%{init: {'theme':'default'}}%%
sequenceDiagram
    participant C as Client
    participant AS as Authorization server
    C->>AS: POST token endpoint (code, code_verifier)
```

`bake` rejects the second BAD source with `Directive lacks the text rules for its canvas` and prints the expected line 1. Node labels never needed either layer: they sit on their fill, and flowchart edge labels sit on the theme's edge-label rect.

On a dark page the canvas is the risk: text the light theme draws `#333` vanishes into it.

```mermaid
%%{init: {'theme':'dark', 'sequence': {'messageFontSize': 18, 'actorFontSize': 18, 'noteFontSize': 16}, 'themeVariables': {'textColor': '#eeeeee', 'titleColor': '#eeeeee', 'signalTextColor': '#eeeeee', 'loopTextColor': '#eeeeee', 'lineColor': '#bbbbbb', 'signalColor': '#bbbbbb'}, 'themeCSS': '.messageText, text.text, .loopText, .titleText { filter: drop-shadow(0 0 2px #000) drop-shadow(0 0 2px #000) drop-shadow(0 0 3px #000); }'}}%%
%% GOOD — the dark line 1, baked with --canvas dark --canvas-color '#0b1017' --format markdown_svg:
%% every free-standing color clears 3:1 on the page (#eeeeee is 16.4:1), and the SVG URL ends ?bgColor=0b1017
flowchart LR
    A["Request"] -->|search| B["Download"]
    classDef blue fill:#3B82F6,stroke:#1D4ED8,color:#fff,stroke-width:2px,font-weight:bold
    classDef teal fill:#14B8A6,stroke:#0F766E,color:#333,stroke-width:2px,font-weight:bold
    class A blue
    class B teal
```

The same source with `'textColor': '#555555'` stops at `1|directive|textColor|#1e1e1e|#555555|2.24|contrast below 3.0 on the canvas`; with the light line 1 under `--canvas dark` it stops at `Theme directive is not the pinned theme | theme='default' expected='dark'`.

## Tools

`bin/init.zsh` — Session setup: creates a fresh `/tmp/ari-diagram-mermaid/<timestamp>/` folder and prints `diagram_dir=` / `diagram_file=` for the workflow. Replaces hand-rolled `mktemp` + `date` (BSD `date` lacks `%3N`).

`bin/bake` — All-in-one: gates the line-1 directive (theme pin, sequence fonts, adaptive free-standing text, or the dark directive under `--canvas dark`) and the fill/text contrast, confirms mermaid.ink renders the format's image, mints the URL, prints it to stdout, and writes a `.url` sidecar next to the `.mmd` (e.g., `diagram.svg_url.url`). The clipboard is untouched unless `--clipboard` is passed. Both services read one state, `{code, mermaid}`, with `mermaid` a JSON string such as `"{\"theme\":\"default\"}"`, never an object (the form mermaid.live's editor keeps); `bake`'s `encode_state` builds it for both payloads, and a generator outside `bake` must write the same form.

| Flag | Meaning |
| --- | --- |
| `--file PATH` | The `.mmd` source. A bare positional path is accepted for older callers. |
| `--format FORMAT` | One of the formats below (default: `markdown_link`). `MERMAID_FORMAT=` in the environment is the fallback. |
| `--canvas light\|dark` | The page the diagram is drawn for (default: `light`). `dark` requires the dark directive, gates its text and line colors against the canvas color, and adds `?bgColor=<canvas color>` to every image URL. |
| `--canvas-color HEX` | The dark page's color, `#rgb` or `#rrggbb` (default: `#1e1e1e`, mermaid.live's dark view). Only with `--canvas dark`. |
| `--validate-only` | Gate and render-check only; mint no URL. `MERMAID_VALIDATE_ONLY=1` is the fallback. |
| `--clipboard` | Also copy the link to the clipboard, through `/ari-driving-tmux`'s `handoff.zsh --copy --file <sidecar>`. `MERMAID_CLIPBOARD=1` is the fallback. Only when the user asked this turn. |
| `--dark-check` | Also save the renders the canvas does not cover, next to the sidecars. Light canvas: `<name>.dark.jpg` (mermaid.ink on a `#1e1e1e` canvas: site dark, OS light, exercises the glow) and `<name>.dark-scheme.png` (headless Chrome on the view URL with `--force-dark-mode`: site dark, OS dark, exercises the color flip). Chrome is the first executable in `CHROME_CANDIDATES`: `~/Applications/Home Manager Apps/Google Chrome.app`, then `/Applications/Google Chrome.app`; there is no override. With neither, `bake` warns naming both and skips the PNG. Dark canvas: `<name>.light.jpg` (mermaid.ink on white). |

| Format | Output |
| --- | --- |
| `markdown_link` (default) | The raster image linked to its source (`[![](img)](view)`), no alt, no width cap |
| `markdown_svg` | The SVG linked to its source (`[![](svg)](view)`); for a markdown or web page |
| `ink_url` | Direct raster URL, `https://mermaid.ink/img/base64:…` (JPEG); append `?width=620` for Docs |
| `svg_url` | Direct SVG URL, `https://mermaid.ink/svg/base64:…` (`image/svg+xml`) |
| `live_url` | Fullscreen mermaid.live URL (`/view#pako:`); the link target for a Docs image. Swap `view` for `edit` in the path to open the editor; the payload is identical |

`lib/contrast.awk` — The WCAG check `bake` runs. Standalone: `awk -v min_ratio=3.0 -f $HOME/.claude/skills/ari-diagram-mermaid/lib/contrast.awk <diagram.mmd>` prints one `line|directive|name|fill|color|ratio|reason` record per violation and nothing when clean; `-v canvas=1e1e1e` adds the dark directive's text and line colors against that canvas.

`tests/bake.test.zsh` — The formats, the string-form config in both payloads, and both canvases' gates; the format cases call mermaid.ink. Run it after any edit to `bin/bake` or `lib/contrast.awk`: `zsh $HOME/.claude/skills/ari-diagram-mermaid/tests/bake.test.zsh`.

## Line breaks in node labels

Use `<br/>` for line breaks inside node labels — never use `\n`. The `\n` escape is not rendered as a newline by Mermaid and will appear as literal text.

```mermaid
%% GOOD
A["First line<br/>Second line"]

%% BAD — \n renders literally
A[First line\nSecond line]
```

Node labels that contain `<br/>` must be wrapped in double quotes: `["..."]` or `{"..."}`.
