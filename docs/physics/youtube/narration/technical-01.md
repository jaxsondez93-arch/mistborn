## Before and after contact
Illustration: intro
On screen: First: airborne motion | Then: support and impact | One solver step at a time

Part one starts with a boundary that is easy to blur in a dramatic scene: before contact is not the same experiment as after contact. Before the coin reaches the floor, we can predict the relative motion of two free bodies from their masses and an authored impulse. After the floor joins the system, the engine must also resolve support, friction, collision geometry, and motion through a finite time step. Those are different questions. The first prediction can agree beautifully with the recorded flight and still say nothing decisive about whether the coin sticks, slides, bounces, or passes partly through a floor. We will keep that boundary visible as we follow the force from input to motion.

## What this prototype actually is
Illustration: modes
On screen: Live sandbox: force links | Legacy fixtures: separate laws | Python: reference experiments

This is an unofficial Godot and Jolt prototype, not a model of real metal and not a claim about a fictional world’s canon. Its live sandbox implements a particular gameplay force request and rigid-body response. Legacy benchmark fixtures use other presets and can have different limits or even an uncapped force. Separate Python models explore reference laws such as event-resolved vertical motion and spatial experiments. They are useful for calculations under their own assumptions, but they do not run the live contact solver. When I say “the simulation did this,” I mean a recorded state or engine report from a named fixture, not proof that every version or setup behaves the same way.

## Three kinds of evidence
Illustration: evidence
On screen: A: sampled state | B: solver estimate | C and D: distinct calculations

We need labels because a number can look authoritative while answering the wrong question. A is directly sampled state: time, pose, or velocity. It is what the simulation recorded, not independent physical ground truth. B is a solver-reported diagnostic, such as a contact flag or normal; it is an estimate from the engine, not a measured contact force. C is reconstructed from recorded evidence, for example a pose difference or force integrated over a step. D is an independent theoretical prediction made from declared inputs and assumptions, without fitting it to the result. A, B, C, and D can be compared, but they are not interchangeable. Printed decimal places show formatting, not accuracy; uncertainty is unknown unless it was independently established.

## Actual modes, not implied powers
Illustration: modes
On screen: Push and Pull: live links | Flare: live multiplier | Other powers: reference only

In the live force path we are discussing, the implemented actions are Push and Pull links, with a Flare modifier. The link asks for a force on a selected target and an opposite player recoil. Flare changes the request and resistance rule. Hover is a separate controller discussed in its own context; it is not an invisible part of every Push. Atium changes the global engine time scale rather than directly changing mass or velocity. The observer sphere changes a local modal clock and signal behavior, not rigid-body time. Reference-only Iron mass transition, drag, thermal or optical experiments are not live metal actions here. Saying so is not a limitation to hide; it is how we keep a feature demo from turning into a claim about code that is not running.

## Aim and application point
Illustration: force
On screen: Aim uses target centers | Force uses chest-to-target vector | Room frame: plus Y up

The room frame uses positive Y upward. Target selection aims at target centers, but the force geometry is slightly different: the player’s application reference is shifted upward by a chest offset of zero point four five metres, and the target arm is rotated with the body. That arm is capped at one centimetre. In words, the direction vector runs from the player’s chest reference to the target’s application point, not simply from center to center. The target receives its signed kick along that direction, while the player receives the opposite impulse at the player center. Because those two application locations do not lie on one common line, the pair can have an angular effect about the world origin even though the linear impulses cancel. That is geometry, not a mysterious extra spin control.

## Distance fade has a shaped edge
Illustration: force
On screen: Full distance factor through 24 m | Smooth fade from 24 to 30 m | Zero at 30 m

The uncapped base request is four thousand five hundred newtons, multiplied by a distance factor. A three-metre scale appears as three divided by distance plus three, and that ratio is squared. Then a smooth fade begins at twenty-four metres and reaches zero at thirty. To see why “smooth” matters, let the fade coordinate rise from zero to one across those six metres. The curve is three times the coordinate squared minus two times its cube. At the midpoint, the coordinate is one half, so the fade is one half. The inverse-square-like factor at twenty-seven metres is three over thirty, squared, or one hundredth. The combined distance factor there is one two-hundredth, before resistance and other modifiers. At thirty metres the request is zero, regardless of a dramatic pose.

## Targeting and validity
Illustration: force
On screen: Select a target, then build geometry | Invalid links do not deliver | Distance is not a contact test

Targeting decides which body a link addresses; it does not establish that the target is touching anything or that a resulting force will be fully delivered. The live request uses the selected target’s current position and rotated arm, then computes the distance fade. A valid link and a positive burn rate are also required for a funded impulse. A target can be distant and still be a valid target while the fade makes its request tiny; conversely, the line of sight or selection rules can invalidate a link before force calculation. Do not infer contact from a target highlight, and do not infer successful motion from an authored command. Later, when floor support matters, we will treat solver contact reports as estimates and preserve the sampled body trajectory as a different stream of evidence.

## Push and Pull are signed
Illustration: force
On screen: Push points along the target axis | Pull points against it | Recoil is opposite

The direction sign is the cleanest way to distinguish Push from Pull. Define the unit axis from the player’s application reference toward the target. Push uses that axis; Pull uses its negative. The target receives force along the signed axis and the player gets the opposite linear impulse. In the simple vertical example, with the target above, Push drives it upward and recoils the player downward. Pull reverses both directions. “Opposite” means opposite impulse vectors, not necessarily opposite visible trajectories: gravity, other links, support, and existing velocity can all affect the later motion. With multiple links, player response is shared. We should never look at one target moving and assume the recoil or the other target obeyed the same isolated two-body calculation.

## Force is not an impulse
Illustration: launch
On screen: Force: newtons | Impulse: newton-seconds | A tick integrates a finite command

A force is measured in newtons. An impulse is measured in newton-seconds and changes momentum. In an ideal isolated instant, impulse equals momentum change; in the running sandbox, the code authors a bounded impulse for a physics step and Jolt then advances the bodies. The requested force is not automatically the force that makes it through every limit. The row can be capped by a speed-fade rule, a force ceiling, and available fuel time. If the step lasts h seconds and a constant force F is authorized for the full step, the authored impulse is F times h. If fuel runs out partway through, it is F times the funded portion instead. Keep “requested,” “authored,” and “delivered by the solver” separate; the last is not established by reading the first two.

## A free-pair prediction
Illustration: launch
On screen: Player: 70 kg | Coin: 5 g | Relative speed target: 8 m/s

Here is a calculation we can make before contact. Use a seventy-kilogram player and a five-gram coin, both initially at rest in the relevant direction. Five grams is zero point zero zero five kilograms. For a free pair with a central player recoil and no target rotation contribution, an impulse magnitude J changes relative speed by J times the sum of the two inverse masses. The player’s inverse mass is one over seventy, about zero point zero one four two nine per kilogram. The coin’s is one over zero point zero zero five, or two hundred per kilogram. Their sum is about two hundred point zero one four three per kilogram. To make eight metres per second, divide eight by that sum. The independent prediction is about zero point zero three nine nine nine seven newton-seconds.

## Check the arithmetic before trusting a trace
Illustration: launch
On screen: 8 ÷ (1/70 + 1/0.005) | J ≈ 0.039997 N·s | Prediction, not a measurement

Read the calculation slowly: eight metres per second divided by inverse seventy kilograms plus inverse zero point zero zero five kilograms gives about zero point zero three nine nine nine seven newton-seconds. Multiply that impulse by the coin’s inverse mass, two hundred per kilogram, and the coin’s speed change is about seven point nine nine nine four metres per second in the opposite direction from the player’s kick. The player’s speed change is the same impulse divided by seventy, about zero point zero zero zero five seven one metres per second. The relative change is their sum, eight metres per second. This is D: a prediction from the stated masses and free-pair assumptions. It is not a solver-measured impulse, and it does not include a floor reaction or the live target’s application-arm rotation term.

## First-step forces at two tick rates
Illustration: clock
On screen: 120 Hz: 4.799657 N | 240 Hz: 9.599314 N | Similar impulse, different step

The archived legacy airborne fixture recorded first-step force values of four point seven nine nine six five seven newtons at one hundred twenty hertz and nine point five nine nine three one four newtons at two hundred forty hertz. Those are recorded force values, not independently measured contact forces. A tick at one hundred twenty hertz lasts about eight point three three three milliseconds. At two hundred forty, it lasts about four point one six seven milliseconds. Multiply each recorded force by its step duration: both products are close to zero point zero three nine nine nine seven newton-seconds. The faster run has about twice the force over half the time. That is the expected bookkeeping scale when a per-step impulse target is implemented as force over the step; it does not by itself prove the solver delivered that exact impulse.

## What the live limiter means
Illustration: launch
On screen: Speed fade is relative-point based | Limit: 8 m/s | It is not a world-speed brake

In the live force row, the speed limiter looks at relative speed along the signed target axis. It includes target point velocity from linear and angular motion, and subtracts the player’s velocity. The threshold is eight metres per second. The fade stays full below three quarters of the limit, then follows a smooth curve down to zero at the limit. So a target already moving quickly away along the driven axis can reduce the next authored kick; motion in another direction does not mean the same thing. The calculation uses gravity-predicted free velocities. It is not a general cap on every body’s world speed, and it is not a braking force that reverses a runaway body. Jolt still handles actual friction, support and collision response.

## Inverse effective mass, in plain language
Illustration: launch
On screen: A = 1/mp + 1/mt + rotational term | Larger A: more speed per impulse | Frozen bodies add no inverse mass

For one isolated row, inverse effective mass tells us how much relative point speed changes per unit impulse. Its translational pieces are one over player mass and one over target mass. If the target is pushed away from its center, there is also a rotational contribution: the arm crossed with the axis, dotted through inverse world inertia, crossed with the arm and axis again. The resulting A has units of inverse kilograms. Give the row impulse J and its relative speed change is A times J. A large A means a small impulse changes relative speed a lot; the five-gram coin dominates the free pair. A frozen body contributes no inverse mass or inverse inertia. This compact formula is for one free row. It is not an independent prediction for a supported body with other active links and floor constraints.

## Fuel authorizes part of a tick
Illustration: fuel
On screen: Burn rate: units per second | Funded time: min(step, reserve/rate) | Force × funded time = impulse

Available fuel puts a second time bound on the authored impulse. At a positive burn rate b and reserve R, the funded time is the smaller of the physics step h and R divided by b. The live row’s ceiling is capped force times its speed fade times that funded duration. Normal burn is eight units per second; Flare normally costs twenty-four units per second. With exactly eight units per second times one full tick in the reserve, the row is allowed the whole tick and the pool then reaches zero. A smaller reserve funds only the fraction it can afford. Push and Pull fund their rows independently, although their player recoil contributions share the same body. This calculation caps an authored impulse; it does not subdivide Jolt’s contact step into a separate mini-simulation.

## Fixed dt is part of the experiment
Illustration: clock
On screen: Compare equal elapsed time | Keep initial conditions fixed | Step phase matters near contact

A physics tick is not a decorative setting. It determines the interval over which commands and gravity are applied, and it affects when a sampled state can first report a boundary event. To compare one hundred twenty and two hundred forty hertz fairly, use the same physical time window, same initial positions and velocities, same force settings, and same engine version. Do not compare the same number of ticks, because that gives different elapsed times. Nor should you treat the first tick that reports contact as the exact impact time: it only brackets the event at the solver’s sampling resolution. Preserve the original settings and traces. If a result is awkward, don’t tune the threshold after seeing it. A failed contact run remains evidence about that run, not an invitation to erase the failure.

## Recorded flight before the floor
Illustration: evidence
On screen: At 0.050 s: about −8.48993 m/s | A: sampled velocity | Airborne comparison only

Now compare the free-flight recording at a matched time. At zero point zero five zero seconds, archived coin velocities were about negative eight point four eight nine nine two eight metres per second at one hundred twenty hertz and negative eight point four eight nine nine three four at two hundred forty hertz. Those velocities are A, directly sampled state. They include the subsequent downward gravity speed after the initial kick; they are not a measurement of the applied impulse. The difference between the two reported values is tiny at the displayed precision, but that does not establish an uncertainty bound. The useful agreement is that both sampled airborne runs sit at the same expected scale under the fixture’s initial state and gravity. Keep the conclusion scoped to that time, those settings, and the pre-floor interval.

## Pose difference and an independent scale
Illustration: evidence
On screen: C: 1.022 mm pose difference | D: gravity-step scale | Similar size, not contact validation

The recorded positions at that same time differed by about one point zero two two millimetres. That is C, a reconstruction from the two sampled poses. For semi-implicit gravity integration, a useful independent scale for the difference caused by the longer step is one half times gravitational acceleration times time times the difference in step sizes. Use nine point eight one metres per second squared, a time of zero point zero five seconds, and a step-size difference of about four point one six seven milliseconds. The estimate is about one point zero two millimetres. That D calculation is made from the integration assumption and the tick sizes, not fitted to the observed pose difference. Their agreement is a pre-floor consistency check, not proof of floor phase, exact collision timing, or physical accuracy.

## Keep the ledger honest
Illustration: evidence
On screen: State is not ground truth | Contact flags are solver estimates | Never infer a source from a residual

A momentum or energy ledger can organize evidence, but it can also create circular reasoning. Suppose we subtract known authored impulses from a sampled momentum change. The remainder is an estimate of unidentified net impulse, subject to every uncertainty in the sampled masses and velocities and in the known inputs. It does not independently prove that the floor supplied that impulse, nor does it prove momentum closure. Similarly, a floor flag is a solver estimate, not a sticking test. For energy, don’t demand kinetic-energy conservation from a driven or inelastic run. Track work, transfer, dissipation, and external impulses only with a declared system boundary and interval. If friction, gravity, movement input, or a guide crosses that boundary, say so. Unknown uncertainty stays unknown.

## The boundary we are about to cross
Illustration: contact
On screen: Free-flight agreement is scoped | Floor adds support and friction | Next: preserve the contact traces

So far, we have established a modest result. In the archived free-coin fixture, the independent two-body impulse calculation gives about zero point zero three nine nine nine seven newton-seconds for an eight-metre-per-second relative speed target. Recorded first-step force times step duration is on that same scale. At zero point zero five zero seconds, the sampled airborne velocities agree closely across the two tick rates, and the reconstructed pose difference matches an independently calculated gravity-step scale. That is a pre-contact comparison. It does not show what happens when the floor participates. The next frame is the transition: the coin approaches the boundary, and a solver estimate, sampled pose, authored impulse, and independent prediction must remain separate as contact begins.
