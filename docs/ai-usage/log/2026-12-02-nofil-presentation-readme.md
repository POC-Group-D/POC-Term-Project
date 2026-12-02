# Pre-presentation check and README run sheet

- Date: 2026-12-02
- Member: Nofil Siddiqui
- Tools and models:
  - Claude Code desktop app, Claude Opus 5.5 (`claude-opus-5-5`)
- Branch: `nofil-presentation-readme`

## Prompts

1. "Tomorrow is the presentation. I need you to do the following: review the
   code. Make sure it's all ready to run tomorrow (all 4 demos). The README
   file must be clear and simple to implement on the spot."

## What the assistant produced

No code changed since the full end-to-end test of 2026-11-28 (only the
report), so the check focused on whether everything still runs today.

Verification:

- 33 agent unit tests pass.
- Demo 1 (`./shop.sh v1`): ready in 12 s; local smoke test 6/6; Mug shows 4
  products with category reasons.
- Demo 2 (`./shop.sh v2`): the model was still on disk; Mug decided by the
  model in 44 s with a reason per product; refresh `CACHED` in 0 s;
  `./shop.sh watch` printed both lines.
- Groq key (needed by Demo 4): `./shop.sh groq` answered Mug with
  `openai/gpt-oss-20b` in 0.7 s (outcome `agent`).
- Azure, read-only (no cost): logged in to Azure for Students; every app
  `Stopped`; split v1 100% / v2 0% (`v2-1128-1244`); the dashboard workbook
  and the $10 budget exist; spend $0.00.

README:

- A one-page **run sheet** at the top: every command in order, which window
  to type it in, and what to wait for; plus a table of every browser link
  (including a direct link to the canary dashboard workbook, so
  `./dashboard.sh` is no longer needed before class).
- `./smoke-test.sh` without the URL (the script finds it), a note to check
  `GROQ_API_KEY` in `infra/local/.env`, "do Part A before Part B" for Demo 4,
  the measured Demo 2 times, and new troubleshooting rows (the PATH fix for
  `az: command not found`, Groq as a fallback if Demo 2 is too slow, the
  dashboard link).
- `agent-service/README.md`: fixed a link to a README section that was renamed.
