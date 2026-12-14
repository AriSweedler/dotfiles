#!/usr/bin/env zsh
# Tests for bin/bake: the formats (the /img/ raster for Docs, the /svg/ vector for pages,
# the view link), the state both services read (config as a JSON string), and the gates
# on both canvases. Line 1 of each fixture is copied from SKILL.md, so the documented
# directives are the ones tested. The format cases call mermaid.ink and need the network;
# the gate cases stop before any network call.
#   zsh $HOME/.claude/skills/ari-diagram-mermaid/tests/bake.test.zsh

set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly SKILLS_DIR="${HOME}/.claude/skills"
readonly LIB_LOGGING="${SKILLS_DIR}/ari-skill-shellscripts/lib/logging.zsh"
if [[ ! -r "${LIB_LOGGING}" ]]; then
  print -u2 "[ERROR] missing shared logging lib | path='${LIB_LOGGING}'"
  exit 1
fi
source "${LIB_LOGGING}"

readonly BAKE="${SCRIPT_DIR:h}/bin/bake"
readonly SKILL_MD="${SCRIPT_DIR:h}/SKILL.md"
readonly CURL_TIMEOUT="30"

T="$(mktemp -d)"; readonly T="${T:A}"
trap 'rm -rf -- "${T}"' EXIT
export TMPDIR="${T}"
unset MERMAID_FORMAT MERMAID_VALIDATE_ONLY MERMAID_CLIPBOARD

PASS=0
FAIL=0

#######################################
# Record one check.
# Arguments: $1 = name, $2 = expected, $3 = actual
#######################################
expect() {
  local name="${1}" want="${2}" got="${3}"
  if [[ "${want}" == "${got}" ]]; then
    PASS=$(( PASS + 1 ))
    print -- "PASS  ${name}"
    return
  fi
  FAIL=$(( FAIL + 1 ))
  print -- "FAIL  ${name}  want='${want}' got='${got}'"
}

#######################################
# Record one check that a value holds each of some literal parts, in order.
# Arguments: $1 = name, $2 = actual, then the parts
#######################################
expect_has() {
  local name="${1}" got="${2}"; shift 2
  local rest="${got}" part
  for part in "$@"; do
    if [[ "${rest}" != *"${part}"* ]]; then
      FAIL=$(( FAIL + 1 ))
      print -- "FAIL  ${name}  missing='${part}' got='${got[1,200]}'"
      return
    fi
    rest="${rest#*"${part}"}"
  done
  PASS=$(( PASS + 1 ))
  print -- "PASS  ${name}"
}

#######################################
# Record one check that a value starts with a literal prefix.
# Arguments: $1 = name, $2 = prefix, $3 = actual
#######################################
expect_prefix() {
  local name="${1}" prefix="${2}" got="${3}"
  expect "${name}" "${prefix}" "${got[1,${#prefix}]}"
}

#######################################
# The first line of SKILL.md that opens with a prefix: a documented directive.
# Arguments: $1 = prefix
# Returns: the line on stdout
#######################################
skill_line() {
  awk -v p="${1}" '!found && index($0, p) == 1 { print; found = 1 }' "${SKILL_MD}"
}

#######################################
# Write a fixture: line 1, then a flowchart with two palette classes and a styled subgraph.
# Arguments: $1 = path, $2 = line 1, $3 = extra line appended (or empty)
#######################################
write_fixture() {
  local file="${1}" line_1="${2}" extra="${3}"
  cat > "${file}" <<EOF
${line_1}
flowchart LR
    subgraph OAUTH["OAuth 2.0"]
        A["Client"] -->|code| B["Authorization server"]
    end
    style OAUTH fill:#F5F5F5,stroke:#666666,color:#333
    classDef blue fill:#3B82F6,stroke:#1D4ED8,color:#fff,stroke-width:2px,font-weight:bold
    classDef teal fill:#14B8A6,stroke:#0F766E,color:#333,stroke-width:2px,font-weight:bold
    class A blue
    class B teal
${extra}
EOF
}

#######################################
# Run bake; print its exit code, keep stdout and stderr in files.
# Arguments: $1 = name for the output files, then bake's arguments
#######################################
bake_rc() {
  local name="${1}"; shift
  local rc=0
  zsh "${BAKE}" "$@" > "${T}/${name}.out" 2> "${T}/${name}.err" || rc=$?
  print -r -- "${rc}"
}

#######################################
# Decode a minted URL's state and print its config's type, the config, and the theme.
# Arguments: $1 = URL (mermaid.ink base64: or mermaid.live pako:)
#######################################
state_of() {
  node -e '
const zlib = require("zlib");
const url = process.argv[1];
const raw = url.includes("pako:")
  ? zlib.inflateSync(Buffer.from(url.split("pako:")[1], "base64url")).toString()
  : Buffer.from(url.split("base64:")[1].split("?")[0], "base64url").toString();
const s = JSON.parse(raw);
console.log(typeof s.mermaid, s.mermaid, JSON.parse(s.mermaid).theme);
' "${1}"
}

#######################################
# Fetch a URL; print its status and content type.
# Arguments: $1 = URL
#######################################
fetch() {
  curl -s --max-time "${CURL_TIMEOUT}" -o /dev/null -w '%{http_code} %{content_type}' "${1}" || true
}

#######################################
# Skip a network case when mermaid.ink does not answer, so offline is not read as broken.
# Globals: ONLINE
# Arguments: $1 = name
# Returns: 1 when offline (the caller skips)
#######################################
online_or_skip() {
  if [[ "${ONLINE}" == "true" ]]; then
    return 0
  fi
  print -- "SKIP  ${1}  (mermaid.ink unreachable)"
  return 1
}

ONLINE="false"
[[ "$(curl -s --max-time 10 -o /dev/null -w '%{http_code}' https://mermaid.ink/)" == [23]* ]] && ONLINE="true"
readonly ONLINE

LIGHT_LINE="$(skill_line "%%{init: {'theme':'default'")"; readonly LIGHT_LINE
DARK_LINE="$(skill_line "%%{init: {'theme':'dark'")"; readonly DARK_LINE
expect_has "SKILL.md documents the light directive" "${LIGHT_LINE}" "%%{init" themeCSS
expect_has "SKILL.md documents the dark directive" "${DARK_LINE}" "%%{init" textColor

# --- help ---
help_text="$(zsh "${BAKE}" --help 2>&1)"
expect_has "help lists svg_url and markdown_svg" "${help_text}" svg_url markdown_svg
expect_has "help lists --canvas and --canvas-color" "${help_text}" "--canvas CANVAS" "--canvas-color HEX"
expect_has "help shows the dark directive" "${help_text}" "${DARK_LINE}"
theme_block="$(awk '/^## Color Theme/ { on = 1 } on && /^```mermaid$/ { getline; print; getline; print; exit }' "${SKILL_MD}")"
expect "the color theme block's line 2 is the diagram type" "flowchart LR" "${${(f)theme_block}[2]}"

# --- formats, light canvas ---
write_fixture "${T}/light.mmd" "${LIGHT_LINE}" ""
write_fixture "${T}/dark.mmd" "${DARK_LINE}" ""
if online_or_skip "formats and payloads"; then
expect "svg_url bakes" 0 "$(bake_rc svg --file "${T}/light.mmd" --format svg_url)"
svg="$(<"${T}/svg.out")"
expect_prefix "svg_url is a mermaid.ink /svg/ URL" "https://mermaid.ink/svg/base64:" "${svg}"
expect "svg_url sidecar holds the printed URL" "${svg}" "$(<"${T}/light.svg_url.url")"
expect "svg_url serves an SVG" "200 image/svg+xml" "$(fetch "${svg}")"

expect "markdown_svg bakes" 0 "$(bake_rc msvg --file "${T}/light.mmd" --format markdown_svg)"
expect_has "markdown_svg is the SVG linked to its view" "$(<"${T}/msvg.out")" \
  "[![](https://mermaid.ink/svg/base64:" ")](https://mermaid.live/view#pako:" ")"

expect "ink_url bakes" 0 "$(bake_rc ink --file "${T}/light.mmd" --format ink_url)"
ink="$(<"${T}/ink.out")"
expect_prefix "ink_url stays the /img/ raster (the Docs path)" "https://mermaid.ink/img/base64:" "${ink}"
expect "ink_url carries no query on the light canvas" "${ink}" "${ink%%\?*}"
expect "ink_url state: config is a JSON string" "string {\"theme\":\"default\"} default" "$(state_of "${ink}")"

expect "markdown_link bakes" 0 "$(bake_rc md --file "${T}/light.mmd")"
expect_has "markdown_link (default) stays the /img/ raster" "$(<"${T}/md.out")" \
  "[![](https://mermaid.ink/img/base64:" ")](https://mermaid.live/view#pako:" ")"

expect "live_url bakes" 0 "$(bake_rc live --file "${T}/light.mmd" --format live_url)"
live="$(<"${T}/live.out")"
expect_prefix "live_url is the view link" "https://mermaid.live/view#pako:" "${live}"
expect "live_url state: config is a JSON string" "string {\"theme\":\"default\"} default" "$(state_of "${live}")"

# --- render failures ---
printf '%s\n' "${LIGHT_LINE}" "flowchart LR" "    A-->B-->" > "${T}/parse.mmd"
expect "a source that does not parse is refused" 1 "$(bake_rc parse --file "${T}/parse.mmd" --validate-only)"
expect_has "mermaid.ink's parse error is shown" "$(<"${T}/parse.err")" "Diagram does not render" "Parse error"
fi

expect "an unreachable mermaid.ink is not the source's fault" 3 \
  "$(https_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 bake_rc offline --file "${T}/light.mmd" --format svg_url)"
expect_has "it says the source was not judged" "$(<"${T}/offline.err")" "the source was not judged"

# --- gates, light canvas: the SKILL.md BAD examples ---
write_fixture "${T}/nodir.mmd" "flowchart LR" ""
expect "light: no directive refused" 1 "$(bake_rc nodir --file "${T}/nodir.mmd" --validate-only)"
expect_has "light: names the missing directive" "$(<"${T}/nodir.err")" "No init directive on line 1"
write_fixture "${T}/nocss.mmd" "%%{init: {'theme':'default'}}%%" ""
expect "light: theme-only directive refused" 1 "$(bake_rc nocss --file "${T}/nocss.mmd" --validate-only)"
expect_has "light: names the missing text rules" "$(<"${T}/nocss.err")" "Directive lacks the text rules"
write_fixture "${T}/nocolor.mmd" "${LIGHT_LINE}" "    style X fill:#F5F5F5,stroke:#666666"
print -n stale > "${T}/nocolor.markdown_link.url"
expect "light: fill without color refused" 1 "$(bake_rc nocolor --file "${T}/nocolor.mmd")"
expect "a refused bake leaves no stale sidecar" "absent" "$([[ -e "${T}/nocolor.markdown_link.url" ]] && print present || print absent)"
expect_has "light: names the fill without color" "$(<"${T}/nocolor.err")" "|style|X|#F5F5F5|-|-|fill without color"
expect "light: --canvas-color refused" 1 "$(bake_rc lightcolor --file "${T}/light.mmd" --canvas-color '#000000' --validate-only)"
expect_has "light: names the canvas the color needs" "$(<"${T}/lightcolor.err")" "Canvas color needs the dark canvas"

# --- dark canvas ---
if online_or_skip "dark canvas bakes"; then
expect "dark: the documented directive bakes" 0 "$(bake_rc dark --file "${T}/dark.mmd" --canvas dark --format svg_url)"
dark_svg="$(<"${T}/dark.out")"
expect_prefix "dark: the SVG is a mermaid.ink /svg/ URL" "https://mermaid.ink/svg/base64:" "${dark_svg}"
expect "dark: the SVG carries the default canvas color" "?bgColor=1e1e1e" "${dark_svg[-15,-1]}"
expect "dark: the SVG serves" "200 image/svg+xml" "$(fetch "${dark_svg}")"
expect "dark: state config is the dark theme as a string" "string {\"theme\":\"dark\"} dark" "$(state_of "${dark_svg}")"
expect "dark: --canvas-color bakes" 0 "$(bake_rc darkcolor --file "${T}/dark.mmd" --canvas dark --canvas-color '#0B1017' --format markdown_svg)"
dark_md="$(<"${T}/darkcolor.out")"
expect_has "dark: the SVG carries the given canvas color" "${dark_md}" "[![](https://mermaid.ink/svg/base64:" "?bgColor=0b1017)](https://mermaid.live/view#pako:"
dark_live="${dark_md##*\]\(}"
expect "dark: view state config is the dark theme as a string" "string {\"theme\":\"dark\"} dark" "$(state_of "${dark_live%\)}")"
expect "dark: a #rgb canvas color bakes" 0 "$(bake_rc darkrgb --file "${T}/dark.mmd" --canvas dark --canvas-color '#000' --format svg_url)"
expect "dark: a #rgb canvas color is widened" "?bgColor=000000" "$(<"${T}/darkrgb.out" | awk '{ print substr($0, length($0) - 14) }')"
fi

expect "light: the dark directive refused" 1 "$(bake_rc lightdark --file "${T}/dark.mmd" --validate-only)"
expect "dark: the light directive refused" 1 "$(bake_rc darklight --file "${T}/light.mmd" --canvas dark --validate-only)"
expect_has "dark: names the theme it wants" "$(<"${T}/darklight.err")" "expected='dark'"
write_fixture "${T}/dim.mmd" "${DARK_LINE//\'textColor\': \'#eeeeee\'/'textColor': '#555555'}" ""
expect "dark: text under 3:1 on the canvas refused" 1 "$(bake_rc dim --file "${T}/dim.mmd" --canvas dark --validate-only)"
expect_has "dark: names the dim text color" "$(<"${T}/dim.err")" "1|directive|textColor|#1e1e1e|#555555|2.24|contrast below 3.0 on the canvas"
write_fixture "${T}/grey.mmd" "${DARK_LINE//\'textColor\': \'#eeeeee\'/'textColor': '#999999'}" ""
if online_or_skip "dark gate pass"; then
expect "dark: #999999 text clears the default canvas" 0 "$(bake_rc greyok --file "${T}/grey.mmd" --canvas dark --validate-only)"
fi
expect "dark: the same text refused on a #555555 canvas" 1 "$(bake_rc greybad --file "${T}/grey.mmd" --canvas dark --canvas-color '#555555' --validate-only)"
expect "dark: a canvas color that is not hex refused" 1 "$(bake_rc badhex --file "${T}/dark.mmd" --canvas dark --canvas-color zz --validate-only)"

print -- "summary  pass=${PASS} fail=${FAIL}"
(( FAIL == 0 ))
