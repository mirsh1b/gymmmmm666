"""Analytical surface water and automatic fronts; identical units/IDs to weather/climate.gd."""
from math import exp, fmod

WEATHER_AUTO = 7
CLIMATE_PERIOD = 480.
CLIMATE_END = (90., 155., 200., 282., 322., 375., 421., 480.)
CLIMATE_MODES = (0, 3, 4, 1, 4, 6, 5, 0)
CLIMATE_TAU = (76., 32., 235., 112., 155., 220., 47.)


def climate_at(selection: int, age: float, wetness: float, seconds: float) -> tuple[float, float]:
    """Advance the saved snapshot for an arbitrary heartbeat, without server ticking."""
    def water(mode, value, dt):
        target = float(mode == 1)
        return target + (value-target) * exp(-dt / CLIMATE_TAU[mode])

    seconds = max(0., seconds)
    if selection != WEATHER_AUTO:
        return (age+seconds) % CLIMATE_PERIOD, water(selection, wetness, seconds)
    left = min(seconds, CLIMATE_PERIOD*16+fmod(seconds, CLIMATE_PERIOD))
    while left > 1e-8:
        phase = next(i for i, end in enumerate(CLIMATE_END) if age < end)
        step = min(left, CLIMATE_END[phase]-age)
        wetness = water(CLIMATE_MODES[phase], wetness, step)
        age = (age+step) % CLIMATE_PERIOD
        left -= step
    return age, wetness
