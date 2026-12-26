#import "layout.typ": guide, note
#show: guide.with("Validation field guide", "What the traces establish", "Matched time windows, independent predictions, and preserved failures")

#note("Evidence classes")[A: sampled state or authored command, not physical ground truth. B: solver report, an estimate. C: reconstruction from recorded inputs. D: independent prediction from declared assumptions. Record units, frame, sample phase, settings and tolerances; unknown uncertainty stays unknown.]

= Before contact: free coin

In the legacy airborne fixture both bodies start at rest under uniform gravity. The 70 kg player is at 1 m and the 5 g coin at 0.65 m. Gravity cancels from *relative* speed while airborne. For the declared 8 m/s projected speed and both free inverse masses, the first authored kick reference is

$ J_0 = L / (1/m_p + 1/m_t) = 0.0399971 quad "N·s". $

$L$ is in m/s, masses in kg; Push is +Y on the player and −Y on the coin. This is D, not a measurement of delivered impulse. The first recorded forces were 4.799657 / 9.599314 N at 120 / 240 Hz: $F h$ is the reconstruction, and the finer first step is half as long.

At 0.050 s, archived coin velocities were about −8.489928 / −8.489934 m/s (A). The 1.022 mm pose difference (C) matches the scale of $g T(h_120-h_240)/2$ (D) for semi-implicit gravity with the same initial kick and no later force except gravity. This does not validate the floor phase.

#figure(image("figures/contact-traces.svg", width: 86%), caption: [Two settings, each compared at matched times. Lines connect recorded samples; they do not locate substep impacts.])

#pagebreak()
= After contact: keep the failures

At 8 m/s the first Jolt floor reports were at 0.083333 / 0.079167 s (B); neither is exact impact time. In the 800 N / 2 m/s corner, 4 s minima were 2.464 / 2.603 mm (A) versus 25 mm nominal rest-center geometry (D). Both runs failed. This shows sampled overlap, not total tunneling or a particular impulse source. The original pile failure also survives Push-off tests.

On the older supported two-coin interval [0.10, 0.25] s the reconstructed vertical authored Push impulses were −3.85950 / −7.83078 N·s (C), despite nearly stationary coins. The legacy budget retained tangential mobility while Jolt friction held the bodies. Exact contact closure remains unverified. Inferring a ground impulse by subtracting known impulses from momentum change does not independently test that same balance.

_Source:_ `docs/test_log.txt:25`, `:46`, `:51`; `docs/two_coin_ledger.txt:52`. The video uses a separately labeled archive excerpt; it does not replace the original traces.

= Fuel: one matched 8.333 ms window

The isolated live fixture prescribes a constant 100 N request without contacts, gravity, speed clipping, or hover. Initial fuel is 0.040 units at 8 units/s. Independent reference: $h_b=R/b=0.005$ s and $J=F h_b=0.500$ N·s (D). The pre-fix gate predicted 0 / 4.167 ms authorized and 0 / 0.417 N·s commanded (D); those are not older runtime measurements.

#figure(image("figures/depletion.svg", width: 100%), caption: [Post-fix traces: 120 Hz funds 5 ms in one update; 240 Hz funds one full update and the remainder in a second.])

Both rates recorded 5.000 ms authorized and 0.500 N·s authored, and both emptied the pool. With exactly one tick of fuel, 120/240 Hz authorized the full 8.333/4.167 ms, commanded 0.833/0.417 N·s and then emptied the pool. Commands are logged in world +X before Jolt integration; the regression does not measure delivered impulse or contact. Tolerances are 1 ns on funded time, $10^(-9)$ reserve units, and $10^(-6)$ N·s on the authored vector (`tools/verify_sandbox_depletion.gd:3`).

#pagebreak()
= Four falsifiers for the next probes

#table(columns: (0.85fr, 2.1fr, 2.05fr),
  table.header([*Probe*], [*Independent prediction*], [*What would invalidate it?*]),
  [Braced block], [A frozen anchor stays put. On a flat stationary floor the required static coefficient is $|F_x|/(m g-F_y)$ for a downward target force $F_y<0$. The guided 50 kg legacy fixture is not a bolt.], [Motion of an intact frozen target, or a stick/slip result outside the declared model with independently specified friction and load. A floor flag is not a sticking test.],
  [Rim Push], [Prescribe 0.20 N·s in +Y at a +X arm of 0.16 m: angular impulse +0.032 N·m·s about +Z, and +2.50 rad/s for $I_z=0.0128$ kg·m². The live point is not a rim.], [Wrong sign or spin beyond the prescribed fixture tolerance at the same 0.100 s endpoint. The 120 Hz isolated recoil-couple observation is not this rim test.],
  [Hover nudge], [With feasible delivered force and no other input, $m dif v_y/dif t = -c v_y$. Vertical speed decays, but no preferred height occurs.], [Wrong velocity decay when both selected links and the delivered vertical goal are confirmed. A different final altitude is not a failure.],
  [Bubble crossing], [With Atium off, an observer-boundary crossing changes local-clock and signal outputs but has no independent mechanical impulse.], [A reproducible extra kick under identical force/contact conditions attributable only to the observer sphere, or local phase inconsistent with sampled membership.]
)

#note("Protocol")[Record synchronized world pose/twist, incoming and outgoing command impulse, external impulses where independently known, and solver contacts as B. Compare the same elapsed time at 120 and 240 Hz; use step samples around transitions and keep numerical precision separate from uncertainty. No matched live 120/240 result for the rim, hover, or active-contact bubble crossing is claimed here.]

= Reproduce and report

The index in `docs/physics/README.md` links the regression command and media sources. `docs/physics/roadmap.md` tracks acceptance criteria and priority. Preserve `artifacts/physics/sandbox_depletion_120_240.log`, original fixture settings, solver/version, and any failed or inconclusive report. Mark conclusions demonstrated, estimated, or unverified, scoped to the fixture and interval.
