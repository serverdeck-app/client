"""Refresh the checked-in desktop asset from a full ServerDeck workspace."""
import argparse
import json
from pathlib import Path

CLIENT = Path(__file__).resolve().parents[1]
SOURCE = CLIENT.parent / "serverdeck-plugin"
TARGET = CLIENT / "assets" / "codex.json"
PLUGIN = "plugins/serverdeck"
SKILLS = ("inventory", "diagnostics", "logs", "install", "server-updates", "remove", "catalog", "files")


def bundle():
    paths = {".agents/plugins/marketplace.json", f"{PLUGIN}/.codex-plugin/plugin.json"}
    paths.update({f"{PLUGIN}/.mcp.json", f"{PLUGIN}/launch.sh", f"{PLUGIN}/.mcp.unix.json"})
    paths.update(f"{PLUGIN}/skills/serverdeck-{name}/SKILL.md" for name in SKILLS)
    actual = set()
    for item in SOURCE.rglob("*"):
        if item.is_symlink() or getattr(item, "is_junction", lambda: False)():
            raise ValueError("Unexpected link in plugin")
        if item.is_file():
            actual.add(item.relative_to(SOURCE).as_posix())
    if actual != paths | {"README.md"}:
        raise ValueError("Unexpected Codex plugin inventory")
    contents = {key: (SOURCE / key).read_text(encoding="utf-8") for key in sorted(paths)}
    manifest = json.loads(contents[f"{PLUGIN}/.codex-plugin/plugin.json"])
    if manifest["version"] != "0.6.0" or manifest["name"] != "serverdeck":
        raise ValueError("Unexpected plugin version or name")
    return (json.dumps(contents, ensure_ascii=False, indent=2) + "\n").encode()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    windows = {
        "command": "powershell.exe", "cwd": ".",
        "args": ["-NoLogo", "-NoProfile", "-NonInteractive", "-Command",
                 (CLIENT / "tools/codex_connect.ps1").read_text(encoding="utf-8")],
    }
    unix = {
        "command": "/bin/sh", "cwd": ".", "args": ["./launch.sh"],
        "env_vars": ["DBUS_SESSION_BUS_ADDRESS", "XDG_RUNTIME_DIR"],
    }
    for filename, server in ((".mcp.json", windows), (".mcp.unix.json", unix)):
        server["startup_timeout_sec"] = 95
        path = SOURCE / PLUGIN / filename
        text = json.dumps({"mcpServers": {"serverdeck": server}}, indent=2) + "\n"
        if args.check:
            if path.read_text(encoding="utf-8") != text:
                raise SystemExit(f"Stale {filename}")
        else:
            path.write_text(text, encoding="utf-8", newline="\n")
    data = bundle()
    if args.check:
        if TARGET.read_bytes().replace(b"\r\n", b"\n") != data:
            raise SystemExit("Stale Codex plugin asset")
    else:
        TARGET.write_bytes(data)
