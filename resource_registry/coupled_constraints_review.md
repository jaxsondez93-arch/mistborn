# Coupled constraints resource check

## Account and provider evidence

- Sam and Jaxson: authorized Gemini web sessions, visible identities and editable composers rechecked. No visible evidence establishing a specific eligible no-additional-cost model/plan or credit behavior. Google's [usage documentation](https://support.google.com/gemini/answer/16275805?hl=en) distinguishes no-plan allowances and paid AI credits; it does not establish either principal's current route. No submission, report, or blind comparison. Separate sessions would not by themselves prove different model families.
- Klaid: prior visible identity verified; Gemini redirected to a page without an editable composer. Not retried. No separately authorized free AI route tied to this principal was established. No permissions or settings changed.
- Groq, Cerebras, Hugging Face and OpenRouter: published offerings, but no verified account/model/free allocation. GitHub metadata authorization does not establish GitHub Models inference entitlement. No tests on those routes. See `ai_providers.md` for provider documentation and authorization gaps.
- Kilo: anonymous `recursive/flint-v1.1:free`; prior zero-price catalog and functional sentinel, per-IP quota with remaining count unknown. A new public constraints task timed out after 25.002 s with zero response bytes. No retry, no answer to grade, no principal assigned, no paid fallback.
- Free Code: anonymous `qwen3-8b` (catalog label Qwen4 35B), listed as free tier immediately before the test. Ran with fresh temporary home/workspace and provider keys unset, `ask --no-mcp --max-steps 1 --model qwen3-8b --print`, on a public problem; 6.34 s for discovery and inference. Functional response, **correctness test failed**. Exact prompt, raw response, and UTC timestamp: `~/.local/state/mistborn/resource-check.Q3bG6L6W/`. Remaining anonymous quota not observed. No paid calls.

## Independent arithmetic and source comparison

For a 2 kg central body and two 1 kg targets along +x with candidate impulses 1 and 2 N·s, shared player recoil contributes (1+2)/2 = 1.5 m/s to each separation rate. The increments are 2.5 and 3.5 m/s, so the uniform scale for headrooms of 2 m/s is 4/7. Free Code instead treated the impulses as opposite between targets, used the wrong effective mass, and reported independent scales. It did not verify the derivation.

- [Catto, Modeling and Solving Constraints (GDC 2009)](https://box2d.org/files/ErinCatto_ModelingAndSolvingConstraints_GDC2009.pdf), velocity constraints and Jacobians: central body coupling enters through the shared inverse mass. A directional contact velocity row can also contain angular terms.
- [Jolt response estimator source](https://github.com/jrouwe/JoltPhysics/blob/master/Jolt/Physics/Collision/EstimateCollisionResponse.cpp) (MIT SPDX) iterates accumulated normal and friction impulses, limits tangent impulse from normal load, and updates linear and angular velocities. It solves a different problem than uniform scaling of prescribed gameplay impulses.
- [Jolt estimator test](https://github.com/jrouwe/JoltPhysics/blob/master/UnitTests/Physics/EstimateCollisionResponseTest.cpp) (MIT SPDX) checks predicted against actual linear/angular velocities for varied motion types, friction, restitution, inertia scale and surface motion. Read, not executed. Reuse the prediction-versus-engine testing pattern, not the estimator as proof of the gameplay clamp design.
- [Jolt architecture documentation](https://github.com/jrouwe/JoltPhysics/blob/master/Docs/Architecture.md), body types, allowed degrees of freedom and material combination: projected/contact mobility is distinct from free translation. No integration attempted.

No production changes, settings changes, baseline or trace changes. Sam/Jaxson sealed synthesis remains blocked by missing permitted-cost evidence and consequently missing reports.
