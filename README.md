# Mighty MacMini

**Claude lives and works in a MacMini.** This is our super simple but powerful, always-on Claude setup. Steal it.

- Every session is accessible 24/7 from any native Claude app on any of your devices.
- Claude uses tools, applications and credentials stored locally on the Mini.
- It continues working when your other devices are offline.
- You can run multiple sessions in parallel.
- A permanent remote bridge runs as a background service on the Mini. It starts when the Mac starts, and restarts if the bridge ever dies.
- Your projects live in folders that get backed up to private GitHub repos.
- Every Claude session has access to every repo and can work across repos to find information and get things done.

> **Use it at your own risk.** Claude works on its own here, and it can make mistakes. We make no claims about the safety or security of this setup.
> Read the [disclaimer](DISCLAIMER.md) before you run it.

## What you need

- A Mac mini with Apple silicon, 16 GB of memory and macOS 15 or newer. The thinking happens in the cloud, so a used M4 is plenty.
- A paid Claude plan. On a Team or Enterprise plan, an owner first has to turn on Remote Control in the admin settings.
- For the full setup, a free GitHub account. Every project is saved there, in private, and Claude does the saving.
- For the full setup, a password manager, so Claude can use a password or a key without it showing up in the chat. The setup is built for 1Password. If you use another one, Claude checks whether it can work here.
- Tailscale, if you want the Mini's screen and what Claude builds within reach away from home. Free for personal use, paid for a business. You can skip it.

## Set it up

**1. Get the Mini ready.** Finish Apple's own setup. In System Settings, under Users & Groups, turn on "Automatically log in as" your
account, so Claude comes back by itself after a power cut. (See "Automatic login" below first.)

**2. Run this in Terminal, on the Mini.** If it offers to install Apple's command line tools, click Install, wait for it to finish, and run it again.

```
git clone https://github.com/mightyconsulting/mighty-macmini ~/mighty-macmini && ~/mighty-macmini/setup.sh
```

It shows the disclaimer first and stops unless you type that you agree to it. Then you choose:

- **The full setup** is what we use to run our own company: private backups on GitHub, a password manager, alerts, and rules and guards for Claude.
- **Just the basics** keeps your Mini awake and Claude always there. It adds no rules, guards or GitHub. You set up the rest your own way, and `./setup.sh full` adds the rest whenever you want.

It asks for your Mac password once, for the power settings, and opens a browser to sign in to Claude, and to GitHub for the full setup.

The full setup ends with the three things that are easiest to do while you're there: connecting 1Password, turning on Screen Sharing, and installing Tailscale. Skip any of them and come back
with `./setup.sh here`. The key that connects 1Password is the only one you ever paste. Every other key goes into 1Password, from any device, and Claude uses it from there.

**3. Pick up your phone.** Open the Claude app, go to Code, pick the Mini under Devices (it has your Mac's name, and setup shows it at the end) and say:

> Finish my setup

Claude can walk you through the rest from your phone, one step at a time: locking the way in, alerts, the tools you use, and getting your projects organized.
Or it gives you a short list of what we recommend, and you do it your way. After that you rarely need to sit at the Mini.

## Day to day

- **Start something:** in the Claude app, go to Code, pick the Mini under Devices, and say what you need. On a computer it's the same at https://claude.ai/code.
- **One session per job.** You can have up to 16 going at once. Every session can use all of your projects, so just name the one you mean.
- **Hand it off:** say what you want at the end, and what it should check with you first. Then close your laptop. Claude keeps going.
- **Pick it back up:** choose the session from the list, on any device.
- **Send a photo or a file** right in the chat.
- **Start fresh often.** When a job is done, use a new session for the next one. What matters is in the project's notes, so you can ask "where were we with the rentals?"
- **Tell it once.** When you correct Claude, ask it to remember. It writes that down for every session after.

## Good to know

**The sign-in runs out about every 4 weeks.** That's Claude's rule, and nothing here gets around it. You get a warning 3 days ahead, by Slack, email or a free phone app, whichever you pick. Say "renew the
login" in any session, tap the link, paste the code back, done. If you miss it, you have to sign in at the Mini or over Screen Sharing.

**Your Claude account is the way in.** Whoever gets into it can reach the Mini. Turn on "Require trusted devices" in your Claude account settings. Claude
walks you through it.

**Automatic login** means anyone who can touch the Mini can use it, and it only works with FileVault (disk encryption) off. Keep the Mini somewhere
you'd keep a laptop you never lock. If you'd rather have FileVault on, everything still works, but after a power cut or an update someone has to
type the password before Claude comes back.

**Claude works in auto mode.** It doesn't ask before every step. A second check looks at what it is about to do, and the rules here tell it to ask before
it sends, publishes, spends or deletes. That makes mistakes less likely, not impossible. Start with things you can undo.

**The guards are a backstop.** They stop Claude from reading or repeating secrets in the usual ways. They are not a vault. Your password manager is.

## What it changes on your Mac

This is the full setup. The basics add only Node, Claude Code, the power settings, the bridge with two background services that watch over it, and a short note in `~/code`.

| Where | What |
|---|---|
| `~/.local` | Node, the GitHub and 1Password command line tools, Claude Code. No Homebrew. |
| `~/code` | Your projects. |
| `~/system` | The Mini's own scripts (`bin`), guards (`hooks`) and notes (`CLAUDE.md`). |
| `~/.claude` | Settings and rules for Claude, and `/scope`, which helps you plan. What you already had stays, and your old settings are kept as `settings.json.before-mighty`. |
| `~/.claude.json` | Marks `~/code` as a folder you trust, so the bridge can work in it. |
| `~/.mighty` | Where the keys for Slack or email alerts are in 1Password. If you use another password manager, its key. |
| `~/.zprofile` | Two lines, so Terminal finds the tools. |
| `~/Library/LaunchAgents` | Five background services, all named `com.mighty.*`. |
| Power settings | Never sleep, start after a power cut, wake for the network. |
| Your GitHub | One private repo, `mighty-backup`: an hourly copy of the setup, so a broken Mini isn't a lost one. |

We don't collect anything, and nothing here updates by itself except Claude Code. To get a newer version: `cd ~/mighty-macmini && git pull && ./setup.sh`
Rules you changed yourself stay as they are. If there are new ones, setup says so, and Claude adds them when you say "update my rules".

`./setup.sh check` tests everything. `./setup.sh remove` stops it all and puts your old Claude settings back.

## We'll set you up

Would you rather have someone do it with you? https://mightyconsulting.ai

---

Made by Mighty Consulting. Not made or endorsed by Anthropic, Apple, GitHub or 1Password. [MIT License](LICENSE). [Disclaimer](DISCLAIMER.md).
