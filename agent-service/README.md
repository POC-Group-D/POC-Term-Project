# recommendationservice v2: AI agent

Drop-in replacement for Online Boutique's `recommendationservice`. It serves
the same gRPC API (`hipstershop.RecommendationService/ListRecommendations`,
generated from `online-boutique/protos/demo.proto`), so the frontend cannot
tell which version answered.

| | v1 (upstream) | v2 (this service) |
|---|---|---|
| Decision | Random products not in the context | A language model chooses, using catalog tools |
| Context used | Only to exclude products | Names, categories and descriptions of the shopper's products |
| Reason per product | The product's category | The model's own reason |
| When the model fails | (no model) | Falls back to v1 behaviour |

## How a request is handled

```
ListRecommendations(user_id, product_ids)
  │
  ├─ cache hit for this context? ──────────────────────────► reuse decision ("cached")
  │
  ├─ prompt: shopper's products + candidate products (from productcatalogservice)
  ├─ model loop (max 4 steps, time budget, capped by the caller's gRPC deadline)
  │    model ──► get_products / search_catalog (optional) ──► productcatalogservice
  │    model ──► recommend(product_ids, product_reasons, reason)
  │
  ├─ guardrails: keep only real catalog ids, drop the shopper's own products,
  │  dedupe, keep max_results (default 5), top up with random products to reach it
  │
  └─ any error, timeout or no valid ids ───────────────────► v1 random ("fallback")
```

The model must call tools to decide; v2 never just rephrases v1's output.

### Context and tools

Before the first model call the agent reads the catalog
(`ProductCatalogService.ListProducts`, cached 60 s) and builds a bounded
prompt, whatever the catalog size (200 products, see `/catalog`):

- the shopper's products with descriptions
- the store's categories with product counts
- a shortlist (`SHORTLIST_SIZE`, default 20) of products sharing the most
  categories with the shopper's products, topped up with a category-balanced
  sample

Products are written as compact `- id: name (categories)` lines, about half
the tokens of JSON. The model can answer from the shortlist in one call, or use
tools first:

| Tool | Backend call | Purpose |
|---|---|---|
| `browse_category` | catalog cache | All products in one category (up to 40) |
| `get_products` | catalog cache | Descriptions of specific products |
| `search_catalog` | `ProductCatalogService.SearchProducts` | Keyword search; returns a hint when nothing matches |
| `recommend` | none | Final answer: product ids, a short reason per product, and a one-sentence summary |

On the last step only `recommend` is offered, so the model must answer.

## Decision record (data model)

Each request produces one record. It is logged to stdout as JSON (collected by
Log Analytics on Azure) and, if configured, written to Cosmos DB
(`recommendations` / `agent-decisions`, partition key `/userId`, 30-day TTL).

| Field | Type | Meaning |
|---|---|---|
| `id` | string (UUID) | Record id |
| `userId` | string | Frontend session id (partition key) |
| `timestamp` | ISO 8601 | When the request was served |
| `version` | `"v2"` | Lets the canary split metrics by version |
| `contextProductIds` | string[] | Products the shopper is viewing or has in the cart |
| `maxResults` | int | How many products the caller asked for (after the default) |
| `recommendedProductIds` | string[] | What was returned |
| `productReasons` | string[] | The reason shown for each returned product, same order |
| `outcome` | `agent` \| `cached` \| `fallback` \| `error` | Who decided (`error`: the catalog was unreachable and the request failed) |
| `fallbackReason` | string | Why the agent fell back (empty otherwise) |
| `reason` | string | The model's one-sentence explanation |
| `toolCalls` | object[] | Tool name and arguments, in order |
| `steps` | int | Model calls made |
| `toppedUp` | int | Random products added to reach `maxResults` |
| `model` | string | Model id, or `none` |
| `promptTokens`, `completionTokens` | int | Model usage for this request |
| `estimatedCostUsd` | number | Tokens × configured prices |
| `latencyMs` | number | Server-side handling time |

## Model providers

The client speaks the OpenAI chat completions API, so the provider is chosen
purely by configuration:

| Provider | `MODEL_BASE_URL` | `MODEL_NAME` | Cost |
|---|---|---|---|
| Local Ollama (default in `docker-compose.v2.yml`) | `http://ollama:11434/v1` | `qwen3:4b-instruct` (Hugging Face `Qwen/Qwen3-4B-Instruct-2507`, 4-bit) | Free; CPU inference, seconds per request |
| Groq Free (optional local check) | `https://api.groq.com/openai/v1` | `openai/gpt-oss-20b` | Free within account limits |
| Hugging Face Inference Providers | `https://router.huggingface.co/v1` | `Qwen/Qwen3-4B-Instruct-2507` | Pre-paid credits; the free account had none |

### Measured: local Qwen3-4B on CPU (2026-10-24, 200-product catalog)

Ryzen 7 8840HS, 16 threads, no GPU; settings from `docker-compose.v2.yml`
(`MAX_AGENT_STEPS=1`, `SHORTLIST_SIZE=12`); one request at a time.

| Shopper has | v2 recommended |
|---|---|
| Mug | Nonstick Frying Pan, Travel Coffee Mug, Kitchen Scale, Gooseneck Kettle, Silicone Spatula |
| French Press | Espresso Cups, Travel Coffee Mug, Whole Bean Coffee, Coffee Canister, Ceramic Teapot |
| Yoga Mat | Adjustable Dumbbells, Kettlebell, Foam Roller, Fitness Tracker Band, Resistance Bands |
| Rain Jacket | Trench Coat, Windbreaker, Denim Jacket, Quilted Vest, Wool Overcoat |

| Metric | Result |
|---|---|
| Decided by the model | 4 / 4, no random top-ups |
| Prompt tokens | about 690 per request |
| Latency | 22-39 s per request (one model call) |
| Cost | $0 (local) |

Lessons from tuning on CPU (about 30 prompt tokens/s):

- With 4 steps and a 20-item JSON shortlist (about 1,300 prompt tokens), every
  request timed out: one call took about 35 s and the model usually wanted a
  second one.
- Ollama keeps working on a request after the caller gives up, so timed-out
  requests queue up and slow everything behind them. Avoid overlapping
  requests when running locally.
- Use the check below to measure a hosted model before choosing the Azure
  canary settings.

### Check Groq locally

1. Save `GROQ_API_KEY=<your key>` in the git-ignored `infra/local/.env`.
   Use a key from a Groq Free account.
2. Open PowerShell in the repository root and run the commands below. If the
   virtual environment is missing, follow [Development](#development) first.

   ```powershell
   Set-Location .\agent-service
   .\.venv\Scripts\python.exe .\check_groq.py
   ```

3. Read the five case rows and the two summary lines in the same terminal.
   A pass shows `Valid responses 5/5`, `model decisions 5/5`, `fallbacks 0`,
   and `Local agent p95` at or below `2000 ms`. Each case row shows the
   returned products and how many the model picked. A row marked `fallback`
   means the agent returned random picks for that case.

The check makes five sequential requests through the existing agent with one
model call per request and the decision cache disabled. It uses low reasoning
effort and requests the `recommend` tool explicitly. It uses the checked-in
200-product catalog and runs without the shop, Docker, or Azure. The key is
separate from `MODEL_API_KEY` used by the shop, so adding it leaves the Ollama
demo configuration unchanged.

The check prints results in PowerShell. To see Groq recommendations on a
product page, follow the
[Groq browser demo](../README.md#optional-demo-2-with-groq-instead-of-ollama).
Check your Groq rate limits before using `--rounds` for a larger sample.

## Configuration

| Variable | Default | Notes |
|---|---|---|
| `PRODUCT_CATALOG_SERVICE_ADDR` | required | e.g. `productcatalogservice:3550` |
| `PORT` | `8080` | |
| `MODEL_BASE_URL` | empty | OpenAI-compatible endpoint. Without it every request uses the fallback. |
| `MODEL_API_KEY` | empty | **Secret**: Container Apps secret or local `.env`, never in git. Not needed for Ollama. |
| `MODEL_NAME` | `qwen3:4b-instruct` | Any chat model with tool calling on that endpoint |
| `MODEL_MAX_TOKENS` | `300` | Per model call (the local shop and Azure use `600`) |
| `MODEL_REASONING_EFFORT` | empty | Optional OpenAI-compatible reasoning setting, e.g. `low` for Groq |
| `MODEL_TOOL_CHOICE` | empty | Optional name of a specific tool to require, e.g. `recommend` in a single-step run |
| `MODEL_INPUT_PRICE_PER_MTOK`, `MODEL_OUTPUT_PRICE_PER_MTOK` | `0` | USD per million tokens, for cost per request (0 for local inference) |
| `MAX_RECOMMENDATIONS` | `5` | Default when the caller sends no `max_results`; same as v1 |
| `MAX_AGENT_STEPS` | `4` | `1` = decide in one call from the shortlist (used for local CPU inference) |
| `SHORTLIST_SIZE` | `20` | Candidates in the prompt; the rest are reachable through tools |
| `AGENT_TIMEOUT_SECONDS` | `8` | Overall model budget per request |
| `CACHE_TTL_SECONDS` | `600` | Reuse a decision for the same context; `0` disables (use `0` when measuring model cost per request) |
| `COSMOS_ENDPOINT`, `COSMOS_KEY` | empty | Enables the Cosmos DB sink. `COSMOS_KEY` is a secret. |
| `COSMOS_DATABASE`, `COSMOS_CONTAINER` | `recommendations`, `agent-decisions` | |

## Development

```bash
cd agent-service
python -m venv .venv
.venv/Scripts/pip install -r requirements-dev.txt   # .venv/bin/pip on macOS/Linux
.venv/Scripts/python -m pytest
./genproto.sh                                       # only if demo.proto changes
```

The tests use a scripted fake model and an in-process fake catalog, so they
need no network or token. The Docker build runs them and fails if any fail.

Run v2 inside the local shop (`infra/local`):

```bash
cd ../infra/local
docker compose -f docker-compose.yml -f docker-compose.v2.yml up -d --build
./smoke-test.sh
docker compose logs -f recommendationservice      # one JSON decision record per request
```
