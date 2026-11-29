"""Register turn events alongside existing Codex and Claude Code user hooks."""
import json
import os
from pathlib import Path
import shlex
import tempfile

root = Path(__file__).resolve().parents[1]
binary = root / "build/WaitaSecondIsland.app/Contents/MacOS/WaitaSecondIsland"
if not binary.is_file():
    raise SystemExit("Build the island with scripts/bundle.sh first.")

for name, path in [
    ("Codex", Path(os.environ.get("CODEX_HOME", Path.home() / ".codex")) / "hooks.json"),
    ("Claude", Path(os.environ.get("CLAUDE_CONFIG_DIR", Path.home() / ".claude")) / "settings.json"),
]:
    original = path.read_text() if path.exists() else "{}"
    config = json.loads(original)
    hooks = config.setdefault("hooks", {})
    events = {"UserPromptSubmit": "start", "Stop": "stop", "SessionEnd": "cancel", "PermissionRequest": "input", "PreToolUse": "input"}
    if name == "Claude":
        events["Notification"] = "input"
        events["StopFailure"] = "cancel"
    changed = False
    for event, action in events.items():
        group = {"hooks": [{"type": "command", "command": shlex.join([str(binary), "--agent-event", name, action])}]}
        if event == "PreToolUse":
            group["matcher"] = "^AskUserQuestion$" if name == "Claude" else "^(request_user_input|request_user_input_async)$"
        if event == "Notification":
            group["matcher"] = "^(agent_needs_input|elicitation_dialog|elicitation_url_dialog)$"
        groups = hooks.setdefault(event, [])
        if group not in groups:
            groups.append(group)
            changed = True
    if changed:
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as tmp:
            json.dump(config, tmp, indent=2)
            tmp.write("\n")
        os.replace(tmp.name, path)
    print(f"{name} turn hooks configured at {path}")
