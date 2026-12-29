# Capso: screenshots, an annotation editor, OCR (open source, MIT: github.com/lzhgus/Capso), on every
# Mac. It owns ⌘⇧4; macOS' own ⌘⇧4 is turned off only once Capso is ready to answer it (below).
# Not in nixpkgs, so this takes the author's signed release, at the version capso-pin.json names.
#
# On a new Mac: switch, open Capso and grant it Screen Recording, then switch again.
#
# Nothing may rewrite the bundle (dontFixup): a broken signature makes macOS deny Screen Recording.
# A switch copies the app into ~/Applications/Home Manager Apps and would revert a self-update, so its
# updater (Sparkle) is kept off and the pin owns the version. To move the pin, quit Capso, then:
#   nix-pin-update --pin ~/dotfiles/.config/dotfiles/nix/capso-pin.json --github lzhgus/Capso \
#     --url 'https://github.com/lzhgus/Capso/releases/download/v{version}/Capso-{version}.zip' --execute
{ config, lib, pkgs, ... }:
let
  bundleId = "com.awesomemacapps.capso";
  pin = lib.importJSON ./capso-pin.json;
  capso = pkgs.stdenvNoCC.mkDerivation {
    pname = "capso";
    inherit (pin) version;
    src = pkgs.fetchurl { inherit (pin) url hash; };
    nativeBuildInputs = [ pkgs.unzip ];
    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      mkdir -p $out/Applications
      cp -R Capso.app $out/Applications/
      runHook postInstall
    '';
    meta = {
      description = "Screenshot tool with an annotation editor";
      homepage = "https://github.com/lzhgus/Capso";
      license = lib.licenses.mit;
      platforms = lib.platforms.darwin;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    };
  };

  # A global shortcut as Capso stores it (the KeyboardShortcuts package): a JSON string of Carbon codes.
  keyCodes = {
    "1" = 18; "2" = 19; "3" = 20; "4" = 21; "5" = 23; "6" = 22; "7" = 26; "8" = 28; "9" = 25; "0" = 29;
    t = 17; y = 16;
  };
  modifiers = { cmd = 256; shift = 512; option = 2048; control = 4096; };
  key = name: mods: builtins.toJSON {
    carbonKeyCode = keyCodes.${name};
    carbonModifiers = lib.foldl' (sum: mod: sum + modifiers.${mod}) 0 mods;
  };
  optShift = name: key name [ "option" "shift" ];

  # A switch puts these back over a change made in Capso's settings; quit and reopen Capso to load them.
  # No key yet: captureAllInOne captureAreaAndPin editClipboardImage pinFromClipboard
  # recordFullscreen selfTimerCapture togglePins translateTypedText. The editor's own tool keys
  # (A arrow, T text, ...) are fixed in Capso's code.
  shortcuts = {
    captureAreaAndAnnotate = key "4" [ "cmd" "shift" ];
    captureLastArea = key "4" [ "control" "shift" "cmd" ]; # the last area again, at once; no adjusting
    captureArea = optShift "1";
    captureFullscreen = optShift "2";
    captureWindow = optShift "3";
    captureText = optShift "4"; # OCR
    recordScreen = optShift "5"; # an area
    captureScrolling = key "6" [ "cmd" "shift" ];
    captureAreaToClipboard = optShift "7";
    screenshotHistory = optShift "9";
    captureAreaAndShare = optShift "0"; # needs a cloud bucket set up
    captureAndTranslate = optShift "t";
    translateSelectedText = optShift "y";
  };
  settings = {
    SUEnableAutomaticChecks = false;
    SUAutomaticallyUpdate = false;
  } // lib.mapAttrs' (name: lib.nameValuePair "KeyboardShortcuts_${name}") shortcuts;

  # macOS' own area screenshots (System Settings > Keyboard > Keyboard Shortcuts > Screenshots): 30 is
  # ⌘⇧4, to a file; 31 is ⌃⌘⇧4, to the clipboard. The parameters are the character, the key code and
  # the modifiers. Every macOS shortcut sits in one dictionary, which targets.darwin.defaults would
  # replace whole, so the script adds single entries, and only when one is not already off.
  macShortcuts = { "30" = [ 52 21 1179648 ]; "31" = [ 52 21 1441792 ]; };

  # What `defaults read` prints for a setting.
  shown = v: if v == true then "1" else if v == false then "0" else toString v;

  # First the gate: Capso installed at the pinned version with a valid signature, every setting above in
  # place, and Screen Recording granted. Any miss, or a check that cannot be made, and macOS' shortcuts
  # are not written, so a Mac is never left with a dead ⌘⇧4. It never fails the switch.
  #
  # Every run writes a report (each check with what it wanted and got, macOS' shortcuts before and after,
  # and this script's store path) to ~/.local/state/dotfiles/capso/last.log. A run that failed a check or
  # changed something is also appended to history.log there. A failed run puts its report on the Desktop
  # as capso-cmd-shift-4-warning.log, for /ari-dotfiles; the next good run removes that file.
  # The arguments are for a test.
  takeOver = pkgs.writeShellScript "capso-take-cmd-shift-4" ''
    app=''${1:-"${config.home.homeDirectory}/Applications/Home Manager Apps/Capso.app"}
    settings=''${2:-${bundleId}}
    tcc=''${3:-"/Library/Application Support/com.apple.TCC/TCC.db"}
    hotkeys=''${4:-com.apple.symbolichotkeys}
    logs=''${5:-"${config.home.homeDirectory}/.local/state/dotfiles/capso"}
    desktop=''${6:-"${config.home.homeDirectory}/Desktop"}
    warning="$desktop/capso-cmd-shift-4-warning.log"

    checks= first= changed=
    note() { checks+="$1"$'\n'; }
    fail() { # what, wanted, got, fix
      note "FAIL  $1: wanted $2, got ''${3:-nothing}"
      note "      fix: $4"
      [ -n "$first" ] || first="$1: $4"
    }
    check() { # what, wanted, got, fix
      if [ "$3" = "$2" ]; then note "ok    $1: $3"; else fail "$@"; fi
    }
    # false is off; true, or nothing (never set, macOS' default), is on.
    enabled() {
      /usr/bin/defaults export "$hotkeys" - 2>/dev/null \
        | /usr/bin/plutil -extract "AppleSymbolicHotKeys.$1.enabled" raw -o - - 2>/dev/null || true
    }
    state() { for id in ${toString (lib.attrNames macShortcuts)}; do s=$(enabled "$id"); printf '%s=%s ' "$id" "''${s:-unset}"; done; }

    check "Capso's version" ${lib.escapeShellArg pin.version} \
      "$(/usr/bin/defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null)" \
      "Capso ${pin.version} is not at $app; run dotfiles switch"
    signature=$(/usr/bin/codesign --verify --deep "$app" 2>&1) && signature=valid
    check "Capso's code signature" valid "$signature" "the app was changed after it was built; run dotfiles switch"

    # jq evens out the key order of the shortcuts' JSON, which Capso may write its own way.
    setting() {
      check "setting $1" "$2" "$(/usr/bin/defaults read "$settings" "$1" 2>/dev/null | ${pkgs.jq}/bin/jq -cS . 2>/dev/null)" \
        "not what capso.nix sets; run dotfiles switch, then reopen Capso"
    }
    ${lib.concatStrings (lib.mapAttrsToList (name: v: ''
      setting ${name} ${lib.escapeShellArg (shown v)}
    '') settings)}
    # Reading this database takes Full Disk Access: a failed read is "not checked", not "not granted".
    if allowed=$(/usr/bin/sqlite3 -readonly "$tcc" "select auth_value from access where service = 'kTCCServiceScreenCapture' and client = '${bundleId}'" 2>&1); then
      check "Screen Recording permission (2 is allowed)" 2 "$allowed" \
        "grant it to Capso in System Settings > Privacy & Security, then run dotfiles switch"
    else
      fail "Screen Recording permission (2 is allowed)" 2 "a failed read: $allowed" \
        "could not check it; give this terminal Full Disk Access, then run dotfiles switch"
    fi

    before=$(state)
    off() {
      [ "$(enabled "$1")" = false ] && return
      changed=1
      error=$(/usr/bin/defaults write "$hotkeys" AppleSymbolicHotKeys -dict-add "$1" "$2" 2>&1)
      check "macOS shortcut $1 turned off" false "$(enabled "$1")" "defaults write did not take: ''${error:-no error}"
    }
    if [ -z "$first" ]; then
      ready=1
      ${lib.concatStrings (lib.mapAttrsToList (id: parameters: ''
        off ${id} ${lib.escapeShellArg (lib.generators.toPlist { escape = true; } {
          enabled = false;
          value = { inherit parameters; type = "standard"; };
        })}
      '') macShortcuts)}
      # Loads a change into the running session; without it, it waits for the next login.
      [ -z "$changed" ] || /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
    fi

    if [ -z "$ready" ]; then result="WARNING: macOS' own ⌘⇧4 not checked, left as it is"
    elif [ -n "$first" ]; then result="ERROR: tried to turn off macOS' own ⌘⇧4 and could not"
    elif [ -n "$changed" ]; then result="OK: turned off macOS' own ⌘⇧4 and ⌃⌘⇧4"
    else result="OK: macOS' own ⌘⇧4 and ⌃⌘⇧4 were already off"
    fi
    report="$result
    ''${first:+first problem: $first
    }
    time:    $(/bin/date '+%Y-%m-%d %H:%M:%S %z')
    macOS:   $(/usr/bin/sw_vers -productVersion)
    script:  $0
    source:  ~/dotfiles/.config/dotfiles/nix/capso.nix
    logs:    $logs (last.log, history.log)
    debug:   in Claude Code, type /ari-dotfiles and this file's path

    macOS shortcuts in $hotkeys (30 is ⌘⇧4, 31 is ⌃⌘⇧4; false is off, unset is macOS' default, on)
      before: $before
      after:  $(state)

    checks
    $checks"

    put() { printf '%s\n' "$report" > "$1" || echo "warning: capso: could not write $1" >&2; }
    /bin/mkdir -p "$logs"
    put "$logs/last.log"
    if [ -n "$first$changed" ]; then printf '%s\n----\n' "$report" >> "$logs/history.log"; fi
    if [ -n "$first" ]; then
      put "$warning"
      echo "capso: $result: $first (report: $warning)" >&2
    else
      /bin/rm -f "$warning"
      [ -z "$changed" ] || echo "capso: $result"
    fi
    exit 0
  '';
in
{
  config = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    home.packages = [ capso ];
    targets.darwin.defaults.${bundleId} = settings;
    home.activation.capsoTakeCmdShift4 = lib.hm.dag.entryAfter [ "copyApps" "setDarwinDefaults" ] ''
      run ${takeOver}
    '';
  };
}
