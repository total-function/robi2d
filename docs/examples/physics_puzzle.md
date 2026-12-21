# Physics puzzle

The physics puzzle is a Wave 4a slice. One crane holds a rigid crate on a soft
rope. The player moves the trolley, releases the crate, and tries to drop it on
the goal pad. A reset rebuilds the rope, crate, and goal.

## Run

```sh
make run GAME=examples
make test-game GAME=examples
make headless GAME=examples
make play SCENARIO=physics_puzzle_goal
```

Open the scene with `--example Physics_Puzzle`. The scenario fields it expects
are listed at the end of this page.

## Controls

| Action | Keyboard | Gamepad | Mouse |
|---|---|---|---|
| Move the crane | `A`, `D`, left, right | Left stick or D-pad left/right | |
| Drag the crane | | | Left mouse button on the trolley |
| Release the crate | `Space` | South face button | |
| Reset the puzzle | `R` or the HUD button | Left shoulder or the HUD button | |
| Leave the scene | HUD button | | |

A key, the stick, or the D-pad moves the crane at 260 pixels per second. The
inputs combine and clamp to the range -1 to 1, so holding two does not move
faster. A mouse drag moves the crane at the same speed toward the pointer. The
crane stops at both rail ends. The crate cannot be released twice.

## Loop

`scene_update` reads the keys, gamepad, and mouse, moves the trolley, and
handles release and reset. `scene_fixed_update` calls `physics_world_step` once
per fixed step and then checks the crate pose.

The rope is pinned at the top. The crate hangs from the last rope particle
through a soft-to-rigid joint. Moving the trolley translates the whole rope, so
the pin keeps its place and the joint carries the crate.

The crate is a dynamic box with linear and angular damping. The damping acts as
a crane brake, so the load settles instead of swinging forever. The goal is a
static chain at the pad's top edge. A second chain below is the catch floor.

The crate wins when its center is inside the pad, its bottom edge is near the
pad top, and its vertical speed is low. A crate that falls past the pad marks
the attempt as missed. A reset keeps the attempt count.

## Engine features

- `engine.Physics_World` with one soft rope, one rigid box, two static chains,
  and one soft-to-rigid joint.
- `physics_soft_add_rope` with 16 segments and the first particle pinned.
- `physics_rigid_add_polygon` for the crate and `physics_rigid_add_chain` for
  the goal and floor.
- `physics_joint_add_soft_rigid` and `physics_joint_remove_soft_rigid` to hang
  and release the crate. See the wall below.
- `physics_world_step` at the fixed step, with the built-in soft-to-rigid
  contact coupling.
- `physics_world_clear` for the reset. The reset reuses the solver storage.
- Shapes only: the rope is a polyline, the crate is a polygon, and the goal is a
  rect. The slice adds no asset pack files.

## The soft-to-rigid joint wall

The plan expected no soft-to-rigid joint. The first try pinned the last rope
particle to the crate anchor each fixed step with
`physics_soft_set_particle_position`. That only made the rope follow the crate.
The crate still fell at full gravity, so the crane could not hold or carry it.

The engine now has a small soft-to-rigid joint:

```odin
joint, ok := engine.physics_joint_add_soft_rigid(
	&world,
	rope,
	last_particle,
	crate,
	{0, -32},
)
// later, to drop the crate
engine.physics_joint_remove_soft_rigid(&world, joint)
```

The joint runs inside every substep of `physics_world_step`. It is a distance
constraint between one soft particle and a local point on a rigid body. The
particle and the body share the position correction by inverse mass and
inertia. The joint wakes a sleeping side when the joint stretches by more than
2 pixels. Both sides can sleep together, so a resting crane stops paying for
the joint.

The crate anchor sits 6 pixels above the crate top. A rope particle at the
surface would overlap the crate, and the soft-to-rigid contact pass would push
it out on every substep. The joint would fight that contact and keep both
bodies awake.

The joint stores the soft body handle, so `physics_soft_remove` makes it stale
safely. A removed joint keeps its slot and sets `removed`, so other handles keep
their index. The engine tests cover the hold, the removal, a bad particle index,
and a sleeping crate that wakes when the rope moves.

A rigid removal API is not in this slice. The crate does not break, so the slice
does not need `physics_rigid_remove`. The missing removal stays a wall for a
later puzzle that breaks or consumes a body.

## Pressure report

Measured in the debug test runner on the development machine:

| Item | Result | Budget |
|---|---|---|
| One fixed step | 0.22 to 0.34 ms | 2 ms |
| Rope particles | 17 | none |
| Rope constraints | 30 | none |
| Dynamic rigid bodies | 1 | none |
| Static chains | 2 | none |
| Joint drift at rest | under 1 px on a 50 px test rope | none |

Soft step cost is the largest part of the step. The joint adds one solve per
substep per joint. The rope and crate sleep after about 0.5 s at rest. A crane
move wakes the rope, and the joint wakes the crate.

The crate damping is 3.0. Without it the load swings for many seconds and the
release timing becomes unpredictable. With it the crate settles near the crate
anchor in about 3 s.

## Tests

`game/examples/physics_puzzle_test.odin` runs headless and adds no window:

- The rope runs 180 fixed steps at rest. Every particle stays finite and within
  12 pixels of its start.
- The crane moves over the goal, waits, releases, and the crate lands on the
  pad.
- A reset restores the rope particles, the crate position, the anchor, the goal
  rect, and the win and miss flags. The attempt count is kept.
- The gamepad axis combines with keys and clamps to -1 to 1. The stick moves
  the crane, the south face releases, the left shoulder resets, and the camera
  returns to its fixed view.
- A cost check logs one fixed step and fails above 2 ms.

`engine/physics_rigid_test.odin` covers the new joint at the engine level.

## Scenario fields

The scenario `game/examples/scenarios/physics_puzzle_goal.json` holds `D` for
45 frames, waits 240 frames, then presses `Space`. It expects
`final.finished` to be true. The shell trace reads these fields from
`Physics_Puzzle_Scene_Data`:

| Trace field | Source |
|---|---|
| `finished` | `scene.world.won` |
| `x`, `y` | `physics_puzzle_world_crate_position(&scene.world)` |
| `score` | `scene.world.attempts` |
| `count` | `scene.world.released ? 1 : 0` |
| `time` | `scene.world.elapsed` |
