# Mighty Workflow for Claude

The free setup that makes a Mac mini an always-on home for Claude. `README.md` is for people; `setup.sh` does the work at the Mini; `FINISH.md`
is what Claude follows when the owner says "finish my setup", and `MOVE.md` when they come from another computer.

**If the owner of this Mini says "finish my setup" or something close, follow `FINISH.md`.**

**If someone asks you to help them set it up** and it isn't running yet: tell them in a few lines what it is, what they need (README) and that there are two ways, the full setup or just the basics.
Then walk them through "Set it up" in the README, one step at a time. They run `setup.sh` themselves, in Terminal at the Mini: it shows a disclaimer that only they can accept.

Working on the repo itself:

- **It is meant for strangers.** No person, client, company or credential in it, and nothing that only works on one machine.
- `bin/` and `hooks/` are copied to `~/system` by `setup.sh`; `templates/` become the Mini's settings and `CLAUDE.md` files. Change them here, then run `./setup.sh files`.
- Every step can be run twice. Nothing the person already had is overwritten or removed. The bridge is never reloaded by a script.
- **Versions:** people get an update when a signed tag `v<VERSION>` is on GitHub; `bin/mighty-update` ignores anything else. Each one has a section in `CHANGES.md`, whose bold openings go in the alert:
  plain words for the owner, and what has to be done at the Mini starts with "At your MacMini:".
  Save those up: they go together in one version, and only when it is worth the trip. They never have a command to type: `bin/at-the-mini` (the Mighty Workflow app) does the step, and the notes say to open that. Changing `DISCLAIMER.md` means everyone has to accept it again: in a Claude session since 1.5.0, at their Mini on older versions. It still says Mighty MacMini for that reason; put the new name in with its next change, and take out the line about it in `setup.sh` (`agree`) and the README. A withdrawn version: delete its tag.
  The public key is `templates/signers`. To replace it, the version that brings the new one is signed with the old one. Never commit the private one.
- A new file that `setup.sh` puts on the Mini also goes in `KEEP` in `bin/mighty-update`, or an update can't take it back.
- **Claude Bridge** is made on each Mini from `bin/bridge-app.swift`, signed for that Mini only. Making it again loses its Full Disk Access, so `build` never replaces one that works. A changed app only reaches new
  Minis; if everyone has to get it, that is an "At your MacMini:" step.
- **After setup day, whatever needs the owner arrives as an alert with a link,** and says what to do in a line or two. Nothing to remember, save or type.
- Guards let the command through when they fail themselves.
- **Permission rules:** `~/` is home and `//` is the whole disk. A single `/` or `**/` only counts from the settings or session folder, so it protects nothing else.
- **A line we drop or make stricter in `templates/settings.json`** also goes, word for word, in `RETIRED` in `templates/config.py`, or people keep the old one. A new kind of key goes in `bin/secret-scan.py` and `hooks/secret-output-guard.sh`.
- `bin/setup-watch` alerts on changes to what Claude may do. If a script of ours changes one of those files, it runs `setup-watch accept` after.
- The disclaimer is `DISCLAIMER.md`; `setup.sh` (`agree`) shows all of it and the README has a short version. Never call the setup safe or secure anywhere. Its legal part follows Texas law:
  it has to name **our own negligence** in so many words, stay in bold capitals and mention merchantability, or it may not count (Dresser v. Page Petroleum, 853 S.W.2d 505; Bus. & Com. Code 1.201(b)(10), 2.316).
- Words are plain and short. No em-dashes in anything a person reads.
- **Test:** `test/run.sh`. It uses a made-up home folder and stand-ins for the commands that would change the Mac, so it is safe anywhere. It does not replace a run on a clean Mini.
