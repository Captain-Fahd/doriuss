# Linux desktop build environment for NixOS. From client/: `nix-shell`, then the usual flutter commands.
# Flakes-only systems: nix-shell -I nixpkgs=flake:nixpkgs
{ pkgs ? import <nixpkgs> { } }:
let
  # libwebrtc (from flutter_webrtc, for voice) links against these without saying where they are.
  runtime = with pkgs; [ libsecret libgbm libdrm libpulseaudio ];
in
pkgs.mkShell {
  packages = with pkgs; [ flutter pkg-config ] ++ runtime;
  shellHook = ''
    export LDFLAGS="-Wl,-rpath-link,${pkgs.libgbm}/lib -Wl,-rpath-link,${pkgs.libdrm}/lib''${LDFLAGS:+ $LDFLAGS}"
    export LD_LIBRARY_PATH="${pkgs.lib.makeLibraryPath runtime}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  '';
}
