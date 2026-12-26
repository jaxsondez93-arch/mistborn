## A small force, a big question
Illustration: intro
On screen: A live sandbox | Authored rules | Not a material claim

Imagine a coin on a table, and a person asking an invisible hand to push it. The interesting question is not merely whether the coin moves. We want to know what the program asked for, what the physics solver reported, and what motion was actually recorded. Those are different kinds of evidence.

This is part one of a series about a small Godot and Jolt prototype. It is an unofficial game experiment, not a claim about real metals or a translation of a story. Today we will follow one force request from its setup through motion, contact, fuel, and a few careful checks. The goal is not to make every result sound certain. It is to show where certainty stops.

## Two bodies, one request
Illustration: modes
On screen: Player and target | Push or Pull | Equal authored recoil

In the live sandbox, a player can Push or Pull a target. The program first chooses a direction from the player and target positions, with a small offset near the player's chest. It then computes a requested force. Greater distance weakens that request, and resistance can weaken it too. Flare changes the request and, in one defined resistance tier, reduces resistance.

The request is an authored gameplay rule. It is not a measured force from a real metal. And it is not automatically the force the solver delivers. The program also applies an opposite recoil request to the player. In the live setup that recoil is applied at the player's center, while the target-side request uses the chest-to-target geometry. The two force directions oppose each other, but the application points need not sit on one shared line.

## What the evidence can say
Illustration: evidence
On screen: State is sampled | Solver reports are estimates | Reconstructions keep their limits

Four labels keep the evidence straight. A is sampled state, like position or velocity at a particular time. It tells us what the simulation recorded, not independent truth about nature. B is a solver report, such as a contact flag or normal, and remains an estimate. C is reconstructed from recorded evidence, such as a force command over a time step. D is a prediction from declared inputs and a model, not fitted to the result under test.

A printed number does not tell us its accuracy. Record units, frame, sample time, settings, and uncertainty. If uncertainty is unknown, say so. A balance equation must not be used to prove itself.

## A coin versus an anchor
Illustration: force
On screen: A loose coin can recoil | A bolt can carry load | Support changes the system

Picture pushing a loose coin on a smooth table. The coin can move, and the pusher can recoil. Now bolt a block firmly into the floor and push it sideways. The bolt and floor can carry a reaction, so the block may stay still. The same force request does not imply the same motion, because the constraints and support are different.

A frozen target in a simulation is like a body whose pose is prescribed not to change. A loose target has mass and can respond. A supported target may also have contact forces and friction. Those support forces cross the boundary of a system that includes only the target and player. If we draw a wider boundary around the floor or bolt as well, the ledger changes. That is why naming the system matters before saying momentum is conserved or lost.

## A floor is not a bolt
Illustration: contact
On screen: Floor pushes, not pulls | Contact flags are reports | Overlap is not a full diagnosis

The floor has a different job from a bolt. It can push upward on a body that presses into it; ordinary floor contact cannot pull a body down to keep it attached. Friction can resist sliding, but the amount depends on the contact model and load. A body may stick, slip, lift, or collide. Those are separate outcomes to test.

In the archived high-speed coin fixture, the solver's first floor-contact reports occurred at about eighty-three and seventy-nine milliseconds for two tick rates. Those are reported sample times, not exact impact times. In a tougher low-speed, low-force corner, the recorded coin centers ended inside the nominal resting geometry. Both runs failed. That overlap does not tell us whether the cause was tunneling, a particular impulse, or another contact detail. The failure stays on record; it is not a successful floor model.

## A kick is not a speed limit
Illustration: launch
On screen: Impulse changes momentum | Speed depends on mass | Solver handles contact

A useful everyday image for an impulse is a brief kick. A short shove can change momentum, but the resulting speed depends on the body's mass and what else constrains it. In the prototype, a row uses relative point speed along the chosen push direction. As that predicted speed approaches its authored limit, the row fades its own impulse ceiling.

That is not a universal speed governor and not a brake that guarantees a final speed. It is a limiter on one authored impulse request for that step. The Jolt solver still handles actual contact, friction, and pose correction. A large body and a tiny coin can therefore react very differently to a similar request. Also, if several links act on the player, they share the player's response; a one-link calculation is not a complete prediction of a multi-link situation.

## The arm makes a difference
Illustration: anchors
On screen: Direction sets the kick | Offset sets the turning effect | Center recoil is separate

A push through an object's center tends to change its straight-line motion. A push at the rim also tends to turn it. Think of closing a door: pushing near the handle turns it readily, while pushing close to the hinge is much less effective. The distance and direction from the center to the contact point form the lever arm.

For a target, the live request uses a small rotated target offset, at most one centimeter, along with the player's chest offset. But the player's recoil is central, at its center. So the pair of authored impulses can be equal and opposite without acting along the same line. That geometry can produce a turning effect in the combined system. It is an important distinction from a clean rim-push experiment, which would deliberately apply a known impulse at a known offset to see whether the predicted spin appears.

## Central push, rim push, and a couple
Illustration: torque
On screen: Center push: mostly translation | Rim push: translation plus turn | Offset pair can make a couple

Imagine pushing a book straight through its middle: the obvious effect is translation. Now push its edge sideways: the book can translate and rotate. For a fixed impulse, turning effect grows with the perpendicular distance from the center. The direction matters too; an offset parallel to the push does not create the same turning effect as a perpendicular offset.

A couple is a pair of opposite forces whose lines do not coincide. Straight-line impulses can cancel while turning effects do not. The player's central recoil and target's offset request mean equal-and-opposite impulses do not guarantee zero angular effect everywhere. This geometry intuition is not a passed live rim test. We still need a controlled fixture, stated inertia, common time window, and independent prediction.

## What the ledgers include
Illustration: energy
On screen: Momentum needs a boundary | Work follows motion | Loss is not automatically heat

For a free pair, compare the authored kick with the momentum change only after accounting for external impulses over the same interval. If the floor is outside our boundary, its reaction is external. Subtracting known impulses from measured momentum change only estimates the missing term; it does not independently prove closure.

Energy asks something different. A force does work when its application point moves in the force direction. Count gravity as explicit work or as potential change, not both. Contact, friction, guides, and player movement can transfer energy across a boundary. Mechanical energy loss is not measured heat, and driven or inelastic cases need not conserve kinetic energy.

## Hover is not a height lock
Illustration: hover
On screen: Damps vertical speed | No preferred altitude | Links may clip the request

The hover controller is more like a gentle hand trying to reduce vertical speed than a crane holding a marked height. Its upward force request depends on mass, gravity, and vertical velocity. If the player is moving upward, the controller asks for less upward force; if moving downward, it asks for more, within what the available links can provide. The goal is to damp vertical motion.

There is no target-height term in this rule. So stopping at a different altitude is not a failure. Horizontal motion is not actively damped by this law either. If a link is unavailable or the requested force clips at its limit, the controller may not reach its ideal vertical goal. We should test velocity decay with the delivered force and selected links recorded, rather than judging success by whether the character hovers at a favorite height.

## Two clocks, two different jobs
Illustration: clock
On screen: Atium scales simulation time | Observer sphere changes local time | Neither means the same thing

The global time effect called Atium changes the engine's overall time scale to forty-five percent for about one-point-one seconds of wall time. It makes physics steps shorter and reduces burn drain per wall-clock second because the simulation is advancing more slowly. It does not directly rewrite velocity, mass, or inertia. A display that extends current velocity forward is only an extrapolation; it does not predict later forces or impacts.

The observer sphere is different. It models an eight-times local clock inside a moving sphere about sixty-five centimeters in radius. Membership is sampled once per step. That local clock affects observer or acoustic timing; it does not rescale the rigid-body clock, magic, or contact. It is like a narrator hearing a sound in a different time zone while the room's mechanics continue on their ordinary clock. The two mechanics must not be described as interchangeable slow-motion effects.

## Five milliseconds of fuel
Illustration: fuel
On screen: Fuel can end inside a tick | Corrected time is five milliseconds | Equal steps empty cleanly

Here is a small but important correction. Suppose an isolated fixture requests a constant one hundred newtons, begins with zero-point-zero-four fuel units, and burns eight units per second. The available fuel lasts five milliseconds. At one hundred and twenty hertz, a physics step is about eight-point-three-three milliseconds, so the entire step cannot be funded. At two hundred and forty hertz, each step is about four-point-one-seven milliseconds, so the first step is fully funded and the remaining fuel funds part of the next.

The independent prediction is five milliseconds of authorized force time, or a half newton-second authored impulse, at either rate. The post-fix regression records those same totals and empties the pool. With exactly one step's worth of fuel instead, each rate funds that full step and then reaches zero. This verifies the authored command budget in that isolated fixture. It does not prove Jolt delivered that impulse to a body, and it says nothing about contact, because those were excluded from the fixture.

## Why compare at a common time?
Illustration: checks
On screen: Match elapsed time | Keep sample phases clear | Preserve failures and settings

Suppose one simulation runs at one hundred and twenty steps per second and another at two hundred and forty. Comparing each after one step compares different amounts of time. It is like comparing runners after strides of different durations. Compare at the same elapsed time, preserve settings, and note whether a sample is before or after a step.

A shorter step may split an event across more updates, but that alone does not establish better physical accuracy. Keep state samples, solver reports, reconstructions, and predictions separate. Record the system boundary, initial conditions, frame, units, interval, and tolerance. If a run fails or remains inconclusive, keep that result; do not adjust criteria until it passes.

## What is ready, and what comes next
Illustration: roadmap
On screen: Live rules are inspectable | Fuel correction is tested | Contact and torque remain open

What is ready today is a live force-request path with recoil, resistance, a speed-related impulse fade, and fuel-limited authored impulse. There is also a regression for the corrected depletion timing, plus archived contact traces that keep the failure visible. Separate reference models and older benchmarks exist, but they are not the live Jolt sandbox and should not be blended into one claim.

What comes next is more controlled testing: a bolted or frozen anchor versus a body supported only by a floor; sticking, sliding, and lifting as distinct outcomes; a deliberate rim impulse with predicted spin; hover velocity decay; and observer-sphere crossings under matched conditions. We also need to decide whether the live chest-to-center angular couple is intentional before adding richer behavior. These are proposals, not results. No game release or public post is being claimed here. The useful achievement is a clearer experiment: one where the request, solver estimate, observed motion, and independent prediction can each be checked without pretending they are the same thing.
