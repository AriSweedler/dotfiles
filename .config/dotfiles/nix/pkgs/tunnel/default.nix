# tunnel, the Rust portal for an ssh tunnel (paint, preview, open), built from the shared flake's
# tunnel input: the checkout's HEAD at a `dotfiles switch` (it overrides the input with
# ~/dotfiles/.config/tunnel), the locked commit otherwise. bin/tunnel-dev keeps the edit-and-run
# loop. Its one crate, libc, is the one the repo's Cargo.lock pins, fetched by its checksum.
{ rustPlatform, src }:
rustPlatform.buildRustPackage {
  pname = "tunnel";
  version = "0";
  inherit src;
  cargoLock.lockFile = "${src}/Cargo.lock";
}
