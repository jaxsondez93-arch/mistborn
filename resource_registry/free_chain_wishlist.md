# Free AI chain: requested services in priority order

**Added** means an implemented route; live verification is noted separately. **Waiting** means a user-owned credential, account verification, or consent is required; it does not imply a live adapter is ready. **Skipped** means no eligible route was established for this chain. Published limits are not a guarantee of account quota. Media is separate from the text/code relay. The scheduled Hal9000 worker never sets `--public`.

The hosted text/code order is **Ollama → Groq → OpenRouter**, omitting unavailable entries. Private tasks never leave the machine. Groq requires `GROQ_API_KEY` and an explicit `MISTBORN_GROQ_FREE_CONFIRMED=1` only after checking the project is on Free with no payment method; if it is upgraded, remove the opt-in. OpenRouter requires `OPENROUTER_API_KEY`, a pinned `:free` model, zero price caps, and no internal fallback. Provide keys via the environment or a secrets store, not this file or chat. Hosted use requires `--public` and non-sensitive input; opt in only after you have reviewed the provider terms.

| Service | Status | Route, requirement, or reason |
|---|---|---|
| Google AI Studio | Skipped | Browser playground; accounts previously hit age requirements. No browser automation. |
| ChatGPT | Skipped | Consumer chat is not an API allowance. |
| Gemini app | Skipped | Consumer chat quota is not Gemini API quota. |
| Claude | Skipped | Consumer chat isn't API access; no verified recurring free direct API route. |
| Ollama | Added | Loopback CPU runtime, cloud disabled on Hal9000. No key or provider quota. |
| LM Studio | Skipped | Local option, but not installed/reachable on Hal9000; duplicates Ollama. |
| Gemini API | Waiting | `GEMINI_API_KEY` only after eligibility is confirmed. [Free model](https://aistudio.google.com/docs/models/gemini-3.1-flash-lite) `gemini-3.1-flash-lite`; [project-specific limits](https://aistudio.google.com/docs/rate-limits), daily reset midnight Pacific. [Free-use data terms](https://aistudio.google.com/docs/terms) permit improvement use in applicable regions. Not wired. |
| DeepSeek | Skipped | Chat is separate; [direct API](https://api-docs.deepseek.com/quick_start/pricing) metered with no documented recurring free grant. |
| Qwen Chat | Skipped | Web chat isn't a recurring API allowance. Local Qwen below. |
| Groq | Waiting | Adapter written. `GROQ_API_KEY` and Free-plan confirmation. [Free limits](https://console.groq.com/docs/rate-limits) for `openai/gpt-oss-20b`: 10 RPM, 100 RPD, 8K TPM, 200K TPD; organization-specific. [Developer billing is a separate upgrade](https://console.groq.com/docs/billing-faqs). [Data terms](https://console.groq.com/docs/legal/services-agreement). |
| NotebookLM | Skipped | No verified recurring no-billing inference endpoint for this workflow. |
| Microsoft Copilot | Skipped | Consumer app quota isn't API entitlement. |
| Grok | Skipped | Web quota isn't xAI API quota; no recurring no-billing route verified. |
| Meta AI | Skipped | Consumer app isn't a free developer API route. Local Llama below. |
| Mistral Le Chat / Vibe | Skipped | App/agent, not a recurring external inference entitlement. |
| Kimi | Skipped | Chat isn't Moonshot API credit; no eligible recurring API route verified. |
| Z.ai chat | Skipped | Browser only for this entry; distinct API entry below. |
| Perplexity | Skipped | Consumer web chat isn't Sonar API entitlement. |
| Mistral API | Skipped | [Official limits](https://docs.mistral.ai/admin/billing-usage/usage-limits#plan-usage-and-limits) state Free mode has no API usage. |
| Duck.ai | Skipped | Browser chat; no eligible public inference API established. |
| OpenRouter | Waiting | Adapter written. `OPENROUTER_API_KEY`; exact `z-ai/glm-5.3:free` listed at zero prompt/completion price in [catalog](https://openrouter.ai/api/v1/models). [Free limits](https://openrouter.ai/docs/api_reference/limits): 20 RPM, 50/UTC day without purchase. [Routing safeguards](https://openrouter.ai/docs/guides/routing/provider-selection); downstream data policies vary. |
| NVIDIA NIM | Skipped | [Hosted prototyping](https://docs.api.nvidia.com/nim/docs/product) exists; exact recurring model quota and payment requirements unverified. |
| Cloudflare Workers AI | Waiting | `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`, only on Workers Free. [10K neurons/day](https://developers.cloudflare.com/workers-ai/platform/pricing/), UTC reset; `@cf/meta/llama-3.1-8b-instruct-fp8-fast` is an example. [Data policy](https://developers.cloudflare.com/workers-ai/platform/data-usage/). No adapter yet. |
| Z.AI API | Skipped | [Pricing](https://docs.z.ai/guides/overview/pricing) lists `glm-4.7-flash` at $0; recurring account limit and exhaustion billing unverified. |
| OpenAI data-sharing tokens | Waiting | Explicit consent first, then eligible project/account confirmation. Never used as fallback. |
| Google Antigravity | Skipped | Agent product, not a direct free API route. Installed app elsewhere is separate. |
| GitHub Copilot Free | Skipped | Client allowance does not establish a free standalone API route. |
| OpenCode | Added | Hal9000 local client using Ollama, not another provider. Verified local request; hosted free route previously hit quota. |
| Cline | Skipped | Client, not its own verified recurring route here. |
| Kilo Code | Skipped | Client/router; prior anonymous probe did not establish eligibility under this account-bound setup. |
| Kiro | Skipped | App credits aren't verified recurring API access. |
| Cursor | Skipped | Hobby client limits aren't a verified free API route. |
| Devin Desktop | Skipped | Editor/agent; no qualifying standalone route verified. |
| Trae | Skipped | Editor/agent; no qualifying standalone route verified. |
| Jules | Skipped | Agent, not a configured inference API; prior sign-in hit service restriction. |
| Ollama Cloud | Skipped | [Official pricing](https://ollama.com/pricing) lists no cloud credits on $0 plan. |
| Hugging Face | Skipped | [Inference Providers pricing](https://huggingface.co/docs/inference-providers/pricing) lists no Free monthly credits. Downloading models is separate. |
| Vercel AI Gateway | Skipped | [Payment method required](https://vercel.com/docs/ai-gateway/pricing). |
| Cohere | Skipped | [1,000 monthly evaluation calls](https://docs.cohere.com/docs/rate-limits) and 20 chat RPM; evaluation key, not enabled for an unattended worker. |
| LLM7.io | Skipped | [Current terms](https://github.com/chigwell/llm7.io/blob/main/TERMS.md) require a token; recurring quota and hard stop not verified. |
| APInex | Skipped | [Advertised free-model allowance](https://apinex.bond/pricing) requires a top-up. |
| Infron | Skipped | [Free IDs](https://infron.ai/docs/overview/free-models) require at least $5 balance. |
| Requesty | Waiting | `REQUESTY_API_KEY` if enabled later. [200/day, 20/min on listed free models](https://docs.requesty.ai/features/free-models); pin `google/gemma-4-31b-it` and verify live eligibility before enabling, no paid fallback. Some upstreams train or retain prompts. No adapter yet. |
| Routeway | Skipped | [Terms](https://routeway.ai/terms) require a valid payment method despite documented free IDs. |
| CLōD | Waiting | Sandbox key only, stored as `CLOD_API_KEY` if added. [50 requests and 200K tokens/day](https://app.clod.io/docs/free-usage); `clod/trinity-mini`; [sandbox key rejects billable calls](https://app.clod.io/docs/keys-and-usage). No adapter yet. |
| Jan | Skipped | Local UI duplicate; not needed for an Ollama relay. |
| Open WebUI | Skipped | Local UI, not additional inference capacity. |
| llama.cpp | Skipped | Local runtime alternative; Ollama already provides inference. |
| AnythingLLM | Skipped | UI/orchestration layer, not a model allowance. |
| GPT4All | Skipped | Local runtime duplicate. |
| KoboldCpp | Skipped | Local runtime duplicate. |
| Msty | Skipped | Local client, no distinct inference route configured. |
| Text Generation WebUI | Skipped | Local UI/runtime duplicate. |
| llamafile | Skipped | Local runtime packaging duplicate. |
| LocalAI | Skipped | Local server alternative; no separate capacity benefit here. |
| vLLM | Skipped | No suitable GPU on Hal9000 for this deployment. |
| Qwen | Added | Local `qwen2.5:0.5b`, `qwen2.5:1.5b`, `qwen2.5-coder:1.5b`; replies verified. |
| Gemma 4 | Skipped | Not installed or capacity-tested on Hal9000; **Gemma 3 `gemma3:1b`** is added and tested instead. |
| gpt-oss | Skipped | No small model staged on Hal9000; Groq's example is a separate hosted route. |
| DeepSeek local | Skipped | No model size/quantization validated on Hal9000. |
| GLM | Skipped | No local model staged; OpenRouter variant separately gated. |
| Mistral Small | Skipped | No suitable local quantization validated for current CPU/RAM budget. |
| Llama | Added | Local `llama3.2:1b`; replies verified. |
| Nemotron | Skipped | No suitable local variant validated for this host. |
| Phi | Skipped | No downloaded or verified local model in this pass. |
| ComfyUI | Skipped | No validated CPU image workflow; leave overnight review capacity available. |
| FLUX.1 schnell | Skipped | No verified practical local run on Hal9000's Intel HD 520/CPU. |
| Whisper | Skipped | Local transcription is a separate pipeline, not installed/tested here. |
| Google Flow | Skipped | Consumer credits are not an API entitlement; earlier tabs showed an age restriction. |
| Suno | Skipped | [Free MCP credits](https://help.suno.com/en/articles/14486145) require account authorization; recurring REST API entitlement unverified. No original-music routing in this relay. |
| Dreamina | Skipped | No eligible recurring official API quota verified. |
| Stable Diffusion Forge | Skipped | No validated image model/runtime on Hal9000. |
| Kokoro | Skipped | No local speech route added to this relay. |
| Fooocus | Skipped | No local image runtime validated. |
| InvokeAI | Skipped | No local image runtime validated. |
| Wan | Skipped | No validated video runtime or suitable GPU capacity on Hal9000. |
| LTX-Video | Skipped | No validated video runtime or suitable GPU capacity on Hal9000. |
| ACE-Step | Skipped | No original-music routing in this relay. |
| Chatterbox | Skipped | No local speech route added. |
| Piper | Skipped | No local speech route added. |
| Leonardo.Ai | Skipped | [Production API prepaid](https://docs.leonardo.ai/docs/pricing-and-plans-faq); consumer credits separate. |
| ElevenLabs | Skipped | [API pricing](https://elevenlabs.io/pricing/api) and [free-key help](https://elevenlabs.io/docs/help-center/technical/how-much-does-it-cost-to-use-the-api) conflict; eligibility unverified. |
| Adobe Firefly | Skipped | [API entitlement required](https://developer.adobe.com/firefly-services/docs/firefly-api/getting-started/dev-console). |
| Ideogram | Skipped | [Weekly free credits exclude API use](https://docs.ideogram.ai/plans-and-billing/ideogram-api). |
| PixVerse | Skipped | [API credits](https://docs.platform.pixverse.ai/billing-and-usage-2394984m0) separate; recurring free API quota unverified. |
| Udio | Skipped | [No public API](https://help.udio.com/en/articles/10756277-udio-public-api). |
| Kling | Skipped | [Developer API pricing](https://app.klingai.com/global/dev/pricing) uses paid packages. |
| Hailuo | Skipped | [MiniMax API packages](https://platform.minimax.io/docs/guides/pricing-video) paid; no recurring free API quota verified. |
| HeyGen | Skipped | [Direct monthly free API credits ended](https://help.heygen.com/en/articles/10060327-heygen-api-pricing-explained); separate account-authorized MCP route not integrated. |
| Pollinations | Added | Separate public-only Classic image command using documented `sana` route, [one image per 45 seconds/IP](https://gen.pollinations.ai/docs/tag/quick-start); no key or paid fallback. |
| Poe | Skipped | App points aren't a verified recurring no-billing developer entitlement. |
| Venice | Skipped | [Free app allotment](https://venice.ai/pricing) isn't free API credit. |
| AnyAPI | Skipped | [Advertises 100K ANY Tokens/24h](https://docs.anyapi.ai/get-started/faq), no card, but free-exhaustion behavior not verified. |
| Gonka Broker | Waiting | `GONKA_BROKER_API_KEY` if added; [at least 1M monthly tokens](https://gonkabroker.com/free-llm-api/), e.g. `MiniMaxAI/MiniMax-M2.7`; must keep paid balance empty to prevent fallback. No adapter yet. |
| FreeModel | Waiting | `FREEMODEL_API_KEY` if added. [Manual claim every 30 days](https://freemodel.in/docs/free-plan), 1M weighted tokens; model example `deepseek-v4.1-flash-1017`; one-time Telegram verification; exhaustion returns 402. No adapter yet. |
| CleanAPIs | Skipped | [Free offer advertised](https://www.cleanapis.com/), but official pricing variants differ and provisioning/cutoff are unverified. |
| IBM watsonx | Skipped | [Lite quota](https://www.ibm.com/docs/en/watsonx/saas?topic=runtime-watsonxai-plans) is recurring, but [new account requires a card](https://www.ibm.com/docs/en/watsonx/saas?topic=cloud-setting-up-account). |
| OrcaRouter | Skipped | [No paid fallback on free routes](https://docs.orcarouter.ai/routing/free-models); exact live lineup, limits and account eligibility not verified. |
| Coze | Skipped | [30 free API calls](https://www.coze.com/open/docs/developer_guides/coze_api_overview), no recurring API reset established. |
| Qiniu | Skipped | [Conatus campaign](https://www.qiniu.com/ai/free-models/conatus-2026) ends Dec 31, 2026 Beijing time; time-limited event, not recurring. |
