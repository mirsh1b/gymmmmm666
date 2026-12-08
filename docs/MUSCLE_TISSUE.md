# Muscle tissue simulation (native PC)

54 independent functional bundles (27 per side). Each has activation, normalized
fiber length and velocity, passive force, elastic tendon strain, fatigue and
local fluid volume. The original skeleton supplies solved joint angles; a
muscle-specific moment-arm approximation maps those angles to musculotendon
length. A stable damped series-compliance model integrates force-length,
force-velocity and passive stretch. Slow/fast fiber mixtures change activation,
fatigue and recovery rates; fiber velocity is measured independently from the
joint path. Tendon slack ratios distribute total path length between tendon
extension and fiber contraction. Active ragdoll keeps tension while limp
ragdoll reduces activation but preserves passive stretch. The visible cross-section uses approximate
constant fiber volume (radius proportional to inverse square root of length),
plus transient fluid volume. GPU masks split the former 16 regions into
bilateral muscle subregions. Existing 16 persistent growth channels and six
gameplay attributes remain unchanged; new states are transient and derived
locally from the replicated pose, load and pump. No new save schema.

Reference: Hill-type active/passive/tendon concepts, OpenSim Millard 2012
documentation: https://opensimconfluence.atlassian.net/wiki/spaces/OpenSim/pages/53090555
Original implementation and game-specific coefficients; not a calibrated
OpenSim model, anatomical atlas, per-cell simulation, volumetric FEM or
muscle-driven locomotion. Tendon geometry and forces are reduced-order
approximations, and forces do not feed back into the gameplay skeleton.
All 30 NPCs retain existing active gameplay simulation; tissue updates follow
their existing displayed pose cadence. Full desktop performance needs
measurement on actual hardware. Tests cover volume, independent sides,
passive stretch, fatigue, workout pose and 30-athlete numerical stability.
