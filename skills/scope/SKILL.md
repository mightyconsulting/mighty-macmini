---
name: scope
description: Scope any plan by grilling it one decision at a time until it's locked, then carry it out. Works for software projects and for everything else (machine setup, business decisions, operations, a trip, a document). Use any time the user's message starts with "/scope" or "/grill-me" (case-insensitive, leading whitespace OK). Also use when they say "grill me", "scope this", "let's plan this", "help me think this through", "stress-test this plan", or similar, especially when they want the decisions locked before work starts.
---

# /scope

Read what's already recorded first (the repo's or project's `CLAUDE.md` and docs, memory, live data), so you only ask what only the user can answer. Then:

- **One decision per message.** Plain language, your recommendation first, short options if there are real alternatives, then stop and wait. Each answer can change or remove the next question, so re-check what's still open before asking again. Never batch decisions. Ask inline, never the multiple-choice UI.
- **Ask about substance, not execution.** Scope, business rules, architecture and anything domain-specific you'd otherwise be inferring are theirs. Format, file names and structure are yours.
- **Weigh options by the end state, never by build effort.** Claude does all the engineering. The real costs are external waits, money, operational burden, security and irreversibility.
- **If an answer shows the scope is wrong, say so** and re-scope rather than finishing the original plan.
- **Write it down when it locks**: for repo work, a spec in `<repo>/docs/projects/<name>.md` with a decisions table; otherwise wherever the project keeps its record.
- **Then do it.** For repo work, anything customer-visible stops for the user's review and "ship it" before it goes live. If the build breaks, or you want to deviate from a locked decision, stop and report rather than patching around it.
