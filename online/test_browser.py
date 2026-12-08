"""Smoke test the actual Godot Web export, two independent browser contexts."""
import asyncio
import json
from pathlib import Path
import tempfile

from aiohttp.test_utils import TestServer
from playwright.async_api import async_playwright
from host import World


async def wait_until(predicate, seconds=100):
    for _ in range(seconds * 5):
        if predicate():
            return
        await asyncio.sleep(.2)
    raise AssertionError("Browser did not reach expected multiplayer state")


async def main():
    source = Path(__file__).resolve().parents[1] / "web-dist"
    sha = (source / "version.txt").read_text().strip()
    with tempfile.TemporaryDirectory() as temp:
        path = Path(temp)
        world = World(path / "data", path / "builds")
        world.current = sha
        (world.builds / sha).symlink_to(source, target_is_directory=True)
        async with TestServer(world.app()) as server:
            async with async_playwright() as pw:
                browser = await pw.chromium.launch(args=[
                    "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader",
                    "--autoplay-policy=no-user-gesture-required"
                ])
                pages = []
                errors = []
                observed = {role:{} for role in ("host","guest")}
                def on_frame(role, payload):
                    try:
                        msg=json.loads(payload)
                        if msg.get("type")=="npc_roster" and msg.get("sequence",0)>0 and len(msg.get("states",[]))==30:
                            key=(msg["epoch"],msg["sequence"])
                            observed[role][key]=(msg["profiles"],msg["states"],msg["stations"])
                            while len(observed[role])>180:
                                observed[role].pop(next(iter(observed[role])))
                    except (ValueError,TypeError,KeyError,AttributeError):
                        pass
                for role in ("host", "guest"):
                    context = await browser.new_context(viewport={"width":1280,"height":720})
                    page = await context.new_page()
                    page.on("pageerror", lambda exc: errors.append(str(exc)))
                    page.on("websocket", lambda ws,r=role: ws.on("framereceived",lambda payload: on_frame(r,payload)))
                    page.on("console", lambda msg: print("BROWSER", msg.type, msg.text, flush=True)
                            if msg.type in ("error","warning") else None)
                    pages.append(page)
                    await page.goto(str(server.make_url("/")) + "#key=" + world.keys[role], wait_until="domcontentloaded")
                    await wait_until(lambda: role in world.peers)
                print("Both real browser clients connected to one server", flush=True)
                # Canvas controls: the first save card is in the top half of the menu.
                # Try only its right-hand action area until a state packet arrives.
                for role, page in zip(("host","guest"),pages):
                    for y in (255, 270, 240, 285, 230, 300, 215):
                        if role in world.states:
                            break
                        await page.mouse.click(1080,y)
                        await asyncio.sleep(2)
                    try:
                        await wait_until(lambda: role in world.states, 40)
                    except AssertionError:
                        await page.screenshot(path=str(source.parent / f"web-{role}-failure.png"))
                        raise
                    assert world.profiles(role)[0] is not None, f"{role} did not create slot"
                print("Both browser clients entered the same world and saved their profiles", flush=True)
                await wait_until(lambda: bool(set(observed["host"]) & set(observed["guest"])), 45)
                common=set(observed["host"]) & set(observed["guest"])
                for key in common:
                    assert observed["host"][key]==observed["guest"][key], "NPC snapshots diverged"
                print("Both browsers received identical NPC identity, progress, pose and station snapshots",flush=True)
                owner=world.npc_owner
                follower="guest" if owner=="host" else "host"
                old_epoch=world.npc_epoch
                old_profiles=[p["name"] for p in world.npc_profiles]
                await pages[0 if owner=="host" else 1].context.close()
                await wait_until(lambda: world.npc_owner==follower and world.npc_epoch>old_epoch and world.npc_sequence>0,45)
                assert [p["name"] for p in world.npc_profiles]==old_profiles
                assert len(world.npc_checkpoint)==30
                print("NPC simulation continued on remaining browser without changing identities",flush=True)
                assert not errors, errors
                await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
