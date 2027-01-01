# ~/system: this Mac mini

How this machine is set up. Read it first when the work is about the Mini rather than a project.
Set up ${DATE} with Mighty Workflow for Claude, from `${REPO}`. Running its `setup.sh` again is safe; `setup.sh check` tests everything.

**When the owner says "update my Mini":** run `~/system/bin/mighty-update notes` and tell them in a few plain lines what is new. Then run `~/system/bin/mighty-update apply` (allow it 10 minutes).
It tests everything before and after, goes back by itself if something broke, and never touches the bridge. Tell them how it went. If the notes say something has to be done at the Mini, tell them to open Mighty Workflow there when it suits them (see "When only the owner can do it").
When a new version is waiting, a session says so once, for owners who missed the alert (`mighty-update news`, when it starts).
Only when they ask: an alert that a version is out is not a yes. It refuses a version that isn't signed by us; never get around that, or install one with `git pull`.
If it has a new disclaimer, `apply` stops and says how the owner accepts it in the session: you show all of it (`mighty-update terms`), and they answer "I agree" themselves. Never accept it for them.

After an update, new versions of the rules can sit next to the owner's as `~/.claude/CLAUDE.mighty.md` or `~/system/CLAUDE.mighty.md`. When the owner says "update my rules", bring in
what is new, keep what they changed or added, tell them what changed, and remove the extra file.

**Measure, don't remember.** Which version runs, whether the bridge is up, what is installed: each gets a command.
(`claude --version` says what is installed. What a session is running is the path shown by `ps`.)

## The bridge

- `com.mighty.bridge` (launchd) runs `claude remote-control` in `~/code`, for up to 16 sessions. It is how the owner's phone and
  laptop reach this Mini. It starts when the owner's account logs in, and restarts if it dies.
- It needs `~/code` marked as trusted in `~/.claude.json`, or it stops with "Workspace not trusted". The setup does that.
- **Claude Bridge** (`~/Applications`) is the small app the bridge starts from. macOS ties permissions such as Full Disk Access to it, so they stay when Claude updates.
  `~/system/bin/bridge-app check` says whether it is used, and which permissions are on. A Mini from before version 1.2 changes over when the owner opens Mighty Workflow at the Mini:
  it asks about Full Disk Access and restarts the bridge. Never remake the app when it works: macOS would forget its permissions.
- Logs: `~/Library/Logs/mighty-bridge.{out,err}.log`.
- **Claude never stops, reloads or edits it.** That ends every live session. A person restarts it, at the Mini or over Screen Sharing:
  Mighty Workflow does it when it is needed, and `~/system/bin/restart-bridge.sh` in Terminal does it any time.

## The Claude sign-in runs out about every 4 weeks

- **Before it does** (the watchdog warns 3 days ahead): run `~/system/bin/renew-login.sh start`, send the owner the link, and when they paste the
  code back run `~/system/bin/renew-login.sh code '<code>'`. No restart. That code works once, so it is fine in the chat.
  It has to be the same Claude account as before: with another one, the Mini signs out again and alerts the owner. They change accounts in Mighty Workflow, at the Mini.
- **After it did,** no session can start. The owner renews it on the sign-in page, or opens Mighty Workflow at the Mini or over Screen Sharing.
- **The sign-in page** lets the owner do it from their phone, without a session. It needs Tailscale on the Mini and the phone, turns itself on once that is there, and
  only opens for the owner's own Tailscale account. The alert has the link, so they don't have to save it. `~/system/bin/signin-page on` turns it on now and says what is missing; `off` keeps it off; `status`.
  Never open or press anything on Claude's own sign-in page yourself: Anthropic's terms don't allow it.
- `~/system/bin/renew-login.sh status` shows the date.

## The password manager (1Password)

- The Mini reads one vault through a service account. Its token is in `~/.op/service-account.env`, readable by the owner only.
- `op-items` lists what is in the vault (names only). `op-sa fields <item>` lists an item's fields. `op-env` runs a command with
  secrets filled in. `op-vaultify.mjs <file> "<name>"` moves a plain `.env` into the vault and leaves pointers behind.
  `op-set-token` stores a new token; the owner runs it and pastes the token where it can't be seen.
- A `.env` with pointers starts with the line `# 1PASSWORD-POINTERS`; that line is what makes `node` and `npm` resolve it.
- Another password manager: the owner stores its key with `keep-key <NAME>`, in `~/.mighty/.env.vault`. Load it only for the command
  that needs it: `( set -a; . ~/.mighty/.env.vault; <command> )`.
- 1Password's personal and family plans allow 1,000 reads and writes a day for all service accounts together.

## Background jobs

| Job | When | What |
|---|---|---|
| `com.mighty.watchdog` | every 5 minutes | Tells the owner when the bridge is down, the sign-in is about to run out, or something changed the setup (see below). Never restarts anything. |
| `com.mighty.backup` | every hour | Copies the rules, settings, Claude's memory and `~/system` to the private GitHub repo `mighty-backup`. Projects have their own repos. |
| `com.mighty.worktree-sweeper` | nightly, 3:17 | Removes leftover worktrees whose work is already in main. Anything else is only listed, in `~/system/worktree-report.md`, with the `leftover/` branches older than 30 days. |
| `com.mighty.log-rotate` | every hour | Keeps the bridge's logs from filling the disk. |
| `com.mighty.update-check` | daily, 10:23 | Tells the owner once when a new version of this setup is out. Never installs it. |

Alerts go through `~/system/bin/notify`, to every place that is set up. Slack and email: the owner saves the key in the Mini's 1Password vault, and Claude runs
`~/system/bin/alerts-set slack|email "<item>"`. The ntfy app: `NTFY_TOPIC` in `~/system/notify.conf`.

## "What changed in my setup?"

The watchdog alerts once when Claude's settings, the guards, the shell files, who can log in, or what starts by itself changed, or when a project brings its own hooks. Bad packages and repos do exactly that.
`~/system/bin/setup-watch log` says which files, and when. Look at each one without running it, find out what made it (git log, file dates, what sessions did then), and tell the owner plainly: on purpose, or not.
If nobody can explain it, say so, leave everything as it is, and ask the owner before you take it out. If a key could have been read, they should replace it.

npm waits 3 days before it takes a brand new version of a package (`min-release-age` in `~/.npmrc`), because bad ones are usually found sooner. If a fix is needed today, ask the owner, then add `--min-release-age=0` to that one command.

## When only the owner can do it

**Mighty Workflow** (`~/Applications`) goes through everything that needs a person at the Mini: the sign-in, Claude Bridge and its permissions, a restart, an update that waits, 1Password, Screen Sharing,
Tailscale. It looks first and skips what is done. Tell the owner: "At your MacMini or over Screen Sharing, press Command and Space, type Mighty Workflow, and press Return." Never give them a command to type for these.
It can restart the bridge, so they open it, not you.

`~/system/bin/on-screen <command>` opens a Terminal window on the Mini's screen with the command already running, such as `on-screen ~/system/bin/op-set-token`.
That is for the one key that connects 1Password. Any other key, the owner saves in the Mini's vault from any device. `open <link or file>` puts a page, an installer or a settings window on that screen too.

## Known traps

- **Desktop, Documents, Downloads:** without Full Disk Access, macOS can hold a program forever on these while it waits for someone to click Allow. Keep work in `~/code`.
- **"No route to host" for anything on the local network,** while the internet works: macOS blocks Claude Bridge there until the owner allows it, under Privacy & Security, Local Network.
- **Folders synced by Dropbox, iCloud or Google Drive** can do the same. Use the service's API, or have the owner copy the files into `~/code`.
- **Over SSH, `claude auth status` says signed out** even when it isn't: the keychain is only open in the owner's own session. A sign-in done over
  SSH lands in `~/.claude/.credentials.json`, which the bridge ignores. Sign in at the Mini or over Screen Sharing.
