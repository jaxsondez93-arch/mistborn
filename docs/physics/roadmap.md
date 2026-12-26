# Physics roadmap and validation checklist

## Priorities

| Priority | Work | Evidence required before calling it done |
|---|---|---|
| Now | Fix fractional reserve depletion without changing contact physics. | Same 8.333 ms window at 120 and 240 Hz: 0.040 units at 8 units/s funds 5 ms, produces 0.500 N·s at 100 N, and leaves zero. Exactly one tick's fuel funds that full tick. This command-side regression is recorded. |
| Next | Separate sticking, sliding, and lift-off, with held Push and no-Push controls. | Same physical intervals, signed clearances and tangential point velocity, authored world impulses, and Jolt contact estimates labeled separately. Preserve the failed 800 N / 2 m/s coin and five-coin pile records. |
| Next | Decide whether the chest-to-center recoil couple is intentional. | Compare COM-to-COM and chest-origin free pairs about a fixed world origin. If the couple stays, name the modeled angular input explicitly; if it goes, put action and reaction on a common line and verify the changed target response. |
| Then | Check dual links, hover and observer crossings. | One-link depletion must not unexpectedly terminate the surviving link. Hover nudge recovery is velocity, not return to a height. A local observer sphere must not add a mechanical kick while contact or force is active; run with Atium disabled. |
| Optional | Approximate mount compliance, useful surface sounds, or wind/water only where players can exploit or perceive them. | A specific route, navigation cue, or decision changes. Do not label solver impulse as material stress or mechanical loss as measured heat. |

## Checklist

- [x] Keep live gameplay, benchmark presets, and Python reference laws separate in the guides.
- [x] Record independent fuel reference, before/after reserve, authorized time, and authored impulse at both rates.
- [x] Verify an exact-tick reserve spends the full tick before reaching zero.
- [ ] Freeze initial state, boundary, axes, engine/version, settings, matched time window, and acceptance tolerances *before* contact runs. Do not replace old thresholds after seeing a result.
- [ ] Record floor geometry and minimum signed gap; put support-contact points, normals and impulse estimates in a separate stream from state and authored kicks.
- [ ] Test static sticking with a known load below its independent friction limit, sliding above it, and a vertical load that crosses lift-off. Include force-off controls.
- [ ] Track momentum using independent external impulse entries. A residual used to estimate the missing reaction is not a second closure check.
- [ ] Keep the free-coin, braced block, rim, hover and bubble verdicts individually scoped as demonstrated, estimated or unverified.
- [ ] Review media and text for privacy, asset licenses, community rules, and rights-holder requirements before any wider game release or posting a build.

## What is not on the release-critical path

Full deformation, contact thermodynamics, fluid simulation, wave acoustics, and optical rendering do not make the existing support and recoil behavior more predictable. Keep these as reference experiments unless a playtest identifies a player-facing reason to add a reduced model.
