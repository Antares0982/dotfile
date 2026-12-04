# Proxy management and speed tests

## Shared Mihomo configuration

Set the three host options under `antares.proxy`. All default to false.

| Host | enable | insideGFW | lan |
|---|---|---|---|
| PC, RPi, MacBook | yes | yes | yes |
| WSL | no | yes | yes |
| SZ | yes | yes | no |
| HK | yes | no | no |

`enable` owns the service, subscription, clients and listeners. `insideGFW`
enables dual-stack TUN, system DNS and fail-closed egress. Shells and the
Nix daemon on TUN hosts use system routing without global proxy variables.
Services can still select a proxy listener explicitly, including on HK.
`lan` enables the authenticated WebUI and shares proxy listeners with the
home IPv4 network. Preserve GZ for historical evaluation only.

| Port | Purpose |
|---|---|
| 1081 | HTTP/SOCKS5, service policies; other traffic defaults to JP |
| 1082 | HTTP/SOCKS5, all traffic through GLOBAL |
| 1083 | HTTP/SOCKS5, direct |
| 17900 | MetaCubeXD `/ui/` and authenticated control API |
| 17901 | Private loopback bandwidth probes |

Home access requires the physical uplink, router 192.168.0.1, its configured
link-layer address, and client source 192.168.0.0/24. When replacing the
router, update the router identity for both platforms. Unknown networks retain
loopback access. The dashboard is on port 17900 at the host address (PC .2,
RPi .3, Mac .5). Obtain its local credential with `mihomoctl secret`.
HK and SZ expose 1081–1083 and the authenticated API exclusively on loopback.
Both omit the WebUI. Port 17901 always stays on loopback; only PC serves the
public Clash Mi override on port 18080.

```sh
mihomoctl tui
mihomoctl status
mihomoctl select JP 'exact node name'
mihomoctl update
mihomo-speed-test --refresh JP > results.json
mihomo-speed-test SG
curl --noproxy '' -x socks5h://127.0.0.1:1081 https://www.cloudflare.com/cdn-cgi/trace
```

In clashtui, press `3`, use `j/k` to select a policy or region, `l` to expand,
and Enter to choose its target. `h` returns to the group, `r` refreshes, `q` exits. Keep Rule
mode. Web UI and TUI use the same API; saved node choices survive restarts.
Nix owns ports and routing: edit `modules/mihomo-common.nix` and rebuild. Do not apply
clashtui File profiles to replace the managed daemon configuration.

Service groups are `Telegram`, `AI`, `Netflix`, `YouTube`, `国内` and `其他`.
On all hosts and mobile, Telegram defaults to SG. AI, Netflix and YouTube
follow `其他` (JP). `国内` defaults to DIRECT.
Private networks always go DIRECT; advertisements and carrier authentication
remain blocked. Service rules use upstream MRS domain/IP datasets instead of
separate JP/SG rule lists. Keep the core in Rule mode; 1082/1083 bypass those
rules through native listener targets.

1082 follows the GLOBAL selector even in Rule mode. Select SG, JP or DIRECT in
GLOBAL using the Web UI or TUI; 1081 keeps its service rules in Rule mode.
Global mode also sends 1081 through GLOBAL. The shared config defaults GLOBAL
to SG everywhere. Mihomo otherwise auto-generates GLOBAL
with DIRECT first. Saved selections override the configured default; existing
devices that saved DIRECT must select the desired region once. Restarts and
subscription updates retain that choice.

`全部节点` is an independent manual selector containing all subscription nodes,
without a region filter. Every service group and GLOBAL can select it. For
YouTube through Hong Kong, select a Hong Kong node in `全部节点`, then set
`YouTube → 全部节点` in the Web UI or TUI. Other service defaults stay unchanged.
All groups using `全部节点` share its selected node. The mobile override includes
this selector; update the remote override and reconnect after switching PC.

Subscriptions update hourly, rules daily. Downloads bootstrap subscriptions
through DIRECT, then fetch missing rules through JP. Empty region groups reject
connections. There is no automatic bandwidth-based selection timer.
The API credential persists under `/var/lib/mihomo-config`; node/provider
caches and selections use the native service's private state directory.
Disabling the feature preserves persistent files, including retired proxy data.

The subscription provider removes the traffic multiplier immediately before
the country flag, for example `Tokyo|HY|0.6🇯🇵` becomes `Tokyo|HY🇯🇵`.
The rule also handles the subscription's `|Onidel0.6🇦🇺` spelling. Protocols,
IPv6 labels and flags remain part of the saved name. On the first switch,
reselect any node previously saved with a multiplier in each affected selector.
Later changes to the multiplier preserve that selection.

On MacBook the launchd supervisor owns the utun descriptor, routes, system
DNS and PF anchor. The core runs as the dedicated `_mihomo` account, using
private state under `/var/db/antares-mihomo`. On first activation it imports the
previous selection cache. The CLI credential and speed-test lock remain in
the user's private state. On Mac, `clashtui` and `mihomoctl tui` both use
the authenticated local API on 17900. An explicit `clashtui --config-dir`
selects a separate client configuration. The utun routes leave the zero-address
lookup available for sockets bound to the physical interface. Compare
`route -n get 223.5.5.5` (utun) with `route -n get -ifscope en0 223.5.5.5`
(physical gateway, substitute the active interface). Startup failures keep
the PF guard installed.
Use a local console for the first switch. Check the WebRTC and DoH entries
in `chrome://policy`. Test sleep, wake and moving to
another network, including one with the same IPv4 subnet.

### WSL through the Windows gateway

WSL defaults to mirrored networking with Windows-provided DNS. The local
Mihomo service, TUN guard and proxy environment are disabled. In the Windows
user's `.wslconfig`, use `networkingMode=mirrored`, `dnsTunneling=true` and
`autoProxy=false` under `[wsl2]`.

Before changing the Windows routes, run `nixos-rebuild build --flake ./hosts/wsl#wsl`
from the repository root and keep its `result` symlink. After Windows can reach
the internet through the [RPi gateway](#windows-through-the-rpi-gateway), run
`sudo nixos-rebuild switch --store-path "$(readlink -f ./result)"` from the
same directory. This uses the already built closure offline. Save WSL work and
run `wsl.exe --terminate NixOS` then `wsl.exe -d NixOS` from PowerShell so WSL
regenerates its resolver configuration. In the new shell, check IPv4 and IPv6
route selection with `ip -4 route get 1.1.1.1` and
`ip -6 route get 2606:4700:4700::1111`, then fetch a hostname over both families.

### Optional local Mihomo on WSL

With `antares.proxy.enable = true`, WSL uses the distro's systemd, TUN device and resolver. In the Windows user's
`.wslconfig`, set `networkingMode=mirrored` under `[wsl2]`. Apply host changes
at a convenient `wsl --shutdown`. Check for existing Windows listeners on
1081–1083 and 17900. In elevated PowerShell, configure narrow Hyper-V rules:

```powershell
$id = '{40E0AC32-46A5-438A-A0B2-2B479E8F2E90}'
New-NetFirewallHyperVRule -Name MihomoHomeTCP -DisplayName 'Mihomo home TCP' -Direction Inbound -VMCreatorId $id -Protocol TCP -LocalPorts 1081,1082,1083,17900 -RemoteAddresses 192.168.0.0/24
New-NetFirewallHyperVRule -Name MihomoHomeUDP -DisplayName 'Mihomo home UDP' -Direction Inbound -VMCreatorId $id -Protocol UDP -LocalPorts 1081,1082,1083 -RemoteAddresses 192.168.0.0/24
```

Verify `/dev/net/tun`, nftables, the mirrored default gateway identity, communication
from a second LAN device and isolation on another network. WSL's TUN covers
Linux processes. Windows clients can opt into port 1081.

WSL sets `antares.proxy.clientAddress = "127.0.0.2"`. Mirrored networking can
route `127.0.0.1` TCP/UDP through Windows' `loopback0` before Linux's local table.
The client address drives explicit proxy URLs, API clients (including systemd
readiness), clashtui and the private bandwidth listener. `mihomo-loopback`
assigns this alternate address as a `/32` on `lo` before Mihomo starts, so the
kernel also chooses `.2` as the connection source. Without that address, replies
to the default `.1` source can still stall larger API/proxy responses.
Other hosts default to
`127.0.0.1`; LAN listener scope is independent. WSL also disables
`antares.mihomo.autoRedirect` to avoid the observed netlink `file exists` startup
error, retaining TUN `auto-route`. No priority-zero loopback rules are needed.
After changing these settings, test a fresh login shell, `mihomoctl status`,
ordinary curl and `curl --noproxy '*'`, then restart Mihomo and repeat without
temporary port 1081/17900 routing rules before switching permanently.

Windows clients use the mixed HTTP/SOCKS5 listener at `127.0.0.1:1081`.
In mirrored mode the host's connections arrive on `loopback0` with IPv4 source
and destination `127.0.0.1`. The WSL home and guard ingress chains accept TCP
and UDP on the configured mixed port for that path. This also carries the
SOCKS5 UDP relay. To test from Windows PowerShell:

```powershell
curl.exe --noproxy no-match.invalid --proxy http://127.0.0.1:1081 -I https://example.com
```

When WSL provides the Windows proxy, prefer `[wsl2] autoProxy=false` in the
Windows user's `.wslconfig`: Linux processes already use the local TUN, and importing
Windows' `.1` proxy back into WSL can give applications the wrong endpoint.
Keep `networkingMode=mirrored`. These Windows settings require a later WSL
restart to apply; do not interrupt a live repair with `wsl --shutdown`.
Windows applications using the proxy depend on WSL/Mihomo staying available;
the WSL TUN does not automatically proxy all Windows traffic.
See Microsoft's [networking documentation](https://learn.microsoft.com/en-us/windows/wsl/networking)
and [WSL settings](https://learn.microsoft.com/en-us/windows/wsl/wsl-config).

Keep launchd script paths in the system closure using Nix path interpolation.
`toString` on a source path loses its dependency context; garbage collection can
then remove the scripts while launchd still references them. Mac checks verify
that both supervisor and preparation scripts retain their dependency context.

Bandwidth tests use BENCH and port 17901 without touching JP or SG selections.
They sample every candidate for up to three seconds, then the best three for
five seconds each. Only successful final downloads enter the ranking. JSON
version 1 reports `node`, `mbps`, bytes and timing; failures exit nonzero.
Successful results are cached for ten minutes, invalidated by subscription
updates. Tests share a host-wide lock. Downloads consume subscription traffic.
Node selection verifies egress through BENCH/17901 under the same lock and
restores BENCH afterwards. It no longer relies on a region-specific port.

RPi agents use `mihomoctl --via-worker status/select/update/restart` and
`mihomo-speed-test --via-worker --refresh JP`. A sandboxed dynamic-user worker
reads fixed action requests under `.agent/mihomo`, with its API credential
provided by systemd. The agent cannot read that credential or select outside JP.
The agent guide is installed at `.agents/skills/mihomo/SKILL.md`.

Validation: `python3 resource/test_mihomo_tools.py`,
`python3 resource/test_mihomo_darwin.py`,
`python3 scripts/check-mihomo.py` on each deployed host, and
`bash scripts/check-configs.sh`. The live check verifies both protocols, egress
regions, rule matching, direct routing, forced routing and API authentication.
The tools package also runs its regression checks during builds. Linux startup
checks execute as a systemd dynamic user without a home directory; resolve
macOS home paths only on Darwin. Configuration evaluation alone does not test
this service environment.

## Windows through the RPi gateway

RPi enables `antares.mihomo.lanGateway`. Each Windows device can opt in
independently. Applications use the RPi's normal Rule policy for TCP and UDP.
Turn off any previous Windows manual proxy or application proxy settings
on the participating device so its connections use the gateway.
The home router continues to provide DHCP addresses and IPv6 prefixes.
Forwarding requires the verified home uplink and a source in its IPv4 subnet
or current on-link IPv6 prefixes. If the TUN disappears, the Pi drops forwarded
internet traffic. Its DNS endpoints follow the same gateway path.
Keep the RPi's DHCP reservation at `192.168.0.3`. Its wired IPv6 next hop
is link-local and survives ISP prefix changes. On the Pi, run
`ip -6 addr show dev end0 scope link` and copy the `fe80::` address
without the trailing `/64`. Keep that value for setup and recovery.

In an elevated PowerShell, choose the home adapter by its IPv4 address.
Run this on a home adapter with automatic gateways, and record its current DNS
settings. The routes persist across restarts and follow that adapter. Restore
automatic settings before taking a laptop to a different network.

```powershell
Get-NetIPConfiguration
$i = (Get-NetAdapter -Name 'Ethernet').ifIndex   # use the displayed adapter name
Get-NetIPInterface -InterfaceIndex $i | Select-Object AddressFamily,IgnoreDefaultRoutes
Get-DnsClientServerAddress -InterfaceIndex $i
Get-NetRoute -InterfaceIndex $i -DestinationPrefix '0.0.0.0/0','::/0'
```

Keep automatic default routes and IPv6 router discovery enabled. Install two
more-specific routes per address family to prefer the Pi for internet traffic.
The on-link LAN routes still take precedence. Both DNS addresses belong to the
Pi's TUN. Set them after checking that Windows selects the Pi for both families.

```powershell
$pi6 = Read-Host 'IPv6 link-local address from the Pi'
foreach ($prefix in '0.0.0.0/1','128.0.0.0/1','::/1','8000::/1') {
    $hop = if ($prefix.Contains(':')) { $pi6 } else { '192.168.0.3' }
    New-NetRoute -InterfaceIndex $i -DestinationPrefix $prefix -NextHop $hop -RouteMetric 1 -ErrorAction Stop
}
Find-NetRoute -RemoteIPAddress 1.1.1.1
Find-NetRoute -RemoteIPAddress 2606:4700:4700::1111
```

When both lookups select the Pi, set the adapter's DNS servers.

```powershell
Set-DnsClientServerAddress -InterfaceIndex $i -ServerAddresses '198.18.0.2','fdfe:dcba:9876::2'
Clear-DnsClientCache
```

Check both next hops, then confirm the same choices after reconnecting the
adapter. Also check with Wi-Fi or a VPN active if the device uses several
interfaces. A and AAAA lookups for the test domain should return fake IPs.
In the Pi dashboard, open Connections while fetching a site and check the
Windows source address and selected rule. LAN peers remain directly reachable.

```powershell
Find-NetRoute -RemoteIPAddress 1.1.1.1
Find-NetRoute -RemoteIPAddress 2606:4700:4700::1111
Resolve-DnsName www.cloudflare.com -Type A -Server 198.18.0.2 -DnsOnly
Resolve-DnsName www.cloudflare.com -Type AAAA -Server fdfe:dcba:9876::2 -DnsOnly
curl.exe --noproxy "*" -4 https://www.cloudflare.com/cdn-cgi/trace
curl.exe --noproxy "*" -6 https://www.cloudflare.com/cdn-cgi/trace
Test-NetConnection 192.168.0.3 -Port 22
```

To restore automatic gateways and DNS, select the same adapter again and run
the commands below. For an adapter with manually assigned DNS servers, supply
the recorded addresses to `Set-DnsClientServerAddress` instead of resetting.

```powershell
$i = (Get-NetAdapter -Name 'Ethernet').ifIndex
$pi6 = Read-Host 'IPv6 next hop recorded during setup'
Set-DnsClientServerAddress -InterfaceIndex $i -ResetServerAddresses
foreach ($prefix in '0.0.0.0/1','128.0.0.0/1','::/1','8000::/1') {
    $hop = if ($prefix.Contains(':')) { $pi6 } else { '192.168.0.3' }
    foreach ($store in 'PersistentStore','ActiveStore') {
        Remove-NetRoute -InterfaceIndex $i -DestinationPrefix $prefix -NextHop $hop -PolicyStore $store -Confirm:$false -ErrorAction SilentlyContinue
    }
}
Clear-DnsClientCache
```

See Microsoft's [route configuration](https://learn.microsoft.com/en-us/powershell/module/nettcpip/new-netroute)
and [interface settings](https://learn.microsoft.com/en-us/powershell/module/nettcpip/set-netipinterface).

## TUN and DNS

Every core uses the same DNS upstream policy, including headless HK. On Linux
TUN hosts systemd-resolved sends system queries to Mihomo. Both IP families use fake IPs. Domains in the
`cn` rule set use AliDNS over direct DoH for domestic CDN selection. Default
lookups use Cloudflare DoH through `其他`. Node names and the exact subscription host
use a separate bootstrap resolver. Home-enabled hosts resolve `.lan` and `.home.arpa` through the verified home router. Chrome uses system DNS and disables unproxied WebRTC UDP.

The `mihomo-guard` service loads its own nftables table before NetworkManager.
While Mihomo is stopped, public traffic fails closed. The PC home subnet retains SSH, Samba and discovery. On SZ conntrack marks
public service connections on eth0 and routes their replies through the main
table. Verify new SSH sessions, Source queries on UDP 27015 and HTTPS on
8443 from outside while the core is stopped (`python3 scripts/check-sz-ingress.py`).
A UDP reply first selects the physical source address using its source port;
only replies to tracked incoming public connections pass the egress firewall. Set a timed rollback before switching. Direct queries to router
DNS from applications are blocked on the physical interface. On the PC, qBittorrent uses the physical IPv4/IPv6 default routes for peers,
trackers and DNS, including while Mihomo is stopped. Its desktop service and
the installed launcher use `qbittorrent.slice`. A socket-creation BPF program
applies mark `0x5142` before source selection. Rule 72 selects the main table
and the egress guard accepts marked local TCP/UDP. The launcher provides real
DNS answers through AliDNS within the application’s mount namespace. The
desktop unit backs up the managed proxy settings and restores them when disabled.
Check the physical route with `ip -4 route get 1.1.1.1 mark 0x5142` and
`ip -6 route get 2606:4700:4700::1111 mark 0x5142`. Compare the unmarked routes
and inspect qBittorrent’s sockets with `sudo ss -ntupe`.

Run `bash scripts/check-mihomo-guard.sh` with network namespace privileges
and nftables on PATH to exercise the guard in isolation.
Test a new configuration locally with a timed rollback to the previous system
closure. Run `python3 scripts/check-mihomo.py`, then repeat the browser DNS
and WebRTC tests. During a supervised service stop, check literal public IPv4
and IPv6, UDP, raw router DNS, and LAN access from another device. Test a fresh
provider cache in a separate private runtime directory. Preserve production
state.

## Clash Mi on Android

PC enables `antares.mihomo.mobileRules` and serves
`http://192.168.0.2:18080/clashmi-pc-routing.js` to home-LAN IPv4 clients.
The public script combines the PC routing policy and subscription naming rule.
The existing `clashmi-pc-routing.yaml` URL continues to serve the routing policy
for clients still using the YAML override.

In Clash Mi, keep the normal Clash-format node subscription. Create a new remote
override using the JS URL and type `js`. Set its update interval to one hour
and appended built-in override to `内置－不覆写`. Bind it to the node subscription
as the core override, update at home and reconnect. Reselect the desired node
once under its new name. This also applies when migrating from the YAML override.

The phone keeps its own nodes, subscription updates, ports and control API.
The override uses the PC's effective DNS, IPv6 and routing rules, including
the `cn` resolver policy and final `MATCH,REJECT`.
It also enables TUN on Android.
Proxy groups and rule providers come from `antares.mihomo.policy`.
Regional groups use native `include-all` and filters to discover the phone's
nodes. The JS override renames inline nodes locally and applies the same name
rule to the phone's proxy providers.
Old subscription policy groups and rules are replaced rather than retained.
Select `Telegram → SG`, `其他 → JP`, and `国内 → DIRECT` in the phone dashboard.
Each device stores its own selections; PC Web UI changes do not synchronize.

### Keeping PC and mobile in sync

When changing PC Mihomo behavior, share every feature that Clash Mi can use.
Define public routing rules, groups and providers once in `modules/mihomo-common.nix`.
For portable core settings such as DNS, export the effective PC value from
`settings` in `modules/mihomo.nix` after the TUN overlay has been applied.
When introducing a new portable field, include it in the mobile export and
compare it with the PC template in `resource/test_mihomo_mobile.py` in the same change.
Keep Linux interface settings, nftables and Chrome policies on the PC.
Clash Mi manages Android VPN routing and app selection. Keep credentials,
node subscriptions and control listeners private to each device.

Switching the PC publishes both generated overrides at their LAN URLs.
On the phone, update the bound remote override and reconnect to apply it.
Rule-provider datasets refresh independently each day. The service sends
fresh content even when a client caches the normalized Nix store timestamp.

Clash Mi checks overdue remote overrides on startup, returning to the foreground
and VPN connection. Its Android implementation does not run the desktop's
periodic timer, so the interval is not a guaranteed background schedule. Open
the app at home to trigger an overdue update; reconnect to apply it. Off-LAN
or while PC is asleep, failed downloads preserve the last downloaded file.
See the [upstream implementation](https://github.com/KaringX/clashmi/blob/main/lib/app/modules/profile_patch_manager.dart).

Validate both files in the generated override directory against the public
`mihomo-base.json` template passed to `mihomo-config.service` with
`python3 resource/test_mihomo_mobile.py GENERATED_YAML PC_TEMPLATE_JSON` (with PyYAML and Node), and run
`bash scripts/check-configs.sh nixos rpi5`. After switching, fetch the URL from
another LAN device and run the normal live proxy check.
