# Working on the proving room

Read [DESIGN.md](DESIGN.md) for the full game vision, then [PLAN.md](PLAN.md) and the current handoff for what to build next. The paths and commands below are proposed until a runnable commit verifies them.

## First assignment: one integrator, no parallel edits yet

From current `main`, build only milestone 1: a launchable Godot project with a third-person chase camera, bounded arena, camera-relative movement and a directional energy-blade strike against a dummy. Give the dummy a visible hit response and a reset. Define keyboard/mouse and gamepad controls in Godot's Input Map. Use original primitives with no external packages or downloaded assets needed.

Deliver `project.godot`, the entry and arena scenes, player and dummy, README launch and control instructions, and the result of a native smoke check. Run from a fresh checkout. Verify that facing the dummy hits it from either side, facing away misses, contact with the arena edge stays in bounds, and reset restores the dummy. Record gamepad as unverified if it cannot actually be exercised. Start milestone 2 only after the runnable checkpoint is pushed and this handoff records what was verified.

## Proposed lanes for later agents

| Lane | Exclusive paths | Owns |
|---|---|---|
| Integration | `project.godot`, `game/main/`, `game/arenas/`, `README.md`, `PLAN.md`, `AGENTS.md` | Entry scene, Input Map, encounter/reset lifecycle, cross-lane integration |
| Combat | `game/combat/`, `game/player/`, `tests/combat/` | Shared combat contracts, player, attack/defence timing and boundary tests |
| Opponents | `game/enemies/`, `game/projectiles/`, `tests/enemies/` | Enemy tells, movement, attacks and projectile handling |
| Feedback | `game/feedback/`, `game/ui/`, `tests/feedback/` | Prompts, audiovisual hit/guard/parry cues and clear/retry UI, not damage decisions |

**Land the contract before parallel work.** Integration and Combat agree a small typed hit payload (source/team, unique attack ID, damage, posture, incoming direction, reflectability) and one authoritative result (hit, blocked, parried or evaded). Targets resolve once per attack; successful reflection changes projectile allegiance once. Feedback listens to the result. The arena owns reset, despawn, clear and death. Record the actual signatures in this file when they land. Integration alone edits the shared scene and Input Map; other lanes expose self-contained scenes with documented signals. Coordinate interface changes with the owner before editing.

## Push and handoff

- Inspect existing refs and working changes first. Do not discard work in someone else's branch or worktree.
- After each runnable improvement, commit and push the checkpoint to the agreed branch, then verify its remote SHA. Use separate review branches for concurrent work. Respect approval requirements for merges, deployments and other destructive or irreversible changes. Never force-push or delete refs as routine cleanup.
- Update this handoff in the same change: **milestone | what is now playable | files/interfaces changed | commands and observed results | unverified items/blockers | next ticket**.
- Keep headless checks, native playthroughs and device benchmarks separate. Don't mark exports or target hardware as verified without exercising them.

## Current handoff: third-person two-room prototype

The two-room source prototype lives on `review/playable-prototype`. Start with `scenes/proving_room.tscn` and `project.godot`; integration owns `scripts/arena.gd` and `scripts/chase_camera.gd`, player combat owns `scripts/player.gd`, opponents own `scripts/enemy.gd` and `scripts/bolt.gd`, and verification owns `tests/combat_smoke.gd`. These real paths supersede the proposed paths above until a deliberate restructure.

The current 3D shoulder camera orbits via mouse or right stick and supplies the world-space forward vector to combat. Preserve LMB strike and RMB tap parry / hold guard. A missed tap incurs recovery, and strikes accept a single late buffer rather than an unbounded queue. The updated scene has a stylised inks-and-embers pass, not finished character art.

Current interface: the player exposes health/facing, `died`, `feedback(text)` and `receive_attack(damage, source_position, reflectable)`, returning `hit`, `blocked`, `parried` or `evaded`. Enemies expose `ranged`, `dead`, `died` and `receive_strike(damage, posture, direction, impulse)`. The arena owns spawn, win/loss, replay, and terminal projectile cleanup. This is the implemented first-slice contract, not yet the eventual typed hit payload.

Verified with the native engine in headless mode using the README command. It checks movement, block/parry/roll timing, an AI-fired bolt returning damage, a full input-driven victory, a defeat, and replay after each. The expanded smoke verifies actual input-driven victory in both encounters and checks boon effects. Audio is synthesized in `scripts/combat_audio.gd`, and `scripts/boons.gd` owns the upgrade catalogue. No physical controller, rendered playthrough, Windows runtime or low-spec benchmark has been verified.

**Latest tuning pass:** faster free movement/guard strafe and a burst-and-coast dodge without extending i-frames. Player and enemy each own the timing and pose of their attacks and emit an `impact(cue, strength)` signal. The arena uses it for contact-only camera response and brief strong-contact freeze; misses never get either. Camera motion can be disabled with H. Keep `tests/impact_smoke.gd` alongside the two prior suites.

**Level and animation lanes:** `scripts/level_layout.gd` builds room-local collision and visuals, owned by the level lane. Layer 1 is world geometry; tall `arena_cover` also uses layer 3 (mask bit 4) for bolts. Keep cover hit, player strike occlusion and AI line of sight consistent. Player visuals remain procedural and live in `scripts/player.gd`; keep action timings and hit dispatch authoritative when changing poses. `tests/layout_smoke.gd` checks the cover and new room/reset behavior.

**Next ticket:** review a real rendered duel for blade and footing readability, then try one active environmental interaction and a boon that changes how the player uses it. No Windows/physical controller claims without a real run.

**Resource and animation pass:** `scripts/resolve.gd` owns stamina and magic recovery. `scripts/player.gd` spends on the accepted action, braces/parries visibly with the blade and rejects unaffordable input. `scripts/arena.gd` carries resources and HP between rooms and applies the chosen reward exactly once, whether a combat boon or a recovery/capacity reward. The final melee slot in Twin Relays uses the Breaker variant. `tests/refinement_smoke.gd` verifies live input spending, sword defence and all six reward routes. Verify human feel and resource balance in the rendered game before adding further rooms.

**Brief milestone update:** `scripts/force_crate.gd` owns movable prop momentum and hit-once contact. Player E/C select a single eligible crate using aim and cover; E retains its direct push. Arena room two exits into room three on Enter, preserving HP and reserves; room three owns the actual run-clear condition. `scripts/enemy.gd`'s `forge_warden` exposes the three attack patterns and `scripts/level_layout.gd` builds Crown Chamber. No procedural routing or permanent progression yet. Next development goal: a real cross-power build interaction before expanding the run generator; then playtest rendered feel on Windows.
