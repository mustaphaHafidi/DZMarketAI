# DZMarket Agent Instructions

- Keep context small: start with `docs/agent/README.md`, then read only the task-specific file.
- For token-heavy chats, prefer a fresh short handoff and targeted reads over reloading old conversation history.
- If the user asks for advice only, answer from existing context when enough; do not inspect the repo or run tools unless needed.
- Treat live code, migrations, and config as source of truth over old handovers.
- Preserve unrelated dirty worktree changes; never revert user work unless explicitly requested.
- Keep fixes narrow, run targeted tests, and report any unverified risk before release.
- Never commit or print secrets, private keys, plist contents, keystores, passwords, service-role keys, or token values.
- When code/config/deploy behavior changes, update the matching `docs/agent/*.md` instruction file in the same turn.
- Commit only intentional files and push after verification when Git auth/remote are available.

## Dedicated DZMarket chat (founder rule, 2026-12-08)

- The Claude Code chat `e52759a9` is reserved for DZMarket only. In that chat, work in
  `C:\src\dzmarket` and never touch El-Himma, Mihna, Keeptra or Mithaq.
- That chat was opened from `C:\src\ElHimma`: use absolute paths and do not apply
  El-Himma's rules to DZMarket.
