# Physics guide and evidence

An unofficial Godot/Jolt sandbox inspired by Brandon Sanderson's *Mistborn*. This is a testbed, not a canon force law or a licensed game release. The live sandbox, legacy benchmarks, and Python references have different scopes.

| Start here | What it explains |
|---|---|
| [Forces, links & ledgers (PDF)](mechanics.pdf) · [editable source](mechanics.typ) | Signed force and impulse, rotation, support, energy, reserves, hover, and clocks. |
| [What the traces establish (PDF)](validation.pdf) · [editable source](validation.typ) | Matched intervals, fuel depletion, free motion versus contact, and the next falsifiable experiments. |
| [Roadmap and validation checklist](roadmap.md) | Priorities, test protocol, and the gates before a wider release. |
| [Community post drafts](outreach.md) | Feedback-first drafts and posting prerequisites. |

## Diagrams

![The chest-height target impulse and lower player recoil form an angular couple in a horizontal Push.](figures/push-recoil.svg)

- [The final 5 ms](figures/depletion.svg): funded burn windows and authored impulses at 120 and 240 Hz.
- [Free launch vs. contact](figures/contact-traces.svg): archived coin-center traces with first solver reports and the retained low-speed overlap.

## Silent videos

- [Fuel depletion (9 s)](video/fuel-depletion.webm) — follows both schedules through the same 8.333 ms window.
- [Free launch and floor contact (11 s)](video/free-launch-and-contact.webm) — compares recorded paths and marks where the contact claim changes.

These are animated evidence diagrams, not gameplay footage or solver substep visualizations. Playback time is stretched for reading. No audio or borrowed art is included.

## Reproduce the checks and media

From the repository root:

```sh
for hz in 120 240; do
  godot --headless --path game --script "$PWD/tools/verify_sandbox_depletion.gd" \
    -- --open-sandbox --hz="$hz"
done
```

The saved [depletion trace](../../artifacts/physics/sandbox_depletion_120_240.log) records reserve before and after, funded burn seconds, and world-X **authored** impulse before Jolt integration. Both rates record 5 ms and 0.500 N·s in the 100 N test; the exactly-one-tick case also passes at each rate. This is not a measurement of delivered impulse.

The media builder uses the saved log and a [short coin CSV excerpt](data/air-samples.csv). It does not start Godot. Dependencies: `uv`, FFmpeg with `libvpx-vp9`, ImageMagick, Fontconfig, and Liberation Sans.

```sh
uv run --no-project --with typst==0.15.2 --with pillow python tools/build_physics_media.py
```

The excerpt contains original pre-update samples from 0–0.5 s, not interpolated values: `default` comes from `block-caps.R2yUYZGl/air-{120,240}-8.csv` (1,200 N / 8 m/s); `corner` comes from `play-corners.dBVtXX/air-{120,240}-800-2.csv` (800 N / 2 m/s). The full 4 s source runs remain in the local Mistborn state archive; rebuilding with `--archive-dir PATH` re-extracts the excerpt if those directories are available. See the [test log](../test_log.txt) and [two-coin ledger](../two_coin_ledger.txt) for original outcomes and their scope.

## Part 1 video editions

[Watch or download Part 1](youtube/README.md): the one-hour technical episode, 15-minute plain-English cut, and 54-second vertical Short. The bundle includes captions, chapters, and a sourced free-tool comparison.

## Questions and ideas

Email [20landonadams09@gmail.com](mailto:20landonadams09@gmail.com) for questions, mechanics ideas, or playtest feedback. Use [GitHub Issues](https://github.com/jaxsondez93-arch/mistborn/issues) for reproducible bugs. Include the game/engine version, setup, tick rate, elapsed interval, what you expected, and what actually happened. Attach only traces you have permission to share.
