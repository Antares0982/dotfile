{ pkgs, lib, ... }:
let
  commonEnv = import ../../../common/shellEnv.nix;
  localFileDef = import ../../../common/localFileDef.nix {
    username = "antares";
  };
  nix-zshell = (import ../../../packages { inherit pkgs; }).nix-zshell;
in
rec {
  inherit localFileDef;
  inherit (localFileDef) username userhome;
  inherit (commonEnv) sysBin;
  usernameCap = "Antares";
  envs = {
    GITHUB_DIR = localFileDef.githubDir;
    SCRIPT_DIR = localFileDef.scriptDir;
    GPG_TTY = "$TTY";
    NIX_BUILD_SHELL = "${nix-zshell}/bin/nix-zshell";
    NIX_DOT_FILES = "${localFileDef.githubDir}/Nix";
    EDITOR = "nvim";
  };
}
