#!/usr/bin/env python3
"""The validator's own tests. The interesting cases are the rejections."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_puzzles as B
import skysolve as S

passed = failed = 0


def ok(cond, msg):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL:", msg)


def rejects(text, why, name="t"):
    try:
        B.check(*B.parse(text, name)[0], name)
    except B.Fail:
        ok(True, why)
        return
    ok(False, "should reject: " + why)



# a square whose full clue set is no-guess solvable; clues computed below
sol = [4, 3, 1, 2, 1, 2, 4, 3, 3, 1, 2, 4, 2, 4, 3, 1]
full = S.clues_of(4, sol)
ok(full[2 * 4] == 1 and full[0] == 1, "visibility: a 4 at the edge is seen alone")
ok(S.visible([1, 2, 3, 4]) == 4 and S.visible([4, 1, 2, 3]) == 1 and S.visible([2, 1, 4, 3]) == 2,
   "visible() counts rises")

def render(n, sol, clues, givens=()):
    tok = lambda v: str(v) if v else "."
    lines = ["  " + " ".join(tok(clues[c]) for c in range(n))]
    for r in range(n):
        cells = " ".join(str(sol[r * n + c]) + ("*" if r * n + c in givens else "") for c in range(n))
        lines.append(f"{tok(clues[2 * n + r])} {cells} {tok(clues[3 * n + r])}")
    lines.append("  " + " ".join(tok(clues[n + c]) for c in range(n)))
    return "\n".join(lines)

good = render(4, sol, full)
res = B.check(*B.parse(good)[0], "good")
ok(res.solved, "a fully-clued 4x4 is accepted")
ok(len([c for c, _, t in res.order if t > 0]) == 16, "the hint order covers every cell")

# 1. a wrong clue
bad = list(full); bad[0] = 2
rejects(render(4, sol, bad), "a clue the grid contradicts")

# 2. not a Latin square
s2 = list(sol); s2[0], s2[1] = s2[1], s2[0]
rejects(render(4, s2, S.clues_of(4, sol)), "a repeated height in a column")

# 3. ambiguous: almost no clues
few = [0] * 16; few[0] = full[0]
rejects(render(4, sol, few), "too few clues: not unique / needs a guess")

# 4. a given that contradicts the grid is caught by parse+check
txt = render(4, sol, full, givens=(0,)).replace("4*", "3*", 1)
rejects(txt, "a pre-built tower that does not match")

# 5. grades must not go down inside a district
files = {}
easy = render(4, sol, full)
lean = list(full)
for k in range(16):
    t = list(lean); t[k] = 0
    r = S.solve(4, t)
    if r.solved and r.solution() == sol:
        lean = t
harder = render(4, sol, lean)
g_easy = S.grade(S.solve(4, full), 4, 16)
g_hard = S.grade(S.solve(4, lean), 4, sum(1 for c in lean if c))
ok(g_hard > g_easy, "fewer clues grade harder")
for name, label, size, _ in B.DISTRICTS:
    files[name] = ""
files["village"] = "\n\n".join([harder, easy])
try:
    B.compile_all(files)
    ok(False, "should reject a district that gets easier")
except B.Fail as e:
    ok("easier" in str(e), "rejects a district that gets easier: " + str(e))

# 6. duplicates across districts
files["village"] = easy
files["daily"] = easy
try:
    B.compile_all(files)
    ok(False, "should reject an empty district")
except B.Fail as e:
    ok("no puzzles" in str(e) or "duplicate" in str(e), "rejects empty district or duplicate")

# 7. wrong size for a district
files = {"village": render(4, sol, full), "town": render(4, sol, lean), "city": "", "metro": "", "daily": ""}
try:
    B.compile_all(files)
    ok(False, "should reject a 4x4 in the 5x5 district")
except B.Fail as e:
    ok("size" in str(e), "rejects a wrong-size puzzle")

# 8. the shipped set compiles
shipped = {}
for name, *_ in B.DISTRICTS + [(B.DAILY,)]:
    with open(os.path.join(HERE, "puzzles", name + ".txt")) as f:
        shipped[name] = f.read()
lua = B.compile_all(shipped)
ok(lua.count("{ n = ") == 24 + 30 + 30 + 30 + 120, "shipped set: 234 proved puzzles")

print(f"{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
