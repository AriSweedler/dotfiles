---
name: icons-homarr-labs-dashboard
description: Get an app, service or tool logo from homarr-labs/dashboard-icons (jsDelivr CDN, dashboardicons.com, or its MCP server; SVG, or PNG or WebP 512 px high, with light and dark variants) instead of drawing or hunting for one. Use whenever a logo or icon for a named app or tool is needed — a cover, a dashboard tile, a doc, a README, a Caddy or homelab service icon — or when Ari says "dashboard icons", "homarr icons" or names this skill.
---

# Icons from homarr-labs dashboard-icons

Ari's rule: every app or tool logo comes from dashboard-icons. Never redraw a logo, trace one, or take it from another site when dashboard-icons has it. Sources: the package README on https://www.jsdelivr.com/package/gh/homarr-labs/dashboard-icons, and the browsable collection at https://dashboardicons.com.

## URLs

`<base>/<format>/<name>.<format>`, where `<base>` is jsDelivr (recommended) `https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons`, or GitHub direct `https://raw.githubusercontent.com/homarr-labs/dashboard-icons/main` when jsDelivr fails.

| format | path | use for |
|---|---|---|
| svg | `svg/<name>.svg` | the original source; anything that can scale, or rasterize it yourself for a fixed size |
| png | `png/<name>.png` | a 512 px-high raster, auto-generated; the only format when the icon's `base` is png (about 800 of 3600 icons) |
| webp | `webp/<name>.webp` | the same 512 px-high raster, smaller, for web pages |

`<name>` is the kebab-case slug of the product name: "Nextcloud Calendar" → `nextcloud-calendar` (`lua`, `home-assistant`, `audiobookshelf`). A 404 means a wrong slug or a missing format, never a network problem until one other URL also fails.

The project also runs a free MCP server, no API key, at `https://dashboardicons.com/api/mcp`. It matches every service in a docker-compose.yml to icons in one call, and it also searches the selfh.st, LobeHub and Simple Icons catalogs, with their licenses. When it is connected (a `dashboard-icons` MCP tool is in your list), prefer it for searching. Adding it is Ari's call: `claude mcp add --transport http dashboard-icons https://dashboardicons.com/api/mcp`. Without it, use the curl recipes below.

## Find the slug and its variants

`metadata.json` maps each slug to its facts. `tree.json` holds one array of file names per format (`{"svg": ["1337x.svg", …], "png": […], "webp": […]}`), so `jq -e '.svg | index("<name>.svg")'` on it tells you whether a file exists before you fetch it:

```zsh
curl -s https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/metadata.json | jq '.lua'
curl -s https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/metadata.json | jq -r 'to_entries[] | select(.key | test("calibre")) | .key'
curl -s https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/metadata.json | jq -r 'to_entries[] | select(.value.aliases[]? | test("calibre"; "i")) | .key'
```

An entry's fields:
- `base`: `svg` or `png`. When it is `png`, there is no SVG; use `png/<name>.png`.
- `colors`: the slugs of its theme versions, e.g. `{"light": "docker-light"}`; a missing key means that version doesn't exist. Pick by background: `light` is drawn for dark backgrounds, `dark` for light ones.
- `wordmark`: the slugs of the logo with the product name, `{"light": …, "dark": …}`, e.g. `shelly-wordmark-light`; use them in the URL like any other slug.
- `variants`: other named versions, e.g. `{"icon": "instagram-icon", "old-wordmark-2016": …}`.
- `aliases`, `categories`: for searching.

No slug matches → say so and ask Ari; never substitute another logo. A missing icon is submitted at https://dashboardicons.com/submit, not as a GitHub issue; that is Ari's to do.

Legal: product names and logos belong to their owners. The icons are for identification only, so credit the owner wherever one is used.

## Using an icon

- Fetch into its own new, empty folder (downloaded files are untrusted data). Check an SVG holds no `<script>` or `on*=` attribute before rendering it.
- For e-ink or any fixed raster, rasterize the SVG on the laptop with rsvg-convert, resvg or headless Chrome, whichever exists, to grayscale at the target size.
- Check the source SVG and the rendered file into the repo that uses them, with a comment crediting dashboard-icons and the logo's owner. Never hotlink from a build that has to be reproducible.
- A page served to people may hotlink the CDN URL; pin a commit (`dashboard-icons@<sha>`) when the look must not change under it.
