# RogueLiteGame design brief

**Current direction after the first playtest:** Use a third-person shoulder/chase camera in the spirit of Sekiro, Jedi and Lies of P, with original bold, stylised colour and lighting inspired by Hades. Left mouse attacks, right mouse parries (hold for guard), and misses/attack recovery should make spam a losing habit. This supersedes the fixed-isometric camera recommendation in the original brief below; its combat, run and progression ideas still stand.

**Godot 4 with lightweight 3D graphics and a fixed isometric camera would be my recommendation.** It would allow you to combine the speed and replayability of Hades with the precision melee combat of Lies of P and the freedom of Jedi Knight, without requiring a powerful gaming PC.

The key is to invest development effort in combat responsiveness, enemy behaviour and build variety rather than graphical fidelity.

## 1. Engine comparison

| Engine | Low-spec performance | Development speed | 3D melee suitability | Overall suitability |
|---|---|---|---|---|
| **Godot 4** | Excellent | Excellent | Very good | **9.5/10** |
| Unity (URP) | Very good | Very good | Excellent | 8.5/10 |
| Unreal Engine 5 | Moderate | Good | Excellent | 7/10 |
| Raylib | Excellent | Slow | Good | 7/10 |
| Bevy (Rust) | Excellent potential | Moderate | Good | 7/10 |
| Three.js | Good | Good | Moderate | 6.5/10 |
| GameMaker | Excellent | Excellent | Limited for 3D | 6/10 |

These are subjective suitability ratings for your particular concept, rather than measured engine benchmarks.

Godot offers three renderers. Its Compatibility renderer is specifically designed for older hardware and games that do not require advanced graphical features. It also supports native desktop and browser exports. [Godot Engine documentation](https://docs.godotengine.org/en/stable/about/system_requirements.html?utm_source=chatgpt.com)

## 2. Recommended visual approach

I would use **fully 3D characters and environments with a 2.5D gameplay perspective**.

| Approach | Performance | Combat potential | Development effort |
|---|---|---|---|
| Pure 2D, like Dead Cells | Excellent | Good | Moderate |
| Isometric sprites, like Hades | Excellent | Very good | High art workload |
| **Low-poly 3D, fixed camera** | **Very good** | **Excellent** | **Moderate** |
| Third-person 3D, like Lies of P | Good | Excellent | High |
| First-person 3D, like Jedi Knight | Good | Very good | High |

Low-poly 3D offers several advantages:

- Actual weapon movement and collision detection.
- Reusable skeletal animations across characters.
- Directional parrying and blocking.
- Physics-based telekinetic abilities.
- Reflecting projectiles with melee weapons.
- Environmental interactions and destructible objects.
- Procedurally assembled environments.
- Less need to create individual sprites for every attack direction.

A stylised art direction with dark environments, colourful energy weapons, bright attack trails and distinctive enemy silhouettes could look excellent without expensive rendering.

## 3. Core combat design

I would aim for something between **Hades' fluidity and Sekiro's precision**, with Jedi Knight's creative use of supernatural abilities.

| Mechanic | Implementation |
|---|---|
| Light attack | Fast directional combo |
| Heavy attack | High posture damage and guard breaking |
| Block | Sustained defence that consumes stamina or guard |
| Perfect parry | Precise timing, damages enemy posture |
| Dodge roll | Directional movement with brief invulnerability |
| Projectile deflection | Return ranged attacks towards enemies |
| Weapon clash | Interrupt or contest opposing melee attacks |
| Execution | Triggered when enemy posture breaks |
| Force push | Knock enemies into walls, hazards or each other |
| Force pull | Pull enemies into melee range |
| Telekinesis | Grab and throw enemies and environmental objects |
| Energy blade throw | Ranged attack with returning weapon |
| Weapon stance | Changes attack patterns and defensive capabilities |

### Combat responsiveness

This should be the highest development priority.

| Parameter | Initial tuning target |
|---|---:|
| Rendering frame rate | 60–144 FPS |
| Combat physics tick rate | 120 Hz, subject to profiling |
| Input buffer | 100–150 ms |
| Perfect parry window | 100–150 ms |
| Dodge invulnerability | 150–220 ms |
| Light attack wind-up | 80–150 ms |
| Hitstop | 30–70 ms |
| Movement acceleration | Near instantaneous |

These are starting values to playtest, not fixed requirements.

Avoid excessively long animations that prevent players from responding to attacks. However, retain enough attack commitment that positioning and timing matter.

## 4. Weapon variety

Weapons should fundamentally change how the game plays rather than simply altering damage.

| Weapon | Playstyle | Unique mechanic |
|---|---|---|
| Single energy blade | Balanced duelling | Superior parry and riposte |
| Dual blades | Fast aggression | Combo-based bonuses |
| Double-ended blade | Crowd control | Wide projectile deflection |
| Heavy energy sword | Slow, powerful | Posture destruction |
| Energy spear | Range and precision | Thrust and counterattacks |
| Energy whip | Unconventional reach | Pull and entangle enemies |
| Blade and shield | Defensive | Absorb and release energy |
| Telekinetic blades | Magical | Remotely controlled attacks |
| Energy gauntlets | Close quarters | Grabs and rapid strikes |

Each weapon could have its own moveset, parry characteristics, upgrade tree and special attacks.

## 5. Roguelite ability system

The most important lesson from Hades is that upgrades should interact with each other to create fundamentally different builds.

### Ability schools

| School | Example abilities |
|---|---|
| Gravity | Pull, push, crushing fields, black holes |
| Lightning | Chain attacks, electrified weapons, stunning |
| Time | Slow enemies, delayed strikes, afterimages |
| Kinetic | Shockwaves, momentum, ricochets |
| Void | Teleportation, phasing, life drain |
| Flame | Burning weapons, explosions, persistent damage |
| Frost | Freeze, shatter, slowing fields |
| Psionic | Mind control, illusions, summoned blades |

### Example emergent builds

| Build | Ability interactions |
|---|---|
| Reflector | Perfect parries reflect projectiles that split and chain lightning |
| Gravity duellist | Pull enemies together, then unleash area melee attacks |
| Time assassin | Perfect dodges slow time and create attacking afterimages |
| Kinetic berserker | Heavy attacks launch enemies, causing collision damage |
| Telekinetic master | Floating weapons attack independently while you defend |
| Frost executioner | Parries freeze enemies; heavy attacks shatter them |

Upgrades should introduce new mechanics, not just "+10% damage".

## 6. Enemy design

A smaller number of mechanically distinct enemies would be better than dozens of similar enemies.

| Enemy | Combat challenge |
|---|---|
| Swordsman | Basic parry timing |
| Duelist | Feints and chained attacks |
| Heavy guardian | Guard breaking and dodging |
| Rifleman | Projectile deflection |
| Sniper | Positioning and precise timing |
| Shield bearer | Flanking and telekinesis |
| Force wielder | Displacement and ranged abilities |
| Assassin | Fast movement and reaction speed |
| Swarm creature | Crowd control |
| Elite weapon master | Stance changes and advanced attack patterns |

Enemies should coordinate. For example, a swordsman pressures you while a rifleman fires from range, creating opportunities to parry a melee attack and then deflect a projectile into another enemy.

## 7. Procedural generation

I would avoid fully random terrain generation initially. Instead, use **handcrafted modular combat arenas assembled into procedurally generated runs**.

A run could follow this structure:

```text
Hub
 └── Choose weapon and starting ability
      └── Region 1
           ├── Combat encounter
           ├── Choose reward
           ├── Branching paths
           ├── Elite encounter
           └── Boss
                └── Region 2
                     └── Region 3
                          └── Final boss
```

Randomise room selection, enemy combinations, spawn positions, hazards, environmental objects, rewards, merchants and bosses' modifiers.

This provides replayability while retaining control over encounter quality.

Permanent progression should primarily unlock weapons, abilities, stances, characters and new regions rather than making the player overwhelmingly powerful through stat increases.

## 8. Target system requirements

With disciplined development, I would set the following performance targets.

| Hardware | Target |
|---|---|
| Intel UHD 620 integrated graphics | 720p, 60 FPS |
| AMD Vega 8 integrated graphics | 1080p low, 60 FPS |
| GTX 1050 | 1080p, 60–120 FPS |
| Steam Deck | 800p, 60 FPS |
| ROG Ally X | 1080p, 120 FPS |
| System RAM | 4 GB minimum, 8 GB recommended |
| Installation size | Under 2 GB |
| Room loading | Under 1 second where practical |

These are proposed development targets, not benchmarked performance estimates.

To achieve them, use simple geometry, baked lighting, limited dynamic shadows, inexpensive energy-blade shaders, pooled projectiles, simplified collision shapes and limited rigid-body simulation. Avoid volumetric lighting, expensive reflections and unnecessary post-processing.

## 9. Recommended technology stack

| Component | Technology |
|---|---|
| Engine | Godot 4 |
| Renderer | Compatibility initially; benchmark Mobile later |
| Language | Typed GDScript |
| Performance-critical code | C++ GDExtension only if profiling warrants it |
| Physics | Built-in 3D physics |
| Character models | Blender |
| Animations | Reusable skeletal animations |
| Combat architecture | State machines and swept weapon hit detection |
| Ability system | Data-driven Godot Resources |
| Procedural generation | Seeded modular room generation |
| Save system | Versioned local saves |
| Input | Native controller and keyboard/mouse support |
| Distribution | Native Windows and Linux builds |
| Development | GitHub, VS Code and Codex |

## 10. Development priorities

| Phase | Deliverable |
|---|---|
| 1 | One arena, player movement and one weapon |
| 2 | Attack combos, blocking, parrying and rolling |
| 3 | Melee and ranged enemies with projectile deflection |
| 4 | Telekinetic powers and environmental interactions |
| 5 | One boss with multiple attack patterns |
| 6 | Randomised abilities and synergistic builds |
| 7 | Procedural rooms and complete run structure |
| 8 | Permanent progression and additional weapons |
| 9 | Performance optimisation, sound and visual polish |
| 10 | Expanded content and difficulty scaling |

**Do not build the roguelite systems until fighting a single enemy is genuinely enjoyable.** A grey-box arena containing a player, a swordsman and a ranged enemy should already be fun to play repeatedly.

## Overall recommendation

| Design decision | Recommendation |
|---|---|
| Engine | Godot 4 |
| Perspective | Isometric 3D with fixed camera |
| Art style | Stylised low-poly sci-fi fantasy |
| Combat speed | Hades |
| Combat precision | Sekiro / Lies of P |
| Weapon and magical freedom | Jedi Knight |
| Build variety | Hades II |
| Run duration | 25–45 minutes |
| Simultaneous enemies | Initially 5–15 |
| Primary performance target | Integrated graphics at 60 FPS |
| Main selling point | Skill-based melee combat combined with emergent magical builds |

The strongest differentiator would be making **parrying, projectile deflection, telekinesis and environmental interactions central to the roguelite ability system**. Rather than simply becoming more powerful during a run, the player develops entirely different ways of fighting.

Godot should be more than sufficient for this. The biggest technical challenge will not be graphics or engine performance, but making melee combat feel consistently precise, responsive and satisfying.
