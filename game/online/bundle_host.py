"""Build the single-file host.py expected by Windows ZIPs and the existing updater.

Source checkouts and PyInstaller import the normal modules directly. The ZIP must
support installing/updating just online/host.py beside the unchanged requirements.
"""
from __future__ import annotations

import ast
from pathlib import Path
import sys

SOURCE = Path(__file__).resolve().parent
# Dependencies first: all local imports are 'from module import name' without aliases.
MODULES = ("host_protocol", "host_climate", "host_storage", "host_socket", "host_authority", "host")


def standalone_source() -> str:
    pieces = ['"""Standalone two-player host generated from online/host*.py."""\n',
              'from __future__ import annotations\n']
    done: set[str] = set()
    for module in MODULES:
        path = SOURCE / (module + ".py")
        source = path.read_text(encoding="utf-8")
        lines = source.splitlines(keepends=True)
        for node in ast.parse(source, filename=str(path)).body:
            if isinstance(node, ast.ImportFrom) and node.module in MODULES:
                if node.module not in done or any(n.asname for n in node.names):
                    raise ValueError(f"Unsupported local import in {path.name}")
            elif isinstance(node, ast.ImportFrom) and node.module == "__future__":
                if any(n.name != "annotations" for n in node.names):
                    raise ValueError(f"Unsupported future directive in {path.name}")
            elif node.lineno != 1 or not isinstance(node, ast.Expr) or not isinstance(node.value, ast.Constant):
                continue
            lines[node.lineno-1:node.end_lineno] = [""] * (node.end_lineno-node.lineno+1)
        pieces.extend(("\n\n# --- " + path.name + " ---\n", "".join(lines).lstrip()))
        done.add(module)
    result = "".join(pieces)
    compile(result, "host.py", "exec")
    return result


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: python bundle_host.py OUTPUT/host.py")
    output = Path(sys.argv[1]).resolve()
    if output.parent == SOURCE:
        raise SystemExit("refusing to overwrite source files")
    output.write_text(standalone_source(), encoding="utf-8")
