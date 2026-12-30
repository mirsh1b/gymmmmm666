# Resident simulation

`res://npc_crowd.gd` is the public Node3D used by the game and tests. It owns
the live roster, navigation grid, scene nodes, save worker and host lease. Its
delegates accept that same crowd; they do not create a second simulation.

| Change | Open first |
| --- | --- |
| Population settings, migration, checkpoints, disk saves | `roster.gd` |
| Frame step, network ownership, gathering nearby players | `tick.gd` |
| Routes, collision clearance, traffic and court spacing | `navigation.gd` |
| Conversations with players, collision reactions | `player_interactions.gd` |
| Social goals, pairing, benches and leisure parties | `leisure.gd` |
| Station reservations, workout phases and simulation | `training.gd` |
| Choosing an exercise/intensity and estimating capacity | `training_plan.gd` |
| Workout execution, fatigue, failure, progress | `../npc_training.gd` |
| Invitations, challenges, duel ownership and scoring | `duels.gd` |
| Snapshot poses, actors, nameplates and event banner | `presentation.gd` |

Edit a delegate for behavior. Keep the matching facade signature compatible if
it is used by a scene, another subsystem or a test. Population count and
visibility are separate; distance must not pause a resident's simulation.

### Resident rounds

`neighborhood_rounds.gd` runs only on the owning simulation and only at a natural
leisure decision. IDs 10–29 use two individual habits each, visit actual on-site
fixtures, observe from a reachable point, then walk back. The two legs reuse
`social_walk` and the existing saved `social_next` string. No trade, equipment
or training reward is generated. Ambient visits yield to real players and
inclement weather. Ordinary exercising regulars 0–9 keep their original plan.
See [behaviour and verification](../docs/NPC_NEIGHBORHOOD_ROUNDS.md).
