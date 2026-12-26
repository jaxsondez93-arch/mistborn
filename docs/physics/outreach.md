# Community feedback posts

Drafts only. Share the technical result and ask a concrete question. No trailer adaptation, official art, download, fundraising, or claim of endorsement. The numbers below are from a sandbox regression, not a claim about canon.

## 17th Shard — Creator’s Corner

**Title:** Mistborn-inspired physics prototype: what should bracing feel like?

I'm working on an unofficial Godot/Jolt mechanics prototype inspired by Steelpush and Ironpull. I'm testing how a loose coin, a floor-braced block, and a fixed anchor respond differently to the same player input. The clearest bug so far was small: when a reserve ran out during a tick, the game could lose the final part of a burn. A controlled 100 N test now authorizes all 5 ms at both 120 and 240 Hz. That checks the command; it doesn't tell me whether the landing is right.

I'd like feedback on one interaction before adding more powers: when a block starts shifting under a Push, what cue would make the transition from braced to sliding feel fair? I'm especially interested in whether you'd expect a gradual change or a distinct breakaway. This is a noncommercial design discussion, not a canon interpretation or a playtest release.

## Reddit — r/Mistborn

**Title:** I’m testing recoil in a Mistborn-inspired prototype. Which anchor cue would help you most?

In my unofficial physics sandbox, pushing a free coin barely moves the player; against a fixed anchor, the player takes the recoil. A block on the floor is the interesting middle case: it can stick, slide, or lift, and that changes what the same Push accomplishes. A free-air solver check passed, but I kept the failing floor traces instead of treating that pass as validation of landing.

If you were lining up a jump, would you rather tell a movable anchor from a fixed one by how the metal line looks, how the surface sounds, or how it begins to move? I’m looking for feedback on that design choice, not offering a downloadable game.

## Posting preflight

- Review [17th Shard policy](https://www.17thshard.com/forums/topic/89569-17s-forum-and-discord-policies/) and [Creator’s Corner](https://www.17thshard.com/forums/forum/35-creators-corner/), and [r/Mistborn rules](https://www.reddit.com/r/Mistborn/about/rules/) before posting. Ask moderators if uncertain; do not repost identical content across related communities.
- Use an authorized, signed-in account; verify the posted URL or moderation status before reporting success. A draft or submit page is not a published post.
- Check [Dragonsteel’s fan-art and licensing policy](https://www.brandonsanderson.com/pages/fan-art-policy) before expanding public distribution. An unofficial label or a zero price is not a gaming license. Keep release links, third-party assets, and downloadable builds out of these discussion drafts.
