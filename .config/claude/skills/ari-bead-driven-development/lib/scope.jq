# Scope and claim holder over a bd bead map (bd 1.3.4 fields), the one copy for every script that reads one.
# Use: jq -L "$HOME/.claude/skills/ari-bead-driven-development/lib" 'include "scope"; …'
# Input is an id (`.id | inscope(...)`), except holder, which takes a row. $m maps an id to an object
# with .parent: the map's INDEX(.id), or {id: {parent}}. The walk ends after a parent missing from $m
# (a closed one), so add each missing parent's `bd show` row to $m first.

# This id and its parent chain, itself first; an empty parent ends it; 64 ids at most, so a parent
# cycle ends (a real chain deeper than that reads as out of scope).
def ancestors($m): [limit(64; recurse(($m[.] // {}).parent // empty | select(. != "")))];

# Whether this id is in the scope of $roots: it or an ancestor is a root, or carries a root's id plus "."
# (beads-xy9.6.1 under beads-xy9 holds when a closed beads-xy9.6 is missing from $m). $roots [] means no
# root, so nothing is in scope; scope `all` skips this call.
def inscope($roots; $m):
  ancestors($m) | any(.[]; . as $a | any($roots[]; . as $r | $a == $r or ($a | startswith($r + "."))));

# Who holds this bead's claim, for this session's $actor: "none" (unassigned), "self", or "other"
# (another session's claude:<uuid>, a bare claude, a person; an empty $actor makes every holder "other").
def holder($actor):
  (.assignee // "") as $a
  | if $a == "" then "none" elif $actor != "" and $a == $actor then "self" else "other" end;
