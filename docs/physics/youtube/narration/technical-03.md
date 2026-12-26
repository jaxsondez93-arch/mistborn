## One link is not the whole story
Illustration: modes
On screen: One target per link | Shared player response | Separate target responses

We have looked at a single target, but the live model can hold a Push link and a Pull link at the same time. That does not mean one magical force gets copied onto everything. Each valid link has its own signed direction, target, distance, resistance, speed fade, and row limit. The target receives the impulse along its own axis. The player receives the opposite impulse for each row, so the player's response is shared: both rows act on the same body. The targets remain distinct bodies with distinct masses, velocities, and supports. A result for one isolated pair cannot be added up as if it predicts two targets independently. Once links coexist, each changes the player's motion relative to the other target, and the solver resolves the combined constraints.

## The recoil ledger has more than two entries
Illustration: evidence
On screen: Equal row impulses | Opposite player recoil | External support still matters

For one row, action and reaction are equal and opposite in linear impulse. With two targets, the player receives both opposite row impulses, while each target receives only its own. That statement describes authored impulses, not the whole world's momentum change. A floor can push, a fixed anchor can carry a reaction, and other bodies can collide; those external effects cross the boundary of a selected player-and-target system. We must say what belongs inside the boundary before writing a momentum ledger. In a free isolated two-body test, the pair's linear momentum change from the row cancels. In a supported scene, a floor or anchor is outside that pair unless explicitly included. A reconstructed missing reaction is an estimate, not independent evidence of closure.

## A flare changes the request
Illustration: force
On screen: Flare multiplier one point seven five | Resistance halved in one tier | Not a calibrated material law

Flare changes the live force request with a multiplier of one point seven five. It also halves resistance, but only in the inclusive resistance tier from zero point five through zero point eight. That conditional matters: it is not a universal half-resistance button. The underlying request still depends on distance, the smooth fade from twenty-four to thirty metres, and other model terms. The flare multiplier does not itself guarantee that the solver delivers one point seven five times as much impulse. Speed limiting, reserve, contact, and multiple active links can alter what happens after the request. The tier edges are authored gameplay settings, not measurements of real materials or a statement of canonical physics. We can describe what the code requests; a separate controlled experiment is needed to establish a response.

## Reserves belong to pools
Illustration: fuel
On screen: Push and Pull pools are independent | Shared recoil is not shared fuel | Invalid links do not burn

Push and Pull have independent reserves. They still share the player's body, but spending one pool does not automatically spend the other. Each valid link's row is limited by the reserve assigned to that action. In the live sandbox, the ordinary burn rate is eight units per second, while a flare normally costs twenty-four units per second. When neither link is valid, each pool can have its own idle sight drain of zero point one units per second. Those rates are simulation-time rules. They do not establish a physical energy cost, and reserve units are not joules. This distinction matters in a dual-target scene: one link may run out while the other continues. A future test should prove that behavior under fixed conditions, rather than inferring it from a visual effect or a single-target run.

## The final part of a tick counts
Illustration: fuel
On screen: Five milliseconds funded | One tick exactly is valid | Commands precede integration

A tick is not an indivisible fuel charge. At a positive burn rate, the funded duration is the smaller of the engine step and reserve divided by burn rate. If the reserve is exactly enough for one complete tick, that whole tick is authorized before the pool reaches zero. This prevents a rounding or boundary check from discarding the last usable interval. At one hundred newtons, five milliseconds corresponds to one half newton-second of authored impulse. This is a command-side calculation: force multiplied by authorized time. It tells us what was asked of the physics engine, not what a moving or contacting body ultimately received. The order of events is important. The command is logged before Jolt integrates the step; the state afterwards is a separate observation with its own possible contact and external influences.

## Same interval at two rates
Illustration: clock
On screen: Eight point three three three milliseconds | One hundred twenty and two hundred forty hertz | Compare equal time

The saved runtime trace compares a common window of eight point three three three milliseconds at one hundred twenty and two hundred forty hertz. In the five-millisecond case, both rates authorize five milliseconds and record about zero point five newton-seconds along world positive X, then leave the reserve at zero. At one hundred twenty hertz that funding happens in one update. At two hundred forty hertz it is split across a full four point one six seven millisecond update and the remaining zero point eight three three milliseconds. This is an apples-to-apples elapsed-time comparison, not an equal-number-of-ticks comparison. The small printed floating-point differences are numerical representation, not a measured uncertainty bound. The test demonstrates the command schedule for this fixture and interval only.

## Exactly one tick is a separate edge case
Illustration: fuel
On screen: One tick of reserve | Full step authorized | Then empty

The trace also gives each run exactly one tick's worth of reserve. At one hundred twenty hertz, that is eight point three three three milliseconds and approximately zero point eight three three newton-seconds. At two hundred forty hertz, it is four point one six seven milliseconds and approximately zero point four one seven newton-seconds. Each full first update is authorized, the pool then reaches zero, and a later update has no burn time or authored impulse. This addresses a boundary case that the five-millisecond comparison alone could miss. The recorded phase explicitly says world positive X impulse command before Jolt integration. Neither the trace nor this regression measures delivered impulse, collision response, contact stability, or general frame-rate independence. Keep those conclusions narrow, even when the test passes.

## Hover asks for velocity control
Illustration: hover
On screen: Damps vertical velocity | No preferred height | Force limits can interfere

The hover controller is a vertical-velocity damper, not a height hold. It asks for upward force equal to mass times gravity minus a damping term proportional to vertical velocity, with the result clamped so it does not pull downward. In the authored law, the damping coefficient is eighty-five kilograms per second. If the body is moving upward, the requested force can be less; if it is moving down, the request can be greater. At zero vertical speed, the nominal request balances weight. But there is no target altitude or height-error term. A body can settle at a different height and still satisfy the velocity goal. Clipping, unavailable links, anchor eligibility, or contact can prevent the controller from achieving it. Hover recovery still needs its own matched, measured test.

## A local clock is not global slow motion
Illustration: clock
On screen: Observer bubble is local | Atium scales the engine | Different clocks, different claims

There are two clock ideas here, and they must not be collapsed into one. The group observer sphere uses an eight-times local modal clock inside a moving radius of zero point six five metres. Membership is sampled once per step. This is an observer and signal model: it changes local elapsed-time or acoustic interpretation, not the rigid-body clock, active magic, or contact mechanics. Atium is different. It scales the global engine time to zero point four five of its prior value for one point one wall seconds, with a four-second activation cooldown. That shortens physics steps and simulation-time burn drain. It does not directly rewrite velocity, mass, or inertia. The observer's clock output and global engine scaling need different evidence and different explanations.

## Reference clocks and mass
Illustration: clock
On screen: State the reference clock | State the frame | Mass rules are reference-only

Any timing claim needs a reference. For the observer sphere, a prescribed path can be compared against elapsed local time computed from total duration, the interior rate, and time inside. That is an independent prediction for the observer model, not proof that a body physically sped up. For Atium, distinguish wall time from scaled simulation time before comparing fuel drain or a contact interval. Also name the coordinate frame for momentum and velocity. A separate Python reference experiment has an Iron mass transition that preserves momentum in a selected moving frame; in a moving frame its formula entails a world impulse. The live Ironpull does not change mass. Mixing that reference-only rule into a live gameplay explanation would be a category error, not an approximation.

## The biggest open risk is contact
Illustration: contact
On screen: Floor reports are estimates | Keep failed traces | A passing free test is narrow

The main unresolved physical risk is contact, especially the transition between sticking, sliding, and lift-off. A reported floor flag or normal is solver evidence, not a direct measurement of an exact impact time or a fully known contact impulse. The existing low-speed corner run has sampled overlap, and the five-coin pile failure remains on record. Those failures are not erased by a free-air coin check or by a passing fuel regression. A trace of pose and velocity is directly observed from the simulation, but it is not independent physical ground truth. Contact impulse reconstructed from a momentum balance has the limitations of every input and cannot independently verify the same balance. We need controlled support loads, explicit boundaries, signed clearances, and separately labeled solver estimates.

## Then test the recoil couple
Illustration: torque
On screen: Chest-to-center geometry | Possible angular couple | Decision still open

The next design question is whether the live chest-to-target force geometry should produce its current angular couple. The player's recoil is applied centrally, while the target force uses a chest-height point. Equal and opposite linear impulses can therefore have a nonzero angular impulse about a fixed world origin. That may be an intentional gameplay model, but it should be named and demonstrated rather than mistaken for a solver artifact. A clean comparison would use the same free-pair conditions, first with the current chest-origin geometry and then with a center-of-mass-to-center-of-mass line. Record pose and twist, preserve the authored impulse stream, and state the boundary and reference frame. Do not claim the existing recoil observation proves a general rotational law or a rotation-lock reaction.

## Other risks stay prioritized, not hidden
Illustration: roadmap
On screen: Dual links and hover next | Bubble crossing later | Optional realism needs a player reason

After contact and the recoil decision, test simultaneous links, hover nudges, and observer crossings with Atium disabled. For dual links, make one pool deplete and confirm whether the surviving link continues as intended. For hover, measure vertical-speed response, not return to a chosen altitude. For a bubble crossing, hold force and contacts fixed and ask whether observer membership adds any mechanical kick; the intended answer is no. Optional compliance, material sounds, wind, water, thermal effects, or richer rendering should wait until a player-facing route, cue, or decision depends on them. More detailed simulation is not automatically more accurate. These priorities follow the roadmap because they address risks that could change motion or the interpretation of evidence. They are proposed tests, not results already demonstrated.

## Preserve the evidence bundle
Illustration: evidence
On screen: PDF and editable source | Diagrams and silent clips | Traces remain primary

The physics bundle pairs a mechanics PDF with its editable Typst source, and a validation PDF with its source. It includes diagrams for the recoil geometry, depletion schedule, and archived coin traces. Two silent clips animate the fuel schedule and free launch versus floor contact. They are evidence diagrams, not gameplay footage, not solver substep visualizations, and not independent data. The saved depletion log captures both rates, reserve before and after, authorized burn time, authored world-X impulse, and the exact-tick case. The coin media uses a short excerpt of recorded samples; original full-run results and failures remain in the test log and ledger. A rebuilt picture should never replace its source trace or conceal the settings that produced it.

## Reproduce before you narrate
Illustration: tools
On screen: Run both rates | Keep settings and failures | Report scope and uncertainty

Reproduction starts from the repository root with the documented headless Godot command, run at one hundred twenty and then two hundred forty hertz. Keep the project and engine version, command, fixture settings, output log, and any warnings together. The saved traces are available, so a video editor should use them rather than inventing a smoother trajectory. The media builder consumes that log and a coin CSV excerpt; it does not run Godot. Its documented dependencies include Typst, Pillow, FFmpeg with VP nine support, ImageMagick, and Fontconfig. If source archives are unavailable, say so rather than implying a full re-extraction happened. Preserve failed or inconclusive records. Precision printed in a JSON field does not establish accuracy, and unknown uncertainty must remain unknown.

## Make claims with evidence labels
Illustration: evidence
On screen: State samples are not ground truth | Solver values are estimates | Predictions stay independent

For every number, identify whether it is directly observed, solver-reported, reconstructed, or theoretical. Pose and velocity are sampled state. A contact flag is a solver report and should be called an estimate. A momentum change or energy value reconstructed from samples inherits their limitations. An independent prediction must come from the declared model and inputs, not a value tuned to match the output. Before comparing, define the system boundary, initial state, reference frame, time interval, and tolerance. Include external impulses where they cross the boundary. Energy accounting should distinguish work, transfer, dissipation, and numerical error; kinetic energy conservation is not a valid demand in driven or inelastic contact. Conclusions should be labeled demonstrated, estimated, or unverified and scoped to this setup.

## Assemble the video without generative evidence
Illustration: tools
On screen: Capture the real application | Animate recorded data | Label every reconstruction

A short accurate production shortlist: first capture the actual sandbox through its ordinary interface, with the setup and controls visible, and do not stage hidden state. Next, use the saved trace and the published diagrams to build simple overlays in a normal editor or an original vector-graphics workflow. Keep axes, units, elapsed time, and the observed versus predicted distinction on screen. If a shot needs motion between recorded samples, label it as interpolation or avoid it; never present invented frames as solver output. Record narration and restrained sound separately, with licensed or self-created elements only. Use screen capture for the application and data animation for the measured chart; neither generated video imagery nor a generative voice is needed to make the evidence persuasive. Review the final cut against the trace, captions, and asset permissions.

## Publication status stays honest
Illustration: roadmap
On screen: Drafts are not posts | No game upload | No video upload

Community feedback drafts exist for Reddit and the seventeenth shard, with policy and preflight reminders. They are drafts, not posts. No claim is made that either community has received or approved anything. The prototype is not published as a game, and these videos have not been uploaded. Local PDFs, diagrams, traces, and silent clips are a project bundle, not a public release. Before sharing beyond the repository, check current community rules, asset permissions, and rights-holder requirements; use an authorized account and verify a live post URL before describing anything as posted. Do not turn an intended next step into a completed achievement in narration, metadata, a thumbnail, or a social caption. Unofficial inspiration is not endorsement or a license.

## Part two: controlled support tests
Illustration: roadmap
On screen: Fix the boundary first | Separate stick, slide, lift | Publish failures with results

Part two will begin with a frozen initial state, a declared system boundary, and independent acceptance criteria. We will compare the same elapsed intervals at both tick rates. First comes a simple support fixture with known geometry and load, then separate no-Push, held-Push, sticking, sliding, and lift-off cases. We will record sampled motion and signed clearance, authored impulses, and Jolt contact estimates in separate streams. External support impulses will be accounted for independently where possible, and an inferred residual will not be treated as proof of closure. We will retain failures and inconclusive outcomes, then revisit dual links, hover, and observer crossings only after the support protocol is trustworthy. The aim is not to claim perfect physics. It is to learn exactly what this prototype demonstrates, what it estimates, and what remains unverified.