#!/usr/bin/python3
"""Looks for passwords and keys in what git would save, before it is pushed anywhere.

  secret-scan.py                 every project in ~/code
  secret-scan.py <folder> ...    only these

In a git project it reads every file that isn't ignored; elsewhere, every file. It prints the file and the KIND of
secret, never the secret. Exits 1 if it found any. It knows common shapes, so a secret in an unusual one gets through."""
import os, re, subprocess, sys

PATS = {
    "shopify": r"shp(at|ss|ca|pa)_[0-9a-fA-F]{20,}",
    "anthropic/openai": r"(?<![A-Za-z0-9])sk-(ant-|proj-|svcacct-|admin-)?[A-Za-z0-9_-]{20,}",
    "github": r"gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}",
    "gitlab": r"glpat-[A-Za-z0-9_-]{20,}",
    "npm": r"(?<![A-Za-z0-9])npm_[A-Za-z0-9]{36}",
    "hugging face": r"(?<![A-Za-z0-9])hf_[A-Za-z0-9]{30,}",
    "slack": r"xox[abposr]-[A-Za-z0-9-]{10,}|hooks\.slack\.com/services/T[A-Z0-9]{6,}/B[A-Z0-9]{6,}/[A-Za-z0-9]{16,}",
    "stripe": r"(?<![A-Za-z0-9])([sr]k_live_[A-Za-z0-9]{16,}|whsec_[A-Za-z0-9+/=]{24,})",
    "aws": r"(AKIA|ASIA)[0-9A-Z]{16}",
    "1password service account": r"(?<![A-Za-z0-9])ops_[A-Za-z0-9_-]{40,}",
    "private key": r"-----BEGIN [A-Z ]*PRIVATE KEY-----",
    "db url w/ password": r"(postgres(ql)?|mysql|mongodb(\+srv)?|redis|amqps?)://[^:\s/]*:[^@\s]{6,}@",
    "jwt": r"eyJ[A-Za-z0-9_-]{20,}\.eyJ[A-Za-z0-9_-]{20,}\.",
    "google": r"1//0[A-Za-z0-9_-]{30,}|AIza[A-Za-z0-9_-]{35}|GOCSPX-[A-Za-z0-9_-]{20,}",
    "service-account json": r'"private_key_id"\s*:',
    "secret assignment": r"(?i)(client_secret|refresh_token|api_key|api_secret|access_token|password)['\"]?\s*[:=]\s*['\"](?!op://)(?:(?!['\"])[!-~]){16,}['\"]",
    # NAME_KEY=value without quotes, as in an env file: long, with letters and a digit, and not a pointer, a path or a variable
    "env value": r"(?m)^\s*(?:export\s+)?[A-Z][A-Z0-9_]*(?:KEY|TOKEN|SECRET|PASSWORD|PASS)\s*=\s*(?=[^\s]*\d)(?=[^\s]*[A-Za-z])(?!op://|https?://)[A-Za-z0-9+/_=.~-]{20,}\s*$",
}
PICTURES = (".png", ".jpg", ".jpeg", ".gif", ".webp", ".heic", ".tif", ".tiff", ".ico", ".mp4", ".mov", ".webm", ".mp3", ".m4a", ".wav", ".aiff", ".woff", ".woff2", ".ttf", ".otf")      # nothing to read in these, and there can be many
SKIP_DIRS = {"node_modules", ".venv", "venv", ".git", "__pycache__", ".next", "dist", "build"}


def scan(path):
    try:
        if path.lower().endswith(PICTURES) or os.path.getsize(path) > 5_000_000:
            return []
        s = open(path, errors="ignore").read()
    except Exception:
        return []
    return [n for n, p in PATS.items() if re.search(p, s)]


def secret_name(f):
    b = os.path.basename(f)
    if b.endswith((".example", ".sample", ".template")) or b in ("example.env", "sample.env"): return False
    return b.startswith(".env") or b.endswith((".env", ".pem", ".key", ".p12", ".pfx")) or b in (".netrc", "id_rsa", "id_ed25519", "id_ecdsa")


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
