#!/usr/bin/env python3
"""Antigravity Stop hook for DAT Study App.

Runs deterministic quick verification (tool/verify_all.sh --quick) when the
agent finishes a turn with modified Dart/asset/test/verification files.

Contract (strict protojson camelCase):
- Reads JSON from stdin (cwd, terminationReason, continuationActive,
  executionNum, artifactDirectoryPath, conversationId, workspacePaths, ...).
- Emits ONLY valid JSON on stdout:
    {"decision": "allow"}
  or
    {"decision": "continue", "reason": "..."}
- All diagnostics go to stderr.
- Working directory when invoked by Antigravity is `.agents/`, so the
  workspace root is always resolved from stdin `cwd` (with fallbacks).
"""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

MAX_RETRIES = int(os.environ.get("VERIFY_STOP_MAX_RETRIES", "2"))

RELEVANT_PREFIXES = (
    "lib/",
    "test/",
    "assets/",
)
RELEVANT_EXACT = {
    "pubspec.yaml",
    "pubspec.lock",
    "analysis_options.yaml",
    "tool/check_visibility.dart",
    "tool/verify_questions.dart",
    "tool/verify_all.sh",
}


def emit(payload: dict) -> None:
    sys.stdout.write(json.dumps(payload) + "\n")
    sys.stdout.flush()


def allow() -> None:
    emit({"decision": "allow"})


def log_err(msg: str) -> None:
    sys.stderr.write(f"[verify_stop_hook] {msg}\n")
    sys.stderr.flush()


def read_stdin_json() -> dict:
    raw = sys.stdin.read()
    if not raw.strip():
        return {}
    return json.loads(raw)


def resolve_workspace_root(data: dict) -> Path:
    cwd = data.get("cwd")
    if isinstance(cwd, str) and cwd.strip() and os.path.isdir(cwd):
        return Path(cwd).resolve()
    ws_paths = data.get("workspacePaths")
    if isinstance(ws_paths, list):
        for p in ws_paths:
            if isinstance(p, str) and p.strip() and os.path.isdir(p):
                return Path(p).resolve()
    # Script lives in <root>/.agents/scripts/verify_stop_hook.sh
    return Path(__file__).resolve().parents[2]


def state_file_path(data: dict) -> Path:
    artifact_dir = data.get("artifactDirectoryPath")
    if isinstance(artifact_dir, str) and artifact_dir.strip():
        base = Path(artifact_dir) / "scratch"
    else:
        base = Path(tempfile.gettempdir())
    base.mkdir(parents=True, exist_ok=True)
    return base / ".verify_stop_state.json"


def load_state(path: Path) -> dict:
    try:
        if path.is_file():
            loaded = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                return loaded
    except Exception as exc:
        log_err(f"Could not read state file {path}: {exc}")
    return {}


def save_state(path: Path, state: dict) -> None:
    try:
        path.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
    except Exception as exc:
        log_err(f"Could not write state file {path}: {exc}")


def is_relevant_path(rel_path: str) -> bool:
    p = rel_path.strip().strip('"')
    if not p:
        return False
    if p.endswith(".dart"):
        return True
    if p in RELEVANT_EXACT:
        return True
    return any(p.startswith(prefix) for prefix in RELEVANT_PREFIXES)


def has_relevant_changes(root: Path) -> bool:
    try:
        proc = subprocess.run(
            ["git", "-C", str(root), "status", "--porcelain", "--untracked-files=all"],
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
    except Exception as exc:
        log_err(f"git status failed: {exc}")
        return False

    if proc.returncode != 0:
        log_err(f"git status exited {proc.returncode}: {proc.stderr.strip()}")
        return False

    for line in proc.stdout.splitlines():
        if len(line) < 4:
            continue
        path_part = line[3:]
        if " -> " in path_part:
            old_path, new_path = path_part.split(" -> ", 1)
            if is_relevant_path(old_path) or is_relevant_path(new_path):
                return True
        elif is_relevant_path(path_part):
            return True
    return False


def format_failure_tail(stdout: str, stderr: str, max_lines: int = 20, max_chars: int = 1200) -> str:
    combined = "\n".join(part for part in (stdout.strip(), stderr.strip()) if part)
    lines = combined.splitlines()
    tail = "\n".join(lines[-max_lines:]) if lines else "No output captured."
    if len(tail) > max_chars:
        tail = "..." + tail[-max_chars:]
    return tail


def main() -> int:
    try:
        data = read_stdin_json()
    except Exception as exc:
        log_err(f"Invalid stdin JSON: {exc}")
        allow()
        return 0

    # Guardrail 1: only gate normal end-of-turn stops.
    termination_reason = data.get("terminationReason", "")
    if termination_reason != "NO_TOOL_CALL":
        allow()
        return 0

    conv_id = str(data.get("conversationId") or "default")
    continuation_active = bool(data.get("continuationActive", False))
    root = resolve_workspace_root(data)
    st_path = state_file_path(data)
    state = load_state(st_path)

    # Guardrail 2: skip pure Q&A / docs-only turns with zero cost.
    if not has_relevant_changes(root):
        if conv_id in state:
            state.pop(conv_id, None)
            save_state(st_path, state)
        allow()
        return 0

    # Guardrail 3: cap automatic continuations per turn/conversation.
    # continuationActive is false when a new user turn begins, so reset count.
    if continuation_active:
        attempts = int(state.get(conv_id, {}).get("retries", 0))
    else:
        attempts = 0

    if attempts >= MAX_RETRIES:
        log_err(f"Retry cap reached ({attempts}/{MAX_RETRIES}) for {conv_id}; allowing stop.")
        state.pop(conv_id, None)
        save_state(st_path, state)
        allow()
        return 0

    verify_script = root / "tool" / "verify_all.sh"
    if not verify_script.is_file():
        log_err(f"Verification script not found at {verify_script}; failing open.")
        allow()
        return 0

    try:
        proc = subprocess.run(
            ["bash", str(verify_script), "--quick"],
            cwd=str(root),
            capture_output=True,
            text=True,
            timeout=110,
            check=False,
        )
    except subprocess.TimeoutExpired:
        attempts += 1
        state[conv_id] = {"retries": attempts}
        save_state(st_path, state)
        emit(
            {
                "decision": "continue",
                "reason": (
                    f"Verification timed out after 110s (tool/verify_all.sh --quick, "
                    f"attempt {attempts}/{MAX_RETRIES}). Please investigate and re-run "
                    "verification before finishing."
                ),
            }
        )
        return 0
    except Exception as exc:
        log_err(f"Failed to run verification script: {exc}")
        allow()
        return 0

    if proc.returncode == 0:
        if conv_id in state:
            state.pop(conv_id, None)
            save_state(st_path, state)
        allow()
        return 0

    attempts += 1
    state[conv_id] = {"retries": attempts}
    save_state(st_path, state)
    tail = format_failure_tail(proc.stdout, proc.stderr)
    reason = (
        f"Verification failed (tool/verify_all.sh --quick exited {proc.returncode}, "
        f"attempt {attempts}/{MAX_RETRIES}). Fix the failures and re-verify before "
        f"stopping:\n{tail}"
    )
    emit({"decision": "continue", "reason": reason})
    return 0


if __name__ == "__main__":
    sys.exit(main())
