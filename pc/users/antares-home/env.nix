{ pkgs, ... }:
let
  envs = pkgs.callPackage ./_env.nix { };
in
{
  home.sessionVariables = envs.envs;
}
