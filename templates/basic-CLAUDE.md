# This Mac mini

Claude lives here, set up with Mighty MacMini (`${REPO}`), just the basics: the Mini stays awake and the bridge always runs. Everything else is up to the owner.

- **"Finish my setup":** your very first step is to read `${REPO}/FINISH.md`. Say nothing before it, look at nothing else, and send its opening message.
- **Never stop, restart or edit `com.mighty.bridge`:** it carries this conversation.
- **The Claude sign-in runs out about every 4 weeks.** When the owner says "renew the login": `~/system/bin/renew-login.sh start`, send them the link, then `renew-login.sh code '<code>'`. With Tailscale on the Mini and their phone, `~/system/bin/signin-page on` gives them a page of their own for it.
- **"Update my Mini":** `~/system/bin/mighty-update notes`, tell them in a few plain lines what is new, then `~/system/bin/mighty-update apply` (allow it 10 minutes). It goes back by itself if something breaks. Tell them how it went.
