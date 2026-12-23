# API inventory

- Gemini: `generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent`; the existing adapter obtains a desktop Secret Service key by provider. It has no read-only project/billing OAuth binding. No key value was retrieved for this audit.
- FreeAI.com: `www.freeai.com/api/v1/chat/completions`, explicit `auto/coding:free`, corresponding desktop Secret Service item. Official $0 alias documentation is distinct from token/account authorization and actual model attribution.
- Kilo: `ai-gateway.kilo.ai/api/v1/chat/completions`, no Authorization header, exact `recursive/flint-v1.1:free`. Read `GET /api/v1/models`; a separately authorized peer then verified one trivial known-answer request using that exact free route. It did not exercise a Google principal or enable automatic dispatch.
- Free Code: installed CLI delegates through `free_code.cli`; stock Free.ai endpoint is `api.free.ai/v1/chat/completions`. Default config permits other providers and app tools. No running project agent as a metadata probe. Never inspect the config's credential fields to establish presence.
- `free-ai-worker` reads stdin and disables HTTP redirects/fallback in its own code. It prints answer text, not response model or Retry-After. This is not the permanent dispatcher or enough evidence for a blinded two-model comparison.
- Google resource integrations: no MCP authorization, no ADC binding in this session, no verified project and quota connector. GitHub: active authorized `gh` metadata only. Ollama and LM Studio probes were local catalog checks only.

No publishing, billing changes, new accounts, credential extraction, or uploads. Hosted test prompt must be a preapproved public problem, with exact cost and recipient verified before sending.
