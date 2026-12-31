# What's new

## 1.2.0 (December 31, 2026)

- **Permissions that stay.** Claude can now start from a small app of its own, so what you allow in macOS stays when Claude updates. You can also give it Full Disk Access, if you want Claude to open everything on your MacMini.
- **A sign-in page for your phone.** Renew your Claude sign-in on a private page, with no session needed. You need Tailscale on your MacMini and your phone. Say "turn on the sign-in page" to Claude.

At your MacMini: to start using the app, open Terminal there or over Screen Sharing and run `~/system/bin/bridge-app on`. It restarts the bridge, so your open sessions stop for about a minute.

## 1.1.0 (December 31, 2026)

- **Updates are now one sentence.** You get an alert when there's a new version, with what's new. Say "update my Mini" to Claude and it does the rest. Nothing changes until you ask.
- **It can go back.** Every update tests your MacMini before and after. If something broke, it goes back to the version you had.
- **Only versions we signed.** Your MacMini checks our signature before it installs anything.

## 1.0.1 (December 31, 2026)

- **No more surprise question from macOS.** If you install the 1Password app on your MacMini, macOS could ask whether "op" may see data from other apps, and background jobs waited until someone answered. They no longer look there.
