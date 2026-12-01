"""Add host-side verification to the Gemini trial's aggregate usage report."""

import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path

trial, pid_file, current_pid = sys.argv[1:]
directory = Path(trial)
report = directory / "trial-report.json"
data = json.loads(report.read_text())
start = "@" + str(int(datetime.fromisoformat(data["started"]).timestamp()))
end = "@" + str(int(datetime.fromisoformat(data["restored"]).timestamp()) + 1)
journal = subprocess.check_output(
    [
        "journalctl",
        "-u",
        "qq-codex-agent",
        "--since",
        start,
        "--until",
        end,
        "--no-pager",
        "--quiet",
        "-o",
        "cat",
    ],
    text=True,
)
data["codex"] = {
    "pid_at_cutover": int(Path(pid_file).read_text()),
    "pid_at_reconnect": int(current_pid),
    "napcat_reconnected": True,
    "daily_summaries": {
        status: journal.count("Profile summary " + status + " chat=")
        for status in ("saved", "failed", "skipped")
    },
}
tmp = report.with_suffix(".tmp")
tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
tmp.replace(report)
