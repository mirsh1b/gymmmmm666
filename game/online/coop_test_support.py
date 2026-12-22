"""Common fixtures for WebSocket integration tests."""
BUILD = "a" * 40


def sample(value):
    return {"strength": [value]*6, "endurance": [32]*6, "records": {"0:0:0": value}}


async def until(ws, kind):
    for _ in range(10):
        data = await ws.receive_json(timeout=3)
        if data.get("type") == kind:
            return data
    raise AssertionError(f"Missing message: {kind}")
