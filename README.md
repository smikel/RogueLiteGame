# Parallax Forge — RogueLiteGame

A native isometric 3D action roguelite prototype, made with Godot and original low-poly geometry. **The proving room is playable:** duel a blade warden while a ranged warden fires across the room. Dodge, parry, knock enemies back, or turn a projectile against its shooter. Win or lose, restart without relaunching.

## Play on Windows or Linux

1. Download and extract this branch or clone it. Install the standard (not .NET) [Godot 4 editor](https://godotengine.org/download/). This build was verified with **Godot 4.8 Stable**, using the **Compatibility** renderer.
2. In Godot Project Manager choose **Import**, select the extracted `project.godot`, and open it. Press **F5**. Alternatively, from the project folder run `godot --path .` if Godot is on PATH.
3. Try a normal fight, then try returning an amber bolt. Face its source and tap guard just before it reaches you. Holding guard blocks frontal damage but will not keep re-triggering a parry.

| Action | Keyboard and mouse | Xbox-style pad |
|---|---|---|
| Move / aim | WASD or arrows / mouse | Left / right stick |
| Light / heavy | Left / right click (or J / K) | X / Y |
| Guard / timed parry | Q | LB |
| Dodge | Space with a move direction | A with left stick |
| Telekinetic push | E | B |
| Restart | R | Start |

## Evidence and limitations

Run `godot --headless --fixed-fps 60 --path . --script res://tests/combat_smoke.gd` from the project root. This loads the actual game entry scene, checks movement and combat timing, returns a real AI-fired projectile, drives a full win through inputs, and verifies defeat and fresh replays.

This is a source project, not a standalone Windows executable or browser export. No physical gamepad, rendered playthrough, low-spec frame rate, full roguelite run, save or build variety has been verified. Gamepad mappings are configured. The arena prioritises readable patterns; combat feel and challenge tuning are still open.

- [DESIGN.md](DESIGN.md): complete design and long-term scope.
- [PLAN.md](PLAN.md): build sequence and acceptance gates.
- [AGENTS.md](AGENTS.md): current handoff and ownership.
