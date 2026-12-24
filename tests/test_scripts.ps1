#Requires -Version 7.0
# tests/test_scripts.ps1
# Self-tests for scripts/worktree.ps1, scripts/verify.ps1, and scripts/agent-guard.py.
# SPDX-License-Identifier: GPL-3.0-or-later

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $scriptDir '..')).Path

$script:PassCount = 0
$script:FailCount = 0
$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("tpl-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmpDir | Out-Null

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

$pyExe = Find-Python
if (-not $pyExe) {
  [Console]::Error.WriteLine('[FAIL] Python 3 is required to run tests/test_scripts.ps1')
  exit 1
}

function Invoke-Checked([string]$Desc, [bool]$ExpectZero, [scriptblock]$Action) {
  $prevErr = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & $Action *>$null
    $rc = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $prevErr
  }
  $passed = if ($ExpectZero) { $rc -eq 0 } else { $rc -ne 0 }
  if ($passed) {
    Write-Output "[PASS] $Desc"
    $script:PassCount++
  } else {
    [Console]::Error.WriteLine("[FAIL] $Desc (exit=$rc, expectZero=$ExpectZero)")
    $script:FailCount++
  }
}

function Assert-GuardDecision([string]$Desc, [string]$Expected, [string]$JsonInput) {
  $out = $JsonInput | & $pyExe (Join-Path $repoRoot 'scripts\agent-guard.py')
  $rc = $LASTEXITCODE
  $decision = ''
  try {
    $decision = ($out | ConvertFrom-Json).decision
  } catch {
    $decision = ''
  }

  if ($rc -eq 0 -and $decision -eq $Expected) {
    Write-Output "[PASS] $Desc (decision=$decision)"
    $script:PassCount++
  } else {
    [Console]::Error.WriteLine("[FAIL] $Desc (rc=$rc decision='$decision' expected='$Expected' raw='$out')")
    $script:FailCount++
  }
}

try {
  $fixture = Join-Path $tmpDir 'repo'
  New-Item -ItemType Directory -Path (Join-Path $fixture 'scripts'), (Join-Path $fixture '.agents') | Out-Null
  Copy-Item (Join-Path $repoRoot 'scripts\verify.ps1'), (Join-Path $repoRoot 'scripts\worktree.ps1'), (Join-Path $repoRoot 'scripts\agent-guard.py'), (Join-Path $repoRoot 'scripts\check-ci.py') -Destination (Join-Path $fixture 'scripts')
  Copy-Item (Join-Path $repoRoot 'LICENSE'), (Join-Path $repoRoot '.gitleaks.toml'), (Join-Path $repoRoot '.env.example') -Destination $fixture
  Copy-Item (Join-Path $repoRoot '.agents\hooks.json') -Destination (Join-Path $fixture '.agents')

  Set-Content -Path (Join-Path $fixture 'AGENTS.md') -Value "# Fixture AGENTS.md`n`nMinimal fixture for self-tests.`n" -Encoding utf8NoBOM
  Set-Content -Path (Join-Path $fixture '.gitignore') -Value "node_modules/`ntarget/`n.worktrees/`n" -Encoding utf8NoBOM

  & git -C $fixture init -b main *>$null
  & git -C $fixture config user.email 'test@example.invalid'
  & git -C $fixture config user.name 'Template Test'
  & git -C $fixture add -A
  & git -C $fixture commit -m 'chore: fixture baseline' *>$null

  $wtScript = Join-Path $fixture 'scripts\worktree.ps1'
  $vfScript = Join-Path $fixture 'scripts\verify.ps1'

  # 1. worktree.ps1 security & lifecycle tests
  Invoke-Checked 'worktree.ps1 rejects .. traversal' $false { pwsh -NoProfile -File $wtScript create '../escape' }
  Invoke-Checked 'worktree.ps1 rejects / in task name' $false { pwsh -NoProfile -File $wtScript create 'foo/bar' }
  Invoke-Checked 'worktree.ps1 rejects leading - branch' $false { pwsh -NoProfile -File $wtScript create 'oktask' '-orphan' }
  Invoke-Checked 'worktree.ps1 rejects leading - base ref' $false { pwsh -NoProfile -File $wtScript create 'oktask' 'feat/ok' '--all' }
  Invoke-Checked 'worktree.ps1 create succeeds' $true { pwsh -NoProfile -File $wtScript create 'oktask' 'feat/ok' 'main' }
  if (Test-Path (Join-Path $fixture '.worktrees\oktask')) {
    Write-Output '[PASS] worktree.ps1 creates inside fixture only'
    $script:PassCount++
  } else {
    [Console]::Error.WriteLine('[FAIL] worktree.ps1 creates inside fixture only')
    $script:FailCount++
  }
  Invoke-Checked 'worktree.ps1 status succeeds' $true { pwsh -NoProfile -File $wtScript status 'oktask' }
  Invoke-Checked 'worktree.ps1 list succeeds' $true { pwsh -NoProfile -File $wtScript list }
  Invoke-Checked 'worktree.ps1 remove succeeds' $true { pwsh -NoProfile -File $wtScript remove 'oktask' }

  # 2. verify.ps1 baseline + gitignore + injection + negative tests
  New-Item -ItemType Directory -Path (Join-Path $fixture 'node_modules'), (Join-Path $fixture 'target') | Out-Null
  Set-Content -Path (Join-Path $fixture 'node_modules\bad.json') -Value "{invalid json :latest`n" -Encoding utf8NoBOM
  Set-Content -Path (Join-Path $fixture 'target\ignored.json') -Value "{invalid json`n" -Encoding utf8NoBOM

  $quoteYaml = Join-Path $fixture "quote'test.yaml"
  Set-Content -Path $quoteYaml -Value "key: value`n" -Encoding utf8NoBOM
  Invoke-Checked "verify.ps1 passes clean fixture (ignores node_modules/target & quote'test.yaml)" $true { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Remove-Item -LiteralPath $quoteYaml -Force

  # Subdir .env tracked
  New-Item -ItemType Directory -Path (Join-Path $fixture 'subdir') | Out-Null
  Set-Content -Path (Join-Path $fixture 'subdir\.env') -Value "SECRET=1`n" -Encoding utf8NoBOM
  & git -C $fixture add -f 'subdir/.env'
  Invoke-Checked 'verify.ps1 fails when subdir/.env is tracked' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  & git -C $fixture reset -q HEAD -- 'subdir/.env'
  Remove-Item -LiteralPath (Join-Path $fixture 'subdir') -Recurse -Force

  # Unpinned :latest in YAML
  $badYaml = Join-Path $fixture 'bad.yaml'
  Set-Content -Path $badYaml -Value "image: alpine:latest`n" -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails on :latest in YAML' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Remove-Item -LiteralPath $badYaml -Force

  # Floating @main and missing permissions in workflow
  $wfDir = Join-Path $fixture '.github\workflows'
  New-Item -ItemType Directory -Path $wfDir -Force | Out-Null
  Set-Content -Path (Join-Path $wfDir 'bad.yaml') -Value "name: Bad`non: [push]`njobs:`n  build:`n    runs-on: ubuntu-24.04`n    steps:`n      - uses: actions/checkout@main`n" -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails on floating @main and missing permissions' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path (Join-Path $wfDir 'bad.yaml') -Value "name: BadWrite`non: [push]`npermissions:`n  contents: read`njobs:`n  build:`n    runs-on: ubuntu-24.04`n    permissions:`n      contents: write`n    steps:`n      - run: echo ok`n" -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails on job-level contents: write' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Remove-Item -LiteralPath (Join-Path $fixture '.github') -Recurse -Force

  # Tampered LICENSE
  $licBackup = Join-Path $tmpDir 'LICENSE.orig'
  Copy-Item (Join-Path $fixture 'LICENSE') $licBackup
  Add-Content -Path (Join-Path $fixture 'LICENSE') -Value 'X' -NoNewline
  Invoke-Checked 'verify.ps1 fails when LICENSE is modified' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Move-Item -LiteralPath $licBackup -Destination (Join-Path $fixture 'LICENSE') -Force

  # Missing '#' SPDX header
  $noSpdx = Join-Path $fixture 'scripts\no_spdx.ps1'
  Set-Content -Path $noSpdx -Value "Write-Output 'hi'`n" -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails when script lacks 3-line SPDX header' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Remove-Item -LiteralPath $noSpdx -Force

  # Missing & valid '//' SPDX header on Rust source
  $rsDir = Join-Path $fixture 'crates\typst-editor-core\src'
  New-Item -ItemType Directory -Path $rsDir -Force | Out-Null
  $rsFile = Join-Path $rsDir 'lib.rs'
  Set-Content -Path $rsFile -Value "pub fn ping() {}`n" -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails when Rust file lacks 3-line // SPDX header' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path $rsFile -Value "// crates/typst-editor-core/src/lib.rs`n// Fixture Rust module for SPDX self-test.`n// SPDX-License-Identifier: GPL-3.0-or-later`n`npub fn ping() {}`n" -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 passes when Rust file has valid 3-line // SPDX header' $true { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Remove-Item -LiteralPath (Join-Path $fixture 'crates') -Recurse -Force

  # Tauri CSP & capability guard tests + src-tauri/build.rs SPDX
  $tauriDir = Join-Path $fixture 'src-tauri\capabilities'
  New-Item -ItemType Directory -Path $tauriDir -Force | Out-Null
  $buildRs = Join-Path $fixture 'src-tauri\build.rs'
  Set-Content -Path $buildRs -Value "fn main() {}`n" -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails when src-tauri/build.rs lacks // SPDX header' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path $buildRs -Value "// src-tauri/build.rs`n// Fixture Tauri build script for SPDX self-test.`n// SPDX-License-Identifier: GPL-3.0-or-later`n`nfn main() {}`n" -Encoding utf8NoBOM
  Set-Content -Path (Join-Path $fixture 'src-tauri\tauri.conf.json') -Value '{"app":{"security":{"csp":null}}}' -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails when Tauri CSP is null' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path (Join-Path $fixture 'src-tauri\tauri.conf.json') -Value '{"app":{"security":{"csp":"img-src ''self''"}}}' -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails when Tauri CSP omits default-src self' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path (Join-Path $fixture 'src-tauri\tauri.conf.json') -Value '{"app":{"security":{"csp":"default-src ''self''; img-src https://evil.example"}}}' -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails when Tauri CSP allows external origin' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path (Join-Path $fixture 'src-tauri\tauri.conf.json') -Value '{"app":{"security":{"csp":"default-src ''self''; script-src ''self'' ''unsafe-inline''"}}}' -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails when Tauri CSP allows unsafe-inline script-src' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path (Join-Path $fixture 'src-tauri\tauri.conf.json') -Value '{"app":{"security":{"csp":"default-src ''self''; img-src ''self'' typst-preview: blob: data:"}}}' -Encoding utf8NoBOM
  Set-Content -Path (Join-Path $tauriDir 'default.json') -Value '{"permissions":["fs:allow-all"]}' -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails on over-broad Tauri capability fs:allow-all' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path (Join-Path $tauriDir 'default.json') -Value '{"permissions":["fs:read-all"]}' -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails on over-broad Tauri capability fs:read-all' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path (Join-Path $tauriDir 'default.json') -Value '{"remote":{"urls":["https://evil.example"]},"permissions":["core:default"]}' -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 fails on Tauri capability remote.urls' $false { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Set-Content -Path (Join-Path $tauriDir 'default.json') -Value '{"permissions":["core:default"]}' -Encoding utf8NoBOM
  Invoke-Checked 'verify.ps1 passes strict Tauri CSP, scoped capability, and build.rs SPDX' $true { pwsh -NoProfile -File $vfScript -GitleaksExternal }
  Remove-Item -LiteralPath (Join-Path $fixture 'src-tauri') -Recurse -Force

  # check-ci.py CLI smoke test
  Invoke-Checked 'check-ci.py --help exits 0' $true { & $pyExe (Join-Path $fixture 'scripts\check-ci.py') --help }

  # 3. agent-guard.py deterministic hook tests
  $fxJson = $fixture -replace '\\', '/'
  $tmpJson = $tmpDir -replace '\\', '/'
  Assert-GuardDecision 'agent-guard denies rm -rf' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"rm -rf /tmp/foo`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies rm -Rf' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"rm -Rf /tmp/foo`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies split rm -r -f' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"rm -r -f /tmp/foo`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies git push --force' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"git push --force origin main`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies chained git push -f; echo hi' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"git push -f; echo hi`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies git checkout -f' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"git checkout -f`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies gh auth token' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"gh auth token`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies gh pr merge 1' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"gh pr merge 1`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies gh api --method=POST' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"gh api repos/a/b --method=POST`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies chained gh api -f before GET' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"gh api repos/a/b -f k=v; gh api repos/a/b -X GET`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies cat .env' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"cat .env`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies Get-Content .env' 'deny' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"Get-Content .env`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard allows cat .env.example' 'allow' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"cat .env.example`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard allows python ./scripts/check-ci.py' 'allow' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"python ./scripts/check-ci.py --limit 1`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard asks on direct git commit on main' 'force_ask' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"git commit -m test`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard fails closed when git commit target dir is not a repo' 'force_ask' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"git commit -m test`"}},`"cwd`":`"$tmpJson`"}"
  Assert-GuardDecision 'agent-guard allows git status' 'allow' "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"git status`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies read_file on backend/.env' 'deny' "{`"toolCall`":{`"name`":`"read_file`",`"args`":{`"Path`":`"$fxJson/backend/.env`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies uppercase .ENV' 'deny' "{`"toolCall`":{`"name`":`"read_file`",`"args`":{`"Path`":`"$fxJson/backend/.ENV`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard denies read_file on keys/id_rsa' 'deny' "{`"toolCall`":{`"name`":`"read_file`",`"args`":{`"Path`":`"$fxJson/keys/id_rsa`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard allows read_file on .env.example' 'allow' "{`"toolCall`":{`"name`":`"read_file`",`"args`":{`"Path`":`"$fxJson/.env.example`"}},`"cwd`":`"$fxJson`"}"
  Assert-GuardDecision 'agent-guard fails closed (force_ask) on malformed JSON' 'force_ask' '{not-valid-json'

  Push-Location (Join-Path $fixture '.agents')
  try {
    $hookOut = "{`"toolCall`":{`"name`":`"run_command`",`"args`":{`"CommandLine`":`"git status`"}},`"cwd`":`"$fxJson`"}" | & $pyExe '..\scripts\agent-guard.py'
    if ($LASTEXITCODE -eq 0 -and ($hookOut | ConvertFrom-Json).decision -eq 'allow') {
      Write-Output '[PASS] hooks.json relative ../scripts/agent-guard.py works from .agents/ CWD'
      $script:PassCount++
    } else {
      [Console]::Error.WriteLine('[FAIL] hooks.json relative ../scripts/agent-guard.py from .agents/ CWD')
      $script:FailCount++
    }
  } finally {
    Pop-Location
  }

  Write-Output "`n[SUMMARY] Passed: $($script:PassCount), Failed: $($script:FailCount)"
  if ($script:FailCount -gt 0) { exit 1 }
} finally {
  if (Test-Path -LiteralPath $tmpDir) {
    Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
  }
}
