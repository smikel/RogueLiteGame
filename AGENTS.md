# Working on the proving room

Read [DESIGN.md](DESIGN.md) for the full game vision, then [PLAN.md](PLAN.md) and the current handoff for what to build next. The paths and commands below are proposed until a runnable commit verifies them.

## First assignment: one integrator, no parallel edits yet

From current `main`, build only milestone 1: a launchable Godot project with a fixed camera, bounded arena, camera-relative movement and a directional energy-blade strike against a dummy. Give the dummy a visible hit response and a reset. Define keyboard/mouse and gamepad controls in Godot's Input Map. Use original primitives with no external packages or downloaded assets needed.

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

**Current handoff:** Planning only. No project, controls, scenes, binaries or test results. Next ticket: build the movement-and-dummy arena above. Enemy encounters, telekinetic combat, bosses, procedural runs, saves and polish are later work.
