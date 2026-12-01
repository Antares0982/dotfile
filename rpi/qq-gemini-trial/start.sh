# Run as root on the Pi with the host's HTTP proxy URL (empty when disabled).
set -euo pipefail
proxy=${1?Supply the host HTTP proxy URL or an empty argument}
if [[ -n "$proxy" && ! "$proxy" =~ ^http://127\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+$ ]]; then
    echo "Expected a loopback HTTP proxy URL" >&2
    exit 2
fi
cd -- "$(dirname -- "$0")"
control=/run/qq-gemini-control
units=/run/systemd/system
gemini=qq-gemini-trial.service
restore=qq-gemini-restore.service
systemctl is-active --quiet qq-codex-agent.service
for unit in "$gemini" "$restore" qq-gemini-restore.timer; do
    state=$(systemctl show "$unit" -P ActiveState)
    [[ "$state" == inactive || "$state" == failed ]]
done
test ! -e /run/qq-gemini-trial.active
test ! -e "$units/qq-codex-agent.service.d/90-qq-gemini-trial.conf"
test ! -e "$control/armed"
test ! -e "$control/ready"
test -x /var/lib/qq-gemini-trial/app/.venv/bin/python
for secret in /run/qq-gemini-keys/{gemini,deepseek} /run/qq-codex-auth/token /run/agenix/{qqCodexAllowlist,openaiPersonalApiKey}; do
    test -s "$secret"
done
# Use nft from the running OS closure even if it is absent from the system PATH.
closure=$(nix-store -qR /run/current-system)
nft=$(awk '/\/[^/]+-nftables-[0-9][^/]*$/ {print $0 "/bin/nft"; exit}' <<<"$closure")
test -x "$nft"
install -d -m 0755 "$control"
install -m 0644 switch.sh host-report.py "$control/"
ln -sfn "$nft" "$control/nft"
printf 'http_proxy=%s\nhttps_proxy=%s\nno_proxy=127.0.0.1,localhost,::1\n' "$proxy" "$proxy" > "$control/network"
install -m 0644 "$gemini" "$restore" "$units/"
# Remove the previous trial's inactive rollback timer during migration.
rm -f "$units/qq-gemini-restore.timer"
systemctl daemon-reload
systemd-analyze verify "$units/$gemini" "$units/$restore"
touch "$control/armed"
if ! systemctl start "$gemini"; then
    systemctl start "$restore"
    exit 1
fi
systemctl show "$gemini" -p ActiveState -p ActiveEnterTimestamp -p RuntimeMaxUSec
