"""Role-scoped contest referee for the existing sampled 3D movement stream.

The owning simulation still runs physics. A remote result is bounded by the
server-observed completed motion/continuous hold, not a free-standing number.
"""
import math

CONTEST_MODES = (0, 4, 6, 1, 5, 9, 100, 102, 10, 3, 101, 103, 104)
CONTEST_EXERCISES = (0, 1, 3, 4, 5, 6, 9, 10)
MATS = ((-2.7, 5.2), (0., 5.2), (2.7, 5.2), (-2., 9.2), (1.2, 9.2))


def contest_location(duel, station, pos):
    if duel.get("station") != station or not isinstance(pos, list) or len(pos) < 3:
        return False
    if station >= 0:
        return True  # owning game also checks distance to this numbered station
    mat = duel.get("mat")
    return (duel.get("ex") == 1 and isinstance(mat, list) and len(mat) == 3
            and all(type(v) in (float, int) and math.isfinite(v) for v in mat)
            and any(math.hypot(mat[0]-x, mat[2]-z) < .15 for x, z in MATS)
            and math.hypot(pos[0]-mat[0], pos[2]-mat[2]) <= 2.1)


class ContestReferee:
    def __init__(self, duel, epoch, now):
        self.exercise = duel["ex"]
        self.mode = duel.get("mode", self.exercise)
        self.station = duel["station"]
        self.kg = duel.get("kg", 0)
        self.mat = duel.get("mat")
        self.epoch = epoch
        self.start = now
        self.last = None
        self.turned = False
        self.reps = 0
        self.best = self.hold = 0.
        self.last_count = 0

    def observe(self, state, station, now):
        ex = self.exercise
        valid = (station == self.station and state[4] == 1 and state[5] == ex
                 and abs(state[9]-self.kg) < .01 and (ex != 0 or state[10] == 0)
                 and state[12] >= .95)
        if self.mat:
            valid = valid and math.hypot(state[0]-self.mat[0], state[2]-self.mat[2]) <= .9
        if not valid:
            self.last = None
            self.turned = False
            self.hold = 0.
            return
        dt = 0. if self.last is None else now-self.last
        self.last = now
        if not 0 <= dt <= .75:
            self.turned = False
            self.hold = 0.
            dt = 0.
        if self.mode == 100 or ex in (3, 4, 9, 10):
            # Hang keeps a different rest pose; its continuous timer is emitted
            # only while the hands remain on the bar. Plank/statics must be held.
            if state[18] <= 0 or (ex != 9 and (state[6] < .85 or state[8] < .89)):
                self.hold = 0.
            else:
                self.hold += dt
                self.best = max(self.best, min(self.hold+.12, state[18], now-self.start))
        else:
            height = state[6] if ex != 5 else 1.-state[6]
            if height >= .78:
                self.turned = True
            if self.turned and height <= .22:
                self.reps += 1
                self.turned = False
            self.last_count = max(self.last_count, int(state[17]))

    def certify(self, ex, kg, grip, reps, hold, now):
        if ex != self.exercise or abs(kg-self.kg) > .01 or (ex == 0 and grip != 0):
            return 0, 0.
        elapsed = max(0., min(150., now-self.start))
        if self.mode == 100 or ex in (3, 4, 9, 10):
            return 0, math.floor(10.*min(hold, self.best, elapsed)+1e-8)/10.
        return min(reps, self.reps, self.last_count, int(elapsed/.25)), 0.
