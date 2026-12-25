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
  # No key yet: captureAllInOne captureAreaAndPin captureLastArea editClipboardImage pinFromClipboard
  # recordFullscreen selfTimerCapture togglePins translateTypedText. The editor's own tool keys
  # (A arrow, T text, ...) are fixed in Capso's code.
  shortcuts = {
    captureAreaAndAnnotate = key "4" [ "cmd" "shift" ];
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
  # place, and Screen Recording granted. Any miss, and macOS' shortcuts are neither read nor written, so
  # a Mac is never left with a dead ⌘⇧4. It never fails the switch. The arguments are for a test.
  takeOver = pkgs.writeShellScript "capso-take-cmd-shift-4" ''
    app=''${1:-"${config.home.homeDirectory}/Applications/Home Manager Apps/Capso.app"}
    settings=''${2:-${bundleId}}
    tcc=''${3:-"/Library/Application Support/com.apple.TCC/TCC.db"}
    hotkeys=''${4:-com.apple.symbolichotkeys}

    not_ready() {
      echo "warning: capso: macOS' own ⌘⇧4 not checked, left as it is: $1" >&2
      exit 0
    }

    [ "$(/usr/bin/defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null)" = ${lib.escapeShellArg pin.version} ] \
      || not_ready "Capso ${pin.version} is not installed"
    /usr/bin/codesign --verify --deep "$app" 2>/dev/null \
      || not_ready "Capso's code signature is not valid"

    # jq evens out the key order of the shortcuts' JSON, which Capso may write its own way.
    setting() {
      [ "$(/usr/bin/defaults read "$settings" "$1" 2>/dev/null | ${pkgs.jq}/bin/jq -cS . 2>/dev/null)" = "$2" ] \
        || not_ready "its setting $1 is not in place"
    }
    ${lib.concatStrings (lib.mapAttrsToList (name: v: ''
      setting ${name} ${lib.escapeShellArg (shown v)}
    '') settings)}
    # Reading this database takes Full Disk Access: a failed read is "not checked", not "not granted".
    allowed=$(/usr/bin/sqlite3 -readonly "$tcc" "select auth_value from access where service = 'kTCCServiceScreenCapture' and client = '${bundleId}'" 2>/dev/null) \
      || not_ready "could not check its Screen Recording permission; give this terminal Full Disk Access, then switch again"
    [ "$allowed" = 2 ] \
      || not_ready "it has no Screen Recording permission; grant it in System Settings, then switch again"

    changed=
    off() {
      now=$(/usr/bin/defaults export "$hotkeys" - 2>/dev/null \
        | /usr/bin/plutil -extract "AppleSymbolicHotKeys.$1.enabled" raw -o - - 2>/dev/null)
      [ "$now" = false ] && return
      if /usr/bin/defaults write "$hotkeys" AppleSymbolicHotKeys -dict-add "$1" "$2"; then
        changed=1
      else
        echo "capso: could not turn off macOS shortcut $1" >&2
      fi
    }
    ${lib.concatStrings (lib.mapAttrsToList (id: parameters: ''
      off ${id} ${lib.escapeShellArg (lib.generators.toPlist { escape = true; } {
        enabled = false;
        value = { inherit parameters; type = "standard"; };
      })}
    '') macShortcuts)}
    if [ -n "$changed" ]; then
      echo "capso: turned off macOS' own ⌘⇧4 and ⌃⌘⇧4"
      # Loads the change into the running session; without it, it waits for the next login.
      /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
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
