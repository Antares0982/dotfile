set -euo pipefail
control=/run/qq-gemini-control
trial=/var/lib/qq-gemini-trial
gemini=qq-gemini-trial.service
codex=qq-codex-agent.service
nft=$control/nft
table=qq_gemini_trial
socket_filter='( cgroup = /system.slice/qq-codex-agent.service and dst 127.0.0.1 and dport = :3001 )'

codex_socket() {
    ss -Hnt state established "$socket_filter"
}

exec 9>"$control/switch.lock"
flock -x 9

case "$1" in
    isolate)
        test -e "$control/armed"
        systemctl is-active --quiet "$codex"
        pid=$(systemctl show "$codex" -P MainPID)
        old_socket=$(codex_socket)
        test -n "$old_socket"
        printf '%s\n' "$pid" > "$control/codex-pid"
        uid=$(id -u qq-codex-agent)
        "$nft" -f - <<RULES
create table inet $table
add chain inet $table output { type filter hook output priority -150; policy accept; }
add rule inet $table output meta skuid $uid ip daddr 127.0.0.1 tcp dport 3001 reject with tcp reset
add rule inet $table output meta skuid $uid ip6 daddr ::1 tcp dport 3001 reject with tcp reset
RULES
        ss -Knt state established "$socket_filter" >/dev/null
        remaining=$(codex_socket)
        test -z "$remaining"
        test "$(systemctl show "$codex" -P MainPID)" = "$pid"
        echo "Codex PID $pid isolated from NapCat"
        ;;
    ready)
        remaining=$(codex_socket)
        test -z "$remaining"
        test "$(systemctl show "$codex" -P MainPID)" = "$(cat "$control/codex-pid")"
        date --iso-8601=seconds > "$trial/started-at"
        touch "$control/ready"
        ;;
    restore)
        # A concurrent manual start must either see a disarmed trial or install
        # its gate after restoration. Both operations hold this same lock.
        test "$(systemctl show "$gemini" -P MainPID)" = 0
        rm -f "$control/armed"
        tables=$("$nft" list tables)
        if grep -Fxq "table inet $table" <<<"$tables"; then
            "$nft" delete table inet "$table"
        fi
        systemctl start "$codex"
        for ((i=0; i<30; i++)); do
            connected=$(codex_socket)
            if [[ -n "$connected" ]]; then break; fi
            sleep 1
        done
        test -n "$connected"
        pid=$(systemctl show "$codex" -P MainPID)
        echo "Codex PID $pid reconnected to NapCat"
        date --iso-8601=seconds > "$trial/restored-at"
        if [[ -e "$control/ready" ]]; then
            python3 "$trial/app/deploy/report.py" > "$trial/trial-report.json.tmp"
            mv "$trial/trial-report.json.tmp" "$trial/trial-report.json"
            python3 "$control/host-report.py" "$trial" "$control/codex-pid" "$pid"
            rm -f "$control/ready"
        fi
        ;;
    *) exit 2 ;;
esac
