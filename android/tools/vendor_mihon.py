#!/usr/bin/env python3
"""
Copies Mihon's real extension API (module `source-api` plus the few classes it needs from elsewhere in the repository)
into android/app/src/mihon-vendored/java, so Yomiko's native host is binary-compatible with current extensions (API 1.6 / KeiSource).

Mihon is licensed under the Apache License 2.0 (Copyright 2015 Javier Tomas, Copyright 2024 Mihon Open Source Project).
Copied files keep their original headers; files changed by this script get a "Modified for Yomiko" line.

Usage (CI):  python3 android/tools/vendor_mihon.py            # env MIHON_REF (default: main), MIHON_DIR (default: /tmp/mihon)
It also writes android/vendor-report.txt (tree, copied files, unresolved imports and the API signatures) for diagnostics.
"""
import os, re, shutil, subprocess, sys

REF = os.environ.get("MIHON_REF", "main")
CLONE = os.environ.get("MIHON_DIR", "/tmp/mihon")
HERE = os.path.dirname(os.path.abspath(__file__))
ANDROID = os.path.dirname(HERE)
OUT = os.path.join(ANDROID, "app", "src", "mihon-vendored", "java")
REPORT = os.path.join(ANDROID, "vendor-report.txt")
NOTICE = os.path.join(ANDROID, "app", "src", "main", "assets", "mihon-source-notice.txt")

# Classes Yomiko provides itself (src/native/java/eu/kanade/tachiyomi/...): never take these from Mihon.
PROVIDED = {
    "eu.kanade.tachiyomi.network.NetworkHelper",
    "eu.kanade.tachiyomi.network.AndroidCookieJar",
    "eu.kanade.tachiyomi.network.interceptor.UserAgentInterceptor",
    "eu.kanade.tachiyomi.AppInfo",
    "eu.kanade.tachiyomi.network.interceptor.UncaughtExceptionInterceptor",
    "eu.kanade.tachiyomi.network.interceptor.CloudflareInterceptor",
    "eu.kanade.tachiyomi.network.interceptor.RateLimitInterceptor",
    "eu.kanade.tachiyomi.network.interceptor.SpecificHostRateLimitInterceptor",
}
# Parts of the Mihon repository that are never needed by the extension API.
SKIP_DIRS = ("/.git/", "/build/", "/test/", "/androidTest/", "/iosMain/", "/jvmMain/", "/desktopMain/",
             "/presentation-core/", "/presentation-widget/", "/baseline-profile/", "/macrobenchmark/", "/telemetry/",
             "/i18n/", "/data/", "/domain/", "/source-local/", "/eu/kanade/presentation/", "/eu/kanade/tachiyomi/ui/")
INTERNAL = ("eu.kanade.", "tachiyomi.", "mihon.")
MODIFIERS = {"public", "internal", "private", "protected", "open", "abstract", "sealed", "final", "data", "enum", "annotation",
             "inline", "value", "fun", "expect", "actual", "const", "lateinit", "tailrec", "suspend", "operator", "infix", "override",
             "external", "inner", "vararg"}
MAX_FILES = 500

report = []
def log(*a):
    line = " ".join(str(x) for x in a)
    print(line)
    report.append(line)

def run(cmd, **kw):
    return subprocess.run(cmd, check=True, **kw)

# ---------------------------------------------------------------- clone
if not os.environ.get("MIHON_SKIP_CLONE"):          # (skip only for offline tests of this script)
    if os.path.isdir(CLONE):
        shutil.rmtree(CLONE)
    cmd = ["git", "clone", "--depth", "1"]
    if REF != "main":
        cmd += ["--branch", REF]
    run(cmd + ["https://github.com/mihonapp/mihon.git", CLONE])
commit = subprocess.run(["git", "-C", CLONE, "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip() or "unknown"
log("Mihon commit:", commit)

def rel(p):
    return os.path.relpath(p, CLONE).replace(os.sep, "/")

all_kt = []
for root, dirs, files in os.walk(CLONE):
    dirs[:] = [d for d in dirs if d != ".git"]
    for f in files:
        if f.endswith(".kt"):
            p = os.path.join(root, f)
            if any(s in "/" + rel(p) for s in SKIP_DIRS):
                continue
            all_kt.append(p)
log("Kotlin files indexed:", len(all_kt))

# ---------------------------------------------------------------- tree of source-api (diagnostics)
api_dir = os.path.join(CLONE, "source-api")
log("\n== source-api tree ==")
for root, dirs, files in os.walk(api_dir):
    for f in sorted(files):
        log("  " + rel(os.path.join(root, f)))

# ---------------------------------------------------------------- declaration index
DECL_KW = re.compile(r"\b(class|interface|object|typealias|fun|val|var)\b")
def declared(line):
    """Name declared by a top-level (column 0) Kotlin line, or None."""
    if not line or line[0] in " \t/*@}" and not line.startswith("@"):
        return None
    m = DECL_KW.search(line)
    if not m:
        return None
    prefix = line[:m.start()].split()
    if any(w not in MODIFIERS and not w.startswith("@") for w in prefix):
        return None
    kw = m.group(1)
    rest = line[m.end():]
    if kw == "fun" and rest.lstrip().startswith("interface"):
        rest = rest.lstrip()[len("interface"):]
        kw = "interface"
    rest = re.sub(r"^\s*<[^>]*>", "", rest)
    if kw in ("class", "interface", "object", "typealias"):
        n = re.match(r"\s*(\w+)", rest)
        return n.group(1) if n else None
    head = re.split(r"[(:=]|\bby\b", rest, maxsplit=1)[0]
    ids = re.findall(r"\w+", head)
    return ids[-1] if ids else None

index = {}        # "pkg.Name" -> set(files)
pkg_files = {}    # "pkg" -> set(files)
file_pkg = {}
file_text = {}
file_decls = {}
PKG = re.compile(r"^\s*package\s+([\w.]+)", re.M)
for p in all_kt:
    try:
        t = open(p, encoding="utf-8").read()
    except Exception:
        continue
    m = PKG.search(t)
    if not m:
        continue
    pkg = m.group(1)
    file_pkg[p] = pkg
    file_text[p] = t
    pkg_files.setdefault(pkg, set()).add(p)
    names = set()
    for line in t.splitlines():
        n = declared(line)
        if n:
            names.add(n)
            index.setdefault(pkg + "." + n, set()).add(p)
    file_decls[p] = {pkg + "." + n for n in names}

# ---------------------------------------------------------------- seeds
seeds = [p for p in all_kt if rel(p).startswith("source-api/")]
if not seeds:
    log("ERROR: no Kotlin files under source-api/")
    open(REPORT, "w").write("\n".join(report))
    sys.exit(1)
log("seed files (source-api):", len(seeds))

IMPORT = re.compile(r"^\s*import\s+([\w.]+)(\.\*)?(?:\s+as\s+\w+)?\s*$", re.M)
TOKEN = re.compile(r"\b[A-Za-z_]\w*\b")

def providers(sym):
    """Files declaring sym (or the longest declared prefix: nested class imports)."""
    parts = sym.split(".")
    while len(parts) > 1:
        key = ".".join(parts)
        if key in index:
            return index[key]
        parts.pop()
    return set()

chosen = []
seen = set()
unresolved = {}
queue = list(seeds)
while queue:
    p = queue.pop()
    if p in seen or p not in file_text:
        continue
    if file_decls.get(p, set()) & PROVIDED:
        continue
    seen.add(p)
    chosen.append(p)
    if len(chosen) > MAX_FILES:
        log("ERROR: dependency closure exceeds", MAX_FILES, "files - aborting")
        open(REPORT, "w").write("\n".join(report))
        sys.exit(1)
    t = file_text[p]
    pkg = file_pkg[p]
    for m in IMPORT.finditer(t):
        sym, star = m.group(1), m.group(2)
        if not sym.startswith(INTERNAL) and not star:
            continue
        if star:
            if sym.startswith(INTERNAL):
                queue.extend(pkg_files.get(sym, ()))
            continue
        found = providers(sym)
        if sym in PROVIDED or any(f in seen or (file_decls.get(f, set()) & PROVIDED) for f in found):
            pass
        if found:
            queue.extend(found)
        elif sym.startswith(INTERNAL) and sym not in PROVIDED:
            unresolved.setdefault(sym, set()).add(rel(p))
    for tok in set(TOKEN.findall(t)):
        key = pkg + "." + tok
        if key in index:
            queue.extend(index[key])

log("\nfiles to copy:", len(chosen))

# ---------------------------------------------------------------- copy + adapt
shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(OUT, exist_ok=True)
EXPECT = re.compile(r"^\s*(?:(?:public|internal|private|open|abstract|sealed|data|enum|annotation|inline|value|suspend|const)\s+)*expect\s", re.M)
ACTUAL = re.compile(r"\bactual\s+(?=(?:class|fun|val|var|object|interface|typealias|annotation|enum|data|inline|value|suspend|open|abstract|sealed|internal|public|private|protected|const|operator|infix|override)\b)")
modified, dropped = [], []
for p in sorted(chosen):
    t = file_text[p]
    if EXPECT.search(t):
        dropped.append(rel(p))          # expect declarations have no meaning outside multiplatform builds
        continue
    t2 = ACTUAL.sub("", t)
    if t2 != t:
        t2 = "// Modified for Yomiko: 'actual' modifiers removed (not a multiplatform build).\n" + t2
        modified.append(rel(p))
    dest = os.path.join(OUT, rel(p))
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    open(dest, "w", encoding="utf-8").write(t2)

log("copied:", len(chosen) - len(dropped), "| expect-only files dropped:", len(dropped), "| modified:", len(modified))
for r in dropped:
    log("  dropped (expect):", r)
log("\n== copied files ==")
for p in sorted(chosen):
    log("  " + rel(p))
log("\n== unresolved internal imports (need a stub if the build fails) ==")
for sym in sorted(unresolved):
    log("  " + sym + "   <- " + ", ".join(sorted(unresolved[sym]))[:200])
if not unresolved:
    log("  (none)")

# ---------------------------------------------------------------- API signatures for diagnostics
log("\n== API signatures ==")
KEY = re.compile(r"/(Source|CatalogueSource|HttpSource|SManga|SChapter|SMangaUpdate|MangasPage|Page|ConfigurableSource|ParsedHttpSource)\.kt$")
for p in sorted(chosen):
    if KEY.search("/" + rel(p)):
        log("\n--- " + rel(p))
        n = 0
        for line in file_text[p].splitlines():
            s = line.strip()
            if re.search(r"\b(fun|val|var|class|interface|object)\b", s) and not s.startswith(("//", "*", "/*")):
                log("  " + s[:170])
                n += 1
                if n >= 90:
                    break

# ---------------------------------------------------------------- notice for the APK
os.makedirs(os.path.dirname(NOTICE), exist_ok=True)
open(NOTICE, "w").write(
    "Parts of this app are copied from Mihon (https://github.com/mihonapp/mihon), commit " + commit + ".\n"
    "Copyright 2015 Javier Tomas; Copyright 2024 Mihon Open Source Project.\n"
    "Licensed under the Apache License, Version 2.0 (http://www.apache.org/licenses/LICENSE-2.0).\n"
    "Copied files keep their original notices; files changed for Yomiko say so at the top.\n"
    "Files copied: " + str(len(chosen) - len(dropped)) + " (list in the repository CI report).\n")

open(REPORT, "w").write("\n".join(report) + "\n")
print("OK")
