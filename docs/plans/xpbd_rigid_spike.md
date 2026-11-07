# XPBD rigid body spike

Status: passed on 2026-11-07. Test only, no engine API.

## Question

Can one XPBD solver replace the sequential impulse rigid layer? The engine
currently runs XPBD for soft bodies and sequential impulses for rigid bodies.
That split is a hybrid, and soft and rigid coupling is one way only.

## Method

The spike lives in `engine/xpbd_rigid_spike_test.odin`. It is package private
and ships only with the tests.

It reuses the existing engine pieces:

- `Rigid_World` owns the bodies, shapes, joints, and contact list.
- `_rigid_world_generate_contacts` builds the two-point contact manifolds.
- Revolute joints keep their local anchors and use a 2x2 block solve.
- Circle, polygon, and chain shapes are the same ones the impulse layer uses.

It replaces only the solver. Each fixed step runs eight substeps. Each substep:

1. Predicts position and rotation from velocity and gravity.
2. Rebuilds contacts against the predicted poses.
3. Solves revolute joints and contacts in four position iterations.
4. Recovers velocity from the position and rotation change.

A contact has two anchor sets. The predicted anchors drive the normal
constraint with the measured penetration. The start-of-substep anchors drive
the tangent constraint, so friction sees the motion of the substep. Normal and
tangent response accumulate per substep, and the tangent response is clamped
to `friction * normal_response`.

## Result

Tests in `engine/xpbd_rigid_spike_test.odin`:

| Test | Result |
|---|---|
| Three-box stack | Centers 60.05, 20.10, -19.85 against 60, 20, -20. Tip under 0.01 rad. |
| Six-box stack | Within 4 px of the expected centers. Worst tip 0.13 rad. |
| Revolute anchor | Worst drift under 0.001 px over 4 s. |
| Wheel from spin | Spin 10 rad/s becomes rolling. Travels 209 px. Slip 0.17 px/s. |

A one-off slope check also held a box with friction, with the box rotation
matching the slope. It is not part of the spike tests.

## Limits

The spike does not prove the full migration:

- Soft and rigid coupling is still not shared. Two-way cloth on a box is not
  tested.
- Slider springs, motors, restitution, sleeping, and continuous collision are
  not ported.
- Four iterations are needed for the six-box stack. Two iterations collapse it,
  so stacking stability depends on the iteration budget.
- Contacts are rebuilt each substep with no cache or warm start. Other gravity
  values and timesteps may need retuning.
- `Rigid_World` is still the storage. The spike swaps the solver, not the whole
  world model.
- Static chain contacts are skipped. Only circle and polygon contacts run.
- Pair checks are brute force, as in the current layer.

## Recommendation

Go, as a staged migration. The risk that blocked the first decision, stacking
stability, is manageable with substepping and four position iterations.

Suggested order:

1. Keep `Rigid_World` as the public facade and move integration, contacts, and
   joints onto the XPBD solver.
2. Port all rigid tests and the spike tests to the new backend.
3. Replace one-way particle pushout with shared contacts for two-way coupling.
4. Move Trials and the physics demo to the new backend, then retune suspension
   and motor values.
5. Delete the sequential impulse solver after the full gate passes.

Do not delete the working rigid layer until the port passes the same tests. The
migration is a multi-commit phase, not a single change.
