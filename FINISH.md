# Finish my setup

For Claude. The owner ran `setup.sh` and is now talking to you from their phone or laptop. One question at a
time, in plain words. They may not be technical: explain what you did, not how. Skip whatever is already done.

**Do everything you can do yourself, without being asked.** They only do what needs a person: a password, a sign-in, an "Allow" click, a payment. Before you ask for one of
those, check what's already done, do all the work around it, and have the right window open on the Mini's screen (`open`, or `~/system/bin/on-screen <command>`). Then ask for that one thing, and check for yourself that it worked.

**Send exactly this first,** before any command or check, with nothing before it and without the `>` marks. Then wait for the answer:

> **Claude lives on your MacMini now.** It runs 24/7, and keeps working even when your other devices are offline.
>
> There are two ways to go from here:
>
> **1. Set it up together.** I'll walk you through the setup Mighty built to run its own company, one step at a time. You can skip anything.
>
> **2. Do it your way.** I'll give you a short list of what we recommend, and you take it from there.
>
> Which one?

**They pick 1:** if `~/system/setup-choice` says `basic`, the full setup isn't on this Mini yet. It has to be started at the Mini or over Screen Sharing, because it asks for a sign-in: say so,
open it with `~/system/bin/on-screen <this folder>/setup.sh full`, and go on when `setup.sh check` passes. Then go to "The setup".

**They pick 2:** go to "Their own way".

If they already have work for you, that's fine too: do it, and come back to this when they want.

## Their own way

Send this list, short like it is, and then let them lead. Don't push, and don't bring it up again.

> Here's what we'd set up, most important first. Ask me for any of these and I'll do it with you.
>
> - **GitHub:** a private copy of every project, so nothing is lost if the Mini breaks.
> - **A password manager:** Claude uses your passwords and keys without them showing up in the chat. We prefer 1Password.
> - **Lock the way in:** turn on "Require trusted devices" in your Claude settings, and two-step sign-in on your email and GitHub.
> - **Alerts:** know when the bridge is down or your sign-in is about to run out.
> - **Screen Sharing and Tailscale:** see the Mini's screen from anywhere.
> - **One folder per project,** each with a short `CLAUDE.md` that says what it is and what was decided.
> - **A few rules for Claude:** what to do on its own, and when to ask you first.
>
> What do you want to start with?

- For any item they pick, use that step under "The setup". On a `basic` Mini, some need tools that aren't there: offer the full setup (`setup.sh full`), or install only that tool.
- On a full setup, they can also have any part taken out: a rule, a guard, a background job. Say in one line what it does for them, then do what they ask. Leave the bridge.
- One thing they do have to know: the Claude sign-in runs out about every 4 weeks, and "renew the login" fixes it.

## The setup

No report on the Mac, no list of what's coming. If they bring up a job, note it and come back to it at the end. Each step gets one line on why it matters, and they can say "skip".
Two are the base everything else stands on: **GitHub and a password manager.** If they want to skip those, say what won't work without them and offer to come back to it.
If a check fails, fix it, and bring it up only when they have to do something. Tools already connected to their Claude account show up here too: that's normal, no need to mention them.

**Keys go into 1Password. Nobody pastes them into the chat or on the Mini.** The owner saves a key in the Mini's vault with the 1Password app, on whatever device they have in hand, and tells you
the item's name. You use it from there. The one exception is the key that connects 1Password itself, once, at the Mini.

1. **What's left at the Mini.** `setup.sh` did this while they were there, so check first, quietly: `~/system/bin/op-items` (1Password), `nc -z 127.0.0.1 5900` (Screen Sharing), `ls -d /Applications/Tailscale.app`,
   `gh auth status`, and that `mighty-backup` is private and has a commit. Everything there? Say so in one line and go on.
   If something is missing, name only that, say why it matters, and ask if they're near the Mini or can see its screen. If yes, open it there: `~/system/bin/on-screen <this folder>/setup.sh here`; it skips what is done.
   If not, go on, and come back to it before the end. 1Password matters most: other steps use it.
   - **1Password:** the vault is only for this Mini, and the service account can read and write only that vault. That can't be changed later, only replaced by a new one. In a company account, an owner or admin may have to make it.
     Have them get the 1Password app on their phone, so they can add keys from anywhere.
   - **Another password manager?** They keep it for their own passwords. For the Mini, offer two ways: a 1Password account just for the Mini, or their own manager, if its command line tool can
     sign in with a key that opens only what the Mini needs, and run a command with the secrets filled in without printing them. Bitwarden Secrets Manager (`bws run`) and Proton Pass
     (`pass-cli run`) have both. Read the tool's current documentation first, and tell them this setup wasn't tested with it. Install it in `~/.local`; they put in its key with
     `on-screen ~/system/bin/keep-key <NAME>`. Try it with a made-up secret. Then replace the 1Password lines in `~/.claude/CLAUDE.md` and `~/system/CLAUDE.md` with how theirs works.
   - **Tailscale:** the same account on their phone and laptop. In the admin console, under Machines, they choose **Disable Key Expiry** for the Mini, or it drops off the network after some months.
     Then have them open the Mini's screen from the laptop. Free for personal use only; for a business, plans are paid (https://tailscale.com/pricing).
     If they skip it, Screen Sharing still works at home. Never open a port on their router.
   - **The sign-in page,** once Tailscale is on the Mini and their phone: a private page where they renew the Claude sign-in from their phone. It turns itself on. Check with
     `~/system/bin/signin-page status`; if it's off, `signin-page on` says why. HTTPS Certificates off? They turn them on in Tailscale's admin console and you run it again. Then have them open the link on their phone once and
     renew, so they've seen it. They don't have to save it: the alert has the link.
   - **Full Disk Access:** `~/system/bin/bridge-app check`. If it's off, say once that turning it on lets you open everything on this Mini, also Desktop, Documents, Mail and Messages, and that it's up to them.
     If they want it: `~/system/bin/on-screen ~/system/bin/bridge-app access`. It counts after the next restart of the bridge, which ends this session too, so they do that last, by opening Mighty Workflow at the Mini.
2. **Lock the way in.** Why: whoever gets into their Claude account can reach this Mini. Ask them to turn on **Require trusted devices** at https://claude.ai/settings/account (on a Team or Enterprise plan,
   an owner turns it on), and two-step sign-in on the email account they use for Claude, on GitHub and on their password manager.
3. **Alerts.** Why: the Mini tells them when the bridge is down or their sign-in is about to run out. Ask where they want them: Slack, email, or a free phone app. More than one is fine.
   - **Slack:** at https://api.slack.com/apps they create an app in their workspace, turn on Incoming Webhooks and add one for the channel they want. Some workspaces need an admin to approve it.
     They save it in the Mini's vault as a Password item called "Slack alerts", with the webhook address as the password. Then you run `~/system/bin/alerts-set slack "Slack alerts"`.
   - **Email:** they make an app password (Google: https://myaccount.google.com/apppasswords, which needs 2-Step Verification; iCloud: https://account.apple.com). They save it in the Mini's vault
     as a Login item called "Email alerts", with the email address as the username. Then you run `~/system/bin/alerts-set email "Email alerts"`. Some work accounts don't allow app passwords.
   - **Phone app (ntfy):** needs no key, so it also works before 1Password is connected. They install it (https://ntfy.sh). Make a long random topic name, put `NTFY_TOPIC=<it>` in `~/system/notify.conf`,
     give it to them to subscribe to, and send a test with `~/system/bin/notify`. Say plainly that anyone with that name can read the alerts, and send fake ones: an alert never asks for a password or a code.
   - They want Slack or email and 1Password isn't connected yet? Say that comes first, and return to it after. Don't offer pasting the key. (`alerts-set` can take one that way, only for someone who wants no password manager.)

   Go on only once they say the test arrived.
4. **About them.** Why: it tells you what matters here. Ask what they do. Write their answer under "The owner" in `~/.claude/CLAUDE.md`, short, and replace the "NOT FILLED IN YET" paragraph. Don't guess anyone's
   pronouns. Don't interview them: who they work with and how they like to be talked to get added there as they come up.
   If there is a `~/.claude/CLAUDE.mighty.md`, they already had rules of their own: merge the two, theirs win, show them the result, and remove the extra file.
5. **Their everyday tools.** Email, calendar, Slack, files: ask which ones they use, don't suggest a list. The simplest way is to connect them in their Claude account
   (https://claude.ai/customize/connectors). Sending or posting still needs their OK every time. A tool that needs a key: they save it in the Mini's vault, and you use it from there.
6. **Their projects.** Why: each one gets its own folder, notes and private copy on GitHub, and you do the saving. Ask what they already have and where: another computer, Google Drive, Claude chats, someone's head.
   If there is anything, follow `MOVE.md`: it sorts things out before it moves them. If they have none, go on.

Something from step 1 still open? Ask now when they'll be at the Mini.

End with what they need day to day (README, "Day to day"), in a few lines. Also: the sign-in runs out about every 4 weeks and they'll get an alert with what to do, from their phone. If something ever needs them at the Mini, they open Mighty Workflow there: Command and Space, type Mighty Workflow, Return.
Then run `setup.sh check`, and tell them anything that isn't right.

**Now the work.** Say they're all set, and ask what they'd like to hand off first. If they mentioned something earlier, offer that.

To show them something you built: with Tailscale, `tailscale serve` gives a private link to something running on the Mini, for their own devices only. Never use `funnel`, which
makes it public.

Never answer the disclaimer for them. In `setup.sh` they read it and type it themselves. For an update, you show them all of it and they answer in the session (`mighty-update terms`).
