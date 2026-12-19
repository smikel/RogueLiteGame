# Parallax Forge — RogueLiteGame

A native third-person 3D action roguelite prototype, made with Godot and original low-poly geometry. The closer shoulder view, ink-dark stone, ember lights and teal blade begin a graphic fantasy art direction. **Two fights are playable:** clear Ember Threshold, pick one combat boon, then face three wardens at the Twin Relays. Dodge, parry, knock enemies back, or turn a projectile against its shooter. Win or lose, start again without relaunching.

## Play on Windows or Linux

1. Download and extract this branch or clone it. Install the standard (not .NET) [Godot 4 editor](https://godotengine.org/download/). This build was verified with **Godot 4.8 Stable**, using the **Compatibility** renderer.
2. In Godot Project Manager choose **Import**, select the extracted `project.godot`, and open it. Press **F5**. Alternatively, from the project folder run `godot --path .` if Godot is on PATH.
3. Try a normal fight, then try returning an amber bolt. Face its source and tap right mouse just before it reaches you. A missed parry leaves a recovery gap; holding right mouse becomes a normal frontal guard. Attacks now have committed wind-up and recovery, and holding left mouse does not repeat the combo.

| Action | Keyboard and mouse | Xbox-style pad |
|---|---|---|
| Move / look | WASD or arrows / mouse | Left / right stick |
| Light / heavy | Left click / F (or J / K) | X / Y |
| Timed parry / guard | Tap / hold right click (or Q) | Tap / hold LB |
| Dodge | Space with a move direction | A with left stick |
| Telekinetic push | E | B |
| Choose a reward after the first win | Click or press 1–6 | D-pad and A |
| Pause or recapture the mouse | Esc / Resume | — |
| Restart the two-room attempt | R | Start |
| Toggle combat sound | M | — |

**Gravity Well** improves push knockback and cooldown. **Mirror Edge** widens the parry window and strengthens reflected bolts. **Phase Step** extends dodge protection and shortens its cooldown. Or pick **Field Mend** (+45 vitality), **Ether Flask** (+40 magic and +20 capacity), or **Iron Breath** (+35 stamina and +20 capacity). Health, stamina and magic carry into the next room; starting a new attempt resets them. Successful sword parries restore 4 stamina and 8 magic. A normal block costs 8 stamina; without it the hit gets through. Light/heavy attacks cost 7/14 stamina, dodges cost 12, and pushes cost 22 magic.

## This playtest pass

Footwork is faster, a dodge bursts off the line then settles, and movement comes back during strike recovery without letting you cancel into instant repeat attacks. Melee enemies plant, wind up, step into the swing and recover. Only contact gives the camera a small kick; a swing that misses makes a soft whoosh. Press **H** to turn camera impact motion off, or **M** to mute.

## Two arena layouts

**Ember Threshold** keeps sightlines open but puts a low plinth underfoot to split the approach. It blocks movement, not bolts. **Twin Relays** adds two waist-high screens on the flanks that can catch incoming or reflected bolts. Move around a relay for a fresh angle; the wardens can reposition rather than relying on a static arena.

The player braces and deflects with the sword, not a summoned shield. Held guard, absorbed block, and timed parry have different poses. The rematch adds a violet Breaker whose long overhead tell opens a larger recovery window; use the relay corners to separate threats.

## Evidence and limitations

Run `godot --headless --fixed-fps 60 --path . --script res://tests/combat_smoke.gd` from the project root. This loads the actual game entry scene, checks movement and combat timing, returns a real AI-fired projectile, drives both fights to victory through inputs, verifies defeat and fresh replays, and checks that boon selection changes actual combat timing or damage.

This branch contains the source project; a portable Windows build may be provided separately. There is no browser export. No physical gamepad, rendered playthrough, low-spec frame rate, full roguelite run, permanent save or procedural rooms have been verified. Gamepad mappings are configured. Run `godot --headless --fixed-fps 60 --path . --script res://tests/third_person_smoke.gd` to check physical event mappings, camera-relative movement and anti-spam behavior using synthetic events. `res://tests/impact_smoke.gd` separately checks movement speed, real hit versus miss, and contact feedback. `res://tests/refinement_smoke.gd` tests live meter spending and recovery, sword poses, all six reward inputs and the Breaker attack. The arena prioritises readable patterns; combat feel and challenge tuning are still open.

- [DESIGN.md](DESIGN.md): complete design and long-term scope.
- [PLAN.md](PLAN.md): build sequence and acceptance gates.
- [AGENTS.md](AGENTS.md): current handoff and ownership.
