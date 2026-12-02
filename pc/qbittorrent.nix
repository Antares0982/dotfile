{
  config,
  lib,
  pkgs,
  ...
}:
let
  direct =
    config.antares.desktop.enable && config.antares.proxy.enable && config.antares.proxy.insideGFW;
  uid = toString config.users.users.antares.uid;
  slice = "qbittorrent.slice";
  cgroup = "/sys/fs/cgroup/user.slice/user-${uid}.slice/user@${uid}.service/${slice}";
  mark = "0x5142";
  attach = pkgs.runCommandCC "qbittorrent-mark-sockets" { buildInputs = [ pkgs.libbpf ]; } ''
    $CC -O2 -Wall -Werror -DQBIT_CGROUP='"${cgroup}"' -DQBIT_MARK=${mark} \
      ${../resource/qbittorrent-socket-mark.c} -lbpf -o "$out"
  '';
  nss = pkgs.runCommand "qbittorrent-nsswitch.conf" { } ''
    sed 's/^hosts:.*/hosts: files dns/' ${config.environment.etc."nsswitch.conf".source} > "$out"
  '';
  dns = pkgs.writeText "qbittorrent-resolv.conf" ''
    nameserver 223.5.5.5
    nameserver 223.6.6.6
  '';
  prepare = pkgs.replaceVars ../resource/qbittorrent-startup.py {
    qbittorrent = lib.getExe pkgs.qbittorrent;
    gdbus = lib.getExe' pkgs.glib "gdbus";
  };
  launcher = pkgs.writeShellScript "qbittorrent-direct" ''
    set -eu
    if ! ${pkgs.gnugrep}/bin/grep -Fq '/${slice}/' /proc/self/cgroup; then
      exec ${pkgs.systemd}/bin/systemd-run --user --scope --quiet --collect \
        --slice=${slice} -- "$0" "$@"
    fi
    /run/wrappers/bin/sudo -n -- ${attach}
    ${pkgs.python3}/bin/python3 ${prepare} --set-direct
    dns_mounts=()
    if [[ -d /run/nscd ]]; then dns_mounts+=(--tmpfs /run/nscd); fi
    exec ${pkgs.bubblewrap}/bin/bwrap --dev-bind / / \
      --ro-bind ${nss} "$(${pkgs.coreutils}/bin/realpath /etc/nsswitch.conf)" \
      --ro-bind ${dns} "$(${pkgs.coreutils}/bin/realpath /etc/resolv.conf)" \
      "''${dns_mounts[@]}" -- ${lib.getExe pkgs.qbittorrent} "$@"
  '';
  package = pkgs.symlinkJoin {
    name = "qbittorrent-direct-${pkgs.qbittorrent.version}";
    paths = [ pkgs.qbittorrent ];
    postBuild = ''ln -sfn ${launcher} "$out/bin/qbittorrent"'';
    meta.mainProgram = "qbittorrent";
  };
  ip = "${pkgs.iproute2}/bin/ip";
  installRoutes = pkgs.writeShellScript "qbittorrent-routes" ''
    set -eu
    for family in -4 -6; do
      # A missing physical route must not fall through to Mihomo's table.
      if ! ${ip} "$family" rule show pref 73 | ${pkgs.gnugrep}/bin/grep -q 'fwmark ${mark} unreachable'; then
        ${ip} "$family" rule add pref 73 fwmark ${mark} unreachable
      fi
      if ! ${ip} "$family" rule show pref 72 | ${pkgs.gnugrep}/bin/grep -q 'fwmark ${mark} lookup main'; then
        ${ip} "$family" rule add pref 72 fwmark ${mark} lookup main
      fi
    done
  '';
  allow = pkgs.writeText "qbittorrent-egress.nft" ''
    insert rule inet mihomo_guard egress meta iif 0 meta mark ${mark} meta l4proto { tcp, udp } counter accept
  '';
  load = "${pkgs.nftables}/bin/nft -f ${allow}";
in
{
  options.antares.desktop.qbittorrentPackage = lib.mkOption {
    type = lib.types.package;
    readOnly = true;
    internal = true;
    default = if direct then package else pkgs.qbittorrent;
  };
  config = lib.mkIf direct {
    security.sudo.extraRules = [
      {
        users = [ "antares" ];
        commands = [
          {
            command = ''${attach} ""'';
            options = [ "NOPASSWD" ];
          }
        ];
      }
    ];
    systemd.services.mihomo-guard.serviceConfig = {
      ExecStart = lib.mkAfter [ load ];
      ExecReload = lib.mkAfter [ load ];
    };
    systemd.services.qbittorrent-routes = {
      description = "Route qBittorrent sockets through the main routing table";
      wantedBy = [ "multi-user.target" ];
      before = [
        "mihomo-guard.service"
        "shutdown.target"
      ];
      requiredBy = [ "mihomo-guard.service" ];
      unitConfig.DefaultDependencies = false;
      after = [ "systemd-modules-load.service" ];
      conflicts = [ "shutdown.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = installRoutes;
        ExecStopPost =
          lib.concatMap
            (family: [
              "-${ip} ${family} rule del pref 72 fwmark ${mark} lookup main"
              "-${ip} ${family} rule del pref 73 fwmark ${mark} unreachable"
            ])
            [
              "-4"
              "-6"
            ];
      };
    };
  };
}
