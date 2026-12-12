# Linux desktop build environment for NixOS. From client/: `nix-shell`, then the usual flutter commands.
# Flakes-only systems: nix-shell -I nixpkgs=flake:nixpkgs
{ pkgs ? import <nixpkgs> { } }:
let
  # Newer nixpkgs renamed xorg.libXfoo to libxfoo; accept either.
  x = new: old: pkgs.${new} or pkgs.xorg.${old};
  # Loaded at run time: libsecret for the login keyring, and everything libwebrtc (from flutter_webrtc,
  # for voice) links against without saying where it is, and PipeWire, which it opens to capture the screen on Wayland.
  runtime = with pkgs; [
    libsecret glib libgbm libdrm libpulseaudio pipewire
    (x "libx11" "libX11") (x "libxext" "libXext") (x "libxfixes" "libXfixes")
    (x "libxrandr" "libXrandr") (x "libxdamage" "libXdamage") (x "libxcomposite" "libXcomposite")
  ];
in
pkgs.mkShell {
  packages = with pkgs; [ flutter pkg-config ] ++ runtime;
  shellHook = ''
    export LDFLAGS="-Wl,-rpath-link,${pkgs.libgbm}/lib -Wl,-rpath-link,${pkgs.libdrm}/lib''${LDFLAGS:+ $LDFLAGS}"
    export LD_LIBRARY_PATH="${pkgs.lib.makeLibraryPath runtime}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  '';
}
