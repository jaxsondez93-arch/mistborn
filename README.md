# Mistborn Allomancy Sandbox

A 3D Godot prototype for exploring Steelpush and Ironpull-style mechanics. Push a loose coin, brace against a fixed anchor, or try moving a heavy block. The same interaction can move the metal, the player, or both, depending on mass and support.

This is an unofficial, Mistborn-inspired fan project and a physics testbed, not a finished game or a claim about canon. The public build is a test room; it does not require the AI tooling in the repository.

## Run from source

Use **Godot 4 with Jolt Physics**. The project metadata targets Godot 4.8. No packaged release is currently published.

1. Open `game/project.godot` in Godot and press **F5**.
2. Choose a setup in the room: start with **Fixed anchor**, **Loose coin**, or **Block**.
3. Hold **Space**, the **left mouse button**, or controller **A** to Push. Release to coast. Press **R** or controller **B** to reset.
4. Compare the same setup with different force caps and link-speed limits. The link-speed limit is not a global speed cap.

From the repository root, you can also launch directly:

```sh
godot --path game
```

If your installation names the executable `godot4`, use that in the commands instead.

## Run a physics check

```sh
godot --headless --path game -- --benchmark --setup=anchor --hz=120
```

Try `--hz=240` for a tick-rate comparison. Other setup IDs include `air`, `floor`, `wall`, `block`, `two`, `pile`, and `stress`.

| Path | What it contains |
|---|---|
| [`game/`](game/) | Godot project, test room, and Allomancy code |
| [`reference/`](reference/) | Python reference models and tests |
| [`tools/`](tools/) | Numerical checks and trace tools |
| [`docs/assumptions.txt`](docs/assumptions.txt) | Force model, support assumptions, and known limits |
| [`docs/test_log.txt`](docs/test_log.txt) | Recorded results, including failures and inconclusive cases |
| [`docs/physics/`](docs/physics/README.md) | Physics guides, diagrams, trace animations, and the validation checklist |
| [Physics Lab Part 1](docs/physics/youtube/README.md) | Technical deep dive, plain-English cut, vertical Short, and captions |

The reference model and runtime test room have different scopes. Passing an isolated impulse check does not validate general contact behavior, hover recovery, or every tick rate.

## Feedback

Open a repository issue with the setup, tick rate, force cap, speed limit, and steps to reproduce. If you have a trace, include the relevant interval and describe what you expected versus what you saw.
