"""Smoke test the actual Godot Web export, two independent browser contexts."""
import asyncio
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
                for role in ("host", "guest"):
                    context = await browser.new_context(viewport={"width":1280,"height":720})
                    page = await context.new_page()
                    page.on("pageerror", lambda exc: errors.append(str(exc)))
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
                assert not errors, errors
                await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
