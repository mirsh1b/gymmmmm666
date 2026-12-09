#!/usr/bin/env python3
"""Build deterministic side-by-side GIFs from the Godot before/after review."""
from __future__ import annotations

import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

SCENARIOS = (
    "jab", "cross", "hook", "uppercut", "body_hook",
    "head_hit", "body_hit", "high_block", "low_block",
    "slip_left", "slip_right", "weave_forward", "knockdown", "getup",
)


def frame_paths(folder: Path, scenario: str) -> list[Path]:
    return sorted(folder.glob(f"{scenario}_*.png"))


def compose(before: Image.Image, after: Image.Image, scenario: str) -> Image.Image:
    before = before.convert("RGB")
    after = after.convert("RGB")
    if before.size != after.size:
        after = after.resize(before.size, Image.Resampling.LANCZOS)
    width, height = before.size
    canvas = Image.new("RGB", (width * 2, height + 34), "#101820")
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.load_default()
    draw.text((12, 10), f"BEFORE  |  {scenario.replace('_', ' ').upper()}", fill="#f2f4f6", font=font)
    draw.text((width + 12, 10), f"AFTER  |  {scenario.replace('_', ' ').upper()}", fill="#8fe3b0", font=font)
    canvas.paste(before, (0, 34))
    canvas.paste(after, (width, 34))
    return canvas


def save_gif(frames: list[Image.Image], path: Path) -> None:
    if not frames:
        raise RuntimeError(f"No frames to write for {path.name}")
    palette_frames = [frame.quantize(colors=128, method=Image.Quantize.MEDIANCUT) for frame in frames]
    palette_frames[0].save(
        path,
        save_all=True,
        append_images=palette_frames[1:],
        duration=90,
        loop=0,
        optimize=True,
        disposal=2,
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--before", required=True, type=Path)
    parser.add_argument("--after", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)

    master: list[Image.Image] = []
    contact_tiles: list[Image.Image] = []
    for scenario in SCENARIOS:
        old_paths = frame_paths(args.before, scenario)
        new_paths = frame_paths(args.after, scenario)
        if not old_paths or len(old_paths) != len(new_paths):
            raise RuntimeError(
                f"{scenario}: before has {len(old_paths)} frames, after has {len(new_paths)}"
            )
        sequence = [
            compose(Image.open(old), Image.open(new), scenario)
            for old, new in zip(old_paths, new_paths)
        ]
        save_gif(sequence, args.output / f"{scenario}-before-after.gif")
        master.extend(sequence)
        contact_tiles.append(sequence[len(sequence) // 2].copy())

    save_gif(master, args.output / "combat-animation-comparison.gif")

    tile_width = 320
    tile_height = 177
    columns = 2
    rows = (len(contact_tiles) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * tile_width, rows * tile_height), "#101820")
    for index, tile in enumerate(contact_tiles):
        tile.thumbnail((tile_width, tile_height), Image.Resampling.LANCZOS)
        x = (index % columns) * tile_width
        y = (index // columns) * tile_height
        sheet.paste(tile, (x, y))
    sheet.save(args.output / "combat-animation-contact-sheet.png", optimize=True)
    print(f"Created {len(SCENARIOS)} comparison GIFs and one overview GIF")


if __name__ == "__main__":
    main()
