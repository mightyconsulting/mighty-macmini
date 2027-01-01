# Mighty Workflow for Claude

**A simple but mighty Claude workflow.**

Claude lives on a MacMini, runs 24/7, and keeps working even when your other devices are offline. We built it to run our own company, and now it's free.

> **Use it at your own risk.** Claude works on its own and can make mistakes. We make no claims about the safety or security of this setup. Read the [disclaimer](DISCLAIMER.md) before you run it. It still uses our old name, Mighty MacMini.

## Full access to everything

- **Work from anywhere.** Start on your laptop, continue on your phone. All of your sessions are in the native Claude app on any device.
- **All of your projects.** Work on multiple projects in parallel, and access any project repo from any session.
- **Credential management.** Passwords and API credentials are stored in a password manager, and Claude uses them from there. We prefer 1Password.
- **Claude remembers.** Memory files stay up-to-date and backed up to GitHub for continuous learning.

## Always-on, always working

- **Claude never sleeps.** Your MacMini is on 24/7, so Claude continues working even when your other devices are offline.
- **Persistent bridge.** The bridge keeps you connected to all of your sessions. It starts when your MacMini starts, and restarts itself if it ever stops.
- **Error monitoring.** Your MacMini checks for errors or failures every five minutes, and sends alerts to your email, Slack or phone.
- **Backups.** Every project gets its own private GitHub repo, and Claude does the saving. The setup itself is backed up every hour.

## What you need

- **A MacMini.** Apple chip, 16 GB of memory, macOS 15 or newer. A used M4 is plenty.
- **A Claude plan.** Any paid plan. On a Team or Enterprise plan, an owner has to turn on Remote Control in the admin settings first.
- **A GitHub account.** The free one is fine.
- **A password manager.** We prefer 1Password, and the setup is built for it. If you use another one, Claude checks if it can work here.
- **Tailscale (optional).** See your MacMini's screen when you're away from home. Free for personal use, paid for a business.

If you only want the basics, you can skip GitHub and the password manager.

## Set it up

You can do it yourself with the steps below, or send this to Claude and it will walk you through them:

```
Read github.com/mightyconsulting/mighty-workflow-for-claude and help me set it up.
```

### 1. Get your MacMini ready

Finish Apple's own setup. Then go to System Settings, Users & Groups, and set "Automatically log in as" to your account. This brings Claude back after a power cut. Read [Automatic login](#automatic-login) first.

### 2. Run the setup

Open Terminal on your MacMini and run this:

```
git clone https://github.com/mightyconsulting/mighty-workflow-for-claude ~/mighty-workflow-for-claude && ~/mighty-workflow-for-claude/setup.sh
```

If it offers to install Apple's command line tools, click Install, wait for it to finish, and run it again.

You'll see the disclaimer first, and you have to agree to it to continue. Then you choose:

- **The full setup (recommended).** What we use to run our own company: private backups on GitHub, a password manager, alerts, and rules and guards for Claude.
- **Just the basics.** Your MacMini stays awake and Claude is always available. You set up the rest your own way. Run `./setup.sh full` if you want the rest later.

It asks for your Mac password once to change the power settings. Then it opens a browser to sign in to Claude, and to GitHub for the full setup.

The full setup ends with three things that are easiest to do at your MacMini: connecting 1Password, turning on Screen Sharing, and installing Tailscale. You can skip any of them and come back later: open Mighty Workflow on your MacMini.

The key that connects 1Password is the only one you ever paste. Every other key goes into 1Password from any device, and Claude uses it from there.

### 3. Finish from your phone

Open the Claude app, go to Code, and pick your MacMini under Devices. Then say:

```
Finish my setup
```

Claude walks you through the rest one step at a time: locking down your account, alerts, the tools you use, and your projects. If you'd rather do it your way, you get a short list of what we recommend.

## Day to day

- **Start a session.** In the Claude app, go to Code, pick your MacMini, and say what you need. On a computer, you can also use https://claude.ai/code.
- **Use one session per job.** You can have up to 16 going at once. Every session can use all of your projects, so just name the one you mean.
- **Hand it off.** Say what you want at the end, and what Claude should check with you first. Then close your laptop and Claude keeps going.
- **Pick it back up.** Choose the session from the list on any device.
- **Send photos and files.** Add them right in the chat.
- **Start fresh often.** Use a new session for each new job. Claude keeps the important things in your project's notes, so you can ask "where did we leave off?"
- **Say it once.** When you correct Claude, ask it to remember. Every session after that will know.

## Good to know

### Claude sign-in

Claude signs you out about every 4 weeks, and we can't change that. You get an alert 3 days ahead. With Tailscale on your MacMini and your phone, the alert has a link to your own private page: tap it, approve, and paste the code. The page turns itself on, and you don't have to save the link. Tailscale may ask you to turn on one setting first.

Without Tailscale, say "renew the login" in any session, tap the link, and paste the code back.

The page's address has your MacMini's name in it, and names with a certificate are on a public list. The page only opens on devices signed in to your own Tailscale account, and only the Claude account you set up with can renew.

### When something needs you at your MacMini

Press Command and Space, type Mighty Workflow, and press Return. It checks what needs you and goes through it with you: your sign-in, permissions, or a restart. You never have to type a command. You can do it from your laptop with Screen Sharing.

### What Claude can reach

macOS asks if Claude Bridge can use your local network. Allow it if you want Claude to reach other things in your home or office, such as a printer or another computer.

You also decide if Claude can open everything on your MacMini, also Desktop, Documents, Mail and Messages. This is called Full Disk Access. The full setup asks, and you can skip it. It counts for everything Claude runs, and any other program on your MacMini could use it through Claude Bridge too.

Claude Bridge is a small app the setup makes on your MacMini. macOS gives these permissions to the app, so they stay when Claude updates. To change them later, go to System Settings, Privacy & Security.

### Your Claude account

Anyone who gets into your Claude account can reach your MacMini. Turn on "Require trusted devices" in your Claude settings. Claude walks you through it in the full setup.

### Automatic login

With automatic login on, anyone who can touch your MacMini can use it. It also only works with FileVault (disk encryption) off. Keep your MacMini somewhere you'd leave an unlocked laptop.

You can keep FileVault on instead. Everything still works, but after a power cut or an update, someone has to type the password before Claude comes back.

### Auto mode

The full setup puts Claude in auto mode, so it doesn't ask before every step. A second check looks at what it's about to do, and the rules tell Claude to ask before it sends, publishes, spends or deletes anything. Mistakes are less likely, but they can still happen. Start with things you can undo.

### Guards

The full setup has guards that stop Claude from reading or repeating passwords and keys in common ways. They don't catch everything, so keep your passwords and keys in your password manager.

### When Claude reads something bad

A web page, an email or someone else's code can have hidden instructions for Claude. This is called prompt injection, and nobody has a complete fix for it. The setup makes it harder:

- The rules tell Claude that what it reads is information, and only you give instructions.
- The second check in auto mode looks out for things like sending your files to an address Claude found in a text. It can miss some.
- You get an alert when something changes Claude's settings, or adds something that starts by itself.
- New versions of code packages wait 3 days, because bad ones are usually found sooner.

What helps most is up to you: only connect what you need, and read what goes out before you say yes.

## What it changes on your Mac

This is the full setup. The basics only add Node, Claude Code, the power settings, the bridge and its app, three background services (two look after the bridge, one looks for new versions), and a short note in `~/code`.

| Where | What |
|---|---|
| `~/.local` | Node, the GitHub and 1Password command line tools, Claude Code. No Homebrew. |
| `~/code` | Your projects. |
| `~/system` | Your MacMini's own scripts (`bin`), guards (`hooks`) and notes (`CLAUDE.md`). |
| `~/.claude` | Settings and rules for Claude, and `/scope`, which helps you plan. What you already had stays, and your old settings are kept as `settings.json.before-mighty`. |
| `~/.claude.json` | Marks `~/code` as a trusted folder, so the bridge can work in it. |
| `~/.mighty` | Where the keys for Slack or email alerts are in 1Password. If you use another password manager, its key. |
| `~/.local/share/mighty` | Which version you have, a copy of the one before it, and fingerprints to notice changes: your setup and your Claude account. |
| `~/.zprofile` | Two lines, so Terminal finds the tools. |
| `~/.zshrc` | One line, so Claude's sessions can use keys from 1Password. |
| `~/Applications` | Claude Bridge, the small app the bridge starts from, and Mighty Workflow, for what needs you there. |
| `~/Library/LaunchAgents` | Six background services, all named `com.mighty.*`. One more for the sign-in page, if you have Tailscale. |
| `~/.npmrc` | One line, so new versions of code packages wait 3 days. |
| Power settings | Never sleep, start after a power cut, wake for the network. |
| Your GitHub | One private repo, `mighty-backup`: an hourly copy of the setup, so nothing is lost if your MacMini breaks. |

We don't collect anything. Once a day your MacMini asks GitHub if there's a new version.

## Update, check or remove

- **Update:** you get an alert when there's a new version, with what's new. If you miss it, Claude mentions it once in your next session. Say "update my Mini" in any session. Claude tests everything before and after, and goes back to the old version if something broke. Nothing changes until you ask. Only Claude Code updates by itself.
- **Your own rules:** the ones you changed stay as they are. If there are new ones, say "update my rules" and Claude adds them.
- **Coming from version 1.0:** it doesn't know "update my Mini" yet. Say "update my Mini from https://github.com/mightyconsulting/mighty-workflow-for-claude" to Claude, once. Claude runs `cd ~/mighty-macmini && git pull --ff-only && ./setup.sh` for you, and your open sessions keep going.
- **Check:** `./setup.sh check` tests everything.
- **Remove:** `./setup.sh remove` stops everything and puts your old Claude settings back.

## Want some help?

We love helping other business owners fully leverage the power of AI. Hire us at https://mightyconsulting.ai

---

Made by Mighty Consulting. Not made or endorsed by Anthropic, Apple, GitHub or 1Password. [MIT License](LICENSE). [Disclaimer](DISCLAIMER.md).
