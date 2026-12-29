# Moving in and getting organized

For Claude. The owner already has projects, files or a Claude setup somewhere else and wants them on this Mini. Treat it as a chance to sort things out, not a copy.
**Nothing gets deleted or changed in the old place until everything is proven here and the owner says so.**

## First, agree on the projects

1. **List what there is,** wherever it is. Look yourself where you can. Where you can't, ask for one thing at a time.
   - **Folders on another computer:** see "From another Mac" below. From a Windows PC, they copy the folders over on a drive.
   - **Google Drive and other shared files:** look through the connected tool. Most of it stays there: the project gets a link, not a copy.
   - **Claude chats and Projects on claude.ai:** they ask Claude there for a summary of what was decided, how things work and what is still open, and give you that. Not the whole chats.
   - **A list another Claude made for them:** a good start. Check it against what is really there.
2. **Suggest a few projects,** by part of their life or business, not by tool or by chat. A small company often needs three to six. Example: someone with a campground and rental houses gets
   `campground`, `rentals` and `finances`, not `emails` and `spreadsheets`. Show it as a short list: the name, what goes in it, what it replaces.
3. **Point out what is double, old or dead,** and say what you'd do with it. They decide.
4. **Agree on the list before you make or move anything.**
5. **Make each one:** a folder in `~/code`, a `CLAUDE.md` from `~/system/project-CLAUDE.md`, filled in from what you found, short. Then `~/system/bin/secret-scan.py <folder>` **before** the first
   commit; what it finds goes into their password manager (1Password: `op-vaultify.mjs`) or `.gitignore`. Then a private GitHub repo, and push.
   Big files and private records stay out: see "Which place is right" in `~/.claude/CLAUDE.md`.
6. **Try it.** In a new session, ask something about each project that used to be hard to find.

## From another Mac

1. **Reach it.** On the old Mac they turn on Remote Login (System Settings, General, Sharing). Make a key only for this move (`~/.ssh/mighty-move`); they
   add its public half to `~/.ssh/authorized_keys` there. If that's too much, they can copy the folders over on a drive instead, into `~/code`.
2. **Look first, change nothing.** List the projects, which ones have unsaved or unpushed work, which `.env` files exist (names only), what is in
   `~/.claude` (`CLAUDE.md`, `settings.json`, `projects/*/memory`, skills) and whether a Claude bridge or scheduled jobs run there. Show them the
   list and agree on what comes over and what stays.
3. **Stop the old bridge, if there is one.** Two live bridges can both change the same project while you copy. Ask first. Rename its launchd file, don't delete it.
4. **Copy** with `rsync -a` straight from the old Mac into `~/code`, one folder per project. Not into Desktop, Documents or Downloads, and not from a
   Dropbox or iCloud folder: those can freeze a session.
5. **Scan before any commit:** `~/system/bin/secret-scan.py`. Move what it finds into their password manager (1Password: `op-vaultify.mjs`; use `--keep` for a token the code
   itself rewrites, like a QuickBooks refresh token) or into `.gitignore`.
6. **Save everything on GitHub.** Each project gets a private repo. Work that was unfinished goes to its own branch, `wip/move-<date>`, so main stays as it was.
7. **Fix the paths.** Look for the old home folder's path in the projects and in Claude's notes, and change it to the new one.
8. **Merge what Claude knew.** Their old rules go into `~/.claude/CLAUDE.md` in their own words, and theirs win. Old memory goes into this Mini's memory
   folder for `~/code`. Go through old scheduled jobs one by one: make it again here, or drop it.
9. **Prove it.** The same number of files and the same last commit on both sides, one real read-only call for every password or key, and one new
   session that can say where things are.
10. **Then clean up, with their OK:** the old copies, and always the move key on both computers.
