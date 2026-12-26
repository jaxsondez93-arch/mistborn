#import "layout.typ": guide, note
#show: guide.with("Model guide", "Forces, links & ledgers", "How the live sandbox turns a force request into motion")

#note("Scope")[The live sandbox (`--open-sandbox`), legacy Godot benchmarks, and Python reference models are separate. The Allomancy equations are authored gameplay rules, not measurements of metal behavior or claims about canon.]

= The live request

In the room frame (+Y up), let $bold(d)=bold(x)_t + bold(ell) - bold(x)_p - bold(a)_p$ in metres. The positions are target/player centers, $bold(ell)$ is the rotated target arm (at most 0.01 m), and $bold(a)_p$ is the 0.45 m upward chest offset. With $r=|bold(d)|$, the target axis is $bold(d)/r$ for Push and its negative for Pull. The player receives the opposite impulse at its center, not at the chest.

$ F_"req" = F_0 phi (r_0/(r+r_0))^2 [1-S(r)](1-eta) $

$F_0=4500$ N; $r_0=3$ m. The fade $S=q^2(3-2q)$ uses $q=op("clamp")((r-r_f)/(r_m-r_f),0,1)$, with $r_f=24$ m and $r_m=30$ m. The dimensionless resistance $eta$ is clamped to 0–1. Flare uses $phi=1.75$ instead of 1 and halves resistance only in the inclusive 0.5–0.8 tier. The discontinuous tier edges are not physically calibrated. Mass does not multiply the live request; it changes the response and can change how much the limiter delivers.

#figure(image("figures/push-recoil.svg", width: 100%), caption: [Horizontal example in room axes. Equal and opposite central/lateral kick locations need not lie on the same line.])

_Source:_ `game/allomancy/sandbox_force.gd:3`; `application_offset` in `game/levels/group_trial.gd`; `_sandbox_targets` in `game/levels/fixed_anchor.gd`. Aim selection uses target centers; force geometry uses the application point.

#pagebreak()
= From request to authored impulse

Along the signed target axis $bold(e)$, the row uses relative point speed $s=bold(e) dot.op (bold(v)_t + bold(omega)_t times bold(ell) - bold(v)_p)$ in m/s. Positive is motion in the driven direction. With limit $L=8$ m/s, $u=op("clamp")((s/L-0.75)/0.25,0,1)$ and fade $(1-u)^2(1+2u)$. The fade uses gravity-predicted free velocities; this is neither a world-speed limit nor a brake. Jolt still owns actual friction, contact and pose correction.

Let $h$ be the engine step in seconds, $R$ the available reserve in units, and $b$ the burn rate in units/s. For a valid link and positive rate, $h_b=min(h,R/b)$. The row ceiling in N·s is capped force × fade × $h_b$. A player with exactly $b h$ units funds the full tick, even though the reserve then becomes zero. Flare normally costs 24 rather than 8 units/s. Push and Pull share player recoil but fund their rows independently. This caps one authored impulse per tick; it does not split Jolt's contact step. Live idle sight drain is 0.1 units/s per pool when neither link is valid.

_Source:_ `game/levels/sandbox_reserves.gd:14`; `game/levels/sandbox_defaults.tres:7`; `_tick_pgs` in `game/levels/group_trial.gd`; `game/allomancy/rigid_rows.gd:29`.

== Why the same impulse feels different

For one free pair with central player recoil, a positive impulse magnitude $J$ increases relative point speed by $A J$. The isolated row's inverse effective mass is

$ A=1/m_p + 1/m_t + (bold(ell) times bold(e)) dot.op I_t^(-1) (bold(ell) times bold(e)). $

$A$ is in kg⁻¹; $m_p,m_t$ are the player and target masses (kg), and $I_t$ is the target's world inertia (kg·m²). A frozen target supplies no inverse mass or inverse inertia. Multiple links share the player response; this one-row expression is not an independent prediction of a supported body's motion. The live solver uses reported floor normals as predictive rows, not as authored contact impulses.

= Recoil, supports, and energy

For a fixed-pose kick $bold(J)=integral bold(F) dif t$ in N·s, $Delta bold(p)=bold(J)$ and $Delta bold(H)_"COM"=bold(ell) times bold(J)$ in N·m·s, where $bold(p)=m bold(v)$, mass is in kg, and arm in m. About a fixed world origin, add $bold(x) times bold(p)$ to the spin angular momentum. For a free pair in the illustrated chest-to-target geometry, the world angular kick is $bold(a)_p times bold(J)_t$, even though $bold(J)_p + bold(J)_t=0$. The player has central recoil and locked rotation. An isolated geometry check does not measure a rotation-lock reaction.

$ E = 1/2 m |bold(v)|^2 + 1/2 bold(omega) dot.op I bold(omega) + m g y $

In this real-world ledger, $I$ is world inertia (kg·m²), $bold(omega)$ is in rad/s, and $g=9.81$ m/s² points down, with zero potential at $y=0$. Each energy term is in J. Work is $integral bold(F) dot.op dif bold(x)_"point"$, positive into the body. Gravity belongs in potential *or* explicit work, not both. A fixed bolt can carry impulse without moving; a floor can provide a normal reaction but cannot pull. Friction, collisions, guide reactions and movement input belong in the external ledger when they cross the selected boundary. Mechanical loss is not measured heat.

_Source:_ `game/allomancy/transfer_ledger.gd:19`; `_audit_room` in `game/levels/group_trial.gd`; `game/project.godot:17`.

#pagebreak()
= What changes at a boundary?

== Hover damps vertical velocity

The controller asks for $F_y=max(0,m g-c v_y)$, upward positive, with $c=85$ kg/s and $F_y$ in N. It weights two eligible frozen-anchor links within their available force, minimizing horizontal resultant where feasible. A zero vertical velocity at a different height is not failure; there is no height error term. Horizontal motion is not actively damped by this law. Force clipping or lost links can prevent the goal being reached.

== Two kinds of clock change

*Atium* changes the global engine scale to 0.45 of its prior value for 1.1 wall seconds (4 s activation cooldown). It shortens physics steps and simulation-time burn drain. It does not directly rewrite velocity, mass, or inertia. The HUD preview extrapolates current velocity; it does not predict forces or impacts.

*The group observer sphere* uses an 8× local modal clock in a moving 0.65 m radius. Its modal update samples membership once per step. For a prescribed path the independent elapsed local time is $T+(k-1)T_"in"$ in s, with $k$ the interior rate and $T_"in"$ time inside. This is an observer/acoustic model; crossing does not rescale the rigid-body clock or change active magic or contact mechanics. Python has a separate chord-integrated clock implementation.

_Source:_ `game/allomancy/sandbox_force.gd:15`; `_start_atium` and `_physics_process` in `game/levels/fixed_anchor.gd`; modal timing in `game/levels/group_trial.gd`; `game/allomancy/world_step.gd:26`; `reference/spatial_world.py:39`.

= Keep the reference boundaries explicit

The legacy fixed-anchor preset defaults to uncapped force. Other legacy presets usually use 1200 N and 8 m/s with a different, metal-mass-dependent law. The event-resolved vertical Python model is not a Jolt contact solver; its analytical potential and apex predictions assume the uncapped calibrated force. The spatial Python model has optional mass, drag, clock, optical and thermal experiments; they are not live Allomancy powers.

The reference-only Iron mass transition preserves momentum in a chosen frame moving at $bold(u)$ (m/s): $bold(v)'=bold(u)+(m/m')(bold(v)-bold(u))$. At the event, old and new inertial masses $m,m'$ are in kg and location is unchanged. The default frame is stationary; a moving frame implies a world impulse $bold(u)(m'-m)$. The reference separately accounts for the kinetic change and the change in gravitational potential from gravitational mass. Neither the live Ironpull nor the observer bubble changes mass (`reference/spatial_world.py:594`).

#note("Next decisions")[Preserve failing contact traces, test stick/slip/lift separately, and decide whether the live chest-to-center angular couple is deliberate before adding deformation or richer media. See the companion validation field guide and roadmap.]
