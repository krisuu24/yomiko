#!/usr/bin/env python3
"""Regenerates Yomiko/LNShim.swift from shim/lnshim.js (run after editing the JS)."""
import pathlib
root = pathlib.Path(__file__).resolve().parent.parent
js = (root / "shim" / "lnshim.js").read_text()
assert '"""#' not in js
(root / "Yomiko" / "LNShim.swift").write_text(
    '// GENERATED from shim/lnshim.js by tools/gen_shim.py - do not edit by hand\n'
    'let lnShimJS = #"""\n' + js + '\n"""#\n')
print("ok")
