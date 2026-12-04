{
  config,
  lib,
  inputs,
  pkgs,
  ...
}:
let
  c = config.services.group-chat-agent;
  secret = name: config.age.secrets.${name}.path;
  groupFeature =
    config.antares.qq.enable
    && config.antares.qq.group.enable
    && config.antares.openai.enable
    && config.services.simple-moderation.enable;
  gpt = "group-chat-gpt";
  launcher = pkgs.writeShellScript "group-chat-codex" ''
    set -eu
    export GH_TOKEN="$(${pkgs.coreutils}/bin/cat "$CREDENTIALS_DIRECTORY/github")"
    exec ${c.package}/bin/group-chat-worker gpt
  '';
in
{
  imports = [ inputs.group-chat-agent.nixosModules.default ];
  options.antares.qq.group.enable = lib.mkEnableOption "multi-agent group conversations";
  config = lib.mkMerge [
    { services.group-chat-agent.enable = groupFeature; }
    (lib.mkIf c.enable {
      assertions = [
        {
          assertion = config.services.napcat.enable && config.services.simple-moderation.enable;
          message = "Group chat requires NapCat and simple-moderation.";
        }
      ];
      age.secrets = {
        groupChatConfig.file = ../secrets/group-chat-config.age;
        groupChatGeminiKey.file = ../secrets/group-chat-gemini-key.age;
        groupChatDeepseekPersona.file = ../secrets/group-chat-deepseek-persona.age;
        groupChatGeminiPersona.file = ../secrets/group-chat-gemini-persona.age;
        openaiPersonalApiKey.file = ../secrets/openai-personal-api-key.age;
        qqCodexGhToken.file = ../secrets/qq-codex-gh-token.age;
        l4d2-rcon.file = ../secrets/l4d2-rcon.age;
        qqRelayEnv.file = ../secrets/qq-relay-env.age;
      };
      services.group-chat-agent = {
        configFile = secret "groupChatConfig";
        credentials = {
          gateway = {
            napcat = "/run/group-chat-napcat/token";
            classifier = secret "openaiPersonalApiKey";
          };
          gpt = {
            image = secret "openaiPersonalApiKey";
            github = secret "qqCodexGhToken";
          };
          gemini = {
            model = secret "groupChatGeminiKey";
            persona = secret "groupChatGeminiPersona";
            image = secret "openaiPersonalApiKey";
            search = secret "simpleModerationKey";
          };
          deepseek = {
            persona = secret "groupChatDeepseekPersona";
            model = secret "simpleModerationKey";
            image = secret "openaiPersonalApiKey";
            search = secret "simpleModerationKey";
          };
        };
        extraPackages = [
          pkgs.nix
          pkgs.gh
        ];
        environment = {
          http_proxy = lib.mkIf config.antares.proxy.exportEnvironment config.antares.proxy.httpUrl;
          https_proxy = lib.mkIf config.antares.proxy.exportEnvironment config.antares.proxy.httpUrl;
          no_proxy = "127.0.0.1,localhost,::1";
          TZ = ":/etc/localtime";
        };
        codexSettings = {
          model_provider = "openai-http";
          model_providers.openai-http = {
            name = "OpenAI";
            base_url = "https://chatgpt.com/backend-api/codex";
            wire_api = "responses";
            requires_openai_auth = true;
            supports_websockets = false;
          };
          mcp_servers.animegarden.url = "https://api.animes.garden/mcp";
        };
        codexMounts = [
          "/nix/var/nix/daemon-socket"
          "/run/group-chat-game/password:/etc/group-chat-game/password"
        ];
      };
      users.users.group-chat-gpt.extraGroups = [ "codex-auth-clients" ];
      systemd.services.group-chat-napcat = {
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          UMask = "0077";
          RuntimeDirectory = "group-chat-napcat";
          RuntimeDirectoryMode = "0700";
          EnvironmentFile = secret "qqRelayEnv";
        };
        restartTriggers = [ config.age.secrets.qqRelayEnv.file ];
        script = ''printf '%s' "$NAPCAT_WS_TOKEN" > /run/group-chat-napcat/token'';
      };
      systemd.services.group-chat-game = {
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          RuntimeDirectory = "group-chat-game";
          RuntimeDirectoryMode = "0711";
          LoadCredential = "rcon:${secret "l4d2-rcon"}";
        };
        restartTriggers = [ config.age.secrets.l4d2-rcon.file ];
        script = ''${pkgs.coreutils}/bin/install -m 0400 -o ${gpt} "$CREDENTIALS_DIRECTORY/rcon" /run/group-chat-game/password'';
      };
      systemd.services.group-chat-workspaces.restartTriggers = [
        config.age.secrets.groupChatConfig.file
      ];
      systemd.services.group-chat-gateway = {
        restartTriggers = [ config.age.secrets.groupChatConfig.file ];
        requires = [ "group-chat-napcat.service" ];
        after = [
          "group-chat-napcat.service"
          "napcat.service"
          "simple-moderation.service"
        ];
        wants = [ "simple-moderation.service" ];
      };
      systemd.services.group-chat-gpt = {
        restartTriggers = [ config.age.secrets.groupChatConfig.file ];
        after = [
          "codex-auth.service"
          "group-chat-game.service"
        ];
        requires = [
          "codex-auth.service"
          "group-chat-game.service"
        ];
        environment = {
          L4D2_RCON_PASSWORD_FILE = "/etc/group-chat-game/password";
          NIX_REMOTE = "daemon";
          NIX_CONFIG = "experimental-features = nix-command flakes";
        };
        serviceConfig.ExecStart = lib.mkForce "${launcher}";
      };
      systemd.services.group-chat-deepseek.restartTriggers = [
        config.age.secrets.groupChatConfig.file
        config.age.secrets.groupChatDeepseekPersona.file
      ];
      systemd.services.group-chat-gemini.restartTriggers = [
        config.age.secrets.groupChatConfig.file
        config.age.secrets.groupChatGeminiKey.file
        config.age.secrets.groupChatGeminiPersona.file
      ];
    })
  ];
}
