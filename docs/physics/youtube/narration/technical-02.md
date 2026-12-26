## Contact time is a bracket
Illustration: contact
On screen: Jolt contact is sampled | Tick time is not impact time | Keep the bracket

We pick up at the instant after the free launch, when the coin is heading down toward the floor. The engine reports contact on physics ticks. That report tells us the solver has identified contact at a sampled state; it does not give us the exact instant the shapes first met. At one hundred and twenty updates per second, the first floor report for this coin arrives at about zero point zero eight three three seconds. At two hundred and forty, it arrives at about zero point zero seven nine two seconds. Those are report times, not precise times of impact. The impact belongs between observations. Say “first reported contact,” and preserve the consecutive-tick interval; a graph line is not a hidden high-speed camera.

## A report is not a cause
Illustration: evidence
On screen: A state is observed | A contact is solver-reported | Causes need independent evidence

This distinction matters because several kinds of evidence can look equally convincing on screen. Position and velocity are sampled state: directly observed from this simulation, but not independent physical ground truth. Contact flags, normals, and impulse vectors come from Jolt, so they are solver-reported estimates. Momentum calculated as mass times sampled velocity is a reconstruction. A calculation made from stated masses, gravity, and starting conditions without using the output is a theoretical prediction. Each one answers a different question. A solver estimate can help us describe what Jolt thought happened, but it is not a measured physical contact impulse. A reconstructed remainder does not identify which contact produced it. Keep the labels visible.

## The harder corner still fails
Illustration: contact
On screen: Eight hundred newtons | Two metres per second | Failure retained

Now the deliberately difficult case: an airborne coin, an eight-hundred-newton force cap, and a two-metre-per-second relative-speed limit. Across four seconds, the minimum sampled coin-center heights at one hundred and twenty, two hundred and forty, four hundred and eighty, and nine hundred and sixty updates per second are about two point four six, two point six zero, two point five nine, and two point six zero millimetres. The declared resting center height from the shape and floor geometry is twenty-five millimetres. Every listed minimum is far below that nominal geometry. These are sampled positions, not a direct measurement of penetration at every instant. The failed case is preserved; it is not converted into a pass by tuning a threshold. After reported contact, the lower-rate traces show coin and descending player approaching similar velocity. That does not prove an impulse source.

## What would falsify the contact story
Illustration: checks
On screen: Keep original traces | Compare matched elapsed time | Name a falsifier

A useful explanation needs a way to lose. If we claim a contact bracket, then a sufficiently fine synchronized trace that places the first contact outside the stated bracket would falsify that claim. If we claim the coin stays at its expected rest-center height, a repeatable center trajectory far below that height would falsify it; and that is exactly why the two-metre-per-second corner remains a failure. Neither test tells us whether the solver used a normal impulse, positional correction, an internal substep, or a combination. Distinguishing those requires instrumentation beyond the current interface. “Unverified” is a result, not an invitation to fill the gap with a confident-sounding guess.

## Push-off does not clear the pile
Illustration: contact
On screen: Pile overlap reproduced | Multiple controls tried | Solver cause unknown

A separate pile test asks whether pushing the coins away from one another solves the overlap. In the original locked-upright coins, the overlap is reproduced and shape queries confirm it. Several isolated variants were tried: disabling continuous collision detection, unlocking rotation, increasing solver iterations, shrinking the shape margin, substituting a convex proxy, excluding player-to-coin collision, and reducing penetration slop. None cleared the failing pile across those tested controls. This does not prove every setting fails or identify the cause. The tested interventions were not a reliable fix. Keep the claim scoped to this setup.

## The floor and the supported pair
Illustration: contact
On screen: Floor is external to coins | Push is authored | Boundary changes the ledger

For a momentum ledger, draw the system boundary before doing arithmetic. Take the two coins alone: gravity, the authored Push forces, and floor contact cross that boundary. The player is outside. Including player makes Push internal; gravity and floor contact remain external. The boundary changes the ledger. With each coin resting at both ends of a four-second trial, the two-coin system begins and ends with zero total momentum. That does not mean nothing acted during the interval. Gravity and Push were present, and the floor supported the coins. The observed endpoint state is category A; the impulses reconstructed from that state are category C; the gravity prediction from the declared model is category D. Keep those accounts separate rather than silently treating the floor as a known balancing force.

## A useful floor prediction
Illustration: force
On screen: Weight is predictable | Floor cannot pull | Friction needs a load

For one stationary coin on a level floor, the theoretical weight is mass times gravity, downward. A five-gram coin has weight about zero point zero four nine newtons. If no other vertical force acts, the floor must provide an upward normal reaction of that magnitude to keep vertical momentum constant. That is a model prediction under the assumptions of rest and no other vertical acceleration; it is not the solver’s reported impulse. Add a downward authored force, and the required support rises. Add an upward force, and the normal can fall toward zero. A floor can push but not pull, so if the needed normal would be negative, the coin must lose support. This catches sign errors, but does not reconstruct contact impulse amid friction, multiple contacts, or position correction.

## The block is not a bolt
Illustration: anchors
On screen: Guided block can move | Frozen anchor cannot | State the fixture

A supported block illustrates why “anchored” is not a complete mechanical description. In the legacy fixture, a fifty-kilogram cube is allowed to translate in the horizontal and vertical directions, while its rotation is locked. It is guided, not bolted to the world. The player is held on its own guide during setup. On a flat stationary floor, a downward target force can increase the normal load available for friction. For a simple static-friction prediction, the needed coefficient is the magnitude of the horizontal force divided by the normal load, which is mass times gravity plus the downward target force. This assumes a level floor, no vertical acceleration, and no other vertical force. A frozen target is different: its pose is fixed by construction. Do not treat a guided block as a frozen anchor or a free body.

## Friction can hold while force still runs
Illustration: force
On screen: Near-zero speed is not zero impulse | Tangential freedom remains in the row | Friction can carry the load

In the supported two-coin fixture, both coins report floor contact throughout the matched interval from zero point one to zero point two five seconds. Their direct speeds remain below about one point one millionth of a metre per second. Yet the reconstructed vertical authored Push impulse over that interval is minus three point eight six newton-seconds at one hundred and twenty updates per second and minus seven point eight three at two hundred and forty. The coins look stationary because solver friction holds them; the authored Push continues to be calculated by a row that retains tangential mobility. Near the start of the interval, the first coin’s next authored force is about seventeen point zero newtons at the coarser rate and thirty-four point six at the finer rate. That is rate dependence despite tiny visible speed; small speed is not evidence of a small impulse.

## The limiter’s supported-load trap
Illustration: force
On screen: Available force depends on step | Same scene, different rate | Closure remains unverified

The isolated row’s one-link headroom equation predicts upper bounds of about seventeen point zero four newtons and thirty-four point six two newtons for those two rates. That matches the scale of the recorded authored forces. The row treats the coin’s tangential inverse mass as available even while Jolt friction holds the coin at the floor. When that bound is active, the available force is proportional to one over the step duration. Halving the step can therefore roughly double this force ceiling. This explains authored limiter rate dependence, not the exact floor impulse. Solver-reported estimates leave residuals of about zero point zero zero three four and zero point zero two two four newton-seconds, above the one times ten to the minus four scale. Closure remains unverified.

## A subtraction is not a contact measurement
Illustration: evidence
On screen: Balance can estimate a remainder | It cannot identify its source | Do not reuse it as proof

Suppose we take the measured change in coin momentum, then subtract the independently specified gravity impulse and reconstructed authored Push impulse. The remainder is an inferred unidentified net impulse. In the two-coin trial, it is consistent with a substantial support contribution under the chosen model. The subtraction did not measure floor impulse: the balance equation created the remainder, so it cannot independently verify that balance. Solver estimates are separate evidence, and missing contact records are not generally exact zero. In the full-trial comparison, the residual after using reported estimates remains above the selected small scale. So we can describe a likely support role, and mark exact closure unverified. That is more informative than dressing an inference up as a measurement.

## Lift is a threshold, not a label
Illustration: force
On screen: Support cannot pull downward | Normal reaches zero | Then inspect the motion

Now increase the upward drive on a supported body. The normal reaction required to maintain contact decreases. Once the body’s upward forcing exceeds its weight, a floor cannot supply the negative normal that would be needed to keep it pinned down. In an idealized single-body vertical model with upward positive, the contact-free acceleration is the sum of upward applied force and downward weight, divided by mass. Lift begins when that net force is positive, assuming no other vertical forces and a support that cannot adhere. In a multi-contact Jolt scene, locate transition from synchronized state samples and contact reports, not a rendered gap. Report the bracket, forces, and shape geometry, not a precise instant.

## Friction is not a universal brake
Illustration: force
On screen: Normal load sets capacity | Direction can change | Work can be dissipative

Friction has a direction and a limit; it is not a magical force that always cancels motion. In the simple Coulomb model, the maximum static friction magnitude is coefficient times normal load. Static friction takes whatever value is needed up to that limit, so a body can remain still while tangential forces act. Once the required value exceeds the limit, sliding can occur and kinetic friction opposes relative slip. In this sandbox, the actual contact behavior belongs to Jolt, while authored Push belongs to the gameplay row. When contact forces and powered forces both act, the observed velocity is their combined result. Kinetic energy can fall through impact or friction while Push supplies energy. Define the system and account for external work; lower speed is not measured heat.

## A force at the center makes no spin
Illustration: torque
On screen: Torque is arm cross force | Center arm is zero | Rotation can be locked

Torque about a chosen point is the application arm crossed with force. If the force is applied through a body’s center of mass, that arm is zero, so the force creates no angular impulse about the center. A force at a rim can create spin. For a deliberately simple independent example, prescribe an impulse of zero point two newton-seconds upward at a point sixteen centimetres to the right of the center. The angular impulse about the vertical axis is positive zero point zero three two newton-metre-seconds. If the body’s moment of inertia about that axis is zero point zero one two eight kilogram-square-metres, the predicted angular velocity change is positive two point five radians per second. This is a theoretical prediction for that specified fixture. It is not a measurement of the live application point, and it should be falsified by a controlled rim test with the same prescribed geometry and interval.

## The chest impulse is a couple
Illustration: torque
On screen: Equal impulses can have angular effect | Recoil is central | Point separation matters

The live geometry has a subtler feature. The target receives its impulse along a line based on the target and the player’s chest aim point. The player receives the equal and opposite impulse at the player’s center, with rotation locked. Equal and opposite linear impulses cancel for the pair, but their application points are separated. About a fixed world origin, the angular impulse of the pair is the chest offset crossed with the target impulse. In the illustrated vertical chest offset and horizontal impulse case, that is a nonzero angular couple. The target can gain angular momentum while pair linear impulse is zero. This follows authored geometry, not visible player rotation. Test the couple before calling it intended behavior.

## Momentum has an interval and boundary
Illustration: evidence
On screen: Momentum is mass times velocity | Include every external impulse | Match the interval

For a rigid body, linear momentum is mass times center-of-mass velocity. Its change over an interval equals the total external impulse over that interval, under the declared mechanics model. Record endpoint states, units, frame, sample phase, and boundary. For coins alone Push is external; for player plus coins, equal-and-opposite Push impulses are internal. Gravity and floor remain external. A comparison at one hundred and twenty and two hundred and forty updates must use the same elapsed physical time, not the same number of ticks. The contact-free launch comparison demonstrates close agreement over its specified interval. The supported interval shows large authored-force dependence on rate. Do not turn the good launch result into a broad claim about contact convergence.

## Energy asks a different question
Illustration: energy
On screen: Track work and transfer | Gravity belongs once | Loss is not heat data

Momentum and energy ledgers are related but not interchangeable. Translational kinetic energy is one half mass times speed squared. Add rotational kinetic energy when rotation is free, and gravitational potential energy when gravity is represented through potential. If gravity is instead counted as explicit work, do not include that same contribution again as potential change. Work is force dotted with displacement at its application point. Contacts transfer energy or remove mechanical energy; friction may dissipate it while Push adds energy. Do not demand kinetic-energy conservation here. Nor does a mechanical energy residual tell us how much heat was produced. The two-coin contact-free launch has a useful accounting check: reconstructed final kinetic energy, about zero point three five four five joules, matches midpoint work from Push and gravity at both rates. That is a scoped powered-work comparison, not a conservation claim.

## The supported energy residual stays open
Illustration: energy
On screen: Work depends on the path | Contact work is estimated | Residual is not heat

Across the full four-second two-coin trial, both coins are observed resting at the endpoints, so their total kinetic-energy change is zero. But the reconstructed Push work differs by rate: about two point six eight joules at one hundred and twenty updates per second and three point five four at two hundred and forty. The midpoint impulse-work sum for Push and gravity is about two point zero eight and three point zero two joules. Estimated contact midpoint work is about minus two point zero three and minus three point one three joules. These reconstructions combine sampled state, authored forces, and estimated contact data, not direct measurements of heat. They show rate-dependent authored and estimated contact work, not verified dissipation. Exact energy closure is unverified.

## Honest scope for the final claim
Illustration: roadmap
On screen: Launch case demonstrated | Supported closure unverified | Keep the failed corner

What can we safely say? In the specified contact-free two-coin interval, measured state and reconstructed momentum agree closely with the independently declared gravity and authored Push inputs at both rates. That is demonstrated for that fixture and interval. The supported coins remain nearly stationary while reconstructed authored Push differs strongly with tick rate; that rate dependence is demonstrated for the tested supported interval. The exact floor impulse closure and exact contact energy accounting remain unverified. The low-force, two-metre-per-second coin corner remains a failure because its sampled center height falls well below the nominal resting geometry. The pile overlap remains reproduced under the tested controls, while its specific solver cause is unknown. These results prove no universal property of Jolt, real metal, or story worlds. Preserve settings and traces; separately test support, friction, lift, and torque geometry.
