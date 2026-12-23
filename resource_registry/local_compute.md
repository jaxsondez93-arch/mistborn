# Local compute

Live read-only snapshot 2026-12-23T04:34:55Z: Intel i7-7500U, four logical CPUs, 16,222,952 kB total RAM and 11,114,604 kB available at probe time; 475G filesystem with 136G available. Native Godot identified Intel HD 620 and Mesa GL compatibility. Godot 4.8 stable, Python 3.15.2; Free Code is isolated in its own uv Python 3.13 environment. Podman executable exists, Docker not on PATH; no containers started.

Ollama catalog on loopback: `llama3.2:3b`, `llama3.2:1b`, `qwen2.5-coder:7b`, `gpt-oss:20b`, `deepseek-v4-flash:cloud`. Catalog availability does not prove current inference. The cloud entry is not local. LM Studio loopback probe refused connection. `systemctl --user is-active godot-local-workers.service` returned active; this audit did not load a model or start any provider worker.

Safe operating envelope: one Godot, renderer, or local model job at a time, historical overload treated as real. Smoke tests use scoped headless runs; a necessary native snapshot uses a short low-FPS replay. Never interpret a headless tick time as rendered FPS. Pi/iMac capacity is unverified and not scheduled by this registry.
