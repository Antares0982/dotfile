{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.antares.mihomo;
  base = builtins.fromJSON (builtins.readFile ../resource/mihomo-base.json);
  proxy = config.antares.proxy;
  tun = (builtins.fromJSON (builtins.readFile ../resource/mihomo-tun.json)).tun;
  address = if proxy.lan then "0.0.0.0" else proxy.clientAddress;
  domains = [
    "cn"
    "private"
    "apple-cn"
    "tld-cn"
    "category-games@cn"
    "category-ads-all"
    "category-ai-!cn"
    "telegram"
    "netflix"
    "youtube"
    "google"
    "dlsite"
    "steam"
    "nixos"
  ];
  provider = kind: name: {
    type = "http";
    behavior = if kind == "geosite" then "domain" else "ipcidr";
    format = "mrs";
    url = "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/${kind}/${name}.mrs";
    path = "./rules/${name}${lib.optionalString (kind == "geoip") "-ip"}.mrs";
    interval = 86400;
    proxy = "JP";
  };
  providers =
    builtins.listToAttrs (
      map (name: {
        inherit name;
        value = provider "geosite" name;
      }) domains
    )
    // builtins.listToAttrs (
      map
        (name: {
          name = "${name}-ip";
          value = provider "geoip" name;
        })
        [
          "cn"
          "telegram"
          "netflix"
        ]
    );
  blocked = [
    "config.cmpassport.com"
    "www.cmpassport.com"
    "wap.cmpassport.com"
    "onekey1.cmpassport.com"
    "log1.cmpassport.com"
    "smsks1.cmpassport.com"
    "verify.cmpassport.com"
    "opencloud.wostore.cn"
    "auth.wosms.cn"
    "id.mail.wo.cn"
    "mdn.open.wo.cn"
    "hmrz.wo.cn"
    "nishub1.10010.com"
    "nissc1.10010.com"
    "enrichgw.10010.com"
    "id6.me"
    "open.e.189.cn"
    "114dev.com"
    "onepass.geetest.com"
  ];
  rules =
    base.rules
    ++ [
      "RULE-SET,category-ads-all,REJECT"
    ]
    ++ map (domain: "DOMAIN-KEYWORD,${domain},REJECT") blocked
    ++ [
      "RULE-SET,category-ai-!cn,AI"
      "RULE-SET,telegram,Telegram"
      "RULE-SET,telegram-ip,Telegram,no-resolve"
      "RULE-SET,netflix,Netflix"
      "RULE-SET,netflix-ip,Netflix,no-resolve"
      "RULE-SET,youtube,YouTube"
      "RULE-SET,dlsite,DLsite"
      "RULE-SET,nixos,NixOS"
      "RULE-SET,private,DIRECT"
      "DOMAIN-SUFFIX,steamcommunity.com,Steam"
      "RULE-SET,steam,DIRECT"
      "RULE-SET,google,Google"
    ]
    ++ map (name: "RULE-SET,${name},国内") [
      "cn"
      "apple-cn"
      "tld-cn"
      "category-games@cn"
    ]
    ++ map (keyword: "DOMAIN-KEYWORD,${keyword},DIRECT") [
      "torrent"
      "peer_id="
      "info_hash"
      "get_peers"
      "find_node"
      "BitTorrent"
      "announce_peer"
    ]
    ++ [
      "RULE-SET,cn-ip,国内"
      "MATCH,其他"
      "MATCH,REJECT"
    ];
  regionGroup = name: filter: {
    inherit name filter;
    type = "select";
    include-all = true;
    empty-fallback = "REJECT";
  };
  regions = [
    "JP"
    "HK"
    "US"
    "SG"
  ];
  choices = regions ++ [ "全部节点" ];
  allChoices = [ "其他" ] ++ choices;
  selectGroup = name: proxies: {
    inherit name proxies;
    type = "select";
  };
  moveFirst = x: y: ([ x ] ++ lib.remove x y);
  groups = [
    (selectGroup "其他" choices)
    (selectGroup "Telegram" (moveFirst "SG" allChoices))
    (selectGroup "AI" allChoices)
    (selectGroup "Netflix" allChoices)
    (selectGroup "YouTube" allChoices)
    (selectGroup "DLsite" allChoices)
    (selectGroup "Steam" (moveFirst "HK" allChoices))
    (selectGroup "NixOS" (moveFirst "HK" allChoices))
    (selectGroup "Google" allChoices)
    (selectGroup "国内" ([ "DIRECT" ] ++ choices))
    (regionGroup "JP" "(?i)Japan|日本|🇯🇵|\\bJP\\b")
    (regionGroup "HK" "(?i)HongKong|香港|🇭🇰|\\bHK\\b")
    (regionGroup "US" "(?i)America|美国|🇺🇸|\\bUS\\b")
    (regionGroup "SG" "(?i)Singapore|新加坡|狮城|🇸🇬|\\bSG\\b")
    (regionGroup "全部节点" ".*")
  ];
  policy = {
    proxy-groups = groups ++ [
      (
        (selectGroup "GLOBAL" ((map (group: group.name) groups) ++ [ "DIRECT" ]))
        // {
          default-selected = "SG";
        }
      )
    ];
    rule-providers = providers;
    inherit rules;
  };
  listener = name: port: proxy: {
    inherit name port proxy;
    type = "mixed";
    listen = address;
    udp = true;
  };
  settings =
    builtins.removeAttrs base [
      "socks-port"
      "port"
      "listeners"
      "proxy-groups"
      "rule-providers"
      "rules"
    ]
    // policy
    // {
      allow-lan = proxy.lan;
      bind-address = address;
      lan-allowed-ips = [
        "127.0.0.0/8"
        "192.168.0.0/24"
      ];
      dns = base.dns // {
        nameserver-policy =
          base.dns.nameserver-policy
          // lib.optionalAttrs proxy.lan {
            "+.lan" = "udp://192.168.0.1:53#DIRECT";
            "+.home.arpa" = "udp://192.168.0.1:53#DIRECT";
          };
      };
      tun =
        if proxy.insideGFW then
          tun
          // {
            auto-redirect = cfg.autoRedirect;
            route-exclude-address =
              (
                if proxy.lan then
                  tun.route-exclude-address
                else
                  lib.remove "192.168.0.0/24" tun.route-exclude-address
              )
              ++ lib.optional (config.virtualisation.waydroid.enable or false) "192.168.240.0/24";
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            device = "utun";
            auto-detect-interface = false;
            auto-route = false;
            auto-redirect = false;
            dns-mode = "disabled";
          }
        else
          base.tun;
      mixed-port = cfg.port;
      external-controller = "${address}:17900";
      external-controller-cors = {
        allow-origins = [
          "http://${proxy.clientAddress}:17900"
          "http://localhost:17900"
        ]
        ++ cfg.dashboardOrigins;
        allow-private-network = true;
      };
      proxy-groups = policy.proxy-groups ++ [ ((regionGroup "BENCH" ".*") // { hidden = true; }) ];
      listeners = [
        (listener "global" (cfg.port + 1) "GLOBAL")
        (listener "direct" (cfg.port + 2) "DIRECT")
        (
          (listener "bandwidth-test" 17901 "BENCH")
          // {
            listen = proxy.clientAddress;
            udp = false;
          }
        )
      ];
    };
in
{
  options.antares.mihomo = {
    autoRedirect = lib.mkOption {
      type = lib.types.bool;
      default = cfg.publicInterface == null;
      description = "Enable Linux TUN auto-redirect; disable on WSL mirrored networking.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 1081;
    };
    publicInterface = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[a-zA-Z0-9_.-]+");
      default = null;
      description = "Physical interface serving public connections during TUN operation.";
    };
    dashboardOrigins = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional dashboard origins allowed by the control API.";
    };
    settings = lib.mkOption {
      type = lib.types.attrs;
      internal = true;
      readOnly = true;
      default = settings;
    };
    policy = lib.mkOption {
      type = lib.types.attrs;
      internal = true;
      readOnly = true;
      default = policy;
    };
  };

  config = lib.mkIf proxy.enable {
    assertions = [
      {
        assertion =
          cfg.port <= 65533
          && !(builtins.elem 17900 (lib.range cfg.port (cfg.port + 2)))
          && !(builtins.elem 17901 (lib.range cfg.port (cfg.port + 2)));
        message = "Mihomo proxy ports must not overlap control or test ports.";
      }
    ];
  };
}
