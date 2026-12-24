#!/usr/bin/env bash
# scripts/verify.sh
# Run Layer-1 verification checks (secrets, syntax, pinning, license, SPDX, NFR-001, Tauri/Rust/UI).
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

# Include standard rustup cargo bin directory when present
if [[ -d "${HOME:-}/.cargo/bin" && ":$PATH:" != *":${HOME}/.cargo/bin:"* ]]; then
  PATH="${HOME}/.cargo/bin:$PATH"
fi

# Resolve repository root from script location (supports running from outside or inside worktrees)
SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)"
if REPO_ROOT="$(git -C "$PARENT_DIR" rev-parse --show-toplevel 2>/dev/null)"; then
  cd "$REPO_ROOT"
else
  REPO_ROOT="$PARENT_DIR"
  cd "$REPO_ROOT"
fi

STRICT=0
GITLEAKS_EXTERNAL=0
FAILURES=0

[[ "${VERIFY_STRICT:-0}" == "1" ]] && STRICT=1
[[ "${VERIFY_GITLEAKS_EXTERNAL:-0}" == "1" ]] && GITLEAKS_EXTERNAL=1

usage() {
  cat <<'EOF'
Usage: ./scripts/verify.sh [--strict] [--gitleaks-external] [--help]

Options:
  --strict             Fail when optional scanners/parsers (gitleaks, shellcheck, PyYAML, tomllib, cargo, cargo-deny) are missing.
  --gitleaks-external  Skip local gitleaks run when CI runs an external Gitleaks step.
  --help               Show this help message.
EOF
}

while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --strict) STRICT=1 ;;
    --gitleaks-external) GITLEAKS_EXTERNAL=1 ;;
    -h|--help) usage; exit 0 ;;
    *)
      printf '[FAIL] Unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
  shift
done

log_info() { printf '[INFO] %s\n' "$1"; }
log_pass() { printf '[PASS] %s\n' "$1"; }
log_warn() { printf '[WARN] %s\n' "$1"; }
log_fail() {
  printf '[FAIL] %s\n' "$1" >&2
  FAILURES=$((FAILURES + 1))
}

find_python() {
  local candidate
  for candidate in python3 python; do
    if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c "import sys" >/dev/null 2>&1; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  return 1
}

declare -a WORKING_FILES=()
declare -a TEXT_FILES=()

is_binary_ext() {
  local lower="${1,,}"
  case "$lower" in
    *.png|*.jpg|*.jpeg|*.gif|*.webp|*.ico|*.icns|*.pdf|*.zip|*.tar|*.gz|*.tgz|*.7z|*.woff|*.woff2|*.ttf|*.otf|*.wasm|*.exe|*.dll|*.so|*.dylib|*.msi|*.dmg|*.appimage|*.deb|*.rpm)
      return 0 ;;
    *)
      return 1 ;;
  esac
}

collect_working_files() {
  WORKING_FILES=()
  TEXT_FILES=()
  local path

  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    while IFS= read -r -d '' path; do
      [[ "$path" == .worktrees/* || "$path" == .git/* ]] && continue
      [[ -f "$path" ]] || continue
      WORKING_FILES+=("$path")
      if ! is_binary_ext "$path"; then
        TEXT_FILES+=("$path")
      fi
    done < <(git ls-files -z -co --exclude-standard)
  else
    while IFS= read -r -d '' path; do
      path="${path#./}"
      [[ -f "$path" ]] || continue
      WORKING_FILES+=("$path")
      if ! is_binary_ext "$path"; then
        TEXT_FILES+=("$path")
      fi
    done < <(
      find . -type d \( -name .git -o -name .worktrees -o -name node_modules -o -name .venv -o -name venv -o -name target -o -name dist -o -name build -o -name __pycache__ -o -name .cache -o -name .typst-cache -o -name packages-cache \) -prune \
        -o -type f -print0
    )
  fi
}

# 1. Forbidden tracked secret files (root and subdirectories)
check_tracked_secrets() {
  if ! command -v git >/dev/null 2>&1 || ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    log_warn "Git unavailable — skipped tracked secret-file check."
    return 0
  fi

  local forbidden
  forbidden="$(git ls-files | awk '{
    l = tolower($0)
    if (l ~ /(^|\/)\.env$/ ||
        (l ~ /(^|\/)\.env\./ && l !~ /(^|\/)\.env\.example$/) ||
        l ~ /\.(pem|key|p12|pfx|jks|keystore)$/ ||
        l ~ /(^|\/)(id_rsa|id_ed25519)$/) print
  }')"

  if [[ -n "$forbidden" ]]; then
    log_fail "Forbidden secret or .env files tracked in Git:"
    printf '%s\n' "$forbidden" >&2
  else
    log_pass "No forbidden .env or private-key files tracked in Git."
  fi
}

# 2. Merge-conflict markers across non-binary working files
check_merge_markers() {
  local marker_pattern='^(<<<<<<< |=======$|>>>>>>> )'
  local -a scan_files=()
  local f hits=''

  for f in "${TEXT_FILES[@]+"${TEXT_FILES[@]}"}"; do
    case "$f" in
      scripts/verify.sh|scripts/verify.ps1|tests/test_scripts.sh|tests/test_scripts.ps1) continue ;;
    esac
    scan_files+=("$f")
  done

  if [[ "${#scan_files[@]}" -gt 0 ]] && command -v grep >/dev/null 2>&1; then
    hits="$(printf '%s\0' "${scan_files[@]}" | xargs -0 grep -nIE "$marker_pattern" -- 2>/dev/null || true)"
  fi

  if [[ -n "$hits" ]]; then
    log_fail "Merge-conflict markers detected:"
    printf '%s\n' "$hits" >&2
  else
    log_pass "No merge-conflict markers detected."
  fi
}

# 3. Secret scanning (Gitleaks or strict fail / fallback regex scan)
check_secret_scan() {
  if [[ "$GITLEAKS_EXTERNAL" -eq 1 ]]; then
    log_pass "Gitleaks handled externally (CI secret-scan job)."
    return 0
  fi

  if command -v gitleaks >/dev/null 2>&1; then
    if gitleaks detect --source . --config .gitleaks.toml --no-git --redact >/dev/null 2>&1; then
      log_pass "Gitleaks secret scan passed."
    else
      log_fail "Gitleaks detected potential secrets. Inspect with: gitleaks detect --source . --config .gitleaks.toml --no-git --redact"
    fi
    return 0
  fi

  if [[ "$STRICT" -eq 1 ]]; then
    log_fail "gitleaks is required in --strict mode (install gitleaks or pass --gitleaks-external)."
    return 0
  fi

  log_warn "gitleaks not installed — running fallback secret-pattern scan."
  local secret_pattern='-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{36}|AKIA[0-9A-Z]{16}|sk-[A-Za-z0-9]{20,}'
  local -a scan_files=()
  local f hits=''

  for f in "${TEXT_FILES[@]+"${TEXT_FILES[@]}"}"; do
    case "$f" in
      scripts/verify.sh|scripts/verify.ps1|tests/test_scripts.sh|tests/test_scripts.ps1|.gitleaks.toml) continue ;;
    esac
    scan_files+=("$f")
  done

  if [[ "${#scan_files[@]}" -gt 0 ]] && command -v grep >/dev/null 2>&1; then
    hits="$(printf '%s\0' "${scan_files[@]}" | xargs -0 grep -nIE "$secret_pattern" -- 2>/dev/null || true)"
  fi

  if [[ -n "$hits" ]]; then
    log_fail "Potential secret or private-key pattern detected:"
    printf '%s\n' "$hits" >&2
  else
    log_pass "Fallback secret-pattern check passed."
  fi
}

# 4. Script syntax checks (bash + shellcheck + optional pwsh AST + Python compile)
check_scripts() {
  local err=0
  local missing_shellcheck=0
  local f py_bin='' sc_out='' pwsh_out=''
  py_bin="$(find_python || true)"

  for f in "${WORKING_FILES[@]+"${WORKING_FILES[@]}"}"; do
    case "$f" in
      scripts/*.sh|tests/*.sh)
        if ! bash -n "$f" 2>/dev/null; then
          log_fail "Bash syntax error in $f"
          err=1
        fi
        if command -v shellcheck >/dev/null 2>&1; then
          if ! sc_out="$(shellcheck -s bash "$f" 2>&1)"; then
            log_fail "shellcheck reported issues in $f"
            printf '%s\n' "$sc_out" >&2
            err=1
          fi
        else
          missing_shellcheck=1
        fi
        ;;
      scripts/*.ps1|tests/*.ps1)
        if command -v pwsh >/dev/null 2>&1; then
          if ! pwsh_out="$(PS_TARGET_FILE="$f" pwsh -NoProfile -NonInteractive -Command - 2>&1 <<'PSEOF'
$p = $env:PS_TARGET_FILE
$e = $null
[void][System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path -LiteralPath $p).Path, [ref]$null, [ref]$e)
if ($e.Count -gt 0) {
  $e | ForEach-Object { [Console]::Error.WriteLine($_.Message) }
  exit 1
}
PSEOF
          )"; then
            log_fail "PowerShell syntax error in $f"
            [[ -n "$pwsh_out" ]] && printf '%s\n' "$pwsh_out" >&2
            err=1
          fi
        fi
        ;;
      scripts/*.py|tests/*.py)
        if [[ -n "$py_bin" ]]; then
          if ! "$py_bin" -c 'import pathlib, sys; compile(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"), sys.argv[1], "exec")' "$f" 2>/dev/null; then
            log_fail "Python syntax error in $f"
            err=1
          fi
        elif [[ "$STRICT" -eq 1 ]]; then
          log_fail "Python required in --strict mode to syntax-check $f"
          err=1
        fi
        ;;
    esac
  done

  if [[ "$missing_shellcheck" -eq 1 ]]; then
    if [[ "$STRICT" -eq 1 ]]; then
      log_fail "shellcheck is required in --strict mode."
      err=1
    else
      log_warn "shellcheck not installed — skipped static shell lint."
    fi
  fi

  if [[ "$err" -eq 0 ]]; then
    log_pass "Script syntax checks passed."
  fi
}

# 5, 7, 8. Batch config syntax/pinning, SPDX 3-line headers (# & //), Tauri CSP/capabilities, and NFR-001 budgets
check_configs_spdx_and_budgets() {
  local py_bin
  if ! py_bin="$(find_python)"; then
    if [[ "$STRICT" -eq 1 ]]; then
      log_fail "Python 3 is required in --strict mode for config, SPDX, and NFR-001 checks."
    else
      log_warn "Python 3 not installed — skipped batch config, SPDX, and NFR-001 checks."
    fi
    return 0
  fi

  local py_script
  py_script=$(cat <<'PYEOF'
import json
import math
import pathlib
import re
import sys

strict = sys.argv[1] == "1"
raw_stdin = sys.stdin.buffer.read()
if raw_stdin.lstrip().startswith(b"["):
    paths = [p.replace("\\", "/") for p in json.loads(raw_stdin.decode("utf-8"))]
else:
    paths = [p.decode("utf-8").replace("\\", "/") for p in raw_stdin.split(b"\0") if p]

errors = []
warnings = []
infos = []

has_tomllib = False
try:
    import tomllib
    has_tomllib = True
except ModuleNotFoundError:
    pass

has_yaml = False
try:
    import yaml
    has_yaml = True
except ModuleNotFoundError:
    pass

need_toml = any(p.lower().endswith(".toml") for p in paths)
need_yaml = any(p.lower().endswith((".yaml", ".yml")) for p in paths)
if need_toml and not has_tomllib:
    msg = "tomllib unavailable — TOML validation skipped"
    (errors if strict else warnings).append(msg)
if need_yaml and not has_yaml:
    msg = "PyYAML not installed — YAML semantic parsing skipped"
    (errors if strict else warnings).append(msg)

sha40_re = re.compile(r"^[a-f0-9]{40}$")
sha256_re = re.compile(r"@sha256:[a-f0-9]{64}$")
uses_sha40_re = re.compile(r"@[a-f0-9]{40}$")
uses_line_re = re.compile(r"^\s*(?:-\s*)?uses\s*:\s*(.+)$")
rev_line_re = re.compile(r"^\s*rev\s*:\s*(.+)$")
user_root_re = re.compile(r"^\s*USER\s+root(?:\s|:|$)", re.IGNORECASE)
user_any_re = re.compile(r"^\s*USER\s+\S+", re.IGNORECASE)

tauri_found = False

for rel in sorted(paths):
    p = pathlib.Path(rel)
    if not p.is_file():
        continue
    suffix = p.suffix.lower()
    name = p.name

    try:
        text = p.read_text(encoding="utf-8")
    except UnicodeDecodeError:
        continue

    if suffix == ".json":
        try:
            parsed_json = json.loads(text)
        except Exception as exc:
            errors.append(f"JSON error in {rel}: {exc}")
            parsed_json = None
    elif suffix == ".toml" and has_tomllib:
        try:
            tomllib.loads(text)
        except Exception as exc:
            errors.append(f"TOML error in {rel}: {exc}")
        parsed_json = None
    elif suffix in (".yaml", ".yml"):
        if "\t" in text:
            errors.append(f"Tab indentation in YAML: {rel}")
        if has_yaml:
            try:
                yaml.safe_load(text)
            except Exception as exc:
                errors.append(f"YAML error in {rel}: {exc}")
        parsed_json = None
    else:
        parsed_json = None

    if suffix in (".yaml", ".yml", ".toml") or name.startswith(("Dockerfile", "Containerfile")):
        for lineno, line in enumerate(text.splitlines(), 1):
            code = line.split("#", 1)[0].strip()
            if code and (":latest" in code or "-latest" in code):
                errors.append(f"Unpinned latest tag in {rel}:{lineno}: {code}")

    if rel.startswith((".github/workflows/", ".forgejo/workflows/")) and suffix in (".yaml", ".yml"):
        non_comment = [ln.split("#", 1)[0] for ln in text.splitlines() if ln.split("#", 1)[0].strip()]
        joined = "\n".join(non_comment)
        if not re.search(r"(?m)^\s*permissions\s*:", joined) or not re.search(r"(?m)^\s*contents\s*:\s*read\b", joined):
            errors.append(f"Workflow missing minimal 'permissions: contents: read' in {rel}")
        if re.search(r"write-all", joined):
            errors.append(f"Workflow uses forbidden 'write-all' permission in {rel}")
        if re.search(r"(?m)^\s*[a-z0-9_-]+\s*:\s*write\b", joined):
            errors.append(f"Workflow contains forbidden write permission scope in {rel}")
        for lineno, line in enumerate(text.splitlines(), 1):
            code = line.split("#", 1)[0].strip()
            m = uses_line_re.match(code)
            if not m:
                continue
            ref = m.group(1).strip().strip("\"'")
            if ref.startswith("docker://"):
                if not sha256_re.search(ref):
                    errors.append(f"Unpinned container ref in {rel}:{lineno}: {ref}")
            elif not uses_sha40_re.search(ref):
                errors.append(f"Unpinned action ref (require 40-char SHA) in {rel}:{lineno}: {ref}")

    if rel == ".pre-commit-config.yaml":
        for lineno, line in enumerate(text.splitlines(), 1):
            code = line.split("#", 1)[0].strip()
            m = rev_line_re.match(code)
            if not m:
                continue
            rev = m.group(1).strip().strip("\"'")
            if not sha40_re.match(rev):
                errors.append(f"Unpinned pre-commit rev (require 40-char SHA) in {rel}:{lineno}: {rev}")

    if name.startswith(("Dockerfile", "Containerfile")):
        has_user = False
        for lineno, line in enumerate(text.splitlines(), 1):
            if user_root_re.match(line):
                errors.append(f"Container runs as root in {rel}:{lineno}")
            if user_any_re.match(line) and not user_root_re.match(line):
                has_user = True
        if not has_user:
            errors.append(f"Container missing non-root USER directive in {rel}")

    # Tauri v2 CSP & Capability least-privilege checks (SEC-005)
    is_tauri_base_conf = rel == "src-tauri/tauri.conf.json"
    is_tauri_override_conf = bool(re.match(r"^src-tauri/tauri\.[^/]+\.conf\.json$", rel))
    if (is_tauri_base_conf or is_tauri_override_conf) and isinstance(parsed_json, dict):
        tauri_found = True
        sec = parsed_json.get("app", {}).get("security", {}) if isinstance(parsed_json.get("app"), dict) else {}
        csp = sec.get("csp") if isinstance(sec, dict) else None
        if is_tauri_base_conf and (not csp or not isinstance(csp, str)):
            errors.append("src-tauri/tauri.conf.json missing explicit non-null app.security.csp.")
        elif "csp" in sec and not isinstance(csp, str):
            errors.append(f"{rel} app.security.csp must be a non-empty string.")
        elif isinstance(csp, str):
            csp_lower = csp.lower()
            if is_tauri_base_conf and not re.search(r"(?i)(?:^|;)\s*default-src\s+'self'(?:\s|;|$)", csp):
                errors.append("src-tauri/tauri.conf.json CSP must declare \"default-src 'self'\".")
            if "unsafe-eval" in csp_lower:
                errors.append(f"{rel} CSP must not contain 'unsafe-eval'.")
            if re.search(r"(?i)\b(?:https?|wss?)://", csp):
                errors.append(f"{rel} CSP must not allow external HTTP(S)/WS origins.")
            if re.search(r"(?:^|[\s;])\*+(?:[\s;]|$)", csp):
                errors.append(f"{rel} CSP must not contain wildcard '*' sources.")
            if re.search(r"(?i)script-src[^;]*'unsafe-inline'", csp):
                errors.append(f"{rel} CSP must not contain 'unsafe-inline' in script-src.")
        dev_csp = sec.get("devCsp") if isinstance(sec, dict) else None
        if isinstance(dev_csp, str) and "unsafe-eval" in dev_csp.lower():
            errors.append(f"{rel} devCsp must not contain 'unsafe-eval'.")

    if rel.startswith("src-tauri/capabilities/") and suffix == ".json" and isinstance(parsed_json, dict):
        tauri_found = True
        forbidden_perms = {
            "fs:allow-all",
            "fs:read-all",
            "fs:write-all",
            "fs:default",
            "shell:allow-open",
            "shell:allow-execute",
            "shell:default",
            "http:allow-all",
            "http:default",
            "opener:allow-open-url",
            "opener:allow-open-path",
        }
        remote = parsed_json.get("remote")
        if isinstance(remote, dict) and remote.get("urls"):
            errors.append(f"Tauri capability enables forbidden remote.urls in {rel}")
        perms = parsed_json.get("permissions", [])
        if isinstance(perms, list):
            for perm in perms:
                pname = perm if isinstance(perm, str) else (perm.get("identifier", "") if isinstance(perm, dict) else "")
                if pname in forbidden_perms or pname.endswith(":allow-all"):
                    errors.append(f"Over-broad Tauri capability permission '{pname}' in {rel}")
                if isinstance(perm, dict) and isinstance(perm.get("allow"), list):
                    for allow_entry in perm["allow"]:
                        val = allow_entry if isinstance(allow_entry, str) else (allow_entry.get("path", "") if isinstance(allow_entry, dict) else "")
                        if isinstance(val, str) and "**" in val:
                            errors.append(f"Over-broad recursive '**' capability scope in {rel} ({pname})")

    # 3-line SPDX header checks: '#' for scripts/tests, '//' for Rust/TS/JS app sources
    if rel.startswith(("scripts/", "tests/")) and suffix in (".sh", ".ps1", ".py"):
        lines = text.splitlines()
        idx = 0
        if lines and (lines[0].startswith("#!") or lines[0].startswith("#Requires ")):
            idx = 1
        if len(lines) < idx + 3:
            errors.append(f"Missing 3-line SPDX header in {rel}")
        else:
            h1, h2, h3 = lines[idx], lines[idx + 1], lines[idx + 2]
            if h1 != f"# {rel}":
                errors.append(f"SPDX header line 1 mismatch in {rel}: got {h1!r}, expected {f'# {rel}'!r}")
            if not h2.startswith("# ") or len(h2.strip()) <= 2:
                errors.append(f"SPDX header line 2 (purpose) missing in {rel}")
            if h3 != "# SPDX-License-Identifier: GPL-3.0-or-later":
                errors.append(f"SPDX header line 3 mismatch in {rel}: got {h3!r}")

    is_app_src = (
        rel.startswith(("crates/", "src-tauri/src/", "frontend/src/", "frontend/scripts/"))
        or rel == "src-tauri/build.rs"
        or (rel.startswith("frontend/") and rel.count("/") == 1)
    )
    if is_app_src and suffix in (".rs", ".ts", ".tsx", ".mts", ".cts", ".js", ".jsx", ".mjs", ".cjs"):
        lines = text.splitlines()
        if len(lines) < 3:
            errors.append(f"Missing 3-line // SPDX header in {rel}")
        else:
            h1, h2, h3 = lines[0], lines[1], lines[2]
            if h1 != f"// {rel}":
                errors.append(f"SPDX header line 1 mismatch in {rel}: got {h1!r}, expected {f'// {rel}'!r}")
            if not h2.startswith("// ") or len(h2.strip()) <= 3:
                errors.append(f"SPDX header line 2 (purpose) missing in {rel}")
            if h3 != "// SPDX-License-Identifier: GPL-3.0-or-later":
                errors.append(f"SPDX header line 3 mismatch in {rel}: got {h3!r}")

if not tauri_found:
    infos.append("Tauri capability/CSP checks skipped (pre-M0: no src-tauri/tauri.conf.json or capabilities/).")

# NFR-001 checks
agents_md = pathlib.Path("AGENTS.md")
if not agents_md.is_file():
    errors.append("AGENTS.md is missing.")
else:
    atext = agents_md.read_text(encoding="utf-8")
    alines = atext.splitlines()
    if alines and alines[0].strip() == "---":
        errors.append("AGENTS.md must not have YAML frontmatter.")
    if len(alines) > 70:
        errors.append(f"AGENTS.md exceeds 70 lines ({len(alines)} lines).")

    always_bytes = agents_md.stat().st_size
    meta_bytes = 0

    def split_fm(md_text):
        m = re.match(r"\A---\r?\n(.*?)\r?\n---(?:\r?\n|\Z)", md_text, re.DOTALL)
        return m.group(1) if m else None

    for rfile in sorted(pathlib.Path(".agents/rules").glob("*.md")) if pathlib.Path(".agents/rules").is_dir() else []:
        rtext = rfile.read_text(encoding="utf-8")
        fm = split_fm(rtext)
        if fm and re.search(r"(?m)^trigger\s*:\s*always_on\s*$", fm):
            always_bytes += rfile.stat().st_size
        elif fm:
            meta_bytes += len(fm.encode("utf-8"))

    for sfile in sorted(pathlib.Path(".agents/skills").glob("*/SKILL.md")) if pathlib.Path(".agents/skills").is_dir() else []:
        stext = sfile.read_text(encoding="utf-8")
        slines = stext.splitlines()
        if len(slines) > 100:
            errors.append(f"{sfile.as_posix()} exceeds 100 lines ({len(slines)} lines).")
        fm = split_fm(stext)
        if fm:
            meta_bytes += len(fm.encode("utf-8"))

    for afile in sorted(pathlib.Path(".agents/agents").glob("**/agent.md")) if pathlib.Path(".agents/agents").is_dir() else []:
        fm = split_fm(afile.read_text(encoding="utf-8"))
        if fm:
            meta_bytes += len(fm.encode("utf-8"))

    always_tok = math.ceil(always_bytes / 4)
    meta_tok = math.ceil(meta_bytes / 4)
    infos.append(f"NFR-001 budgets: always_on={always_bytes} B (~{always_tok} tok, limit 6000 B); metadata={meta_bytes} B (~{meta_tok} tok, limit 4500 B); AGENTS.md={len(alines)} L.")
    if always_bytes > 6000:
        errors.append(f"always_on footprint exceeds 6000 B ({always_bytes} B).")
    if meta_bytes > 4500:
        errors.append(f"Frontmatter metadata exceeds 4500 B ({meta_bytes} B).")

for w in warnings:
    print(f"WARN:{w}")
for i in infos:
    print(f"INFO:{i}")
for e in errors:
    print(f"ERR:{e}", file=sys.stderr)

sys.exit(1 if errors else 0)
PYEOF
)

  local out status=0
  if [[ "${#WORKING_FILES[@]}" -gt 0 ]]; then
    out="$(printf '%s\0' "${WORKING_FILES[@]}" | "$py_bin" -c "$py_script" "$STRICT")" || status=$?
  else
    out="$(printf '' | "$py_bin" -c "$py_script" "$STRICT")" || status=$?
  fi

  while IFS= read -r line; do
    case "$line" in
      WARN:*) log_warn "${line#WARN:}" ;;
      INFO:*) log_info "${line#INFO:}" ;;
    esac
  done <<< "$out"

  if [[ "$status" -eq 0 ]]; then
    log_pass "Config syntax, pinning, SPDX headers, Tauri CSP/capabilities, and NFR-001 checks passed."
  else
    log_fail "Config syntax, pinning, SPDX header, Tauri CSP/capability, or NFR-001 check failed."
  fi
}

# 6. Canonical GPLv3 LICENSE SHA-256 verification
check_license() {
  local expected_sha="3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986"
  if [[ ! -f "LICENSE" ]]; then
    log_fail "LICENSE file missing."
    return 0
  fi

  local actual_sha="" py_bin=""
  if command -v sha256sum >/dev/null 2>&1; then
    actual_sha="$(sha256sum LICENSE | awk '{print tolower($1)}')"
  elif command -v shasum >/dev/null 2>&1; then
    actual_sha="$(shasum -a 256 LICENSE | awk '{print tolower($1)}')"
  elif py_bin="$(find_python)"; then
    actual_sha="$("$py_bin" -c 'import hashlib, pathlib; print(hashlib.sha256(pathlib.Path("LICENSE").read_bytes()).hexdigest())')"
  else
    log_fail "No SHA-256 tool available to verify LICENSE integrity."
    return 0
  fi

  if [[ "$actual_sha" != "$expected_sha" ]]; then
    log_fail "LICENSE SHA-256 mismatch (got $actual_sha, expected $expected_sha)."
    return 0
  fi

  log_pass "Canonical GPLv3 LICENSE SHA-256 verified ($expected_sha)."
}

# Helper to check if a package.json defines a named npm script
pkg_has_script() {
  local pkg="$1" script_name="$2" py_bin=''
  py_bin="$(find_python || true)"
  [[ -n "$py_bin" ]] || return 1
  "$py_bin" -c 'import json, pathlib, sys; d=json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")); sys.exit(0 if sys.argv[2] in d.get("scripts", {}) else 1)' "$pkg" "$script_name" 2>/dev/null
}

# 9. Project-specific extension hooks (active automatically once M0 scaffolds Cargo.toml / package.json)
run_project_linters() {
  if [[ -f "Cargo.toml" ]]; then
    if command -v cargo >/dev/null 2>&1; then
      cargo fmt --all -- --check || log_fail "cargo fmt --check failed."
      cargo clippy --workspace --all-targets -- -D warnings || log_fail "cargo clippy failed."
    elif [[ "$STRICT" -eq 1 ]]; then
      log_fail "cargo is required in --strict mode when Cargo.toml exists."
    else
      log_warn "cargo not installed — skipped Rust fmt/clippy checks."
    fi
  else
    log_info "Rust checks skipped (pre-M0: no Cargo.toml yet)."
  fi

  local fe_dir=""
  if [[ -f "frontend/package.json" ]]; then
    fe_dir="frontend"
  elif [[ -f "package.json" ]]; then
    fe_dir="."
  fi

  if [[ -n "$fe_dir" ]]; then
    if command -v pnpm >/dev/null 2>&1; then
      if pkg_has_script "$fe_dir/package.json" "typecheck"; then
        pnpm --dir "$fe_dir" run typecheck || log_fail "Frontend typecheck failed."
      fi
      if pkg_has_script "$fe_dir/package.json" "lint"; then
        pnpm --dir "$fe_dir" run lint || log_fail "Frontend lint failed."
      fi
    elif [[ "$STRICT" -eq 1 ]]; then
      log_fail "pnpm is required in --strict mode when package.json exists."
    else
      log_warn "pnpm not installed — skipped frontend typecheck/lint."
    fi
  else
    log_info "Frontend checks skipped (pre-M0: no package.json yet)."
  fi
}

run_project_tests() {
  if [[ -f "Cargo.toml" ]]; then
    if command -v cargo >/dev/null 2>&1; then
      cargo test --workspace || log_fail "cargo test --workspace failed."
    elif [[ "$STRICT" -eq 1 ]]; then
      log_fail "cargo is required in --strict mode to run Rust tests."
    else
      log_warn "cargo not installed — skipped Rust tests."
    fi
  else
    log_info "Rust tests skipped (pre-M0: no Cargo.toml yet)."
  fi

  local fe_dir=""
  if [[ -f "frontend/package.json" ]]; then
    fe_dir="frontend"
  elif [[ -f "package.json" ]]; then
    fe_dir="."
  fi

  if [[ -n "$fe_dir" ]] && command -v pnpm >/dev/null 2>&1 && pkg_has_script "$fe_dir/package.json" "test"; then
    pnpm --dir "$fe_dir" run test || log_fail "Frontend tests failed."
  elif [[ -z "$fe_dir" ]]; then
    log_info "Frontend tests skipped (pre-M0: no package.json yet)."
  fi
}

run_project_security_checks() {
  if [[ -f "Cargo.toml" ]]; then
    if [[ -f "deny.toml" ]]; then
      if command -v cargo-deny >/dev/null 2>&1; then
        cargo deny check || log_fail "cargo deny check failed."
      elif [[ "$STRICT" -eq 1 ]]; then
        log_fail "cargo-deny is required in --strict mode when deny.toml exists."
      else
        log_warn "cargo-deny not installed — skipped Rust license/advisory check."
      fi
    else
      log_info "deny.toml not present yet — skipped cargo deny check."
    fi
  else
    log_info "Rust security/license checks skipped (pre-M0: no Cargo.toml yet)."
  fi

  local fe_dir=""
  if [[ -f "frontend/package.json" ]]; then
    fe_dir="frontend"
  elif [[ -f "package.json" ]]; then
    fe_dir="."
  fi

  if [[ -n "$fe_dir" ]] && command -v pnpm >/dev/null 2>&1; then
    if pkg_has_script "$fe_dir/package.json" "check:licenses"; then
      pnpm --dir "$fe_dir" run check:licenses || log_fail "Frontend license check failed."
    fi
  elif [[ -z "$fe_dir" ]]; then
    log_info "Frontend license checks skipped (pre-M0: no package.json yet)."
  fi
}

main() {
  log_info "Starting Layer-1 verification in: $REPO_ROOT (strict=$STRICT)"
  collect_working_files

  check_tracked_secrets
  check_merge_markers
  check_secret_scan
  check_scripts
  check_configs_spdx_and_budgets
  check_license

  run_project_linters
  run_project_tests
  run_project_security_checks

  if [[ "$FAILURES" -gt 0 ]]; then
    printf '\n[RESULT] VERIFICATION FAILED (%d failure(s))\n' "$FAILURES" >&2
    exit 1
  fi

  printf '\n[RESULT] VERIFICATION PASSED (0 failures)\n'
}

main "$@"
