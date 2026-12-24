#!/usr/bin/env python3
# scripts/check-ci.py
# Read-only GitHub Actions CI inspector using gh keyring, env/dotenv token, or public API.
# SPDX-License-Identifier: GPL-3.0-or-later

from __future__ import annotations

import argparse
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile

REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
BRANCH_RE = re.compile(r"^[A-Za-z0-9._/-]+$")
RUN_ID_RE = re.compile(r"^\d+$")
DIAG_RE = re.compile(
    r"(##\[error\]|##\[warning\]|Finding:|RuleID:|\[FAIL\]|^ERR:|leaks found|Traceback|Error:)",
    re.IGNORECASE,
)


class _SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    """Allow HTTPS redirects while stripping Authorization across hosts."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        parsed_new = urllib.parse.urlparse(newurl)
        parsed_old = urllib.parse.urlparse(req.full_url)
        if parsed_new.scheme != "https":
            raise urllib.error.HTTPError(newurl, code, "Blocked non-HTTPS redirect", headers, fp)
        new_req = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new_req is not None and parsed_new.netloc.lower() != parsed_old.netloc.lower():
            new_req.remove_header("Authorization")
        return new_req


_OPENER = urllib.request.build_opener(_SafeRedirectHandler())


def find_repo_root() -> pathlib.Path:
    """Resolve repository root relative to this script or Git."""
    script_parent = pathlib.Path(__file__).resolve().parent.parent
    try:
        res = subprocess.run(
            ["git", "-C", str(script_parent), "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
        if res.returncode == 0 and res.stdout.strip():
            return pathlib.Path(res.stdout.strip())
    except Exception:
        pass
    return script_parent


def detect_repo(root: pathlib.Path) -> str:
    """Extract GitHub owner/repo from git remote origin."""
    res = subprocess.run(
        ["git", "-C", str(root), "remote", "get-url", "origin"],
        capture_output=True,
        text=True,
        timeout=5,
        check=False,
    )
    if res.returncode != 0:
        raise ValueError("Could not read git remote 'origin'; pass --repo owner/name explicitly.")
    url = res.stdout.strip()
    m = re.match(r"^(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?$", url)
    if not m or not REPO_RE.match(m.group(1)) or any(seg in (".", "..") for seg in m.group(1).split("/")):
        raise ValueError(f"Unsupported or non-GitHub origin remote '{url}'; pass --repo owner/name.")
    return m.group(1)


def resolve_token(root: pathlib.Path) -> tuple[str | None, str]:
    """Resolve read-only GitHub token via gh keyring -> env -> local .env -> unauthenticated."""
    gh_candidates = [shutil.which("gh"), r"C:\Program Files\GitHub CLI\gh.exe"]
    for gh_bin in gh_candidates:
        if gh_bin and pathlib.Path(gh_bin).is_file():
            try:
                res = subprocess.run(
                    [gh_bin, "auth", "token"],
                    capture_output=True,
                    text=True,
                    timeout=5,
                    check=False,
                )
                tok = res.stdout.strip()
                if res.returncode == 0 and tok and not tok.startswith("CHANGE_ME_"):
                    return tok, "gh-keyring"
            except Exception:
                pass
            break

    env_tok = os.environ.get("GITHUB_CI_READ_TOKEN", "").strip()
    if env_tok and not env_tok.startswith("CHANGE_ME_"):
        return env_tok, "env"

    dotenv = root / ".env"
    if dotenv.is_file():
        try:
            for raw_line in dotenv.read_text(encoding="utf-8").splitlines():
                line = raw_line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                if k.strip() == "GITHUB_CI_READ_TOKEN":
                    val = v.strip().strip("\"'")
                    if val and not val.startswith("CHANGE_ME_"):
                        return val, "dotenv"
        except Exception:
            pass

    return None, "unauthenticated"


def redact(text: str, token: str | None) -> str:
    """Scrub token material from output strings."""
    if token and len(token) >= 8:
        return text.replace(token, "[REDACTED]")
    return text


def github_get(url: str, token: str | None, accept: str = "application/vnd.github+json") -> bytes:
    """Perform a strictly read-only HTTPS GET request to GitHub API."""
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != "https" or parsed.netloc.lower() != "api.github.com":
        raise ValueError(f"Refused non-GitHub-API URL: {url}")
    headers = {
        "Accept": accept,
        "User-Agent": "typst-editor-check-ci/1.0",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, headers=headers, method="GET")
    max_bytes = 25 * 1024 * 1024
    with _OPENER.open(req, timeout=20) as resp:
        data = resp.read(max_bytes + 1)
    if len(data) > max_bytes:
        raise ValueError("GitHub response exceeded 25 MB safety limit.")
    return data


def github_get_json(url: str, token: str | None) -> dict:
    return json.loads(github_get(url, token).decode("utf-8"))


def fetch_failed_log_excerpts(repo: str, run_id: int, token: str | None) -> list[str]:
    """Download run logs ZIP in memory and extract diagnostic lines."""
    if not token:
        return ["(Skipped full ZIP logs: authentication required for GitHub Actions log download.)"]
    try:
        raw_zip = github_get(
            f"https://api.github.com/repos/{repo}/actions/runs/{run_id}/logs",
            token,
            accept="application/vnd.github+json",
        )
    except urllib.error.HTTPError as exc:
        return [f"(Could not download run logs: HTTP {exc.code})"]

    excerpts: list[str] = []
    total_bytes = 0
    with zipfile.ZipFile(io.BytesIO(raw_zip)) as zf:
        for info in zf.infolist():
            if info.is_dir() or info.file_size > 5 * 1024 * 1024:
                continue
            total_bytes += info.file_size
            if total_bytes > 20 * 1024 * 1024:
                excerpts.append("(Stopped reading log archive after 20 MB safety cap.)")
                break
            content = zf.read(info.filename).decode("utf-8", errors="replace").splitlines()
            hits = [ln for ln in content if DIAG_RE.search(ln)]
            if hits:
                excerpts.append(f"--- {info.filename} (matching diagnostics) ---")
                excerpts.extend(hits[:30])
            elif content:
                excerpts.append(f"--- {info.filename} (tail) ---")
                excerpts.extend(content[-10:])
    return excerpts or ["(No log entries matched in archive.)"]


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Read-only GitHub Actions CI inspector.")
    parser.add_argument("--limit", type=int, default=3, help="Number of recent runs to inspect (1..20).")
    parser.add_argument("--branch", default="", help="Optional branch filter.")
    parser.add_argument("--run-id", default="", help="Inspect a specific workflow run ID.")
    parser.add_argument("--repo", default="", help="GitHub owner/repo (auto-detected from origin if omitted).")
    parser.add_argument("--logs", action="store_true", help="Fetch diagnostic excerpts from failed run logs.")
    parser.add_argument("--wait", action="store_true", help="Wait up to 180s if newest run is queued/in_progress.")
    args = parser.parse_args(argv)
    if args.limit < 1 or args.limit > 20:
        parser.error("--limit must be between 1 and 20.")
    if args.branch and not BRANCH_RE.match(args.branch):
        parser.error("Invalid --branch value.")
    if args.run_id and not RUN_ID_RE.match(args.run_id):
        parser.error("--run-id must be numeric.")
    if args.repo and (not REPO_RE.match(args.repo) or any(seg in (".", "..") for seg in args.repo.split("/"))):
        parser.error("--repo must match owner/name.")
    return args


def main() -> int:
    args = parse_args(sys.argv[1:])
    root = find_repo_root()
    token, auth_mode = resolve_token(root)
    try:
        repo = args.repo or detect_repo(root)
        print(f"[INFO] Repo: {repo} | Auth: {auth_mode}")

        if args.run_id:
            runs = [github_get_json(f"https://api.github.com/repos/{repo}/actions/runs/{args.run_id}", token)]
        else:
            q = f"per_page={args.limit}"
            if args.branch:
                q += f"&branch={urllib.parse.quote(args.branch, safe='')}"
            runs = github_get_json(f"https://api.github.com/repos/{repo}/actions/runs?{q}", token).get("workflow_runs", [])

            if args.wait and runs:
                deadline = time.monotonic() + 180
                while runs[0].get("status") in ("queued", "in_progress", "waiting") and time.monotonic() < deadline:
                    print(f"[INFO] Run {runs[0]['id']} status={runs[0]['status']} — waiting 10s...")
                    time.sleep(10)
                    runs = github_get_json(
                        f"https://api.github.com/repos/{repo}/actions/runs?{q}", token
                    ).get("workflow_runs", [])

        if not runs:
            print("[INFO] No workflow runs found.")
            return 0

        has_failure = False
        for run in runs:
            rid = run["id"]
            status = run.get("status", "?")
            conclusion = run.get("conclusion") or "pending"
            sha = (run.get("head_sha") or "")[:7]
            title = redact(run.get("display_title") or run.get("name") or "", token)
            print(f"[RUN] id={rid} status={status} conclusion={conclusion} branch={run.get('head_branch')} sha={sha} title={title!r}")

            jobs = github_get_json(f"https://api.github.com/repos/{repo}/actions/runs/{rid}/jobs", token).get("jobs", [])
            for job in jobs:
                jcon = job.get("conclusion") or job.get("status") or "?"
                print(f"  [JOB] {job.get('name')} -> {jcon}")
                for step in job.get("steps", []):
                    scon = step.get("conclusion") or step.get("status") or "?"
                    if scon not in ("success", "skipped"):
                        print(f"    [STEP] #{step.get('number')} {step.get('name')} -> {scon}")

            if conclusion not in ("success", "neutral", "skipped"):
                has_failure = True
                if args.logs or args.run_id:
                    for line in fetch_failed_log_excerpts(repo, int(rid), token):
                        print("   ", redact(line, token))

        return 1 if has_failure else 0
    except urllib.error.HTTPError as exc:
        body = redact(exc.read().decode("utf-8", errors="replace")[:300], token)
        print(f"[ERROR] GitHub API HTTP {exc.code}: {body}", file=sys.stderr)
        return 1
    except Exception as exc:
        print(f"[ERROR] {redact(str(exc), token)}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
