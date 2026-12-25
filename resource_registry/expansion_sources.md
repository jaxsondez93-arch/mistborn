# Resource expansion evidence: bounded candidates, not authorization

Snapshot: 2026-12-22. Public pages establish published terms/features only. They do **not** prove that any particular account, principal, project, model, or request is eligible, has quota/credits, or will incur no charge. Do not authenticate, change settings, or call inference based on this inventory. No inference or service test was run for this research.

## Google Gemini API / AI Studio

**Primary evidence**

- [Gemini API Additional Terms of Service](https://aistudio.google.com/docs/terms?hl=en) (effective March 23, 2026): distinguishes Unpaid Services (including AI Studio direct interaction and unpaid API quota) from Paid Services. Unpaid inputs and responses may be used to improve/develop Google products and machine-learning technologies; human reviewers may read/annotate/process them. Terms say not to submit sensitive, confidential, or personal information to unpaid services. Paid prompts/responses are not used for product improvement, but are logged for a limited period for safety/security/legal purposes.
- The same terms say AI Studio access is a Paid Service even when offered free if the accessing account has a Cloud Project with active Cloud Billing or is a Workspace enterprise account. Gemini API is Paid only when accessed through a Cloud Project associated with an active billing account. Thus a displayed $0/free label is not enough to infer service classification or data terms for an actual route.
- [Gemini Developer API pricing](https://aistudio.google.com/docs/pricing): advertises limited model access and free input/output tokens on Free tier, and explicitly lists models unavailable on Free tier. Pricing/model availability are public catalog facts, not the selected project's billing association, eligibility, remaining limits, or a no-charge guarantee.

**Fit**: possible hosted text/reasoning comparison candidate, but only after authorized principal and exact model/project tier are independently established. Not a replacement for deterministic local physics or its engine oracle. Unpaid terms make it unsuitable for private/confidential or account-sensitive material; restrict any future prompt to authorized public data. No account settings or credentials were inspected.

## Hugging Face Inference Providers

**Primary evidence**

- [Pricing and Billing](https://huggingface.co/docs/inference-providers/pricing): Free Users have no included monthly credits; extra use requires purchased credits. PRO and Team/Enterprise receive $2 monthly general-purpose compute credits, automatically applied before pay-as-you-go; those credits are shared across applicable compute services. Published pricing does not establish that a specific user has the subscription/credits or that no paid usage can occur.
- [Providers](https://huggingface.co/docs/inference-providers/providers): language-model requests go through OpenRouter, which routes each request to a serving provider; provider-specific suffixes can pin a provider. Therefore “Hugging Face” alone does not identify the serving party or data policy. The page lists providers/privacy-policy links and says provider selection is available.

**Fit**: candidate pinned-model comparison only if permitted principal, exact model + provider, applicable provider terms/privacy, and billing/credits are confirmed first. Not an independent “Hugging Face model” route by default; routed language inference may be OpenRouter/provider mediated. Not a substitute for local rigid-body behavior, and no inference/authentication was attempted.

## Rigid-body reference: Jolt Physics

- [Jolt repository and project overview](https://github.com/jrouwe/JoltPhysics): C++ rigid-body and collision-detection library intended for games/VR. It describes rigid bodies, constraints, collision detection, and approximations for game/VR use.
- [Jolt LICENSE](https://github.com/jrouwe/JoltPhysics/blob/master/LICENSE): MIT permission with copyright/permission notice inclusion and standard warranty/liability disclaimer. This is a permissive license for the Jolt code, not a license to external assets/dependencies or a mandate to integrate it.
- [EstimateCollisionResponse.cpp](https://github.com/jrouwe/JoltPhysics/blob/master/Jolt/Physics/Collision/EstimateCollisionResponse.cpp): estimator forms contact constraints using inverse masses/inertias and contact arms, includes restitution, iteratively solves normal contact and friction, limits friction impulse by accumulated normal impulse, and estimates linear/angular velocity. This is a contact-response estimator, not a generic prescribed-impulse clamp.
- [EstimateCollisionResponseTest.cpp](https://github.com/jrouwe/JoltPhysics/blob/master/UnitTests/Physics/EstimateCollisionResponseTest.cpp): varies motion type, restitution, friction, contact position, angular velocity, inverse-mass scale, and surface velocities; compares predicted linear/angular velocities to simulated results. Source inspected only; test not run.
- **Public university lecture notes/paper**: [Erin Catto, “Modeling and Solving Constraints,” GDC 2009 PDF](https://box2d.org/files/ErinCatto_ModelingAndSolvingConstraints_GDC2009.pdf). Constraint velocity is expressed as $C=Jv$ and constraint force as $F_c=J^T\lambda$; contact uses inequality/non-penetration constraints. This gives useful conceptual grounding for shared-body coupling through constraint Jacobians, but is a lecture paper, not a Jolt specification or an implementation proof.

**Fit versus existing Jolt/local approach**: use Jolt source/test and Catto notes as reference material for contact coupling, angular effects, friction/restitution, and prediction-vs-simulation validation. The assignment’s gameplay rule is uniform scaling of prescribed impulses to satisfy velocity headroom; Jolt’s iterative contact solver computes contact impulses under contact/friction constraints. They are different problems. Preserve the existing protected physics and local deterministic implementation; do not integrate/import Jolt, replace the clamp with the estimator, or treat an engine test as proof of the clamp. Any future validation should remain an isolated analytic/local comparison against explicit independent expected values.

## Additional comparison: Box2D (actually inspected)

- [Box2D `contact_solver.c`](https://github.com/erincatto/box2d/blob/main/src/contact_solver.c): inspected source. Contact preparation combines inverse mass and rotational lever-arm terms to form normal/tangent effective mass; records relative contact-point velocity; warm-start applies normal/tangent impulses to both bodies and angular velocities. This supports shared-body/contact coupling but is an engine contact solver, not uniform scaling of prescribed gameplay impulses.
- [Box2D `test_restitution.c`](https://github.com/erincatto/box2d/blob/main/test/test_restitution.c): inspected test source, not run. Contains head-on two-body restitution sweeps across densities and checks measured relative speed plus momentum error, as well as ground/support and multi-point landing scenarios. This is useful as a pattern for varied analytic scenarios and engine-observed invariants; it does not directly test a shared-body gameplay impulse cap.
- [Box2D LICENSE](https://github.com/erincatto/box2d/blob/main/LICENSE): inspected; MIT, requiring copyright/permission notice inclusion, with standard warranty/liability disclaimer.
- Box2D is 2D. Its source/test are relevant conceptual comparison for contact Jacobians/effective mass and validation, not evidence to change the local 3D gameplay clamp or integrate an engine. No code was imported or integrated.

## Evidence boundary

Public metadata/documents are discovery evidence only. Actual account eligibility, authorization, model identity, regional/plan restrictions, quota/credit balance, project billing state, provider route, and no-charge proof require separate permitted evidence tied to the exact principal and route. None is established here. No service tests, credentials, or account settings were accessed or changed.
