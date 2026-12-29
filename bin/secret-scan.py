#!/usr/bin/python3
"""Looks for passwords and keys in what git would save, before it is pushed anywhere.

  secret-scan.py                 every project in ~/code
  secret-scan.py <folder> ...    only these

In a git project it reads every file that isn't ignored; elsewhere, every file. It prints the file and the KIND of
secret, never the secret. Exits 1 if it found any."""
import os, re, subprocess, sys

PATS = {
    "shopify": r"shp(at|ss|ca|pa)_[0-9a-fA-F]{20,}",
    "anthropic/openai": r"(?<![A-Za-z0-9])sk-(ant-)?[A-Za-z0-9_-]{20,}",
    "github": r"gh[pousr]_[A-Za-z0-9]{30,}",
    "slack": r"xox[abposr]-[A-Za-z0-9-]{10,}",
    "aws": r"AKIA[0-9A-Z]{16}",
    "private key": r"-----BEGIN [A-Z ]*PRIVATE KEY-----",
    "db url w/ password": r"postgres(ql)?://[^:\s/]+:[^@\s]{6,}@",
    "jwt": r"eyJ[A-Za-z0-9_-]{20,}\.eyJ[A-Za-z0-9_-]{20,}\.",
    "google refresh": r"1//0[A-Za-z0-9_-]{30,}",
    "service-account json": r'"private_key_id"\s*:',
    "secret assignment": r"(?i)(client_secret|refresh_token|api_key|api_secret|access_token|password)\s*[:=]\s*['\"][^'\"\s]{16,}['\"]",
}
SKIP_DIRS = {"node_modules", ".venv", "venv", ".git", "__pycache__", ".next", "dist", "build"}


def scan(path):
    try:
        if os.path.getsize(path) > 5_000_000:
            return []
        s = open(path, errors="ignore").read()
    except Exception:
        return []
    return [n for n, p in PATS.items() if re.search(p, s)]


def secret_name(f):
    b = os.path.basename(f)
    return (b.startswith(".env") and not b.endswith((".example", ".sample"))) or b.endswith((".pem", ".key", ".p12"))


def files_in(p):
    if os.path.exists(os.path.join(p, ".git")):
        out = subprocess.run(["git", "-C", p, "ls-files", "-z", "-c", "-o", "--exclude-standard"], capture_output=True, text=True).stdout
        return [os.path.join(p, f) for f in sorted(set(out.split("\0"))) if f and os.path.isfile(os.path.join(p, f))]
    found = []
    for dp, ds, fs in os.walk(p):
        ds[:] = [d for d in ds if d not in SKIP_DIRS]
        found += [os.path.join(dp, f) for f in fs]
    return found


code = os.path.expanduser("~/code")
projects = [os.path.expanduser(a) for a in sys.argv[1:]] or sorted(d.path for d in os.scandir(code) if d.is_dir() and not d.name.startswith("."))
flagged = 0
for p in projects:
    for f in files_in(p):
        hits = ["SECRET-SHAPED FILENAME"] if secret_name(f) else scan(f)
        if hits:
            print(f"{f}: {', '.join(hits)}"); flagged += 1
print(f"scan done: {len(projects)} project(s), {flagged} flagged")
sys.exit(1 if flagged else 0)
