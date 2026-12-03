#!/usr/bin/env python3
"""Sync preferences and MCP servers into Claude Desktop's config.

Merges claude/desktop-preferences.json into the config's "preferences", and
the MCP server template from claude/desktop-mcp-servers.json (placeholders
resolved from beeminder-utils/.env) into "mcpServers". Other keys the app
writes are left alone.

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


def get_claude_desktop_config_path() -> Path | None:
    if platform.system() == "Darwin":
        return (
            Path.home()
            / "Library"
            / "Application Support"
            / "Claude"
            / "claude_desktop_config.json"
        )

    # WSL → Windows
    if "microsoft" in platform.uname().release.lower():
        try:
            win_user = (
                subprocess.check_output(
                    ["cmd.exe", "/C", "echo %USERNAME%"],
                    stderr=subprocess.DEVNULL,
                )
                .decode()
                .strip()
            )
        except (subprocess.CalledProcessError, OSError):
            return None
        return Path(
            f"/mnt/c/Users/{win_user}/AppData/Roaming/Claude/claude_desktop_config.json"
        )

    return None


def get_beeminder_utils_path() -> str:
    """Return the native OS path to beeminder-utils (Windows path on WSL)."""
    if platform.system() == "Darwin":
        return str(BEEMINDER_UTILS)

    if "microsoft" in platform.uname().release.lower():
        try:
            win_user = (
                subprocess.check_output(
                    ["cmd.exe", "/C", "echo %USERNAME%"],
                    stderr=subprocess.DEVNULL,
                )
                .decode()
                .strip()
            )
        except (subprocess.CalledProcessError, OSError):
            return str(BEEMINDER_UTILS)
        return f"C:\\Users\\{win_user}\\code\\beeminder-utils"

    return str(BEEMINDER_UTILS)


def resolve_mcp_servers() -> tuple[dict, str] | None:
    """Return the MCP servers with placeholders filled, plus the secret to redact."""
    if not BEEMINDER_ENV.is_file():
        print(
            "[env] beeminder-utils not found at ~/code/beeminder-utils, skipping MCP sync"
        )
        return None

    env = read_env(BEEMINDER_ENV)
    repo_path = get_beeminder_utils_path()
    sep = "\\" if "\\" in repo_path else "/"
    mcp_server_path = repo_path + sep + "mcp_server.py"
    token = env.get("BEEMINDER_AUTH_TOKEN", "")

    def replace_placeholders(obj):
        if isinstance(obj, str):
            return (
                obj.replace("__BEEMINDER_MCP_SERVER__", mcp_server_path)
                .replace("__BEEMINDER_USERNAME__", env.get("BEEMINDER_USERNAME", ""))
                .replace("__BEEMINDER_AUTH_TOKEN__", token)
            )
        if isinstance(obj, dict):
            return {k: replace_placeholders(v) for k, v in obj.items()}
        if isinstance(obj, list):
            return [replace_placeholders(v) for v in obj]
        return obj

    servers = json.loads(TEMPLATE.read_text())
    servers.pop("$schema", None)  # the template's schema reference, not a server
    return replace_placeholders(servers), token


def main():
    dry_run = os.environ.get("dry", "0") in ("1", "2")

    config_path = get_claude_desktop_config_path()
    if config_path is None or not config_path.is_file():
        # The app creates this file on first launch; rerun env after that.
        print("[env] Claude Desktop config not found, skipping Claude Desktop sync")
        return

    print("[env] Syncing Claude Desktop preferences and MCP servers...")
    config = json.loads(config_path.read_text())
    config.setdefault("preferences", {}).update(json.loads(PREFERENCES.read_text()))

    token = ""
    resolved = resolve_mcp_servers()
    if resolved is not None:
        servers, token = resolved
        config.setdefault("mcpServers", {}).update(servers)

    if dry_run:
        # Redact resolved secrets: dry-run output lands in terminals and logs
        rendered = json.dumps(
            {k: config.get(k) for k in ("preferences", "mcpServers")}, indent=2
        )
        if token:
            rendered = rendered.replace(token, "<redacted>")
        print("[env] [DRY_RUN] Would write:", rendered)
    else:
        config_path.write_text(json.dumps(config, indent=2) + "\n")
        print("[env] Claude Desktop config updated")


if __name__ == "__main__":
    main()
