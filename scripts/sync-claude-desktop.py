#!/usr/bin/env python3
"""Sync preferences and MCP servers into Claude Desktop's config.

Merges claude/desktop-preferences.json into the config's "preferences", and
the MCP server template from claude/desktop-mcp-servers.json (placeholders
resolved from beeminder-utils/.env) into "mcpServers". Other keys the app
writes are left alone.

Prints the keys that changed, comma-separated, or nothing when the config is
already right. Only the names: MCP servers hold secrets.

Not every setting can be managed here: the Code font lives in the app's
browser storage, not this file.

Works on both macOS and WSL (writing to the Windows filesystem).
"""

from __future__ import annotations

import json
import os
import platform
import subprocess
from pathlib import Path

DOTFILES_DIR = Path(__file__).resolve().parent.parent
TEMPLATE = DOTFILES_DIR / "claude" / "desktop-mcp-servers.json"
PREFERENCES = DOTFILES_DIR / "claude" / "desktop-preferences.json"
BEEMINDER_UTILS = Path.home() / "code" / "beeminder-utils"
BEEMINDER_ENV = BEEMINDER_UTILS / ".env"


def read_env(path: Path) -> dict[str, str]:
    env = {}
    for line in path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        env[key.strip()] = value.strip()
    return env


def windows_user() -> str | None:
    """Return the Windows username when running in WSL, else None."""
    if "microsoft" not in platform.uname().release.lower():
        return None
    try:
        output = subprocess.check_output(
            ["cmd.exe", "/C", "echo %USERNAME%"], stderr=subprocess.DEVNULL
        )
    except (subprocess.CalledProcessError, OSError):
        return None
    return output.decode().strip()


def get_claude_desktop_config_path() -> Path | None:
    if platform.system() == "Darwin":
        return (
            Path.home()
            / "Library"
            / "Application Support"
            / "Claude"
            / "claude_desktop_config.json"
        )

    win_user = windows_user()
    if win_user is None:
        return None
    return Path(
        f"/mnt/c/Users/{win_user}/AppData/Roaming/Claude/claude_desktop_config.json"
    )


def get_beeminder_utils_path() -> str:
    """Return the native OS path to beeminder-utils (Windows path on WSL)."""
    win_user = windows_user()
    if win_user is None:
        return str(BEEMINDER_UTILS)
    return f"C:\\Users\\{win_user}\\code\\beeminder-utils"


def resolve_mcp_servers() -> dict:
    """Return the MCP servers with placeholders filled; none without beeminder-utils."""
    if not BEEMINDER_ENV.is_file():
        return {}

    env = read_env(BEEMINDER_ENV)
    repo_path = get_beeminder_utils_path()
    sep = "\\" if "\\" in repo_path else "/"
    mcp_server_path = repo_path + sep + "mcp_server.py"

    def replace_placeholders(obj):
        if isinstance(obj, str):
            return (
                obj.replace("__BEEMINDER_MCP_SERVER__", mcp_server_path)
                .replace("__BEEMINDER_USERNAME__", env.get("BEEMINDER_USERNAME", ""))
                .replace("__BEEMINDER_AUTH_TOKEN__", env.get("BEEMINDER_AUTH_TOKEN", ""))
            )
        if isinstance(obj, dict):
            return {k: replace_placeholders(v) for k, v in obj.items()}
        if isinstance(obj, list):
            return [replace_placeholders(v) for v in obj]
        return obj

    servers = json.loads(TEMPLATE.read_text())
    servers.pop("$schema", None)  # the template's schema reference, not a server
    return replace_placeholders(servers)


def main():
    dry_run = os.environ.get("dry", "0") in ("1", "2")

    config_path = get_claude_desktop_config_path()
    if config_path is None or not config_path.is_file():
        # The app creates this file on first launch; rerun env after that.
        return

    config = json.loads(config_path.read_text())
    wanted = {
        "preferences": json.loads(PREFERENCES.read_text()),
        "mcpServers": resolve_mcp_servers(),
    }

    changed = []
    for section, values in wanted.items():
        current = config.get(section) or {}
        changed += [
            f"{section}.{key}"
            for key, value in values.items()
            if key not in current or current[key] != value
        ]
        if values:
            config[section] = current | values

    if not changed:
        return
    if not dry_run:
        config_path.write_text(json.dumps(config, indent=2) + "\n")
    print(", ".join(changed))


if __name__ == "__main__":
    main()
