"""Single private two-player world. Run only on the host's computer."""
from __future__ import annotations
import argparse
import asyncio
import contextlib
import hmac
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import time
from aiohttp import web

# Keep historical `from host import ...` consumers (including the native helper) working.
from host_protocol import (
    PROTOCOL, WORLD_SYNC, SAVE_SLOT_COUNT, WEATHER_TIME_HOURS, WEATHER_SECONDS_PER_HOUR,
    NPC_LEASE_SECONDS, NPC_CONGESTION_GRACE, NPC_ALIVE_WINDOW, PLAYER_LEASE_SECONDS,
    MAX_WIRE_BYTES, SNAPSHOT_BACKLOG_BYTES, SNAPSHOT_SEND_TIMEOUT, CONTROL_SEND_TIMEOUT,
    NPC_COUNT, STATION_CENTERS, STATION_TYPES, EXERCISE_COUNT, ROLES, MAX_SAVE_BYTES,
    SHA, ASSET, VERSION_FILE, valid_save_state, number, compact_json, encode_npc_packet,
    decode_npc_packet, clean_outfit, valid_face_damage, valid_height, valid_physique,
    valid_physique_packet, clean_nickname, valid_nickname, valid_save,
    body_mass_from_growth, PLATE_VALUES, clean_plates, clean_state, valid_npcs,
    plates_for, station_for, _clean_motion_base, clean_public_profile, clean_motion,
    valid_checkpoint,
)
from host_storage import (
    atomic_json, load_json, read_profile, write_profile, same_profile,
)
from host_climate import CLIMATE_PERIOD, WEATHER_AUTO
from host_socket import WorldSocketMixin
from host_authority import WorldAuthorityMixin

ROOT = Path(__file__).resolve().parent


class World(WorldSocketMixin, WorldAuthorityMixin):

    def __init__(self, data: Path, builds: Path, native_revision: str = ""):
        if native_revision and not SHA.fullmatch(native_revision):
            raise ValueError("Native version must be the exact 40-character build SHA")
        self.native_revision = native_revision
        self.data = data
        self.builds = builds
        self.data.mkdir(parents=True, exist_ok=True)
        self.builds.mkdir(parents=True, exist_ok=True)
        key_path = data / "keys.json"
        if not key_path.exists():
            atomic_json(key_path, {role: secrets.token_urlsafe(24) for role in ROLES})
        self.keys = load_json(key_path, {})
        if not isinstance(self.keys, dict) or set(self.keys) != set(ROLES) or not all(
            isinstance(k, str) and len(k) >= 24 for k in self.keys.values()
        ) or self.keys["host"] == self.keys["guest"]:
            raise RuntimeError("Invalid keys.json; restore it rather than overwriting profiles")
        self.peers: dict[str, web.WebSocketResponse] = {}
        # One bounded save ledger per private role, retained across reconnects.
        # A fresh client session may restart its operation counter at one.
        self.save_sessions: dict[str, tuple[str, dict[int, int]]] = {}
        self.peer_transports: dict[str, asyncio.Transport] = {}
        self.snapshot_pending: dict[str, dict[str, str]] = {}
        self.compressed_peers: set[str] = set()
        self.npc_ack_peers: set[str] = set()
        self.npc_alive_at = -1e9
        self.snapshot_tasks: dict[str, asyncio.Task] = {}
        self.player_sample_ms: dict[str, int] = {}
        self.npc_sample_ms = -1
        self.states: dict[str, list] = {}
        self.outfits: dict[str, list] = {}
        self.player_plates: dict[str, list] = {}
        self.npc_members: set[str] = set()
        self.player_revision = {role: 0 for role in ROLES}
        self.record_board_revision = 0
        self.rack_revision = 0
        self.weather_revision = 0
        self.npc_owner = ""
        profile_path = data / "npc_profiles.json"
        world_path = data / "world_sync.json"
        damaged_snapshots = []
        try:
            self.npc_profiles = load_json(profile_path, [])
        except (OSError, ValueError):
            damaged_snapshots.append(profile_path)
            self.npc_profiles = []
        self.npc_states: list = []
        self.npc_saved_at = 0.0
        self.npc_epoch = 0
        self.npc_sequence = 0
        self.npc_sample_ms = -1
        self.npc_last_update = 0.0
        self.player_last_state: dict[str, float] = {}
        self.npc_checkpoint: list = []
        self.npc_stations: list = []
        self.player_stations: dict[str, int] = {}
        self.player_motion: dict[str, dict] = {}
        self.rack_stacks = [[15],[15],[15]]
        try:
            saved_world = load_json(world_path, {})
        except (OSError, ValueError):
            damaged_snapshots.append(world_path)
            saved_world = {}
        # An independent play clock; changing the time-of-day lighting never advances tournaments.
        self.meet_stamp = time.monotonic()
        old_clock = saved_world.get("meet_clock",0) if isinstance(saved_world,dict) else 0
        self.meet_seconds = float(old_clock) if number(old_clock,0,1.1e11) else 0.0
        old_key = saved_world.get("meet_key",0) if isinstance(saved_world,dict) else 0
        self.meet_key = int(old_key) if type(old_key) is int and 0<old_key<1e15 else int(time.time()*1000)
        saved_climate = saved_world if isinstance(saved_world, dict) else {}
        choice = saved_climate.get("weather", 0)
        self.weather = int(choice) if number(choice, 0, WEATHER_AUTO) and int(choice) == choice else 0
        wetness, age = saved_climate.get("wetness", 0.), saved_climate.get("climate_age", 0.)
        self.water_anchor = float(wetness) if number(wetness, 0, 1) else 0.
        self.climate_age_anchor = float(age) % CLIMATE_PERIOD if number(age, 0, CLIMATE_PERIOD) else 0.
        self.climate_anchor = time.monotonic()
        saved_time = saved_world.get("weather_time_mode", 0) if isinstance(saved_world, dict) else 0
        saved_hour = saved_world.get("weather_hour", 12.0) if isinstance(saved_world, dict) else 12.0
        self.weather_time_mode = int(saved_time) if number(saved_time, 0, 4) and int(saved_time) == saved_time else 0
        self.weather_hour_anchor = float(saved_hour) % 24.0 if number(saved_hour, 0, 24) else 12.0
        if self.weather_time_mode:
            self.weather_hour_anchor = WEATHER_TIME_HOURS[self.weather_time_mode]
        self.weather_clock_anchor = time.monotonic()
        racks = saved_world.get("racks") if isinstance(saved_world,dict) else None
        if isinstance(racks,list) and len(racks) in (2,3) and all(isinstance(v,list) and len(v)<=5 and all(type(n) in (int,float) and n in PLATE_VALUES for n in v) and sum(v)<=140 for v in racks):
            self.rack_stacks=racks+[[15] for _ in range(3-len(racks))]
        if isinstance(saved_world,dict) and valid_npcs(saved_world.get("profiles"), True) and valid_checkpoint(saved_world.get("checkpoint"), True):
            states = saved_world.get("states")
            if isinstance(states,list) and len(states)==len(saved_world["profiles"])==len(saved_world["checkpoint"]) and all(clean_state(v) is not None for v in states):
                self.npc_profiles = saved_world["profiles"]
                self.npc_states = states
                self.npc_checkpoint = saved_world["checkpoint"]
                self.npc_stations = sorted({int(a["station"]) for a in self.npc_checkpoint
                                            if a["station"] >= 0 and a["phase"] in ("mount","train","exit","failed","fall")})
        if damaged_snapshots:
            if not valid_npcs(self.npc_profiles, True):
                raise ValueError("NPC world snapshots are corrupt; restore server data before continuing.")
            for damaged in damaged_snapshots:
                # Do not silently overwrite the only evidence of a damaged file.
                recovery = damaged.with_name(f"{damaged.stem}.corrupt-{time.time_ns()}.json")
                shutil.copy2(damaged, recovery)
                print("Recovered NPC roster; preserved damaged snapshot:", recovery.name, flush=True)
        self.current = ""
        pointer = builds / "current.txt"
        if pointer.exists():
            candidate = pointer.read_text().strip()
            if self.build_ok(candidate) and self.build_compatible(candidate):
                self.current = candidate
        if self.native_revision:
            self.current = self.native_revision
        self.last_http = 0.0

    def build_ok(self, sha: str) -> bool:
        return bool(SHA.fullmatch(sha)) and all((self.builds / sha / n).is_file()
            for n in ("index.html", "index.js", "index.wasm", "index.pck", VERSION_FILE))

    def build_compatible(self, sha: str) -> bool:
        requirement=self.builds / sha / "world-sync.txt"
        try:
            return not requirement.is_file() or 1 <= int(requirement.read_text().strip()) <= WORLD_SYNC
        except (OSError,ValueError):
            return False

    def role_for(self, key: object) -> str | None:
        if not isinstance(key, str) or len(key) > 128:
            return None
        return next((role for role in ROLES if hmac.compare_digest(key, self.keys[role])), None)

    def profile_path(self, role: str, slot: int) -> Path:
        return self.data / role / f"slot_{slot+1}.json"

    def save_state_path(self, role: str, slot: int) -> Path:
        return self.data / role / f"slot_{slot+1}.state.json"

    def save_state(self, role: str, slot: int) -> dict:
        path=self.save_state_path(role,slot)
        # The backup is written before the primary. A process can die in that
        # narrow window while the old primary is still valid. Select the newest
        # valid revision across BOTH files, otherwise a committed delete could
        # be forgotten and an old profile resurrected on the next launch.
        candidates=[]
        for candidate in (path,path.with_suffix(path.suffix+".bak")):
            try:
                value=load_json(candidate,None)
            except (OSError,ValueError):
                continue
            if valid_save_state(value):
                candidates.append(value)
        if candidates:
            value=max(candidates,key=lambda item:(item["revision"],bool(item["deleted"])))
            if value["deleted"]:
                return value
            # A crash can happen after the atomic profile write but before
            # its manifest update. The profile revision is also durable.
            try:
                profile=read_profile(self.profile_path(role,slot))
            except (OSError,ValueError):
                profile=None
            profile_revision=profile.get("_coop_revision",0) if isinstance(profile,dict) else 0
            if type(profile_revision) is int and profile_revision>value["revision"]:
                return {"revision":profile_revision,"deleted":False}
            return value
        # Migrate old server profiles that predate the durable revision ledger.
        try:
            profile=read_profile(self.profile_path(role,slot))
        except (OSError,ValueError):
            profile=None
        revision=profile.get("_coop_revision",0) if isinstance(profile,dict) else 0
        if type(revision) is not int or revision<0:
            revision=0
        return {"revision":revision,"deleted":False}

    def save_states(self, role: str) -> list:
        return [self.save_state(role,slot) for slot in range(SAVE_SLOT_COUNT)]

    def write_save_state(self, role: str, slot: int, revision: int, deleted: bool) -> None:
        path=self.save_state_path(role,slot)
        state={"revision":revision,"deleted":deleted}
        # Write the recovery copy first so deletion tombstones survive damage.
        atomic_json(path.with_suffix(path.suffix+".bak"),state)
        atomic_json(path,state)

    def profiles(self, role: str) -> list:
        result = []
        for slot in range(SAVE_SLOT_COUNT):
            state=self.save_state(role,slot)
            if state["deleted"]:
                result.append(None)
                continue
            try:
                result.append(read_profile(self.profile_path(role,slot)))
            except (OSError,ValueError) as exc:
                # One damaged profile must not prevent other slots or local recovery.
                print("Preserving unreadable profile:",role,slot+1,type(exc).__name__,flush=True)
                result.append(None)
        return result

    async def deliver(self, role: str, ws: web.WebSocketResponse, payload: str, replaceable: bool = False) -> None:
        # Never build up a queue of obsolete world/pose frames for a slow peer.
        # Reliable events (leases, authority changes, replies) are not dropped.
        if ws.closed or self.peers.get(role) is not ws:
            return
        transport = self.peer_transports.get(role)
        if transport is not None:
            if transport.is_closing():
                return
            if replaceable and transport.get_write_buffer_size() >= SNAPSHOT_BACKLOG_BYTES:
                return
        try:
            await asyncio.wait_for(ws.send_str(payload),
                                   SNAPSHOT_SEND_TIMEOUT if replaceable else CONTROL_SEND_TIMEOUT)
        except asyncio.TimeoutError:
            # Compression is disabled: aiohttp writes an entire uncompressed frame
            # before awaiting drain. A slow drain is not a broken connection.
            # Drop future replaceable snapshots via the backlog check, not the peer.
            if not replaceable:
                print("Control send timed out:", role, flush=True)
                if transport is not None and not transport.is_closing():
                    transport.abort()
        except (ConnectionError, RuntimeError, OSError) as exc:
            print("Peer send failed:", role, type(exc).__name__, flush=True)
            if transport is not None and not transport.is_closing():
                transport.abort()

    async def broadcast(self, data: dict, skip: str = "", *, replaceable: bool = False) -> None:
        payload = compact_json(data)
        # Keep reliable control notifications inline, including disconnect cleanup.
        targets = [(role, ws) for role, ws in list(self.peers.items()) if role != skip]
        compressed = encode_npc_packet(payload) if data.get("type")=="npc_roster" and self.compressed_peers else payload
        if replaceable:
            await asyncio.gather(*(self.deliver(role, ws, compressed if role in self.compressed_peers else payload, True) for role, ws in targets))
        else:
            for role, ws in targets:
                await self.deliver(role, ws, compressed if role in self.compressed_peers else payload)

    def queue_snapshot(self, data: dict, skip: str = "") -> None:
        # One latest frame per stream and peer, independent of the receive loop.
        # Reliable events continue through broadcast/send_to with revisions.
        key = str(data["type"]) + ":" + str(data.get("role", ""))
        payload = compact_json(data)
        compressed = encode_npc_packet(payload) if data.get("type")=="npc_roster" and self.compressed_peers else payload
        for role, ws in list(self.peers.items()):
            if role == skip or ws.closed:
                continue
            self.snapshot_pending.setdefault(role, {})[key] = compressed if role in self.compressed_peers else payload
            task = self.snapshot_tasks.get(role)
            if task is None or task.done():
                self.snapshot_tasks[role] = asyncio.create_task(self.drain_snapshots(role, ws))

    async def drain_snapshots(self, role: str, ws: web.WebSocketResponse) -> None:
        try:
            while self.peers.get(role) is ws and not ws.closed:
                pending = self.snapshot_pending.get(role, {})
                if not pending:
                    return
                transport = self.peer_transports.get(role)
                if transport is not None:
                    if transport.is_closing():
                        return
                    if transport.get_write_buffer_size() >= SNAPSHOT_BACKLOG_BYTES:
                        await asyncio.sleep(.025)
                        continue
                # A player pose is small and should not sit behind the world checkpoint.
                key = min(pending, key=lambda k: 0 if k.startswith("state:") else 1)
                payload = pending.pop(key)
                await self.deliver(role, ws, payload, True)
                await asyncio.sleep(0)
        finally:
            if self.snapshot_tasks.get(role) is asyncio.current_task():
                self.snapshot_tasks.pop(role, None)

    async def stop_snapshots(self, role: str) -> None:
        self.snapshot_pending.pop(role, None)
        task = self.snapshot_tasks.pop(role, None)
        if task is not None:
            task.cancel()
            await asyncio.gather(task, return_exceptions=True)

    @staticmethod
    def sample_stamp(data: dict) -> int:
        value = data.get("sample_ms")
        return int(value) if number(value, 0, 1e15) and int(value)==value else -1

    async def send_to(self, role: str, data: dict) -> None:
        ws = self.peers.get(role)
        if ws is not None:
            await self.deliver(role, ws, compact_json(data))

    def record_board_entries(self, role: str) -> list:
        # Competition data is public to the co-op partner; private save fields,
        # economy, keys and progression internals never leave the host.
        other = "guest" if role == "host" else "host"
        label = "Друг" if other == "guest" else "Хозяин"
        try:
            profiles = self.profiles(other)
        except (OSError, ValueError):
            profiles = []
        entries = []
        for slot, saved in enumerate(profiles):
            if not valid_save(saved):
                continue
            entries.append({
                "name": f"{label} · слот {slot+1}",
                "records": saved.get("records", {}),
                "mass": body_mass_from_growth(saved.get("growth", [])),
                "human": True,
            })
        return entries

    async def send_record_board(self, role: str) -> None:
        self.record_board_revision += 1
        await self.send_to(role, {
            "type": "record_board",
            "revision": self.record_board_revision,
            "entries": self.record_board_entries(role),
        })

    async def home(self, request: web.Request) -> web.StreamResponse:
        self.last_http = time.monotonic()
        if self.native_revision:
            return web.Response(text="DVOR PC server. Open the private link inside the Windows game, not a browser.", headers={"Cache-Control": "no-store"})
        if not self.current:
            return web.Response(text="Web build is not ready. Ask the host to check the console.", status=503)
        # Browsers preserve the invitation fragment when redirect has none.
        raise web.HTTPFound(f"/build/{self.current}/index.html", headers={"Cache-Control": "no-store"})

    async def asset(self, request: web.Request) -> web.StreamResponse:
        version, name = request.match_info["version"], request.match_info["name"]
        if not SHA.fullmatch(version) or not ASSET.fullmatch(name) or name in (".", ".."):
            raise web.HTTPNotFound()
        path = self.builds / version / name
        if not path.is_file() or path.is_symlink():
            raise web.HTTPNotFound()
        self.last_http = time.monotonic()
        return web.FileResponse(path, headers={"Cache-Control": "public, max-age=31536000, immutable"})

    async def command(self, *args: str) -> str:
        proc = await asyncio.create_subprocess_exec(*args, stdout=asyncio.subprocess.PIPE,
                                                     stderr=asyncio.subprocess.PIPE)
        try:
            stdout, stderr = await asyncio.wait_for(proc.communicate(), 180)
        except asyncio.TimeoutError:
            proc.kill()
            await proc.wait()
            raise RuntimeError("GitHub download timed out")
        if proc.returncode:
            raise RuntimeError(stderr.decode(errors="replace").strip())
        return stdout.decode(errors="replace")

    async def update(self, repo: str) -> None:
        raw = await self.command("gh", "run", "list", "--repo", repo, "--workflow", "web-build.yml",
                                 "--branch", "main", "--status", "success", "--limit", "1",
                                 "--json", "databaseId,headSha")
        runs = json.loads(raw)
        if not runs:
            return
        sha = runs[0]["headSha"]
        if not SHA.fullmatch(sha) or sha == self.current:
            return
        if not self.build_ok(sha):
            temp = self.builds / (sha + ".partial")
            shutil.rmtree(temp, ignore_errors=True)
            temp.mkdir()
            await self.command("gh", "run", "download", str(runs[0]["databaseId"]), "--repo", repo,
                               "--name", "workout-web", "--dir", str(temp))
            if (temp / VERSION_FILE).read_text().strip() != sha or not all(
                (temp / n).is_file() for n in ("index.html", "index.js", "index.wasm", "index.pck")
            ):
                raise RuntimeError("Incomplete web artifact")
            shutil.rmtree(self.builds / sha, ignore_errors=True)
            temp.rename(self.builds / sha)
        if not self.build_compatible(sha):
            raise RuntimeError("New browser build requires updated online/host.py; keeping current compatible build")
        if self.peers or time.monotonic() - self.last_http < 15:
            return
        pointer = self.builds / "current.txt"
        tmp = pointer.with_suffix(".tmp")
        tmp.write_text(sha)
        os.replace(tmp, pointer)
        self.current = sha
        print("Web game updated:", sha[:12], flush=True)

    async def updater(self, repo: str) -> None:
        while True:
            try:
                await self.update(repo)
            except Exception as exc:
                print("Update unavailable; keeping current build:", exc, flush=True)
            await asyncio.sleep(60)

    def app(self) -> web.Application:
        app = web.Application(client_max_size=128_000)
        app.router.add_get("/", self.home)
        app.router.add_get("/ws", self.socket)
        app.router.add_get("/build/{version}/{name}", self.asset)
        return app


async def run(args: argparse.Namespace) -> None:
    native_revision = ""
    if args.native_version_file:
        try:
            native_revision = Path(args.native_version_file).read_text(encoding="utf-8").strip()
        except OSError as exc:
            raise SystemExit(f"Cannot read native version.txt: {exc}")
        if not SHA.fullmatch(native_revision):
            raise SystemExit("Invalid native version.txt; use the file from the Windows artifact.")
    world = World(Path(args.data).resolve(), Path(args.builds).resolve(), native_revision)
    runner = web.AppRunner(world.app(), access_log=None)
    await runner.setup()
    try:
        # Binding first ensures only one local server owns this port.
        await web.TCPSite(runner, "127.0.0.1", args.port).start()
    except OSError:
        await runner.cleanup()
        raise SystemExit("Port already occupied: a server may already be running.")
    local = f"http://127.0.0.1:{args.port}"
    print(f"HOST: {local}/#key={world.keys['host']}", flush=True)
    print("Keep this window open. Only share the GUEST link.", flush=True)
    if native_revision:
        print(f"Native PC mode: {native_revision}. Browser updater disabled.", flush=True)
    update = None if native_revision else asyncio.create_task(world.updater(args.repo))
    tunnel = None
    try:
        if not args.local_only and shutil.which("cloudflared"):
            tunnel = await asyncio.create_subprocess_exec("cloudflared", "tunnel", "--url", local,
                stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
            async def tunnel_output():
                async for line in tunnel.stdout:
                    text = line.decode(errors="replace").strip()
                    url = re.search(r"https://[a-z0-9-]+\.trycloudflare\.com", text)
                    if url:
                        print(f"GUEST: {url.group(0)}/#key={world.keys['guest']}", flush=True)
            asyncio.create_task(tunnel_output())
        else:
            print("Local only. Install cloudflared for a free external link.", flush=True)
        await asyncio.Event().wait()
    finally:
        if update is not None:
            update.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await update
        if tunnel and tunnel.returncode is None:
            tunnel.terminate()
            await tunnel.wait()
        await runner.cleanup()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--repo", default="mirsh1b/gymmmmm666")
    parser.add_argument("--data", default=str(ROOT / "data"))
    parser.add_argument("--builds", default=str(ROOT / "builds"))
    parser.add_argument("--local-only", action="store_true")
    parser.add_argument("--native-version-file", help="Path to version.txt bundled with the Windows build. Pin clients to this exact revision without downloading a browser build.")
    try:
        asyncio.run(run(parser.parse_args()))
    except KeyboardInterrupt:
        pass
