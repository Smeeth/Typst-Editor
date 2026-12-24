#!/usr/bin/env python3
# scripts/agent-guard.py
# Deterministic Antigravity PreToolUse guard blocking destructive commands and secret file access.
# SPDX-License-Identifier: GPL-3.0-or-later

from __future__ import annotations

import json
import os
import re
import subprocess
import sys

FILE_TOOLS = {
    "read_file",
    "view_file",
    "write_file",
    "edit_file",
    "write_to_file",
    "replace_file_content",
    "multi_replace_file_content",
}

SECRET_EXT_RE = re.compile(r"\.(pem|key|p12|pfx|jks|keystore)$", re.IGNORECASE)
KEY_NAME_RE = re.compile(r"^(id_rsa|id_ed25519)$", re.IGNORECASE)

DESTRUCTIVE_PATTERNS = [
    (
        re.compile(r"(?:^|[;&|(\s])rm\s+(?=[^;&|\n]*(?:-[A-Za-z]*[rR][A-Za-z]*\b|--recursive\b))(?=[^;&|\n]*(?:-[A-Za-z]*f[A-Za-z]*\b|--force\b))"),
        "Blocked destructive recursive forced delete (`rm -rf`).",
    ),
    (
        re.compile(r"(?:^|[;&|(\s])(?:Remove-Item|ri|del)\b(?=[^;&|\n]*-(?:Recurse|r)\b)(?=[^;&|\n]*-(?:Force|fo)\b)", re.IGNORECASE),
        "Blocked destructive recursive forced PowerShell Remove-Item.",
    ),
    (
        re.compile(r"\bgit\b[^;&|\n]*\breset\b[^;&|\n]*--hard\b"),
        "Blocked destructive `git reset --hard`.",
    ),
    (
        re.compile(r"\bgit\b[^;&|\n]*\bclean\b[^;&|\n]*(?:-[A-Za-z]*f|--force\b)"),
        "Blocked destructive `git clean -f`.",
    ),
    (
        re.compile(r"\bgit\b[^;&|\n]*\bpush\b[^;&|\n]*(?:--force(?:-with-lease)?\b|\s-f(?=[;&|\s]|$))"),
        "Blocked forced `git push`.",
    ),
    (
        re.compile(r"\bgit\b[^;&|\n]*\b(?:checkout\s+(?:--\s|(?:-[A-Za-z]*f|--force)\b)|restore\s)"),
        "Blocked destructive working-tree discard (`git checkout` / `git restore`).",
    ),
    (
        re.compile(r"\bgh\s+auth\s+token\b", re.IGNORECASE),
        "Blocked `gh auth token` to prevent keyring token exposure.",
    ),
    (
        re.compile(
            r"\bgh\s+(?:repo\s+(?:delete|archive|edit|rename|create|fork)|pr\s+(?:merge|close|edit|create|ready|reopen|review|comment)|issue\s+(?:create|close|edit|comment|delete)|release\s+(?:create|delete|edit)|secret\b|variable\b|workflow\s+(?:run|enable|disable)|run\s+(?:rerun|cancel|delete))\b",
            re.IGNORECASE,
        ),
        "Blocked mutating GitHub CLI command (read-only policy).",
    ),
    (
        re.compile(
            r"\bgh\s+api\b[^;&|\n]*(?:(?:-X\s*|--method(?:=|\s+))(?:POST|PUT|PATCH|DELETE)\b|(?![^;&|\n]*(?:-X\s*|--method(?:=|\s+))GET\b)(?:\s-[fF]\b|\s--(?:field|raw-field)(?:=|\s|$)))",
            re.IGNORECASE,
        ),
        "Blocked non-GET `gh api` mutation.",
    ),
    (
        re.compile(
            r"\b(?:cat|head|tail|less|more|type|Get-Content|gc|sed|awk|grep|rg|bat)\b[^;&|\n]*(?:^|[\s\"'=/\\])\.env(?:\.(?!example\b)[A-Za-z0-9_.-]+)?(?=$|[\s\"'|;&])",
            re.IGNORECASE,
        ),
        "Blocked direct shell read of `.env` secret file.",
    ),
]

GIT_COMMIT_RE = re.compile(r"\bgit\b[^;&|\n]*\bcommit\b")
GIT_C_DIR_RE = re.compile(r"\bgit\s+-C\s+(?:\"([^\"]+)\"|'([^']+)'|(\S+))")


def emit(decision: str, reason: str | None = None) -> None:
    """Emit Antigravity PreToolUse JSON decision and always exit 0."""
    payload: dict[str, str] = {"decision": decision}
    if reason:
        payload["reason"] = reason
    sys.stdout.write(json.dumps(payload) + "\n")
    sys.exit(0)


def check_run_command(args: dict, cwd: str) -> None:
    """Enforce destructive-command deny rules and main-branch commit confirmation."""
    cmd = str(args.get("CommandLine") or args.get("command") or "").strip()
    if not cmd:
        emit("allow")

    for pattern, reason in DESTRUCTIVE_PATTERNS:
        if pattern.search(cmd):
            emit("deny", f"{reason} Require explicit user execution outside agent guard.")

    if GIT_COMMIT_RE.search(cmd):
        target_dir = cwd or os.getcwd()
        m_dir = GIT_C_DIR_RE.search(cmd)
        if m_dir:
            target_dir = m_dir.group(1) or m_dir.group(2) or m_dir.group(3) or target_dir
        try:
            res = subprocess.run(
                ["git", "-C", target_dir, "symbolic-ref", "--quiet", "--short", "HEAD"],
                capture_output=True,
                text=True,
                timeout=3,
                check=False,
            )
            if res.returncode != 0:
                res = subprocess.run(
                    ["git", "-C", target_dir, "rev-parse", "--abbrev-ref", "HEAD"],
                    capture_output=True,
                    text=True,
                    timeout=3,
                    check=False,
                )
            branch = res.stdout.strip()
            if res.returncode != 0:
                emit(
                    "force_ask",
                    "Could not verify target Git branch before `git commit`; confirm manually.",
                )
            if branch in ("main", "master"):
                emit(
                    "force_ask",
                    f"Direct `git commit` on protected branch `{branch}` detected. Use `.worktrees/<task>` or confirm explicit Tier-0 exception.",
                )
        except Exception:
            emit(
                "force_ask",
                "Could not verify target Git branch before `git commit`; confirm manually.",
            )

    emit("allow")


def check_file_tool(args: dict) -> None:
    """Block direct agent read/write/edit access to real .env and private-key files."""
    raw_path = str(
        args.get("Path")
        or args.get("TargetFile")
        or args.get("AbsolutePath")
        or args.get("path")
        or ""
    ).strip()
    if not raw_path:
        emit("allow")

    norm = raw_path.replace("\\", "/").rstrip("/")
    basename = norm.rsplit("/", 1)[-1]
    b_lower = basename.lower()

    if b_lower == ".env" or (b_lower.startswith(".env.") and b_lower != ".env.example"):
        emit("deny", f"Blocked access to secret env file `{basename}`. Use `.env.example` placeholders only.")

    if SECRET_EXT_RE.search(basename) or KEY_NAME_RE.match(basename):
        emit("deny", f"Blocked access to private-key or keystore file `{basename}`.")

    emit("allow")


def main() -> None:
    try:
        raw = sys.stdin.read()
        data = json.loads(raw)
        if not isinstance(data, dict):
            emit("force_ask", "agent-guard received non-object hook payload; confirm manually.")
    except Exception:
        emit("force_ask", "agent-guard could not parse hook payload; confirm manually.")

    tool_call = data.get("toolCall") if isinstance(data.get("toolCall"), dict) else {}
    tool_name = str(tool_call.get("name") or "").lower()
    args = tool_call.get("args") if isinstance(tool_call.get("args"), dict) else {}
    cwd = str(data.get("cwd") or "")

    if tool_name == "run_command":
        check_run_command(args, cwd)
    elif tool_name in FILE_TOOLS:
        check_file_tool(args)
    else:
        emit("allow")


if __name__ == "__main__":
    main()
