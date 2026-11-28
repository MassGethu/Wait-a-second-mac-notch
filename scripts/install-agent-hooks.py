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
    events = {"UserPromptSubmit": "start", "Stop": "stop", "SessionEnd": "cancel"}
    if name == "Claude":
        events["StopFailure"] = "cancel"
    changed = False
    for event, action in events.items():
        group = {"hooks": [{"type": "command", "command": shlex.join([str(binary), "--agent-event", name, action])}]}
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
