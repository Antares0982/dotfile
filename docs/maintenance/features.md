# Feature modules

## Architecture

### Host Composition

`hosts/{nixos,hk,rpi5,macbook}/configuration.nix` is the feature selection entry
point. Each host explicitly imports its role modules, selects features, and
provides host-specific package arguments through `_module.args`.

Each NixOS host flake constructs its system directly and explicitly lists its
platform modules, Cachix, agenix, and Home Manager where used. RPi uses the
Raspberry Pi builder; the other NixOS hosts use `nixpkgs.lib.nixosSystem`.
Their `specialArgs` remain `inputs`, `currentDevice`, and `agenix`. Feature
activation and business package selection belong to host or feature modules.

The macbook flake uses `nix-darwin.lib.darwinSystem` directly. WSL constructs its
system in its own flake while retaining the root `configuration.nix` dispatch
path; its feature composition remains outside the feature refactoring.

Use `inputs` for upstream module imports. `_module.args` is for ordinary
package dependencies, never for choosing imports. Imports stay static;
`mkIf` controls feature configuration.

### Device Metadata

`_make-device.nix` and the root device descriptors retain platform metadata and
legacy compatibility. New business features use module options, not device
flags. All six active hosts use the shared `antares.proxy` options, including WSL through its existing entry point.

`common/localFileDef.nix` derives user directory conventions. Human and shared
accounts remain in user modules. Dedicated service accounts belong to their
feature modules.

### Module Ownership

- `hosts/<name>/`: independent flake, lock file, and host choices.
- `modules/`: reusable feature implementations and shared option definitions.
- `common/`: shared base configuration and service policy.
- `pc/`, `rpi/`, `server/`, `mac/`: platform configuration and feature integrations.
- `packages/`: package construction without activation or account configuration.
- `secrets/`: encrypted sources and recipient authorization.
- `resource/`: scripts and static assets.

Features own their dedicated services, accounts, groups, secret deployments,
timers, paths, generators, activation hooks, packages, and firewall contributions.
Cross-feature integration exists only while its consumers are enabled. Shared
infrastructure and shared accounts remain independent.

## Feature refactoring

The refactoring covers `nixos`, `hk`, `rpi5`, and `macbook`. WSL is excluded;
keep its existing entry points and shared-module interfaces compatible.

Run `bash scripts/check-configs.sh <host> ...` using the validation scope in
[AGENTS.md](../../AGENTS.md): PC also checks affected other hosts; other machines
check only themselves unless the user explicitly requests broader validation.
The check evaluates locked configurations and feature scenarios without switching.
Stage new Nix files before evaluating Git-backed flakes.

Host configurations select features. Feature modules own their services,
dedicated account declarations, secret deployments, timers, permissions, and
network contributions. Shared accounts and infrastructure remain independent.
Disabling a feature never deletes persistent data or encrypted secret sources.
Commit and validate one feature migration before starting the next.

### Feature Controls

Edit the relevant host configuration; disabling a feature does not require
removing its imports. Native service options control their repository-specific
integration as well as the upstream service.

| Host | Controls |
|---|---|
| all seven hosts | `antares.starship.enable` ([settings](zsh.md#starship)) |
| all seven hosts | `antares.openai.enable` (defaults to `true`) |
| nixos, hk, rpi5 | `services.telegram-output-monitor-bot.enable`, `services.antares-rpc-client.enable`, `services.rabbitmq.enable` |
| all active hosts | `antares.proxy.{enable,insideGFW,lan}` |
| rpi5 | `services.antares-runners.instances.<name>.enable`, `antares.agent.enable`, `antares.qq.enable`, `antares.gitServer.enable`, `services.ssh-probe.enable` |
| hk | `antares.blog.enable`, `antares.blog.metrics.enable`, `antares.messaging.enable`, `mailserver.enable`, `services.mysql.enable`, `services.nginx.enable`, `services.forgejo.enable`, `services.openai-gateway.enable`, `antares.acme.enable` |
| nixos | `antares.desktop.enable`, `antares.wallpaper.enable`, `antares.rust.enable`, `antares.autostart.enable`, `antares.waitOnline.enable`, `services.mcp-nixos.enable` |
| nixos | `services.pipewire.enable`, `hardware.bluetooth.enable`, `i18n.inputMethod.enable`, `services.samba.enable`, `programs.steam.enable`, `programs.ydotool.enable` |
| nixos | `virtualisation.waydroid.enable` ([ARM64 games and debugging](#waydroid-on-pc)) |
| nixos | `antares.gpuUnlock.enable` (RTX 3090 at `0000:01:00.0`, enabled by the host) |
| nixos, wsl | `antares.gitSignUnlock.enable` (desktop startup on PC, user sessions on WSL) |
| wsl | `antares.windowsShell.enable` ([Windows shell](zsh.md#wsl-as-a-windows-shell), selected per session with `AS_WINDOWS_SHELL=1`) |
| macbook | `antares.nixShell.enable`, `antares.systemCompiler.enable` |

QQ components use `antares.qq.{napcat,relay,codex}.enable`. HK messaging components
use `antares.alice.enable`, `antares.trilug.enable`,
`services.telegram-bot-api.enable`, and `antares.agentFiles.enable`.
A stack's master switch dominates component selections. Blog metrics also
require the blog master switch.

GPU unlock requires a systemd initrd and runs before NVIDIA binds the card.
Its source and generated firmware are pinned to the tested revision. After
enabling or disabling it, rebuild and power off before booting the new generation.
Disabling removes its boot parameter, module, firmware and initrd service.
Suspend/resume persistence has not been validated; check the unlock again after
resume. Kernel/driver updates also require a new hardware check.

### Waydroid on PC

The PC uses Waydroid's nftables backend for its container bridge. After
activating the configuration, initialize the official x86_64 VANILLA image
once. Run the UI and Helper as the desktop user in niri.

```sh
sudo waydroid init -s VANILLA
sudo systemctl start waydroid-container
waydroid show-full-ui
```

Open `waydroid-helper`. Under Extensions → Arm Translation → ndk_translation,
install the `ndk_translation-chromeos_zork` build marked Android 13. Approve
the installation, let Helper apply its properties and restart the session,
then reopen the UI. Android shares the x86_64 host kernel and uses this native
bridge to load ARM64 game libraries. Rebuilds retain the images and installed
games. [Helper extension catalog](https://github.com/waydroid-helper/extensions/tree/master/arm_translation)

Enable USB debugging in Android's Developer options (tap the build number
seven times to reveal them). Once `waydroid status` shows an IP address,
connect from the host and accept the Android debugging prompt.

```sh
export ANDROID_SERIAL="$(waydroid status | awk '/^IP address:/ {print $NF}'):5555"
adb connect "$ANDROID_SERIAL"
adb shell getprop ro.product.cpu.abilist
adb shell getprop ro.dalvik.vm.native.bridge
adb shell dumpsys SurfaceFlinger | grep -i GLES
```

Expect `arm64-v8a`, `libndk_translation.so`, and an Intel/Mesa GLES renderer.
To exercise all three, install Luanti's **ARM 64-bit** APK and tap **Join Game**.
A populated server list also checks DNS and HTTPS through the PC's Mihomo
proxy. Use the package name to read logs from the running game.
[Luanti Android downloads](https://www.luanti.org/en/downloads/#android)

```sh
adb install -r ./luanti-5.18.0-arm64-v8a.apk
waydroid app launch net.minetest.minetest
adb logcat --pid="$(adb shell pidof -s net.minetest.minetest)"
```

For a split release, install the base APK and its matching splits together,
for example `adb install-multiple -r base.apk split_config.arm64_v8a.apk split_config.xxhdpi.apk`.
Open the base APK in `jadx-gui` for DEX inspection. Extract the desired
`lib/arm64-v8a/*.so` from the APK or ABI split and open it in Ghidra with
`nix shell nixpkgs#ghidra -c ghidra`. Use `waydroid session stop` to finish.

### OpenAI services

Set `antares.openai.enable = false;` in a host configuration to disable its
OpenAI services. With the shared default of `true`, individual feature switches
select the services deployed on each host.

| Host | Effect when disabled |
|---|---|
| HK | Stops `openai-gateway` and withdraws the agent file exchange at `tg.alyr.dev`, including its certificate declaration and credentials. Alice runs without `ANTARES_FILE_ROOT`. Alice plugins, Tri-LUG and the local Telegram Bot API remain independently managed. |
| RPi | Stops `antares-agent`, its updater and relay, QQ Codex (including its NapCat auth and login units), shared Codex auth and login, and the agent's Mihomo worker, path and guide. DeepSeek image moderation keeps its service and API credential. NapCat, the QQ RabbitMQ relay, its shared credentials and the main proxy stay active. |
| PC, WSL, MacBook, SZ, historical GZ | The switch has no deployment effect. The PC MCP service keeps its own switch, and interactive Codex CLI packages stay installed wherever selected. |

### Dependencies and State

- QQ relay and QQ Codex require NapCat. Alice can use the agent file exchange when enabled.
- Web features require nginx; configured certificates require ACME.
- Blog metrics require MySQL. The host ties MySQL backup activation to MySQL.
- Mihomo updates its subscriptions. TUN hosts use system routing for shells and Nix.
  Desktop autostart owns only repository updates and existing desktop housekeeping.
- Mihomo shares routing configuration across NixOS and Darwin. Darwin owns
  its launchd supervisor and PF anchor. HK/SZ use `antares.proxy.lan = false` and keep all
  proxy and API listeners on loopback.
- Agent proxy actions require both agent and the corresponding proxy feature.
- Remote broker endpoints and external application scripts remain external
  runtime dependencies; local service ordering does not establish ownership.

Missing required components produce evaluation assertions. Disable the whole
stack with its master switch, or explicitly disable its consumers first.
Disabling a feature removes declarations, not persistent data. Keep the existing
user-management policy; do not add `userdel`, recursive removals, database drops,
or automatic secret-source deletion. Shared `antares` and `alice` accounts stay.

HK retains the explicit `couch.chr.fan` certificate and legacy UDP ports in its
host configuration. Mail owns its certificates independently of the blog.
Nginx virtual hosts use `acmeRoot = null` to retain Cloudflare DNS challenges.
Historical database backups remain when blog metrics are disabled.

HK Forgejo uses the locked nixpkgs LTS package, SQLite, and the dedicated
`git:git` system account with home and state in `/var/lib/forgejo`.
`git.chr.fan` requires login and disables registration. Nginx terminates HTTPS;
Forgejo listens on `127.0.0.1:3000` and uses system OpenSSH on port 22.
Upload Git SSH keys through Forgejo; the old direct-login key is removed.
Disabling `services.forgejo.enable` removes its account, group, services,
package and virtual host declarations, preserving all persistent data.
The old `/home/git` repository is not migrated or automatically deleted.
See [administrator setup](build.md#hk-forgejo) after the first deployment.

HK services can call OpenAI at `http://127.0.0.1:61082/v1`. Any local process
can use the personal key's quota. Leave the Authorization header unset or use
a placeholder for SDKs that require a key. The gateway replaces that header
and uses Mihomo on port 1081 through the unit's `HTTPS_PROXY`.
Rotate `openai-personal-api-key.age` as a single raw key, authorized for PC
management and HK. Switching to the updated ciphertext restarts the gateway.
To test locally with Caddy and OpenSSL on PATH, run
`unshare -Urn sh -ec 'ip link set lo up; exec python3 scripts/test-openai-gateway.py'`.

RPi runners use the host flake's nixpkgs, independently of the Raspberry Pi
system nixpkgs. Preserve existing unit names, users, homes, registration data,
and package sources.
