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

## Azure dry run of Demos 3 and 4

Prompt 2: "Yes, run it" (start the cloud shop and run Demos 3-4).

Spend before and after: $0.00 of the $10 budget. About 16 minutes of shop
time (16:17-16:33), then `./cloud.sh stop` (every app `Stopped`, 0 copies).

- Before class: `./cloud.sh start`; `./smoke-test.sh` (no URL) 5/5 in 26 s;
  `./canary.sh status` v1 100% / v2 0%.
- Demo 3: Mug shows 4 random products with category reasons; 10 Container Apps.
- Demo 4A: `./canary.sh 100`: Mug shows coffee items with the AI's reasons
  in 0.66 s; `./canary.sh watch` printed `AGENT 0.4 s ... 792 tokens`, then
  `CACHED` on refresh. `./canary.sh 50`: 3 of 12 refreshes v1, 9 v2.
  `./canary.sh rollback`: 6 of 6 v1.
- Demo 4B: `./canary.sh deploy faulty` (1 min 38 s), then
  `MEASURE_MINUTES=2 ./canary.sh run` (6 min): v2 10 requests, all
  fallbacks; availability, latency (213 ms) and cost passed, correctness 0%
  failed: `ROLLBACK ... at 10%`, traffic back to v1 100%.
- After class: `./canary.sh deploy` created `recommendationservice--v2-1202-1629`
  from the `latest` image; at 100% it answered Sunglasses with AI picks in
  0.9 s; rolled back to v1 100%.

The README's sample rollback output now matches what the script prints
today (it includes the rule next to each criterion).

## D4 slides and study guide

Prompts:

3. "Update the final presentation ... continue on the previous presentations
   ... mention the API change ... keep it simple ... look at the project
   requirements."
4. "Fix the color layout. Keep it simple ... make it look simpler where
   possible."
5. "Write a study guide ... include everything we have done in the project
   and everything from the presentation ... add questions the professor
   might ask."
6. "Review your document to make sure it's accurate." Then: export it to
   Word, add the slides and the guide to the repository, and merge.

What the assistant produced:

- `docs/presentation/D4-presentation-GroupD.pptx` and `.pdf`: the D3 deck
  extended to 13 slides covering the D4 requirements (API change, data
  model, canary criteria and results, v1 vs v2 cost and latency, cost
  monitoring, extra feature, works / doesn't work, live demo), with speaker
  notes per slide; then restyled in plain navy and grey.
- `docs/presentation/D4-Study-Guide-GroupD.docx`: a study guide following
  the slides, with the core concepts, the demo plan, the project history and
  about 30 likely questions with model answers.
- The review checked the guide against the code, scripts and docs and fixed:
  the D1-D3 history (D3 showed v2 only locally; the canary ran on Nov 16),
  the API dates (the full promotion ran on the original API; API version 2
  was re-checked with single steps), Groq latency per call (0.5-1.4 s), the
  availability rule (the higher of two error rates) and per-answer cost
  (tokens are stored; cost is computed at list prices).
- Advice recorded in the guide: do not deploy the faulty v2 before Demo 4A,
  because it takes over the `v2` label.

## Rahil's contribution

Prompt 7: "Delete the merged branch. Also update the report ... For Rahil,
add that he built the presentation slides, including the presentation
proposal, and contributed to the final presentation report and project
documentation ... he tested the code because he ran everything on his end
... he did the code review."

What the assistant produced:

- Deleted the merged branch `nofil-presentation-readme` (local and remote).
- `docs/report/D4-report-GroupD.tex`: filled in Rahil's entry under
  "Contribution of Each Member" with the wording above; recompiled the PDF
  (still 6 pages). The report README no longer asks to fill in TODOs.

## Demo 4 step-by-step sheet

Prompt 8: "Tomorrow ... I am only going to demo 4 ... write a simple demo
file where you start from the beginning ... everything that needs to be done
in Git Bash ... add a small 1 to 2 line [note] on what is happening so that
I can also say [it]."

What the assistant produced:

- `docs/presentation/D4-demo-4-steps.md`: setup from a fresh Git Bash
  window, then Demo 4 Parts A and B, the dashboard, and the after-class
  shutdown, with the expected output and a short "Say" line per step. The
  quoted messages were checked against the scripts and the dashboard panel
  names; Azure was checked read-only (apps stopped, v1 100% / v2 0%).
