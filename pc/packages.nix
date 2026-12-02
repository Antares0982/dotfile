{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  localPackages = import ../packages { inherit pkgs; };
  renewal = inputs.renewal.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  imports = [ ../common/packages.nix ];
  # alphabet order
  environment.systemPackages = with pkgs; [
    actionlint
    android-tools
    antigravity-cli
    aria2
    blender
    localPackages.blender-mcp
    cheat
    clang-tools
    cmake
    codex
    # discord
    element-desktop
    ffmpeg
    gcc
    gdb
    gdu
    google-chrome
    haruna
    imagemagick
    localPackages.vtune
    # kdePackages.dolphin
    kdePackages.gwenview
    kdePackages.kolourpaint
    # kdePackages.konsole
    libnotify
    # libreoffice
    nix-output-monitor
    nixos-shell
    opencode
    openssl
    perf
    pyright
    config.antares.desktop.qbittorrentPackage
    renewal
    ruff
    shfmt
    telegram-desktop
    thunderbird
    tor-browser
    tumbler
    typora
    umu-launcher
    unar
    xarchiver
  ];
}
