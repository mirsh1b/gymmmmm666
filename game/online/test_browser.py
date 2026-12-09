"""Smoke test the actual Godot Web export, two independent browser contexts."""
import asyncio
import json
from pathlib import Path
import tempfile

from aiohttp.test_utils import TestServer
from playwright.async_api import async_playwright
from host import World


async def wait_until(predicate, seconds=100, description="multiplayer state"):
    for _ in range(seconds * 5):
        if predicate():
            return
        await asyncio.sleep(.2)
    raise AssertionError(f"Browser did not reach {description}")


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
                    "--autoplay-policy=no-user-gesture-required",
                    "--disable-background-timer-throttling", "--disable-renderer-backgrounding",
                    "--disable-backgrounding-occluded-windows"
                ])
                pages = []
                errors = []
                sent = {role:{} for role in ("host","guest")}
                def on_sent(role,payload):
                    try:
                        msg=json.loads(payload)
                        kind=msg.get("type","unknown")
                        sent[role][kind]=sent[role].get(kind,0)+1
                    except (ValueError,TypeError,AttributeError):
                        pass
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
                    def attach(ws,r=role):
                        ws.on("framereceived",lambda payload: on_frame(r,payload))
                        ws.on("framesent",lambda payload: on_sent(r,payload))
                    page.on("websocket",attach)
                    page.on("console", lambda msg: print("BROWSER", msg.type, msg.text, flush=True)
                            if msg.type in ("error","warning") else None)
                    pages.append(page)
                    await page.goto(str(server.make_url("/")) + "#key=" + world.keys[role], wait_until="domcontentloaded")
                    await wait_until(lambda: role in world.peers)
                print("Both real browser clients connected to one server", flush=True)
                # Use real keyboard input through the canvas. Do not rely on a
                # fixed pixel location that changes with UI scaling or fonts.
                for role, page in zip(("host","guest"),pages):
                    try:
                        await page.bring_to_front()
                        canvas=page.locator("canvas").first
                        await canvas.wait_for(state="visible")
                        await canvas.focus()
                        for attempt in range(12):
                            if role in world.states or world.profiles(role)[0] is not None:
                                break
                            await page.keyboard.press("Digit1")
                            # A new empty slot opens the nickname form. Submit
                            # the real UI, rather than repeatedly typing 1 into
                            # its focused LineEdit. If loading hasn't started
                            # yet, Escape/click retries are unnecessary.
                            await asyncio.sleep(.8)
                            await page.keyboard.press("ControlOrMeta+a")
                            await page.keyboard.type(f"QA_{role}",delay=45)
                            await page.keyboard.press("Enter")
                            await asyncio.sleep(1)
                        await wait_until(lambda: world.profiles(role)[0] is not None, 45, f"{role} first slot save")
                        await wait_until(lambda: role in world.states, 120, f"{role} world entry")
                        print(f"{role}: entered world; packet counts {sent[role]}",flush=True)
                    except Exception:
                        print("DIAGNOSTICS",role,"sent",sent,"peers",list(world.peers),
                              "states",list(world.states),"NPC owner",world.npc_owner,
                              "NPC sequence",world.npc_sequence,"page errors",errors,flush=True)
                        await page.screenshot(path=str(source.parent / f"web-{role}-failure.png"),timeout=15000)
                        raise
                print("Both browser clients entered the same world and saved their profiles", flush=True)
                await wait_until(lambda: bool(set(observed["host"]) & set(observed["guest"])), 90, "identical NPC snapshots")
                common=set(observed["host"]) & set(observed["guest"])
                for key in common:
                    assert observed["host"][key]==observed["guest"][key], "NPC snapshots diverged"
                print("Both browsers received identical NPC identity, progress, pose and station snapshots",flush=True)
                owner=world.npc_owner
                follower="guest" if owner=="host" else "host"
                old_epoch=world.npc_epoch
                old_profiles=[p["name"] for p in world.npc_profiles]
                await pages[0 if owner=="host" else 1].context.close()
                await wait_until(lambda: world.npc_owner==follower and world.npc_epoch>old_epoch and world.npc_sequence>0,90,"NPC authority handoff")
                assert [p["name"] for p in world.npc_profiles]==old_profiles
                assert len(world.npc_checkpoint)==30
                print("NPC simulation continued on remaining browser without changing identities",flush=True)
                assert not errors, errors
                await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
