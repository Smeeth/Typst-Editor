#Requires -Version 7.0
# scripts/verify.ps1
# Run Layer-1 verification checks (secrets, syntax, pinning, license, SPDX, NFR-001, Tauri/Rust/UI).
# SPDX-License-Identifier: GPL-3.0-or-later

[CmdletBinding()]
param(
  [switch]$Strict,
  [switch]$GitleaksExternal
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Include standard rustup cargo bin directory when present (process-local, cross-OS safe)
$cargoHome = if ($env:USERPROFILE) { $env:USERPROFILE } elseif ($env:HOME) { $env:HOME } else { $null }
if ($cargoHome) {
  $cargoBinDir = Join-Path $cargoHome (Join-Path '.cargo' 'bin')
  $pathSep = [System.IO.Path]::PathSeparator
  if ((Test-Path -LiteralPath $cargoBinDir -PathType Container) -and (($env:PATH -split [regex]::Escape([string]$pathSep)) -notcontains $cargoBinDir)) {
    $env:PATH = "$cargoBinDir$pathSep$env:PATH"
  }
}

if ($env:VERIFY_STRICT -eq '1') { $Strict = $true }
if ($env:VERIFY_GITLEAKS_EXTERNAL -eq '1') { $GitleaksExternal = $true }

$script:Failures = 0

function Write-Info([string]$Message) { Write-Output "[INFO] $Message" }
function Write-Pass([string]$Message) { Write-Output "[PASS] $Message" }
function Write-Warn([string]$Message) { Write-Output "[WARN] $Message" }
function Write-Fail([string]$Message) {
  [Console]::Error.WriteLine("[FAIL] $Message")
  $script:Failures++
}

function Resolve-RepoRoot {
  $parentDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
  if (Get-Command git -ErrorAction SilentlyContinue) {
    $gitRoot = & git -C $parentDir rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($gitRoot)) {
      return (Resolve-Path $gitRoot).Path
    }
  }
  return $parentDir
}

function Test-BinaryExtension([string]$PathValue) {
  $ext = [System.IO.Path]::GetExtension($PathValue).ToLowerInvariant()
  $binaryExts = @('.png', '.jpg', '.jpeg', '.gif', '.webp', '.ico', '.icns', '.pdf', '.zip', '.tar', '.gz', '.tgz', '.7z', '.woff', '.woff2', '.ttf', '.otf', '.wasm', '.exe', '.dll', '.so', '.dylib', '.msi', '.dmg', '.appimage', '.deb', '.rpm')
  return ($binaryExts -contains $ext)
}

function Get-WorkingFileList([string]$Root) {
  $excludedDirs = @('.git', '.worktrees', 'node_modules', '.venv', 'venv', 'target', 'dist', 'build', '__pycache__', '.cache', '.typst-cache', 'packages-cache')
  $relPaths = [System.Collections.Generic.List[string]]::new()

  if ((Get-Command git -ErrorAction SilentlyContinue)) {
    & git rev-parse --is-inside-work-tree 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
      $lines = & git -c core.quotepath=false ls-files -co --exclude-standard 2>$null
      if ($LASTEXITCODE -eq 0) {
        foreach ($entry in @($lines)) {
          if ([string]::IsNullOrWhiteSpace($entry)) { continue }
          $norm = $entry -replace '\\', '/'
          if ($norm.StartsWith('.worktrees/') -or $norm.StartsWith('.git/')) { continue }
          $full = Join-Path $Root ($norm -replace '/', [System.IO.Path]::DirectorySeparatorChar)
          if (Test-Path -LiteralPath $full -PathType Leaf) {
            $relPaths.Add($norm)
          }
        }
        return $relPaths.ToArray()
      }
    }
  }

  Get-ChildItem -Path $Root -Recurse -File -Force | ForEach-Object {
    $rel = ([System.IO.Path]::GetRelativePath($Root, $_.FullName)) -replace '\\', '/'
    $segments = $rel -split '/'
    foreach ($d in $excludedDirs) {
      if ($segments -contains $d) { return }
    }
    $relPaths.Add($rel)
  }

  return $relPaths.ToArray()
}

function Find-Python {
  foreach ($candidate in @('python3', 'python')) {
    $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
    if ($cmd) {
      try {
        & $cmd.Source -c 'import sys' 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { return $cmd.Source }
      } catch {
        continue
      }
    }
  }
  return $null
}

# 1. Forbidden tracked secret files (root and subdirectories)
function Test-TrackedSecrets {
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Warn 'Git unavailable — skipped tracked secret-file check.'
    return
  }

  $tracked = & git ls-files 2>$null
  if ($LASTEXITCODE -ne 0) {
    Write-Warn 'Not inside a Git worktree — skipped tracked secret-file check.'
    return
  }

  $forbidden = @($tracked | Where-Object {
    $_ -match '(^|/)\.env$' -or
    ($_ -match '(^|/)\.env\.' -and $_ -notmatch '(^|/)\.env\.example$') -or
    $_ -match '\.(pem|key|p12|pfx|jks|keystore)$' -or
    $_ -match '(^|/)(id_rsa|id_ed25519)$'
  })

  if ($forbidden.Count -gt 0) {
    Write-Fail "Forbidden secret or .env files tracked in Git: $($forbidden -join ', ')"
  } else {
    Write-Pass 'No forbidden .env or private-key files tracked in Git.'
  }
}

# 2. Merge-conflict markers across non-binary working files
function Test-MergeMarkers([string]$Root, [string[]]$TextFiles) {
  $pattern = '^(<<<<<<< |=======$|>>>>>>> )'
  $hits = [System.Collections.Generic.List[string]]::new()

  foreach ($rel in $TextFiles) {
    if ($rel -in @('scripts/verify.sh', 'scripts/verify.ps1', 'tests/test_scripts.sh', 'tests/test_scripts.ps1')) { continue }
    $full = Join-Path $Root ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    $lineNo = 0
    foreach ($line in [System.IO.File]::ReadLines($full)) {
      $lineNo++
      if ($line -match $pattern) {
        $hits.Add("${rel}:${lineNo}")
      }
    }
  }

  if ($hits.Count -gt 0) {
    Write-Fail "Merge-conflict markers detected: $($hits -join ', ')"
  } else {
    Write-Pass 'No merge-conflict markers detected.'
  }
}

# 3. Secret scanning (Gitleaks or strict fail / fallback regex scan)
function Test-SecretScan([string]$Root, [string[]]$TextFiles) {
  if ($GitleaksExternal) {
    Write-Pass 'Gitleaks handled externally (CI secret-scan job).'
    return
  }

  if (Get-Command gitleaks -ErrorAction SilentlyContinue) {
    & gitleaks detect --source . --config .gitleaks.toml --no-git --redact 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
      Write-Pass 'Gitleaks secret scan passed.'
    } else {
      Write-Fail 'Gitleaks detected potential secrets. Inspect with: gitleaks detect --source . --config .gitleaks.toml --no-git --redact'
    }
    return
  }

  if ($Strict) {
    Write-Fail 'gitleaks is required in -Strict mode (install gitleaks or pass -GitleaksExternal).'
    return
  }

  Write-Warn 'gitleaks not installed — running fallback secret-pattern scan.'
  $secretPattern = '-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{36}|AKIA[0-9A-Z]{16}|sk-[A-Za-z0-9]{20,}'
  $hits = [System.Collections.Generic.List[string]]::new()

  foreach ($rel in $TextFiles) {
    if ($rel -in @('scripts/verify.sh', 'scripts/verify.ps1', 'tests/test_scripts.sh', 'tests/test_scripts.ps1', '.gitleaks.toml')) { continue }
    $full = Join-Path $Root ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    $lineNo = 0
    foreach ($line in [System.IO.File]::ReadLines($full)) {
      $lineNo++
      if ($line -match $secretPattern) {
        $hits.Add("${rel}:${lineNo}")
      }
    }
  }

  if ($hits.Count -gt 0) {
    Write-Fail "Potential secret or private-key pattern detected: $($hits -join ', ')"
  } else {
    Write-Pass 'Fallback secret-pattern check passed.'
  }
}

# 4. Script syntax checks (PowerShell AST + bash -n + optional shellcheck + Python compile)
function Test-Scripts([string]$Root, [string[]]$WorkingFiles, [string]$PythonExe) {
  $err = $false
  $missingShellcheck = $false

  $gitBashCandidates = @('C:\Program Files\Git\bin\bash.exe', 'C:\git\bin\bash.exe')
  $gitCmd = Get-Command git -ErrorAction SilentlyContinue
  if ($gitCmd) {
    $gitRootDir = Split-Path (Split-Path $gitCmd.Source -Parent) -Parent
    $gitBashCandidates += (Join-Path $gitRootDir 'bin\bash.exe')
  }
  $bashExe = $null
  foreach ($cand in $gitBashCandidates) {
    if (Test-Path -LiteralPath $cand -PathType Leaf) {
      $bashExe = $cand
      break
    }
  }
  if (-not $bashExe) {
    $bashCmd = Get-Command bash -ErrorAction SilentlyContinue
    if ($bashCmd -and $bashCmd.Source -notmatch '\\System32\\bash\.exe$') {
      $bashExe = $bashCmd.Source
    }
  }
  $hasShellcheck = [bool](Get-Command shellcheck -ErrorAction SilentlyContinue)

  foreach ($rel in $WorkingFiles) {
    if ($rel -notmatch '^(scripts|tests)/') { continue }
    $full = Join-Path $Root ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    $ext = [System.IO.Path]::GetExtension($rel).ToLowerInvariant()

    if ($ext -eq '.ps1') {
      $tokens = $null
      $parseErrors = $null
      [void][System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$parseErrors)
      if ($parseErrors -and $parseErrors.Count -gt 0) {
        Write-Fail "PowerShell syntax error in ${rel}: $($parseErrors[0].Message)"
        $err = $true
      }
    } elseif ($ext -eq '.sh') {
      if ($bashExe) {
        & $bashExe -n $full 2>$null
        if ($LASTEXITCODE -ne 0) {
          Write-Fail "Bash syntax error in $rel"
          $err = $true
        }
      }
      if ($hasShellcheck) {
        $prevErrPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
          $scOut = & shellcheck -s bash $full 2>&1
          $scExit = $LASTEXITCODE
        } finally {
          $ErrorActionPreference = $prevErrPref
        }
        if ($scExit -ne 0) {
          Write-Fail "shellcheck reported issues in $rel"
          foreach ($line in @($scOut)) { [Console]::Error.WriteLine("$line") }
          $err = $true
        }
      } else {
        $missingShellcheck = $true
      }
    } elseif ($ext -eq '.py') {
      if ($PythonExe) {
        & $PythonExe -c 'import pathlib, sys; compile(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"), sys.argv[1], "exec")' $full 2>$null
        if ($LASTEXITCODE -ne 0) {
          Write-Fail "Python syntax error in $rel"
          $err = $true
        }
      } elseif ($Strict) {
        Write-Fail "Python required in -Strict mode to syntax-check $rel"
        $err = $true
      }
    }
  }

  if ($missingShellcheck) {
    if ($Strict) {
      Write-Fail 'shellcheck is required in -Strict mode.'
      $err = $true
    } else {
      Write-Warn 'shellcheck not installed — skipped static shell lint.'
    }
  }

  if (-not $err) {
    Write-Pass 'Script syntax checks passed.'
  }
}

# 5, 7, 8. Batch config syntax/pinning, SPDX 3-line headers (# & //), Tauri CSP/capabilities, and NFR-001 budgets
function Test-ConfigsSpdxAndBudgets([string]$Root, [string[]]$WorkingFiles, [string]$PythonExe) {
  if (-not $PythonExe) {
    if ($Strict) {
      Write-Fail 'Python 3 is required in -Strict mode for config, SPDX, and NFR-001 checks.'
      return
    }
    Write-Warn 'Python 3 not installed — running reduced PowerShell config fallback.'
    $fallbackErr = $false
    foreach ($rel in $WorkingFiles) {
      if ([System.IO.Path]::GetExtension($rel).ToLowerInvariant() -eq '.json') {
        $full = Join-Path $Root ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        try {
          [void](Get-Content -LiteralPath $full -Raw | ConvertFrom-Json -ErrorAction Stop)
        } catch {
          Write-Fail "JSON error in ${rel}: $($_.Exception.Message)"
          $fallbackErr = $true
        }
      }
    }
    if (-not $fallbackErr) { Write-Pass 'Reduced JSON syntax check passed.' }
    return
  }

  $pyScript = @'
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
'@

  $strictFlag = if ($Strict) { '1' } else { '0' }
  $jsonPayload = ConvertTo-Json -InputObject @($WorkingFiles) -Compress
  $prevErrPref = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $output = $jsonPayload | & $PythonExe -c $pyScript $strictFlag 2>&1
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevErrPref

  foreach ($item in $output) {
    $line = "$item"
    if ($line.StartsWith('WARN:')) {
      Write-Warn $line.Substring(5)
    } elseif ($line.StartsWith('INFO:')) {
      Write-Info $line.Substring(5)
    } elseif ($line.StartsWith('ERR:')) {
      [Console]::Error.WriteLine("[FAIL] $($line.Substring(4))")
    } elseif (-not [string]::IsNullOrWhiteSpace($line)) {
      [Console]::Error.WriteLine($line)
    }
  }

  if ($exitCode -eq 0) {
    Write-Pass 'Config syntax, pinning, SPDX headers, Tauri CSP/capabilities, and NFR-001 checks passed.'
  } else {
    Write-Fail 'Config syntax, pinning, SPDX header, Tauri CSP/capability, or NFR-001 check failed.'
  }
}

# 6. Canonical GPLv3 LICENSE SHA-256 verification
function Test-License([string]$Root) {
  $expectedSha = '3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986'
  $licensePath = Join-Path $Root 'LICENSE'
  if (-not (Test-Path -LiteralPath $licensePath)) {
    Write-Fail 'LICENSE file missing.'
    return
  }

  $actualSha = (Get-FileHash -Algorithm SHA256 -LiteralPath $licensePath).Hash.ToLowerInvariant()
  if ($actualSha -ne $expectedSha) {
    Write-Fail "LICENSE SHA-256 mismatch (got $actualSha, expected $expectedSha)."
    return
  }

  Write-Pass "Canonical GPLv3 LICENSE SHA-256 verified ($expectedSha)."
}

function Test-PkgHasScript([string]$PkgPath, [string]$ScriptName) {
  try {
    $pkg = Get-Content -LiteralPath $PkgPath -Raw | ConvertFrom-Json -ErrorAction Stop
    return ($null -ne $pkg.scripts -and $pkg.scripts.PSObject.Properties.Name -contains $ScriptName)
  } catch {
    return $false
  }
}

function Resolve-FrontendDir([string]$Root) {
  if (Test-Path -LiteralPath (Join-Path $Root 'frontend/package.json')) { return 'frontend' }
  if (Test-Path -LiteralPath (Join-Path $Root 'package.json')) { return '.' }
  return $null
}

# 9. Project-specific extension hooks (active automatically once M0 scaffolds Cargo.toml / package.json)
function Invoke-ProjectLinters([string]$Root) {
  if (Test-Path -LiteralPath (Join-Path $Root 'Cargo.toml')) {
    if (Get-Command cargo -ErrorAction SilentlyContinue) {
      & cargo fmt --all -- --check
      if ($LASTEXITCODE -ne 0) { Write-Fail 'cargo fmt --check failed.' }
      & cargo clippy --workspace --all-targets -- -D warnings
      if ($LASTEXITCODE -ne 0) { Write-Fail 'cargo clippy failed.' }
    } elseif ($Strict) {
      Write-Fail 'cargo is required in -Strict mode when Cargo.toml exists.'
    } else {
      Write-Warn 'cargo not installed — skipped Rust fmt/clippy checks.'
    }
  } else {
    Write-Info 'Rust checks skipped (pre-M0: no Cargo.toml yet).'
  }

  $feDir = Resolve-FrontendDir -Root $Root
  if ($null -ne $feDir) {
    $pkgPath = Join-Path $Root (Join-Path $feDir 'package.json')
    if (Get-Command pnpm -ErrorAction SilentlyContinue) {
      if (Test-PkgHasScript -PkgPath $pkgPath -ScriptName 'typecheck') {
        & pnpm --dir $feDir run typecheck
        if ($LASTEXITCODE -ne 0) { Write-Fail 'Frontend typecheck failed.' }
      }
      if (Test-PkgHasScript -PkgPath $pkgPath -ScriptName 'lint') {
        & pnpm --dir $feDir run lint
        if ($LASTEXITCODE -ne 0) { Write-Fail 'Frontend lint failed.' }
      }
    } elseif ($Strict) {
      Write-Fail 'pnpm is required in -Strict mode when package.json exists.'
    } else {
      Write-Warn 'pnpm not installed — skipped frontend typecheck/lint.'
    }
  } else {
    Write-Info 'Frontend checks skipped (pre-M0: no package.json yet).'
  }
}

function Invoke-ProjectTests([string]$Root) {
  if (Test-Path -LiteralPath (Join-Path $Root 'Cargo.toml')) {
    if (Get-Command cargo -ErrorAction SilentlyContinue) {
      & cargo test --workspace
      if ($LASTEXITCODE -ne 0) { Write-Fail 'cargo test --workspace failed.' }
    } elseif ($Strict) {
      Write-Fail 'cargo is required in -Strict mode to run Rust tests.'
    } else {
      Write-Warn 'cargo not installed — skipped Rust tests.'
    }
  } else {
    Write-Info 'Rust tests skipped (pre-M0: no Cargo.toml yet).'
  }

  $feDir = Resolve-FrontendDir -Root $Root
  if ($null -ne $feDir) {
    $pkgPath = Join-Path $Root (Join-Path $feDir 'package.json')
    if ((Get-Command pnpm -ErrorAction SilentlyContinue) -and (Test-PkgHasScript -PkgPath $pkgPath -ScriptName 'test')) {
      & pnpm --dir $feDir run test
      if ($LASTEXITCODE -ne 0) { Write-Fail 'Frontend tests failed.' }
    }
  } else {
    Write-Info 'Frontend tests skipped (pre-M0: no package.json yet).'
  }
}

function Invoke-ProjectSecurityChecks([string]$Root) {
  if (Test-Path -LiteralPath (Join-Path $Root 'Cargo.toml')) {
    if (Test-Path -LiteralPath (Join-Path $Root 'deny.toml')) {
      if (Get-Command cargo-deny -ErrorAction SilentlyContinue) {
        & cargo deny check
        if ($LASTEXITCODE -ne 0) { Write-Fail 'cargo deny check failed.' }
      } elseif ($Strict) {
        Write-Fail 'cargo-deny is required in -Strict mode when deny.toml exists.'
      } else {
        Write-Warn 'cargo-deny not installed — skipped Rust license/advisory check.'
      }
    } else {
      Write-Info 'deny.toml not present yet — skipped cargo deny check.'
    }
  } else {
    Write-Info 'Rust security/license checks skipped (pre-M0: no Cargo.toml yet).'
  }

  $feDir = Resolve-FrontendDir -Root $Root
  if ($null -ne $feDir) {
    $pkgPath = Join-Path $Root (Join-Path $feDir 'package.json')
    if ((Get-Command pnpm -ErrorAction SilentlyContinue) -and (Test-PkgHasScript -PkgPath $pkgPath -ScriptName 'check:licenses')) {
      & pnpm --dir $feDir run check:licenses
      if ($LASTEXITCODE -ne 0) { Write-Fail 'Frontend license check failed.' }
    }
  } else {
    Write-Info 'Frontend license checks skipped (pre-M0: no package.json yet).'
  }
}

$repoRoot = Resolve-RepoRoot
Push-Location $repoRoot
try {
  Write-Info "Starting Layer-1 verification in: $repoRoot (strict=$([int]$Strict.IsPresent))"
  $workingFiles = @(Get-WorkingFileList -Root $repoRoot)
  $textFiles = @($workingFiles | Where-Object { -not (Test-BinaryExtension $_) })
  $pythonExe = Find-Python

  Test-TrackedSecrets
  Test-MergeMarkers -Root $repoRoot -TextFiles $textFiles
  Test-SecretScan -Root $repoRoot -TextFiles $textFiles
  Test-Scripts -Root $repoRoot -WorkingFiles $workingFiles -PythonExe $pythonExe
  Test-ConfigsSpdxAndBudgets -Root $repoRoot -WorkingFiles $workingFiles -PythonExe $pythonExe
  Test-License -Root $repoRoot

  Invoke-ProjectLinters -Root $repoRoot
  Invoke-ProjectTests -Root $repoRoot
  Invoke-ProjectSecurityChecks -Root $repoRoot

  if ($script:Failures -gt 0) {
    [Console]::Error.WriteLine("`n[RESULT] VERIFICATION FAILED ($script:Failures failure(s))")
    exit 1
  }

  Write-Output "`n[RESULT] VERIFICATION PASSED (0 failures)"
} finally {
  Pop-Location
}
