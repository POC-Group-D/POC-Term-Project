# Safely Replacing a Microservice with an AI Agent

COEN 424/6313 Programming on Cloud, Fall 2026, Group D (Option B).
Team: Mustafa Ghouri (40355660), Nofil Siddiqui (40292948), Rahil Shah (40329714)

We run Google's Online Boutique, an online shop with 200 products, and replace
its recommendation service (the "You May Also Like" box under each product)
with an AI version. A canary moves shoppers to the AI version step by step,
and rolls back automatically if it misbehaves.

| Demo | Where | What you show | Time |
|---|---|---|---|
| **1** | Laptop (Docker) | **v1:** "You May Also Like" shows random products | 2 min |
| **2** | Laptop (Docker) | **v2:** an AI model picks related products | 3 min |
| **3** | Azure | **v1** on Azure: the same shop in the cloud | 3 min |
| **4** | Azure | **v2** on Azure: **A.** a canary step and a rollback by hand, **B.** the automatic canary rolling back a faulty v2, and the dashboard | 12 min |

---

## Run sheet (all commands, in order)

Type every command in **Git Bash**. Two folders are used; open a Git Bash
window in each (File Explorer: right-click the folder > **Open Git Bash here**):

- **LOCAL** = `POC-Term-Project/infra/local` (Demos 1-2)
- **AZURE** = `POC-Term-Project/infra/azure` (Demos 3-4)

| When | Window | Command | Wait for |
|---|---|---|---|
| Day before | LOCAL | `./shop.sh v2` then `./shop.sh stop` | `Ready: ...` (downloads the AI model once) |
| Day before | AZURE | `az login` | your Concordia account is signed in |
| 15 min before | AZURE | `./cloud.sh start` | `The shop is on.` |
| 15 min before | AZURE | `./smoke-test.sh` | `5/5 checks passed` (about 3 min) |
| 15 min before | AZURE | `./canary.sh status` | `v1 ... 100` and `v2 ... 0` |
| **Demo 1** | LOCAL | `./shop.sh v1` | `Recommendations: v1 (random recommendations)` |
| **Demo 2** | LOCAL | `./shop.sh v2` | `Recommendations: v2 (Ollama)` |
| | LOCAL (2nd window) | `./shop.sh watch` | `AGENT ...` lines when you open a product |
| | LOCAL | Ctrl+C in the 2nd window, then `./shop.sh stop` | `Stopped.` |
| **Demo 3** | browser | open the Azure shop | |
| **Demo 4A** | AZURE | `./canary.sh 100` | `Traffic: v1 0%, v2 100%` |
| | AZURE (2nd window) | `./canary.sh watch` | `Watching v2 decisions ...` |
| | AZURE | `./canary.sh 50` | `Traffic: v1 50%, v2 50%` |
| | AZURE | `./canary.sh rollback` | `Traffic: v1 100%, v2 0%` |
| **Demo 4B** | AZURE | `./canary.sh deploy faulty` | `Traffic: v1 100%, v2 0%` (about 2 min) |
| | AZURE | `MEASURE_MINUTES=2 ./canary.sh run` | `ROLLBACK: ...` (about 5 min) |
| **After class** | AZURE | `./canary.sh deploy` | `Traffic: v1 100%, v2 0%` |
| | AZURE | `./cloud.sh stop`, then `./cloud.sh status` | every app `Stopped` and `0` |

### Links to open in the browser

| Tab | Link |
|---|---|
| Local shop | http://localhost:8080 |
| Mug, local | http://localhost:8080/product/6E92ZMYYFZ |
| Azure shop | https://frontend.blueflower-54b52d82.canadacentral.azurecontainerapps.io |
| Mug, Azure | https://frontend.blueflower-54b52d82.canadacentral.azurecontainerapps.io/product/6E92ZMYYFZ |
| Azure portal (resource group) | [rg-poc-group-d](https://portal.azure.com/#resource/subscriptions/30bf2f60-c2e2-40c7-9504-001b63a13a60/resourceGroups/rg-poc-group-d/overview) |
| Canary dashboard | [Canary dashboard workbook](https://portal.azure.com/#resource/subscriptions/30bf2f60-c2e2-40c7-9504-001b63a13a60/resourceGroups/rg-poc-group-d/providers/Microsoft.Insights/workbooks/e9721002-9923-500a-bf9d-6e69f416e71d/workbook) |
| Recorded promotion | [docs/canary-results.md](docs/canary-results.md) |
| API change | [docs/api.md](docs/api.md) |

> **Cost:** the Azure shop uses credit only while it is on. Turn it off right
> after class. Groq (the AI on Azure) and the local AI are free.

---

## Before class

**The day before:**

1. **Docker Desktop** is open and shows "Engine running" (Settings > Resources: at least 8 GB memory).
2. **Download the local AI model once** (about 2.5 GB, 5-15 minutes). In LOCAL:

   ```bash
   ./shop.sh v2
   ```

   Wait for `Ready: ...`, then `./shop.sh stop`. The model stays on disk, so
   the next start takes seconds.

3. **Sign in to Azure** in AZURE: `az login`, with your Concordia account.
4. Check that `infra/local/.env` has a line `GROQ_API_KEY=gsk_...`
   (`./canary.sh deploy` reads the Groq key from there; without it, it asks for the key).

**15 minutes before class**, in AZURE:

1. Turn the cloud shop on:

   ```bash
   ./cloud.sh start
   ```

2. Wake it up and check it (about 3 minutes):

   ```bash
   ./smoke-test.sh
   ```

   It must end with `5/5 checks passed`. If a check fails, run it again: the
   first run can time out while the apps wake up.

3. Check the traffic split:

   ```bash
   ./canary.sh status
   ```

   You should see `v1 ... 100` and `v2 ... 0`. If not, run `./canary.sh rollback`.

4. Open the browser tabs from [Links to open](#links-to-open-in-the-browser).

---

## Demo 1: Local shop, random recommendations (v1)

In LOCAL:

1. Start the shop:

   ```bash
   ./shop.sh v1
   ```

   **You should see:** `Ready: http://localhost:8080   Recommendations: v1 (random recommendations)`

2. Open http://localhost:8080 and click **Mug**. Scroll to **"You May Also Like"**.

   **You should see:** 4 random products, e.g. clothing next to a Mug, each
   with a grey line such as *From our clothing collection*.

   **Say:** "This is v1, Google's random recommender, moved to our redesigned
   recommendation API: the shop asks for 4 products, and each comes back with a
   reason. v1 has no AI, so its reason is just the product's category."

---

## Demo 2: Local shop, AI recommendations (v2)

In LOCAL:

1. Switch to the AI version:

   ```bash
   ./shop.sh v2
   ```

   **You should see:** `Ready: http://localhost:8080   Recommendations: v2 (Ollama)`

2. Open a **second** Git Bash window in LOCAL and start the AI log:

   ```bash
   ./shop.sh watch
   ```

3. In the browser, open **Mug** again. The page waits while the AI decides on
   the laptop's processor: about 45 seconds the first time (the model loads
   into memory), then 20-30 seconds per new product. Talk while it loads.

   **You should see:** related products (kitchen and coffee items), each with
   the AI's own reason under it. The AI log prints a line such as:

   ```
   AGENT     43.8 s | model: qwen3:4b-instruct | tools: ['recommend'] | tokens: 996 | These products complement the shopper's kitchen items...
   ```

   **Say:** "Same shop, same API, but now an AI model (Qwen3-4B from Hugging
   Face) chooses the products, and gives its reason. It runs on my laptop's
   processor, so it is slow. On Azure we use a hosted model that answers in
   under a second."

4. Refresh the Mug page: it is instant, and the log shows `CACHED` (the AI's
   answer for the same product is reused for 10 minutes).

5. Press **Ctrl+C** in the AI log window, then stop the local shop:

   ```bash
   ./shop.sh stop
   ```

---

## Demo 3: Azure, random recommendations (v1)

The shop is already on (from [Before class](#before-class)).

1. Open the [Mug on the Azure shop](https://frontend.blueflower-54b52d82.canadacentral.azurecontainerapps.io/product/6E92ZMYYFZ).

   **You should see:** random products, like Demo 1. Add something to the
   cart and check out.

   **Say:** "This is the same shop on Azure Container Apps: 10 microservices,
   one Container App each, talking over gRPC."

2. In the Azure portal tab (resource group **rg-poc-group-d**), show:
   - the 10 **Container Apps** (the shop's services),
   - **Cosmos DB** (the NoSQL database where v2 stores its decisions),
   - **Log Analytics** (logs),
   - the **budget**: left menu **Cost Management > Budgets** ($10/month, alerts at 50/80/100%).

---

## Demo 4: Azure, AI recommendations (v2) and the canary

v1 and v2 run side by side as two versions (revisions) of the recommendation
service. Azure sends each request to one of them, by the share we set. The
shop cannot tell which one answered. This traffic split is the facade of the
strangler pattern.

**Do Part A before Part B:** Part B replaces v2 with a faulty one.

### Part A: v2 on Azure, a canary step and a rollback by hand

In AZURE:

1. Send all recommendation requests to v2:

   ```bash
   ./canary.sh 100
   ```

   **You should see:** `Traffic: v1 0%, v2 100%`

2. Open a **second** Git Bash window in AZURE and start the AI log (it shows
   each v2 decision as it is stored in Cosmos DB):

   ```bash
   ./canary.sh watch
   ```

   Wait for `Watching v2 decisions in Cosmos DB ...` (about 20 seconds).

3. Refresh the [Mug on the Azure shop](https://frontend.blueflower-54b52d82.canadacentral.azurecontainerapps.io/product/6E92ZMYYFZ).
   The first page after switching can take a few seconds while v2 wakes up.

   **You should see:** coffee items in about a second, each with the AI's
   reason, e.g. *Gooseneck Kettle: Perfect for brewing with your mug*. The AI
   log prints:

   ```
   AGENT      0.6 s | model: openai/gpt-oss-20b | tokens: 800 | Complementary coffee accessories for your mug
   ```

   **Say:** "v2 now runs on Azure. The model is `gpt-oss-20b` on Groq's free
   plan; every decision is stored in Cosmos DB, and this log reads them from there."

4. **Show the API change:** open [docs/api.md](docs/api.md).

   **Say:** "We redesigned the recommendation API: the caller sends
   `max_results`, and the response carries a `reason` per product. The change
   only adds fields, so old clients still work. Both v1 and v2 implement it,
   so the canary compares two services with the same API."

5. A canary step: split the traffic.

   ```bash
   ./canary.sh 50
   ```

   Refresh the Mug page a few times: **about half** the refreshes show coffee
   items (v2), the others random products (v1).

6. Roll back:

   ```bash
   ./canary.sh rollback
   ```

   **You should see:** `Traffic: v1 100%, v2 0%`. Refreshing shows random products again.

   **Say:** "That was one canary step and a rollback by hand. Next, the canary
   does the same automatically, and decides by itself."

7. Press **Ctrl+C** in the AI log window.

### Part B: the automatic canary (rollback of a faulty v2, dashboard)

The canary sends v2 a growing share of traffic: **10% → 25% → 50% → 100%**.
At each step, simulated shoppers (the Online Boutique load generator) use the
shop, then four rules are checked ([criteria table](docs/canary-criteria.md)):

| Rule | v2 must have |
|---|---|
| Availability | at most 1% errors |
| Latency | 95% of answers within 2 seconds |
| Correctness | at least 95% real AI picks (valid products, none from the cart, a reason for each) |
| Cost | at most 1500 tokens per AI call, Azure spend under $8 |

All pass: go to the next step. Any fails: all traffic goes back to v1.

1. Deploy a **faulty v2**: its Groq key is wrong, so it can never reach the
   AI (about 2 minutes):

   ```bash
   ./canary.sh deploy faulty
   ```

   **You should see:** `Traffic: v1 100%, v2 0%`.

2. Start the canary with 2-minute steps (about 5 minutes, talk over it):

   ```bash
   MEASURE_MINUTES=2 ./canary.sh run
   ```

3. **While it runs, show the promotion we recorded:** open
   [docs/canary-results.md](docs/canary-results.md). In Run 1, the good v2
   passed every rule at 10%, 25%, 50% and 100% and was **promoted**.

4. **Back in Git Bash, the rollback:** after about 5 minutes:

   ```
   Requests to recommendationservice: v1 33, v2 10. v2 decisions: 0 by the model, 0 cached, 10 fallback, 0 failed
     PASS  Availability  v2 errors 0.0% (v1 0.0%)                 (rule: <= 1%, at most 1 pt above v1)
     PASS  Latency       v2 p95 213 ms                            (rule: <= 2000 ms)
     FAIL  Correctness   0% correct                               (rule: >= 95%)
     PASS  Cost          0 tokens per model call, Azure $0.00     (rule: <= 1500 tokens, < $8)
   A criterion was violated.

   ROLLBACK: a criterion was violated at 10%.
   Traffic: v1 100%, v2 0%
   ```

   (The `Shop pages ... p95` line above it can show several seconds: idle shop
   services wake up under the load. It is not one of the four rules.)

   **Say:** "The faulty v2 never returned an error, and it was even faster.
   An error-rate check alone would have promoted it. The correctness check
   caught that it was returning random products, and rolled back to v1
   automatically."

5. **Show the dashboard** (the Canary dashboard tab; press refresh, time range **Last hour**):
   - **Requests per revision:** the traffic split over time
   - **Errors by status code:** all successful (2xx)
   - **Latency:** v2's p95
   - **Correctness:** AI decisions vs fallbacks (the faulty v2 is all fallbacks)
   - **Cost:** tokens per AI call

6. Optionally, show the [cost report](docs/cost-report.md) (v1 vs v2 cost per
   request) and the [data model](docs/data-model.md).

---

## After class

In AZURE:

1. Put the good v2 back (at 0% traffic, about 2 minutes):

   ```bash
   ./canary.sh deploy
   ```

2. **Turn the cloud shop off** (no compute cost while off):

   ```bash
   ./cloud.sh stop
   ```

3. Check it is off: every app must show `Stopped` and `0` (if some still show
   `1`, they are shutting down: run it again after a minute).

   ```bash
   ./cloud.sh status
   ```

---

## If something goes wrong

| Message or problem | Fix |
|---|---|
| `Docker is not running` | Start Docker Desktop and wait for "Engine running" |
| `Port 8080 is already used by another container` | In LOCAL run `echo FRONTEND_PORT=8081 >> .env`, start again, and open **http://localhost:8081** |
| `No such file or directory` | Wrong folder (LOCAL for Demos 1-2, AZURE for 3-4), or not in Git Bash |
| Demo 2 shows random products | Run `./shop.sh status`: it must say `v2 (Ollama)`. Look for `FALLBACK` in `./shop.sh watch` |
| Demo 2: no "You May Also Like" box | Wait 30 seconds and refresh |
| Demo 2 page waits 45-60 s | Normal: the AI runs on the laptop's processor. Open one product at a time |
| Demo 2 is too slow on the day | Use Groq locally instead: `./shop.sh groq` (needs `GROQ_API_KEY` in `infra/local/.env`), about 1 s per product |
| Azure link shows "404" or "not found" | The cloud shop is off: `./cloud.sh start`, then `./smoke-test.sh` |
| `az: command not found` | Run `export PATH="$PATH:/c/Program Files/Microsoft SDKs/Azure/CLI2/wbin"`, or close and reopen Git Bash |
| `Not logged in to Azure` | `az login` with your Concordia account |
| Demo 4 still shows random products | `./canary.sh status`: v2 must have the share you set. Look for `FALLBACK` in `./canary.sh watch` |
| `No v2 revision yet` | `./canary.sh deploy` |
| Demo 4B rolls back with `no v2 requests` | Too little traffic reached v2 in 2 minutes. It still rolled back; to show the correctness failure, run `MEASURE_MINUTES=3 ./canary.sh run` |
| The dashboard is empty | Data arrives 2-5 minutes late; refresh, and check the time range |
| Dashboard link does not open | In AZURE run `./dashboard.sh` and open the link it prints |

**Whose Azure account is it?** The repository contains no credentials. Every
Azure script acts as whoever ran `az login`, in that person's own Azure for
Students subscription. The shop above is in Nofil's subscription. A teammate
can deploy their own copy: see [infra/azure/README.md](infra/azure/README.md).

---

## Optional extras

**Demo 2 with Groq instead of Ollama.** The local shop with Groq choosing
(about 1 s per product). It needs `GROQ_API_KEY=...` in `infra/local/.env`. In LOCAL:

```bash
./shop.sh groq
```

Then `./shop.sh watch` in a second window, open Mug, and `./shop.sh stop` when done.

**The full canary again (about 35 minutes of shop time).** Only needed for new results:

```bash
./canary.sh run
```

Each step prints four `PASS` lines; it ends with
`PROMOTED: v2 met every criterion at each step and now serves 100% of traffic.`

`./canary.sh deploy` uses the `latest` images, which CI builds from `main`.
To deploy another build, set `IMAGE_TAG` (for example `IMAGE_TAG=sha-<commit>`).

## More detail

| Document | What it covers |
|---|---|
| [docs/canary-criteria.md](docs/canary-criteria.md) | The four canary rules and why |
| [docs/canary-results.md](docs/canary-results.md) | Recorded promotion and rollback runs |
| [docs/cost-report.md](docs/cost-report.md) | Cost per request and total cost, v1 vs v2 |
| [docs/api.md](docs/api.md) | Our recommendation API (version 2): `max_results` and a reason per product |
| [docs/data-model.md](docs/data-model.md) | The shop's data and what v2 adds |
| [agent-service](agent-service/README.md) | How the AI agent works |
| [infra/local](infra/local/README.md) | Local Docker setup |
| [infra/azure](infra/azure/README.md) | Azure setup, scripts and costs |
| [docs/roadmap.md](docs/roadmap.md) | Progress |
| [docs/ai-usage](docs/ai-usage/) | AI-assisted development log |
