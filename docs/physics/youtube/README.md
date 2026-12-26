# Mistborn Physics Lab — Part 1

An unofficial video devlog about the Godot/Jolt sandbox. Original diagrams illustrate the mechanics; trace-derived charts show the saved fixture samples. Synthetic narration uses Piper's documented LJ Speech voice. No score, game footage, official artwork, or generated contact results. The [physics bundle](../README.md) has the equations, trace animations, and follow-up checklist.

The videos are stored in this repository, not uploaded to YouTube. On GitHub, select **Download raw file** if a video doesn't preview.

| Edition | Video | Upload captions | Navigation |
|---|---|---|---|
| Technical, 60 minutes | [Watch/download](../../../artifacts/video/part-1/mistborn-part1-technical.webm) | [SRT](../../../artifacts/video/part-1/mistborn-part1-technical.srt) | [Chapters](../../../artifacts/video/part-1/mistborn-part1-technical-chapters.txt) · [Thumbnail](../../../artifacts/video/part-1/mistborn-part1-technical-thumbnail.jpg) |
| Plain English, 15 minutes | [Watch/download](../../../artifacts/video/part-1/mistborn-part1-plain.webm) | [SRT](../../../artifacts/video/part-1/mistborn-part1-plain.srt) | [Chapters](../../../artifacts/video/part-1/mistborn-part1-plain-chapters.txt) · [Thumbnail](../../../artifacts/video/part-1/mistborn-part1-plain-thumbnail.jpg) |
| Vertical Short, 54 seconds | [Watch/download](../../../artifacts/video/part-1/mistborn-part1-short.webm) | [SRT](../../../artifacts/video/part-1/mistborn-part1-short.srt) | On-screen captions are baked in. |

The technical edition covers model boundaries, force requests, Jolt evidence, momentum and work, floor failures, support and recoil, hover and clocks, fractional fuel, and the next tests. The plain-English cut follows one Push through the same major decisions. The Short isolates the five-millisecond fix and ends at the contact problem. Captions follow the synthesized sentence timings, with longer sentences split for reading; that is not word-level speech recognition.

## Free production stack

[Comparison with primary sources](free-production-tools.md). This production used Pillow and the repo's original SVGs for visuals, Piper 1.9.2 for narration, and FFmpeg for deterministic animation, audio leveling, and export. The separate model options are for optional B-roll or future episodes, not the source of any physics claim.

## Rebuild locally

Requirements: `uv`, FFmpeg with `libvpx-vp9` and `libopus`, ImageMagick, and Fontconfig with Liberation Sans. Run from the repository root; keep voice weights outside Git.

```sh
voice_dir="$HOME/.cache/mistborn-voices"
mkdir -p "$voice_dir"
uv run --no-project --with piper-tts==1.9.2 python -m piper_tts.download_voices \
  en_US-ljspeech-medium --data-dir "$voice_dir"
uv run --no-project --with piper-tts==1.9.2 --with pillow \
  python tools/build_mistborn_part1.py --voice "$voice_dir/en_US-ljspeech-medium.onnx"
```

The scene text lives in [`narration/`](narration/). The renderer reads the existing figures and silent trace animations from the [physics bundle](../README.md). Use `--edition technical`, `--edition plain`, or `--edition short` to rebuild only one cut.

## Upload notes

- Suggested titles: **What a Steelpush Really Does in Godot — Physics Lab Part 1**, **Why a Coin and an Anchor Feel Different — Part 1**, and **The Five Milliseconds That Fixed a Push**.
- Use the matching SRT and copy the chapter list into each long-form description. Include that this is an unofficial game-physics experiment and that the narration is synthetic. The 60-minute upload requires a [verified YouTube account](https://support.google.com/youtube/answer/71673); see the [current Short eligibility rules](https://support.google.com/youtube/answer/15424877) and [AI disclosure guidance](https://support.google.com/youtube/answer/14328491).
- Describe the key result precisely: the same 100 N trace records a five-millisecond authorized burn and 0.500 N·s **commanded** at both tick rates. That does not validate the coin-floor response. The original failed cases are retained.
