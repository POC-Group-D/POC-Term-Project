# Demo 4 step by step: v2 on Azure, the canary and the rollback

Follow the steps in order. Type every command in **Git Bash**. Lines marked
**Say** are what to tell the class while it happens.

Timing: about 5 minutes of setup **15 minutes before you present**, then
about 15 minutes of demo.

---

## Part 0: Setup, 15 minutes before you present

### 0.1 Open Git Bash and go to the Azure folder

Open a fresh Git Bash window and paste:

```bash
cd "/d/Concordia/Fall 2026/COEN 6313 POC/POC_Project/POC-Term-Project/infra/azure"
```

### 0.2 Check that you are signed in to Azure

```bash
az account show --query name -o tsv
```

**You should see:** `Azure for Students`

- If it says `Please run 'az login'`: run `az login`, sign in with your
  Concordia account in the browser window that opens, then run the check again.
- If it says `az: command not found`, run this, then try again:

  ```bash
  export PATH="$PATH:/c/Program Files/Microsoft SDKs/Azure/CLI2/wbin"
  ```

### 0.3 Turn the cloud shop on

```bash
./cloud.sh start
```

**Wait for:** `The shop is on.` (about 1 minute)

### 0.4 Wake the shop up and check it

```bash
./smoke-test.sh
```

**Wait for:** `5/5 checks passed` (about 3 minutes). If a check fails, run
it again: the first run can time out while the apps wake up.

### 0.5 Check the traffic split

```bash
./canary.sh status
```

**You should see:**

```
v1       recommendationservice--v1-1116-2130  100
v2       recommendationservice--v2-1202-1629  0
```

If v2 is not `0`, run `./canary.sh rollback`.

### 0.6 Open a second Git Bash window

Open another Git Bash window and paste the same `cd` command from 0.1. You
use it in step 3 for the live AI log. From now on:

- **Window 1** = the first Git Bash window (all the commands)
- **Window 2** = the second one (only the AI log)

### 0.7 Open these browser tabs

| Tab | Link |
|---|---|
| 1. Mug on the Azure shop | https://frontend.blueflower-54b52d82.canadacentral.azurecontainerapps.io/product/6E92ZMYYFZ |
| 2. Azure portal, resource group | https://portal.azure.com/#resource/subscriptions/30bf2f60-c2e2-40c7-9504-001b63a13a60/resourceGroups/rg-poc-group-d/overview |
| 3. Canary dashboard | https://portal.azure.com/#resource/subscriptions/30bf2f60-c2e2-40c7-9504-001b63a13a60/resourceGroups/rg-poc-group-d/providers/Microsoft.Insights/workbooks/e9721002-9923-500a-bf9d-6e69f416e71d/workbook |
| 4. Recorded promotion | https://github.com/POC-Group-D/POC-Term-Project/blob/main/docs/canary-results.md |
| 5. API change | https://github.com/POC-Group-D/POC-Term-Project/blob/main/docs/api.md |

---

## Part A: v2 on Azure, a canary step and a rollback by hand

### Step 1: Show v1 first (the starting point)

In **tab 1** (Mug), refresh and scroll down to **"You May Also Like"**.

**You should see:** 4 random products, each with a grey line such as
*From our clothing collection*.

**Say:** "This is our shop on Azure Container Apps: 10 microservices, one
Container App each. Right now 100% of recommendations come from v1, Google's
random recommender, so the products have nothing to do with a mug."

### Step 2: Send all recommendation traffic to v2

In **Window 1**:

```bash
./canary.sh 100
```

**You should see:** `Traffic: v1 0%, v2 100%`

**Say:** "v1 and v2 run side by side as two revisions of the same Container
App. Azure splits traffic between them by the percentage we set. This split
is our strangler facade: the shop doesn't know which version answers."

### Step 3: Start the live AI log

In **Window 2**:

```bash
./canary.sh watch
```

**Wait for:** `Watching v2 decisions in Cosmos DB ...` (about 20 seconds)

**Say:** "This window shows each decision v2 makes. v2 stores every decision
in Cosmos DB, our NoSQL database, and this reads them back."

### Step 4: Show v2's AI recommendations

In **tab 1**, refresh the Mug page. The first load can take a few seconds
while v2 wakes up.

**You should see:** coffee and kitchen items, each with the AI's own reason,
e.g. *Gooseneck Kettle: Perfect for brewing with your mug*. Window 2 prints:

```
AGENT      0.6 s | model: openai/gpt-oss-20b | tokens: 800 | Complementary coffee accessories for your mug
```

**Say:** "Now v2 answers. It's an AI agent: the model, gpt-oss-20b on Groq's
free plan, looks at the catalog with a tool and picks related products in
under a second, with a reason for each."

Refresh the Mug page once more.

**You should see:** the same products instantly; Window 2 prints `CACHED`.

**Say:** "The answer for the same product is cached for 10 minutes, so we
don't pay for the same model call twice."

### Step 5: Show the API change

Open **tab 5** (api.md).

**Say:** "After D3 we redesigned the recommendation API. The caller now sends
`max_results`, and every product comes back with a `reason`. The change only
adds fields, so old clients still work. Both v1 and v2 implement it, so the
canary compares two services with the same API."

### Step 6: One canary step by hand (50/50)

In **Window 1**:

```bash
./canary.sh 50
```

**You should see:** `Traffic: v1 50%, v2 50%`

In **tab 1**, refresh the Mug page 5-6 times.

**You should see:** some refreshes show coffee items with AI reasons (v2),
others random products (v1).

**Say:** "Now half of the requests go to each version. This is what one
canary step looks like: a small share of real users tries the new version."

### Step 7: Roll back by hand

In **Window 1**:

```bash
./canary.sh rollback
```

**You should see:** `Traffic: v1 100%, v2 0%`. Refreshing the Mug page shows
random products again.

**Say:** "Rolling back is one command: all traffic goes back to v1 instantly,
with no redeploy. Next, the canary does this automatically and decides by itself."

In **Window 2**, press **Ctrl+C** to stop the AI log.

---

## Part B: the automatic canary rolls back a faulty v2

### Step 8: Deploy a faulty v2

In **Window 1**:

```bash
./canary.sh deploy faulty
```

**Wait for:** `Traffic: v1 100%, v2 0%` (about 2 minutes)

**Say (while it deploys):** "We deploy a broken v2 on purpose: its Groq key
is wrong, so it can never reach the model. It doesn't crash, it silently falls
back to random products. That is the hardest kind of failure to catch."

### Step 9: Run the automatic canary

In **Window 1**:

```bash
MEASURE_MINUTES=2 ./canary.sh run
```

It takes about 6 minutes: it sets v2 to 10%, runs simulated shoppers (the
Online Boutique load generator) for 2 minutes, waits 3 minutes for Azure
Monitor's numbers, then checks the rules.

**Say (when it starts):** "The canary moves traffic to v2 in steps: 10, 25,
50, then 100%. At each step it sends simulated shoppers and checks four rules
we defined before the migration:

- Availability: at most 1% errors
- Latency: 95% of answers within 2 seconds
- Correctness: at least 95% real AI picks: valid products, none already in
  the cart, a reason for each
- Cost: at most 1500 tokens per model call, and Azure spend under $8

If all pass, it goes to the next step. If any fails, all traffic goes back to v1."

### Step 10: While it runs, show the recorded promotion and Azure

1. Open **tab 4** (canary-results.md), Run 1.

   **Say:** "This is the run with the good v2, recorded earlier. It passed
   every rule at 10, 25, 50 and 100%, and was promoted to 100% of traffic."

2. Open **tab 2** (Azure portal). Click **recommendationservice**, then in the
   left menu **Revisions and replicas**.

   **Say:** "Here are the two revisions, labelled v1 and v2, with the traffic
   share of each. This is what the script changes."

3. Back in the resource group, point at **Cosmos DB** and, in the left menu,
   **Cost Management > Budgets**.

   **Say:** "Cosmos DB stores every v2 decision. We set a $10 a month budget
   with alerts at 50, 80 and 100% before deploying anything."

### Step 11: The automatic rollback

Back in **Window 1**, after about 6 minutes:

**You should see:**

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

(The numbers change from run to run. The `Shop pages ... p95` line above can
show a few seconds: that is the shop waking up, not one of the four rules.)

**Say:** "The faulty v2 never returned an error, and it was even faster than
v1. An error-rate check alone would have promoted it. Our correctness rule
caught that it was returning random products, and the canary rolled back to
v1 automatically, after only 10% of users saw it."

### Step 12: The dashboard

Open **tab 3** (Canary dashboard). Click **Refresh** and set the time range
to **Last hour**.

**Say, panel by panel:**

- **v2 per revision** (the table at the top): "The same numbers the canary
  checks, for each v2 revision: the good one and the faulty one."
- **Availability and traffic:** "The traffic split over time: v2 at 100%,
  then 50/50, then back to v1, then the 10% canary step."
- **Errors:** "Requests by status code: everything was successful, even the
  faulty v2."
- **Latency:** "v2's 95th percentile response time, against our 2-second limit."
- **Correctness:** "v2's answers by outcome: the good v2 is AI decisions,
  the faulty v2 is all fallbacks."
- **Cost:** "Tokens per model call, against our 1500 limit."

(Data arrives 2-5 minutes late; if a panel is empty, refresh.)

**End of the demo.**

---

## After class (do not skip: it stops the cost)

In **Window 1**:

1. Put the good v2 back (at 0% traffic, about 2 minutes):

   ```bash
   ./canary.sh deploy
   ```

2. Turn the cloud shop off:

   ```bash
   ./cloud.sh stop
   ```

3. Check it is off:

   ```bash
   ./cloud.sh status
   ```

   Every app must show `Stopped` and `0`. If some still show `1`, wait a
   minute and run it again.

---

## If something goes wrong

| Problem | Fix |
|---|---|
| `No such file or directory` | You are in the wrong folder: run the `cd` command from 0.1 |
| `az: command not found` | `export PATH="$PATH:/c/Program Files/Microsoft SDKs/Azure/CLI2/wbin"` |
| `Not logged in to Azure` | `az login` with your Concordia account |
| Shop link shows "404" or "not found" | The shop is off: `./cloud.sh start`, then `./smoke-test.sh` |
| Step 4 still shows random products | `./canary.sh status`: v2 must show `100`. In Window 2, `FALLBACK` lines mean v2 could not reach the model |
| No "You May Also Like" box | Wait 30 seconds and refresh |
| Step 11 rolls back with `no v2 requests` | Too little traffic reached v2. It still rolled back; to show the correctness failure, run `MEASURE_MINUTES=3 ./canary.sh run` |
| The dashboard is empty | Refresh after a few minutes and check the time range is **Last hour** |
| Dashboard link does not open | In Window 1 run `./dashboard.sh` and open the link it prints |
