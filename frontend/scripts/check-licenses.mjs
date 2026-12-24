// frontend/scripts/check-licenses.mjs
// Verify all installed frontend npm packages comply with GPL-3.0-or-later compatibility.
// SPDX-License-Identifier: GPL-3.0-or-later

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ALLOWED_LICENSES = new Set([
  "GPL-3.0-or-later",
  "MIT",
  "MIT-0",
  "Apache-2.0",
  "BSD-2-Clause",
  "BSD-3-Clause",
  "ISC",
  "Zlib",
  "0BSD",
  "CC0-1.0",
  "MPL-2.0",
  "BlueOak-1.0.0",
  "Unlicense",
  "Python-2.0",
  "Unicode-3.0",
  "BSL-1.0",
]);

const FORBIDDEN_SUBSTRINGS = [
  "GPL-2.0-only",
  "SSPL",
  "UNLICENSED",
  "BUSL",
  "Elastic-2.0",
  "PolyForm",
];

/**
 * Evaluate a simple SPDX expression (handles parenthesized groups, AND, OR).
 */
function isSpdxAllowed(rawExpr) {
  if (!rawExpr || typeof rawExpr !== "string") return false;
  const expr = rawExpr.trim();
  for (const bad of FORBIDDEN_SUBSTRINGS) {
    if (expr.toUpperCase() === bad.toUpperCase()) return false;
  }
  const tokens = expr.match(/\(|\)|\bAND\b|\bOR\b|[^\s()]+/g);
  if (!tokens || tokens.length === 0) return false;

  let pos = 0;
  function parseOr() {
    let left = parseAnd();
    while (tokens[pos] === "OR") {
      pos += 1;
      const right = parseAnd();
      left = left || right;
    }
    return left;
  }
  function parseAnd() {
    let left = parsePrimary();
    while (tokens[pos] === "AND") {
      pos += 1;
      const right = parsePrimary();
      left = left && right;
    }
    return left;
  }
  function parsePrimary() {
    const tok = tokens[pos];
    if (tok === "(") {
      pos += 1;
      const val = parseOr();
      if (tokens[pos] !== ")") return false;
      pos += 1;
      return val;
    }
    pos += 1;
    if (!tok) return false;
    return ALLOWED_LICENSES.has(tok);
  }

  const ok = parseOr();
  return ok && pos === tokens.length;
}

function extractLicense(pkgJson) {
  if (typeof pkgJson.license === "string" && pkgJson.license.trim()) {
    return pkgJson.license.trim();
  }
  if (
    pkgJson.license &&
    typeof pkgJson.license === "object" &&
    typeof pkgJson.license.type === "string"
  ) {
    return pkgJson.license.type.trim();
  }
  if (Array.isArray(pkgJson.licenses) && pkgJson.licenses.length > 0) {
    const types = pkgJson.licenses
      .map((l) => (typeof l === "string" ? l : l?.type))
      .filter(Boolean);
    if (types.length > 0) return types.join(" AND ");
  }
  return "";
}

function collectPackageJsons(nodeModulesDir, seen) {
  if (!fs.existsSync(nodeModulesDir)) return;
  const pnpmDir = path.join(nodeModulesDir, ".pnpm");
  if (fs.existsSync(pnpmDir)) {
    for (const entry of fs.readdirSync(pnpmDir, { withFileTypes: true })) {
      if (!entry.isDirectory()) continue;
      const innerNm = path.join(pnpmDir, entry.name, "node_modules");
      if (!fs.existsSync(innerNm)) continue;
      scanFlatNodeModules(innerNm, seen);
    }
  }
  scanFlatNodeModules(nodeModulesDir, seen);
}

function scanFlatNodeModules(dir, seen) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name.startsWith(".")) continue;
    const full = path.join(dir, entry.name);
    if (!entry.isDirectory() && !entry.isSymbolicLink()) continue;
    if (entry.name.startsWith("@")) {
      let scopedEntries = [];
      try {
        scopedEntries = fs.readdirSync(full, { withFileTypes: true });
      } catch {
        continue;
      }
      for (const sub of scopedEntries) {
        if (sub.name.startsWith(".")) continue;
        recordPkg(path.join(full, sub.name), seen);
      }
    } else {
      recordPkg(full, seen);
    }
  }
}

function recordPkg(pkgDir, seen) {
  const pkgFile = path.join(pkgDir, "package.json");
  if (!fs.existsSync(pkgFile)) return;
  let realPkgFile = pkgFile;
  try {
    realPkgFile = fs.realpathSync(pkgFile);
  } catch {
    return;
  }
  const dedupKey =
    process.platform === "win32" ? realPkgFile.toLowerCase() : realPkgFile;
  if (seen.has(dedupKey)) return;
  seen.set(dedupKey, realPkgFile);
}

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const frontendDir = path.resolve(scriptDir, "..");
const nmDir = path.join(frontendDir, "node_modules");

if (!fs.existsSync(nmDir)) {
  console.error(
    "[FAIL] frontend/node_modules missing. Run pnpm install first.",
  );
  process.exit(1);
}

const seen = new Map();
collectPackageJsons(nmDir, seen);

const failures = [];
const licenseCounts = new Map();

for (const pkgFile of seen.values()) {
  let pkgJson;
  try {
    pkgJson = JSON.parse(fs.readFileSync(pkgFile, "utf8"));
  } catch (err) {
    failures.push(`Invalid package.json at ${pkgFile}: ${err.message}`);
    continue;
  }
  const id = `${pkgJson.name ?? "<unnamed>"}@${pkgJson.version ?? "?"}`;
  const lic = extractLicense(pkgJson);
  licenseCounts.set(
    lic || "<MISSING>",
    (licenseCounts.get(lic || "<MISSING>") ?? 0) + 1,
  );
  if (!isSpdxAllowed(lic)) {
    failures.push(
      `Disallowed or missing license for ${id}: ${JSON.stringify(lic)}`,
    );
  }
}

console.log(`[INFO] Audited ${seen.size} installed frontend package(s).`);
for (const [lic, count] of [...licenseCounts.entries()].sort()) {
  console.log(`  - ${lic}: ${count}`);
}

if (failures.length > 0) {
  console.error("[FAIL] Frontend GPL-3.0-or-later license check failed:");
  for (const f of failures) console.error(`  * ${f}`);
  process.exit(1);
}

console.log(
  "[PASS] All installed frontend packages are GPL-3.0-or-later compatible.",
);
