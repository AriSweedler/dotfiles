# After copyApps, check that every app in ~/Applications/Home Manager Apps still has a valid code
# signature. macOS ties a privacy grant (Screen Recording, Accessibility, Camera, Microphone) to it:
# with a broken one, System Settings shows the switch on while macOS silently denies the app.
# nixpkgs' zoom-us broke this way and screen sharing stopped working. The check warns and does
# not fail the switch: the fix is to install that app as a cask instead.
{ config, lib, pkgs, ... }:
let
  apps = "${config.home.homeDirectory}/Applications/Home Manager Apps";
in
{
  config = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    home.activation.appSignatures = lib.hm.dag.entryAfter [ "copyApps" ] ''
      for app in "${apps}"/*.app; do
        [ -d "$app" ] || continue
        if ! /usr/bin/codesign --verify --deep "$app" 2>/dev/null; then
          echo "app-signatures: ''${app##*/} has an invalid code signature; macOS privacy permissions (Screen Recording, Accessibility, Camera) will silently fail for it. Install it as a cask instead (ari-dotfiles-nix, Add a tool)." >&2
        fi
      done
    '';
  };
}
