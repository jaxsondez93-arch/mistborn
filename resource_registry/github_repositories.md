# Repository and library inventory

2026-12-23 UTC: `gh auth status --active --hostname github.com` accepted an existing principal. The authorized repository list, filtered to names containing Mistborn or Ashwalker, returned no matches. This does not rule out differently named repos or other principals. No private repo was uploaded, fetched, or changed remotely. Local `~/Projects/mistborn` had branch `main` and no configured remote. Exact block checkpoint `ace5c08218`; concurrent tooling and observations `ecab9091d0`.

| Candidate | Provenance and compatibility | Decision |
|---|---|---|
| Built-in Godot Jolt | [Godot integration guide](https://github.com/godotengine/godot-docs/blob/master/tutorials/physics/using_jolt_physics.rst), [upstream MIT license](https://github.com/jrouwe/JoltPhysics/blob/master/LICENSE). Built into Godot since 4.4; this workstation runs 4.8 stable. | Keep existing engine module. Isolated native `RigidBody3D.apply_central_impulse` test passed in `tools/verify_public_impulse.gd`; its direct-state APIs also produced two-coin velocity/contact diagnostics. Contact impulses are estimates, not a replacement for a measured solver constraint impulse. |
| Standalone godot-jolt extension | [Godot Jolt README](https://github.com/godot-jolt/godot-jolt#readme), [MIT license](https://github.com/godot-jolt/godot-jolt/blob/master/LICENSE.txt). README lists 4.3–4.6 support; maintenance mode. | Reject for 4.8. No missing extension-only joint feature in this milestone; no compatibility installation or dependency change. |

No external code was copied. The reusable parts here are engine capabilities and documented limitations, not a new runtime dependency.
