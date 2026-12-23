# Quota evidence

| Route | Published scope/ceiling | Effective remaining quota |
|---|---|---|
| Gemini | Free-tier availability and rate limits depend on the exact project/model/tier. [AI Studio usage and limits](https://aistudio.google.com/rate-limit) require authorized project access. | Unknown; do not send a call to infer billing. |
| FreeAI.com | [API docs](https://www.freeai.com/docs) state no per-minute or daily request ceiling for free Auto routes, subject to changing model availability. | Unknown for the account/upstream. |
| Kilo anonymous | [Official authentication guide](https://kilo.ai/docs/gateway/authentication): free models only, 200 requests/hour per IP. | Unknown. Publish ceiling, not remaining or reset instant. |
| Free Code | [CLI docs](https://free.ai/code/cli/) describe a 6,000-token anonymous daily pool and 30,000 for a confirmed free account. Exact provider/model runtime spend unverified. | Unknown; do not reload, rotate or create accounts. |
| OpenCode | Prior free usage-limit responses; no verified reset time. | Unknown; a limit was observed historically. |
| Landon Antigravity CLI | Official `agy usage --json` weekly window, checked 2026-12-23 UTC; not a Gemini quota. | 99.26% at probe, reset 2026-12-30 03:39:23 UTC. Billing tier and eligible model unknown. |
| Other hosted routes | No exact eligible project or policy verified. | Unknown. |

Google-account inference calls in this audit: zero. The peer observed one separate anonymous Kilo health success and one read-only weekly Antigravity usage window for Landon. Those observations are not remaining Gemini quota, cost evidence, or permission to dispatch. Future dispatcher state must separate attempts/successes/429s from provider-reported quotas, honor Retry-After, stop on quota/error, and never use a paid fallback or account rotation.
