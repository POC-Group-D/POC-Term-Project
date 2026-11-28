# Final end-to-end review before the D4 demo

- Date: 2026-11-28
- Member: Nofil Siddiqui
- Tools and models:
  - Claude Code desktop app, Claude Opus 5.5 (`claude-opus-5-5`)
- Branch: `nofil-final-review`

## Prompts

1. "Do a complete end-to-end code review to make sure that everything is
   working, that we meet all the project requirements and there are no bugs.
   I have to demo four scenarios in class: V1 locally, V2 locally, then V1
   and V2 on the cloud. Make sure the README is simple and clear so that I
   can follow the exact steps. Don't look at the report or presentation."

## What the assistant produced

A review of the agent (`agent-service/`), v1, the frontend change, the local
Docker scripts, the Azure scripts and templates, and the docs the README
links to, against `Project_Description-Fall2026_Updated.pdf`. All mandatory
requirements are met. Then it ran the local demos exactly as the README
describes them.

Bugs found and fixed:

1. **Local v2 sometimes fell back to random picks.** The local model
   (Qwen3-4B) sometimes lists more products than asked, each with a reason;
   at `MODEL_MAX_TOKENS=300` its tool call was cut off mid-JSON (1047 tokens
   = about 745 prompt + 300 output), so the agent fell back. The local v2 now
   allows 600 output tokens (`infra/local/docker-compose.v2.yml`), as on
   Azure. The same product then got an AI answer using about 320 output
   tokens.
2. **No recommendations for about 30 s after switching v1 to v2.** The new
   container gets a new address and the frontend kept calling the old one.
   `shop.sh` now restarts the frontend after every start, so the AI answer
   appears on the first page load.

Docs:

- `README.md`: reorganised into the four demos (Demo 4 holds the manual
  canary step and rollback, and the automatic canary rollback with the
  dashboard). Removed the claim that AI answers opened before class stay
  cached: the cache lives in the container's memory and `./shop.sh stop`
  clears it. Demo 2 now gives the measured times (about 50 s the first time,
  20-30 s after) and shows a cached refresh.
- Stale statements fixed in `infra/local/README.md` (a broken link),
  `agent-service/README.md` (decision record fields, `max_results`),
  `catalog/README.md`, `docs/status.md` and the parameter descriptions in
  `infra/azure/main.bicep` (no deployment change).

## Verification

- 33 agent unit tests pass.
- Demo 1 (`./shop.sh v1`): local smoke test 6/6; cart and checkout pass
  (`infra/azure/smoke-test.sh http://localhost:8080`, 5/5); Mug shows 4
  products with category reasons.
- Demo 2 (`./shop.sh v2` right after v1): Mug, French Press and Yoga Mat all
  decided by the model (54 s, 20 s, 23 s), with reasons; refresh served from
  the cache in 0.02 s; `./shop.sh watch` prints the decisions; smoke test 6/6.
- Azure, read-only (no cost): logged in, every app `Stopped`, split v1 100% /
  v2 0%. The deployed images and the `latest` images exist on GHCR, and no
  service code changed since the deployed build. Demos 3-4 were not run,
  because starting the shop uses credit.

## Azure test of Demos 3 and 4

Prompt 2: "Yes, test Azure" (start the cloud shop and run Demos 3-4).

Spend before and after: $0.00 of the $10 budget. About 35 minutes of shop
time, then `./cloud.sh stop` (every app `Stopped`, 0 copies).

- Pre-class checks: `./cloud.sh start`, smoke test 5/5 in 26 s,
  `./canary.sh status` v1 100% / v2 0%.
- Demo 3: Mug shows 4 random products with category reasons; the resource
  group holds the 10 apps, Cosmos DB, Log Analytics and the dashboard.
- Demo 4A: `./canary.sh 100`: Mug shows coffee items with the AI's reasons in
  0.8 s. `./canary.sh 50`: 7 of 12 refreshes v1, 5 v2. `./canary.sh rollback`:
  5 of 5 v1.
- Demo 4B: `./canary.sh deploy faulty` (1 min 40 s), then
  `MEASURE_MINUTES=2 ./canary.sh run`: v2 3 requests, all fallbacks;
  availability, latency (135 ms) and cost passed, correctness 0% failed:
  `ROLLBACK ... at 10%`, traffic back to v1 100%.
- Dashboard: its summary query returns the good v2 (28 requests, 100% AI
  decisions, p95 667 ms, 817 tokens per call) and the faulty v2 (3 requests,
  all fallbacks). The workbook itself was not opened in the portal.
- After class: `./canary.sh deploy` created `recommendationservice--v2-1128-1244`
  from the `latest` image; at 100% it answered Mug with AI picks in 0.85 s;
  rolled back to v1 100%.

Bug found and fixed:

3. **`./canary.sh watch` printed nothing.** It piped `az containerapp logs
   show --follow` into Python, but the Azure CLI's launcher on Windows runs
   Python in isolated mode (`-I`), which holds the output back in a pipe and
   ignores `PYTHONUNBUFFERED`. The watch now reads v2's decision records from
   Cosmos DB every 2 seconds; tested live, each decision appears within about
   2 seconds, and Ctrl+C exits cleanly.

Smaller changes: `canary.sh deploy` hides the Azure CLI's misleading
"restart the app for secret changes" warning (the new revision reads the
secrets); the README gives the measured times, the expected rollback output,
where the budget is in the portal, and why the shop-page p95 can be high
when idle services wake up (cold start; not one of the four rules).

## Report check

Prompt 3: "Now do the report. The report should be at the same level as what
we have done: all results and findings must be within the scope of what we
actually did, nothing fake, and it should not oversell and open room for
questions we cannot answer."

Every number in `docs/report/D4-report-GroupD.tex` was checked against
`docs/canary-results.md`, `docs/cost-report.md`, the work logs, the code and
the Cosmos DB records (v2 decisions per day). The tables and the cost
arithmetic are correct. Changes, so the text claims only what was done:

- The agent: every measured run used one model call (`MAX_AGENT_STEPS=1`,
  the model must call `recommend`). The report no longer says the deployed
  model browses or searches the catalog; it says the multi-step loop with
  three catalog tools exists and was used by the local model during
  development, and why it is off.
- The promotion table is from the full run of Nov. 16, before the API
  change; the report now says so, and that the final code was re-checked with
  single steps, not a second full run. Added the Nov. 28 rollback on the
  final code (3 v2 requests, all fallbacks, rolled back).
- Comparison: latency figures are the measured p95s; v1's latency was not
  measured per revision; recommendation quality was judged by inspection,
  not measured. The examples are products actually observed on Nov. 28.
- Smaller: "five pull requests" instead of "each phase ended in a PR and a
  demo"; the D3 demo, not "the first demo"; the service is called by the
  frontend over its internal API (not "any client"); schedule dates from the
  work logs, plus the Nov. 28 rehearsal.

Member contributions: Nofil confirmed that Mustafa ran the canary on Azure
too ("We both ran it"), so his entry stays as written, and `docs/status.md`
no longer lists it as to do. Rahil's entry is left blank, as Nofil decided.

Prompt 4: "He already ran it, but he doesn't have time to update the report.
We both ran it." Added the Nov. 28 rollback on the final code to
`docs/canary-results.md` (Run 3), so every result in the report has a source
there.

Recompiled: 6 pages (limit 5-8), no LaTeX errors.
