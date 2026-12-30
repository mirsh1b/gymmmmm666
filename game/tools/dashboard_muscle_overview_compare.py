#!/usr/bin/env python3
"""Compare exported real game observations; never draw or synthesize screenshots."""
import argparse
import json
from pathlib import Path


def compare(before, after):
    problems = []
    def check(value, message):
        if not value:
            problems.append(message)
    check(before["side"] == "before" and after["side"] == "after", "side identity")
    check(before["engine"] == after["engine"], "engine mismatch")
    allow = {"1152x648/130/" + name + ": whole tile visible Ноги"
             for name in ("uneven", "equal", "same-tenths", "fresh-career")}
    check(set(before["failures"]) <= allow, "unexpected baseline failure")
    check(not after["failures"], "candidate errors")
    bs, aa = [{c["id"]: c for c in r["cases"]} for r in (before, after)]
    check(set(bs) == set(aa) and len(aa) == 32, "expected same 4 profiles × 8 display cases")
    clips_fixed = []
    state_pairs = 0
    byte_identical_old_pairs = 0
    new_volatile = set()
    original_fonts = []
    actions_px = []
    for key in sorted(aa):
        b, a = bs[key], aa[key]
        check(a["canonical_ids"] == b["canonical_ids"] == list(range(8)), key + ": canonical row IDs")
        check(a["values_tenths"] == b["values_tenths"], key + ": different game values")
        check(a["game_state"] == b["game_state"], key + ": different underlying game state between versions")
        state_pairs += int(a["game_state"] == b["game_state"])
        check(all(s["state_before_after_equal"] and s["save_before_after_equal"] for s in (a, b)), key + ": inspection changed saved data")
        if not key.endswith("/fresh-career"):
            same = a["old_save_sha256"] == b["old_save_sha256"] and a["saved_document"] == b["saved_document"]
            byte_identical_old_pairs += int(same)
            check(same, key + ": different old save bytes")
        else:
            av, bv = a["saved_document"], b["saved_document"]
            difference = {k for k in set(av) | set(bv) if av.get(k) != bv.get(k)}
            new_volatile.update(difference)
            check(difference <= {"meet_career_key", "saved_at"}, key + ": fresh save diverged beyond wall clock and unique career key")
        check(a["visible_rows"] == 8, key + ": clipped candidate")
        check(b.get("inspect_reachable") and a.get("inspect_reachable"), key + ": lost model inspection action")
        if a["visible_rows"] > b["visible_rows"]:
            clips_fixed.append(key)
        for rb, ra in zip(b["rows"], a["rows"]):
            check(rb["id"] == ra["id"] and rb["label"] == ra["label"] and rb["value"] == ra["value"], key + ": altered a source label")
            check(ra["name_font_px"] >= rb["name_font_px"] - .15, key + ": reduced actual row font")
            original_fonts.append(ra["name_font_px"])
        expected = sorted(range(8), key=lambda i: (a["values_tenths"][i], i))
        check(a["comparison"]["sorted_ids"] == expected, key + ": rank unstable or wrong")
        actions_px.append(a["comparison"]["sort"][3])
    bt, at = before.get("live_trace", []), after.get("live_trace", [])
    check(len(bt) == len(at) == 4 and [x["sample"] for x in at] == ["before-sort","after-sort","one-clean-rep","after-finish"], "missing real training path")
    check(bt == at, "live active exercise differs between before and after")
    if len(at) == 4:
        check({k:v for k,v in at[0].items() if k != "sample"} == {k:v for k,v in at[1].items() if k != "sample"}, "sorting changed a live approach")
        check(at[2]["reps"] == 1 and at[2]["active"] and not at[3]["active"], "actual credited rep / finish missing")
    nested = after.get("nested_back", {})
    check(nested.get("board_open_after_B") is False and nested.get("workbench_open_after_B") is True
          and nested.get("mass_after") == nested.get("mass_before"), "controller Back did not preserve the underlying bench")
    return {"ok": not problems, "nested_back": {"before":before.get("nested_back"),"after":nested}, "problems": problems, "paired_views": len(aa), "live_trace_identical": bt == at, "live_checkpoints": len(at),
            "identical_live_states": state_pairs, "byte_identical_legacy_views": byte_identical_old_pairs,
            "fresh_save_cross_run_volatile_keys": sorted(new_volatile),
            "baseline_clipping_cases": before["failures"], "fixed_whole_tile_cases": clips_fixed,
            "candidate_min_row_font_px": min(original_fonts, default=0),
            "candidate_min_sort_target_px": min(actions_px, default=0),
            "before_checks": before["checks"], "before_failures": len(before["failures"]),
            "after_checks": after["checks"], "after_failures": len(after["failures"]),
            "engine": after["engine"], "os": after["os"], "display": after["display"],
            "native_before_images": len(before["captures"]), "native_after_images": len(after["captures"])}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    verdict = compare(*[json.loads(p.read_text(encoding="utf-8-sig")) for p in (args.before,args.after)])
    args.output.write_text(json.dumps(verdict, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(verdict, ensure_ascii=False, separators=(",",":")))
    return int(not verdict["ok"])


if __name__ == "__main__":
    raise SystemExit(main())
