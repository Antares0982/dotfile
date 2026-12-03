{
  config,
  lib,
  ...
}:
{
  imports = [
    ./antares-agent.nix
    ./configuration.nix
    ./monitor.nix
    ./rpc-client.nix
    ./nix.nix
    ./packages.nix
    ../modules/nixos/runners.nix
    ./ssh-probe.nix
    ./git-server.nix
    ./user.nix
    ../modules/openai.nix
    ../modules/proxy.nix
    ../modules/mihomo.nix
    ./napcat.nix
    ./qq.nix
    ./qq-credentials.nix
    ./qq-relay.nix
    ./simple-moderation.nix
    ./group-chat-agent.nix
    ./qq-codex-agent.nix
    ./codex-auth.nix
  ]
  ++ [
    ../common/agenix.nix
    ../common/env.nix
    ../common/gnupg.nix
    ../common/nix.nix
    ../common/rabbitmq.nix
    ../common/time.nix
    ../common/zsh.nix
    ../common/nix-zshell.nix
  ];
  config = lib.mkMerge [
    { nixpkgs.config.allowUnfree = true; }
    (lib.mkIf (!config.antares.openai.enable) {
      antares.agent.enable = lib.mkForce false;
      services.qq-codex-agent.enable = lib.mkForce false;
    })
  ];
}
