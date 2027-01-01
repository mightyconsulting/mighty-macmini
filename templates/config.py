#!/usr/bin/python3
"""Puts the settings and the two CLAUDE.md files in place, on top of whatever is already there. Run by ../setup.sh.

Your own settings win: this adds what is missing and never removes anything of yours. Only our own old lines, in RETIRED, make place for the new ones. The first time, your settings.json is kept as
settings.json.before-mighty. A CLAUDE.md you already have is left alone, and ours goes next to it for Claude to merge.
After an update: rules nobody changed are replaced, otherwise the new ones go next to them. ~/system/.templates remembers the last version."""
import datetime, json, os, re, shutil, sys

HERE, H = os.path.dirname(os.path.abspath(__file__)), os.path.expanduser("~")


def fill(name):
    return fill_text(open(f"{HERE}/{name}").read())


def fill_text(text):
    return text.replace("${HOME}", H).replace("${DATE}", datetime.date.today().isoformat()).replace("${REPO}", os.path.dirname(HERE).replace(H, "~"))


def put(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    mode = os.stat(path).st_mode & 0o777 if os.path.exists(path) else 0o600
    with open(path + ".new", "w") as f: f.write(text)
    os.chmod(path + ".new", mode); os.replace(path + ".new", path); print("wrote", path.replace(H, "~"))


def merge(old, new):
    "add what is missing: dictionaries key by key, lists item by item; anything else stays as it was"
    for k, v in new.items():
        if k not in old: old[k] = v
        elif isinstance(v, dict) and isinstance(old[k], dict): merge(old[k], v)
        elif isinstance(v, list) and isinstance(old[k], list): old[k] += [x for x in v if x not in old[k]]
    return old


# Lines from earlier versions that would undo a newer, stricter one. Removed only when they are still word for word ours.
RETIRED = {("autoMode", "allow"): [
    "Routine local work: git (branch, add, commit, merge, rebase, worktrees, deleting merged branches), gh (pull requests), npm install and run, node and npx scripts, and creating, editing and reading files within ~/code and ~/system.",
    "Managing local launchd services, except the bridge (see hard_deny)."]}


def retire(d):
    for path, lines in RETIRED.items():
        at = d
        for k in path[:-1]: at = at.get(k) if isinstance(at, dict) else None
        if isinstance(at, dict) and isinstance(at.get(path[-1]), list): at[path[-1]] = [x for x in at[path[-1]] if x not in lines]
    return d


def trust():  # the bridge only serves a folder you have said you trust
    p = f"{H}/.claude.json"
    d = json.load(open(p)) if os.path.exists(p) else {}
    folder = d.setdefault("projects", {}).setdefault(f"{H}/code", {})
    if not folder.get("hasTrustDialogAccepted"):
        folder["hasTrustDialogAccepted"] = True; put(p, json.dumps(d, indent=2))


# Just the basics: nothing but that, and a note in ~/code so a session knows where it lives. The full setup takes the note away.
note, last = f"{H}/code/CLAUDE.md", f"{H}/system/.templates/basic-CLAUDE.md.raw"
raw = open(f"{HERE}/basic-CLAUDE.md").read()
ours = [raw, open(last).read() if os.path.exists(last) else re.sub(r'- \*\*"Update my Mini.*\n', "", raw)]  # 1.0 had no copy of it, and not that line
unchanged = os.path.exists(note) and open(note).read() in [fill_text(t) for t in ours]
if sys.argv[1:] == ["basic"]:
    if not os.path.exists(note) or (unchanged and open(note).read() != fill_text(raw)): put(note, fill_text(raw))
    put(last, raw); trust(); sys.exit()
if unchanged: os.remove(note)
if not os.path.exists(f"{H}/system/project-CLAUDE.md"): put(f"{H}/system/project-CLAUDE.md", fill("project-CLAUDE.md"))

p = f"{H}/.claude/settings.json"
had = json.load(open(p)) if os.path.exists(p) else {}
if had and not os.path.exists(p + ".before-mighty"): shutil.copy2(p, p + ".before-mighty")
new = json.loads(fill("settings.json"))
if had.get("permissions", {}).get("defaultMode") == "bypassPermissions": del new["permissions"]["disableBypassPermissionsMode"]  # they chose it
put(p, json.dumps(merge(retire(had), new), indent=2) + "\n")

for name, path in (("CLAUDE.md", f"{H}/.claude/CLAUDE.md"), ("system-CLAUDE.md", f"{H}/system/CLAUDE.md")):
    raw, last = open(f"{HERE}/{name}").read(), f"{H}/system/.templates/{name}.raw"
    before = open(last).read() if os.path.exists(last) else None
    same = lambda a, b: re.sub(r"\d{4}-\d\d-\d\d", "", a) == re.sub(r"\d{4}-\d\d-\d\d", "", b)
    if not os.path.exists(path): put(path, fill(name))
    elif raw == before: print("kept", path.replace(H, "~"))
    elif before is not None and same(open(path).read(), fill_text(before)): put(path, fill(name))
    else:
        put(path.replace(".md", ".mighty.md"), fill(name))
        print("kept", path.replace(H, "~"), "with a new version next to it. Say \"update my rules\" to Claude, and it brings in what is new.")
    if raw != before: put(last, raw)

trust()
