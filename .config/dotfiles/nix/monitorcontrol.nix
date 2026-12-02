# MonitorControl (brightness and volume keys for external displays), at the version
# monitorcontrol-pin.json names, with its own updater kept off.
#
# Nix copies the app into ~/Applications/Home Manager Apps at every switch. MonitorControl's updater
# (Sparkle) rewrote that copy in place to 4.4.0 on 2026-12-02 while nixpkgs still had 4.3.3, so the
# next switch would have put 4.3.3 back. The version has one owner, the pin, and Sparkle no longer
# checks or installs by itself (its menu's "Check for Updates…" still works by hand).
#
# The pin is its own JSON file so it can move without touching Nix: version, url and hash of the
# upstream release DMG, the same keys nixpkgs' package reads (src.url, src.outputHash).
{ lib, pkgs, ... }:
let
  pin = builtins.fromJSON (builtins.readFile ./monitorcontrol-pin.json);
  monitorcontrol = pkgs.monitorcontrol.overrideAttrs (_: {
    inherit (pin) version;
    src = pkgs.fetchurl { inherit (pin) url hash; };
  });
in
lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
  home.packages = [ monitorcontrol ];

  # Sparkle reads these from the app's user defaults ahead of its Info.plist; written at each switch,
  # so turning automatic checks back on in the app lasts only until the next one.
  targets.darwin.defaults."app.monitorcontrol.MonitorControl" = {
    SUEnableAutomaticChecks = false;
    SUAutomaticallyUpdate = false;
  };
}
