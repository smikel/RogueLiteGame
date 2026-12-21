# RogueLiteGame: Make one fight worth replaying

**Status:** Three playable encounters, including an initial reward choice, telekinetic props and the Forge Warden on `review/playable-prototype`. Native headless combat and replay checked; visual playtest and hardware targets are still pending. Target native Windows/Linux, Godot 4, Compatibility renderer, typed GDScript, third-person chase camera and original low-poly sci-fi fantasy. The appeal is turning defence into offence: parry a blade to open a heavy strike, or send a ranged bolt back while another enemy closes in. Use the supplied games as feel references, not assets, names or story.

[DESIGN.md](DESIGN.md) is the full design brief. This plan orders the work; it does not remove features from the design.

## First playable: the proving room

1. **Move and strike.** One original grey-box arena, close shoulder camera, energy blade, collision and a target dummy. Camera-relative movement and directional attacks on keyboard/mouse and controller. Left mouse attacks, right mouse opens the timed parry and can be held for guard. Keep attack recovery and a missed-parry penalty before expanding movesets. Pin the working Godot minor in the README. F5 and `godot --path .` must open the same room.
2. **Win a duel.** Add a visibly telegraphed swordsman, buffered light combo, slower heavy posture strike, held guard, timed parry and directional roll. One impact per swing per target. Parry opens a punish window; holding guard must not repeatedly parry. A roll must stop protecting the player when its invulnerability ends. Show the outcome through pose, sound and impact feedback, not HUD text alone.
3. **Win the mixed encounter.** Add a ranged enemy. A well-timed parry reflects a bolt that can hit a foe; ordinary guard does not. Add restart on defeat and replay on clear. Retry resets health, posture, projectiles, timers and enemy state. Exercise this from a fresh checkout using the actual game entry point.

**Tuning, not promises.** Start at 60 physics ticks/s. Try a 100–150 ms input buffer and parry window, 150–220 ms roll invulnerability and 30–70 ms hitstop. Record actual settings and test their boundaries. Make sure buffered input during recovery or hitstop is consumed once. Raise the tick rate only if measurements justify it. Initial target: UHD 620-class hardware at 720p/60. Steam Deck 800p/60 and Ally X 1080p/120 are later targets, not measured results. [Godot renderer reference](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html).

**Exit gate.** Demonstrate an intentional parry and punish, failed parry, a roll through impact, a reflected hit with no double damage, and a clean retry after both defeat and victory. Play the duel and mixed encounter on both input schemes where hardware is available. Record build, controls, observed results, hardware, resolution and frame times, plus which checks were headless or untested. Tune before expanding if dodging or mashing makes defence irrelevant.

## After the room

1. **First pass shipped:** push and pull a real moving crate.
2. **First pass shipped:** the Forge Warden has a sweep, overhead and reflectable bolt in Crown Chamber.
3. **In progress:** build on the existing three boons and three resource rewards so powers interact to create distinct playstyles. First slice: Mirror Edge turns a successful projectile return into a visible, cover-blocked lightning arc to one other foe within 3.5 m. Pick it after Ember Threshold; parry a bolt back into the shooter with another foe nearby in Twin Relays. Held guard and other rewards do not arc. Full split-projectile Reflector and other example builds remain open.
4. **In progress:** one seeded fork after Twin Relays. Take the direct Crown Chamber entrance or risk Iron Spur’s two foes to recover magic before the boss. The seed selects the flank and chooses between a long-screen fight against a blade and a marksman and a short-screen fight against twin blades; manually launch with `godot --path . -- --run-seed=42` to reproduce the same variant. A full run should eventually target 25–45 minutes.
5. Add a versioned local save for permanent sidegrades and unlocks, a second weapon and more content.

Push each working increment. See [AGENTS.md](AGENTS.md) for file ownership, playtest evidence and the first task.
