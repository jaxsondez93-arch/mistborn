# Resource expansion: measured results

UTC timestamp, exact prompts and original responses: `~/.local/state/mistborn/expansion.xxRTp2z5/`. Prior Free Code and Jolt evidence in `coupled_constraints_review.md` remains unchanged. Related published terms and inspected implementations are in `expansion_sources.md`.

| Route | Current evidence | Decision |
| --- | --- | --- |
| Kilo anonymous `liquid/lfm-3-1.7b:free` | Current catalog priced input/output at zero; 262144 advertised context. Public request HTTP 200 in 1.424585 s, response model matched, reported cost 0, 260 reasoning tokens, `finish_reason=length`, no final answer. Anonymous limits per IP; remaining calls unknown. | Functional transport, failed task. Hold this route for this task rather than immediately retrying; no account association or inference correctness claim. |
| Isolated local Qwen2.5-Coder 3B | Unix socket catalog reached; completed a short public calculation in 26.497 s without paid inference. Original response `-0.5 m/s, -1 m/s` was incorrect. | Functional offline alternative; failed the arithmetic oracle and slower than exact Python here. No claim of a newly acquired capable reviewer. |
| Sam and Jaxson Gemini browser | Rechecked both account controls and editable composers. No distinct model-family or account-specific no-charge evidence surfaced; no request sent. | Manual interface verified, distinct eligible inference routes unverified. |
| Klaid | Prior verified identity and blocked Gemini composer; no authorized alternative discovered. No browser retry or permissions change. | Public resources can be researched without attaching them to Klaid; no account-linked role operation. |
| Groq, Cerebras, Hugging Face, OpenRouter, GitHub Models, AI Studio API | Published offerings/terms are not route authorization. No current eligible principal/model/quota proof; GitHub metadata access only. | Discovery only for inference; no calls. |

Exact Python `Fraction` oracle: hub velocity change −3/2 m/s, target-minus-hub increments 5/2 and 7/2 m/s, maximum common scale 4/7. No simulator or physics baseline used or modified for these tests.

## Selection

`route_selection.py` is an offline selector, not a live dispatcher. It excludes unauthorized, unverified, uncertain-cost, wrong-task, exhausted and held routes. For an independent review it requires a known different model family. It prefers reliability, then known remaining quota and latency. Unknown quota is not a synthetic balance. A failure can be held until a verified Retry-After deadline or explicit reset; absent that deadline, skip indefinitely. No automatic retries, paid fallback or account rotation. Holds are in-memory; no persistent automatic dispatch is installed. Prefer exact Python for deterministic arithmetic and primary sources for source verification.
