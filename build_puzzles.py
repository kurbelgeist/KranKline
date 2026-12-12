#!/usr/bin/env python3
"""Compile puzzles/*.txt into source/puzzles.lua, rejecting anything that is
not a proved, no-guess puzzle.

Every puzzle is re-proved here, whatever made it: the text is the content,
the generator is only a convenience. A puzzle is rejected unless

  * the grid is a Latin square of 1..N and every clue matches it,
  * every pre-built tower (a given, marked *) matches it,
  * the deduction solver (skysolve.py: edge, single, line) fills the whole
    grid from the clues and givens alone, and recovers THE authored grid,
  * it is no duplicate of another shipped puzzle (in any district),
  * and, within a district, grades never go down (easy to hard).

    python3 test_build_puzzles.py   # the validator's own tests, run first
    python3 build_puzzles.py        # puzzles/*.txt -> source/puzzles.lua
"""
import os
import sys

import skysolve as S

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "source", "puzzles.lua")

# file, display name, size (0: mixed), ordered by grade?
DISTRICTS = [
    ("village", "Village", 4, True),
    ("town", "Town", 5, True),
    ("city", "City", 6, True),
    ("metro", "Metro", 7, True),
]
DAILY = "daily"


class Fail(Exception):
    pass


def parse(text, where="?"):
    """Parse a district file into [(n, sol, clues, givens)]."""
    blocks, cur = [], []
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("#") or not line:
            if cur:
                blocks.append(cur)
                cur = []
            continue
        cur.append(line.split())
    if cur:
        blocks.append(cur)
    out = []
    for bi, rows in enumerate(blocks, 1):
        n = len(rows) - 2
        if n < 3 or n > 9:
            raise Fail(f"{where} puzzle {bi}: {len(rows)} lines is not a grid")
        if len(rows[0]) != n or len(rows[-1]) != n:
            raise Fail(f"{where} puzzle {bi}: clue rows need {n} entries")
        tok = lambda t: 0 if t == "." else int(t)
        clues = [0] * (4 * n)
        sol, givens = [], []
        for c in range(n):
            clues[c] = tok(rows[0][c])
            clues[n + c] = tok(rows[-1][c])
        for r in range(n):
            row = rows[1 + r]
            if len(row) != n + 2:
                raise Fail(f"{where} puzzle {bi} row {r + 1}: want {n} heights between two clues")
            clues[2 * n + r] = tok(row[0])
            clues[3 * n + r] = tok(row[-1])
            for c, t in enumerate(row[1:-1]):
                if t.endswith("*"):
                    givens.append(r * n + c)
                    t = t[:-1]
                if not t.isdigit():
                    raise Fail(f"{where} puzzle {bi}: '{t}' is not a height")
                sol.append(int(t))
        out.append((n, sol, clues, givens))
    return out


def check(n, sol, clues, givens, where):
    for cells, a, b in S.lines_of(n):
        seq = [sol[k] for k in cells]
        if sorted(seq) != list(range(1, n + 1)):
            raise Fail(f"{where}: a line is not 1..{n} once each: {seq}")
    full = S.clues_of(n, sol)
    for i, c in enumerate(clues):
        if c and c != full[i]:
            raise Fail(f"{where}: clue slot {i} says {c}, the grid shows {full[i]}")
        if c < 0 or c > n:
            raise Fail(f"{where}: clue {c} out of range")
    if not any(clues):
        raise Fail(f"{where}: no clues")
    res = S.solve(n, clues, {i: sol[i] for i in givens})
    if not res.solved:
        raise Fail(f"{where}: deduction stalls, so it needs a guess or is not unique")
    if res.solution() != sol:
        raise Fail(f"{where}: the solver found a different grid than the authored one")
    return res


def par_seconds(n, res, nclues):
    return int(round(15 + n * n * (n - 2) * 1.5 + res.linecount * 6 + (4 * n - nclues) * 2, -1))


def compile_all(files):
    """files: {name: text}. Returns the Lua source; raises Fail."""
    seen = {}
    districts, daily = [], []
    for name, label, size, ordered in DISTRICTS + [(DAILY, "Daily", 0, False)]:
        if name not in files:
            raise Fail(f"missing puzzles/{name}.txt")
        items = parse(files[name], name)
        if not items:
            raise Fail(f"{name}: no puzzles")
        prev = -1
        built = []
        for i, (n, sol, clues, givens) in enumerate(items, 1):
            where = f"{name} #{i}"
            if size and n != size:
                raise Fail(f"{where}: size {n}, district is {size}")
            res = check(n, sol, clues, givens, where)
            key = (n, tuple(sol), tuple(clues), tuple(givens))
            if key in seen:
                raise Fail(f"{where}: duplicate of {seen[key]}")
            seen[key] = where
            nclues = sum(1 for c in clues if c)
            g = S.grade(res, n, nclues)
            if ordered and g < prev:
                raise Fail(f"{where}: grade {g} is easier than the one before ({prev})")
            prev = g
            order = [cell for cell, _, tier in res.order if tier > 0]
            built.append(dict(n=n, sol=sol, clues=clues, givens=givens, order=order,
                              grade=g, par=par_seconds(n, res, nclues), lines=res.linecount))
        if name == DAILY:
            daily = built
        else:
            districts.append((label, size, built))
    return emit(districts, daily)


def lua_puz(p):
    digits = lambda xs: "".join(str(x) for x in xs)
    b36 = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    order = "".join(b36[c] for c in p["order"])
    giv = "".join(b36[c] for c in p["givens"])
    return (f'{{ n = {p["n"]}, sol = "{digits(p["sol"])}", clues = "{digits(p["clues"])}", '
            f'giv = "{giv}", order = "{order}", grade = {p["grade"]}, par = {p["par"]} }}')


def emit(districts, daily):
    out = ["-- Generated by build_puzzles.py from puzzles/*.txt. NEVER EDIT.",
           "-- Every puzzle is proved unique and solvable without guessing",
           "-- (edge, single and line deductions; see skysolve.py).",
           "-- clues: top, bottom, left, right; 0 = none. sol: row-major heights.",
           "-- giv/order: cell indices as 0-9a-zA-Z (pre-built towers / hint order).",
           "", "Districts = {"]
    for label, size, built in districts:
        out.append(f'  {{ name = "{label}", n = {size}, puzzles = {{')
        for p in built:
            out.append("    " + lua_puz(p) + ",")
        out.append("  } },")
    out.append("}")
    out.append("")
    out.append("Daily = {")
    for p in daily:
        out.append("  " + lua_puz(p) + ",")
    out.append("}")
    return "\n".join(out) + "\n"


def main():
    files = {}
    for name, *_ in DISTRICTS + [(DAILY,)]:
        path = os.path.join(HERE, "puzzles", f"{name}.txt")
        if os.path.exists(path):
            with open(path) as f:
                files[name] = f.read()
    try:
        lua = compile_all(files)
    except Fail as e:
        print("REJECTED:", e, file=sys.stderr)
        sys.exit(1)
    with open(OUT, "w") as f:
        f.write(lua)
    counts = lua.count("{ n = ")
    print(f"ok: {counts} puzzles proved -> {OUT}")


if __name__ == "__main__":
    main()
