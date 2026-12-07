"""Set Codex's personal approval defaults while preserving app-written state."""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

APPROVAL_SETTINGS = {
    "approval_policy": "on-request",
    "approvals_reviewer": "auto_review",
}


def sync_approvals(config: Path) -> None:
    if not config.exists():
        config.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        defaults = {**APPROVAL_SETTINGS, "default_permissions": ":workspace"}
        try:
            fd = os.open(config, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            pass
        else:
            with os.fdopen(fd, "w") as new_config:
                for key, value in defaults.items():
                    new_config.write(f"{key} = {json.dumps(value)}\n")
            return

    if not shutil.which("codex"):
        print("[env] Install the Codex CLI and rerun dotfiles env to sync approvals into the existing Codex config.")
        return

    edits = [
        {"keyPath": key, "value": value, "mergeStrategy": "replace"}
        for key, value in APPROVAL_SETTINGS.items()
    ]
    initialize = {"id": 1, "method": "initialize", "params": {"clientInfo": {"name": "dotfiles", "version": "1"}}}
    write = {"id": 2, "method": "config/batchWrite", "params": {"edits": edits}}
    # Keep stdin open until the server replies. EOF shuts it down even with requests pending.
    with subprocess.Popen(
        ["codex", "app-server", "--stdio"],
        cwd=config.parent,
        env={**os.environ, "CODEX_HOME": str(config.parent)},
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        text=True,
    ) as server:
        server.stdin.write(f'{json.dumps(initialize)}\n{{"method":"initialized"}}\n{json.dumps(write)}\n')
        server.stdin.flush()
        for line in server.stdout:
            reply = json.loads(line)
            if "error" in reply and reply.get("id") in (1, 2):
                raise SystemExit("[env] Codex rejected the approval settings. Check your Codex config and CLI version.")
            if reply.get("id") == 2 and "result" in reply:
                return
        raise SystemExit("[env] Codex exited before saving the approval settings.")


if __name__ == "__main__":
    sync_approvals(Path(sys.argv[1]).expanduser().absolute())
