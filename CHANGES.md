# What's new

## 1.5.0 (January 1, 2027)

- **A new name: Mighty MacMini is now Mighty Workflow for Claude.** Apple uses almost the same name in an ad. Your setup works the same way.
- The app on your MacMini is called Mighty Workflow now. The old one goes away by itself within a day or so.
- **You can accept a new disclaimer in chat.** If it ever changes, Claude shows it to you and you answer there. No trip to your MacMini. It hasn't changed this time.

## 1.4.1 (December 31, 2026)

- **The alert about your setup catches more.** It also tells you if something switches all the guards off, or if a project one folder deeper in your code folder brings its own hooks.

## 1.4.0 (December 31, 2026)

- **A full security check.** We went through the whole setup, looked at how AI tools get attacked, and fixed what we found. Nothing makes this risk-free, but common ways in are harder now.
  - Claude has clear rules for when a web page, an email or someone else's code tries to give it instructions: that is information, and only you decide.
  - Some rules that keep Claude away from passwords and keys only worked in some folders. Now they work everywhere, and the guards, the backup and the check before a project goes to GitHub know many more kinds of keys.
  - Only the Claude account you set up with can renew the sign-in. With any other one, your MacMini signs out again and tells you.
  - New versions of code packages wait 3 days, because bad ones are usually found sooner.
- **An alert when something changes your setup.** You hear about it if Claude's settings change, or if something new starts by itself on your MacMini.
- **Claude tells you when an update is waiting.** Once, at the start of a session, in case you missed the alert.

## 1.3.0 (December 31, 2026)

- **Renewing your sign-in is one tap away.** If you have Tailscale, the page for it now turns itself on, and the alert has the link. There's nothing to save.
- **No more commands to type.** When something needs you at your MacMini, open Mighty Workflow there. It checks what's needed and goes through it with you.

## 1.2.0 (December 31, 2026)

- **Permissions that stay.** Claude can now start from a small app of its own, so what you allow in macOS stays when Claude updates. You can also give it Full Disk Access, if you want Claude to open everything on your MacMini.
- **A sign-in page for your phone.** Renew your Claude sign-in on a private page, with no session needed. You need Tailscale on your MacMini and your phone. It turns itself on.

At your MacMini: to start using the app, press Command and Space there or over Screen Sharing, type Mighty Workflow, and press Return. It restarts the bridge, so your open sessions stop for about a minute.

## 1.1.0 (December 31, 2026)

- **Updates are now one sentence.** You get an alert when there's a new version, with what's new. Say "update my Mini" to Claude and it does the rest. Nothing changes until you ask.
- **It can go back.** Every update tests your MacMini before and after. If something broke, it goes back to the version you had.
- **Only versions we signed.** Your MacMini checks our signature before it installs anything.

## 1.0.1 (December 31, 2026)

- **No more surprise question from macOS.** If you install the 1Password app on your MacMini, macOS could ask whether "op" may see data from other apps, and background jobs waited until someone answered. They no longer look there.
