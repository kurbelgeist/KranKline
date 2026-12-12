"""The KranKline deduction solver, shared by gen_puzzles.py and build_puzzles.py.

The puzzle (the "Skyscrapers" / "Towers" logic-puzzle type, public domain):
  1. An N x N block of lots. Every row and every column holds one tower of
     each height 1..N.
  2. A clue outside the grid says how many towers a person standing there
     can see looking along that line: a tower hides every shorter tower
     behind it.

The solver keeps a candidate bitmask per cell and runs only deductions a
person can make, cheapest first, to fixpoint:

  tier 1  EDGE    what a single clue allows at each distance from it
                  (clue 1: the tallest stands right there; clue c: the
                  tower i lots in can be at most N - c + 1 + i tall)
  tier 2  SINGLE  a cell with one candidate left, or a height with one
                  place left in its row or column (the Latin rule)
  tier 3  LINE    try every arrangement of one whole line that both its
                  clues and its candidates allow; keep only what survives

Propagation is sound, so if the fixpoint fills every cell the solution is
unique and nobody had to guess. If it stalls, the puzzle is rejected. The
order in which cells became certain, and the tier that decided each, is
recorded: it is the hint order and the difficulty grade.
"""
from itertools import permutations

EDGE, SINGLE, LINE = 1, 2, 3
TIER_NAMES = {EDGE: "edge", SINGLE: "single", LINE: "line"}

_PERMS = {}


def visible(seq):
    """How many towers you see looking along seq from its start."""
    top, n = 0, 0
    for h in seq:
        if h > top:
            top, n = h, n + 1
    return n


def perms_for(n, a, b):
    """All arrangements of 1..n seen as `a` from the start and `b` from the end.
    0 means that end has no clue."""
    key = (n, a, b)
    if key not in _PERMS:
        out = []
        for p in permutations(range(1, n + 1)):
            if a and visible(p) != a:
                continue
            if b and visible(reversed(p)) != b:
                continue
            out.append(p)
        _PERMS[key] = out
    return _PERMS[key]


def lines_of(n):
    """Each line as (cells in reading order from its first clue, clue slots).
    Clues are indexed top 0..n-1, bottom n..2n-1, left 2n..3n-1, right 3n..4n-1.
    Columns read top to bottom, rows left to right."""
    out = []
    for c in range(n):
        out.append(([r * n + c for r in range(n)], c, n + c))
    for r in range(n):
        out.append(([r * n + c for c in range(n)], 2 * n + r, 3 * n + r))
    return out


def clues_of(n, sol):
    """The full set of 4n clues of a solution (row-major list of heights)."""
    cl = [0] * (4 * n)
    for cells, a, b in lines_of(n):
        seq = [sol[i] for i in cells]
        cl[a] = visible(seq)
        cl[b] = visible(list(reversed(seq)))
    return cl


def bit(v):
    return 1 << (v - 1)


def popcount(m):
    return bin(m).count("1")


def only(m):
    return m.bit_length()


class Result:
    def __init__(self, solved, cand, order, steps, maxtier, linecount):
        self.solved = solved
        self.cand = cand
        self.order = order          # [(cell, value, tier)] as cells became certain
        self.steps = steps
        self.maxtier = maxtier
        self.linecount = linecount  # how many LINE passes made progress

    def solution(self):
        return [only(m) for m in self.cand]


def solve(n, clues, givens=None, max_tier=LINE):
    full = (1 << n) - 1
    cand = [full] * (n * n)
    givens = givens or {}
    lines = lines_of(n)
    order, known = [], set()
    state = {"maxtier": 0, "steps": 0, "lines": 0}

    def note(tier):
        for i, m in enumerate(cand):
            if i not in known and popcount(m) == 1:
                known.add(i)
                order.append((i, only(m), tier))

    def contradiction():
        return any(m == 0 for m in cand)

    for i, v in givens.items():
        cand[i] = bit(v)
    note(0)

    # tier 1: edge bounds from each clue on its own (applied once; static)
    changed = False
    for cells, a, b in lines:
        for clue, seq in ((clues[a], cells), (clues[b], list(reversed(cells)))):
            if not clue:
                continue
            for i, cell in enumerate(seq):
                if clue == 1 and i == 0:
                    allow = bit(n)
                else:
                    top = n - clue + 1 + i
                    allow = (1 << min(n, top)) - 1
                    if i == 0 and clue >= 2:
                        allow &= ~bit(n)
                new = cand[cell] & allow
                if new != cand[cell]:
                    cand[cell] = new
                    changed = True
    if changed:
        state["maxtier"] = max(state["maxtier"], EDGE)
        state["steps"] += 1
        note(EDGE)
    if contradiction():
        return Result(False, cand, order, state["steps"], state["maxtier"], 0)

    def singles():
        progress = False
        # naked singles: remove a settled value from its row and column
        for i in range(n * n):
            m = cand[i]
            if popcount(m) != 1:
                continue
            r, c = divmod(i, n)
            for j in range(n):
                for k in (r * n + j, j * n + c):
                    if k != i and cand[k] & m:
                        cand[k] &= ~m
                        progress = True
        # hidden singles: a height with one place left in a line
        for cells, _, _ in lines:
            for v in range(1, n + 1):
                b = bit(v)
                spots = [k for k in cells if cand[k] & b]
                if len(spots) == 1 and cand[spots[0]] != b:
                    cand[spots[0]] = b
                    progress = True
        return progress

    def line_pass():
        progress = False
        for cells, a, b in lines:
            if all(popcount(cand[k]) == 1 for k in cells):
                continue
            union = [0] * n
            for p in perms_for(n, clues[a], clues[b]):
                ok = True
                for idx in range(n):
                    if not cand[cells[idx]] & bit(p[idx]):
                        ok = False
                        break
                if ok:
                    for idx in range(n):
                        union[idx] |= bit(p[idx])
            for idx in range(n):
                k = cells[idx]
                new = cand[k] & union[idx]
                if new != cand[k]:
                    cand[k] = new
                    progress = True
            if progress:
                # stop after the first productive line: cheapest-first means
                # singles get to run again before the next line is tried
                return True
        return False

    while True:
        if contradiction():
            return Result(False, cand, order, state["steps"], state["maxtier"], state["lines"])
        if all(popcount(m) == 1 for m in cand):
            break
        if singles():
            state["steps"] += 1
            state["maxtier"] = max(state["maxtier"], SINGLE)
            note(SINGLE)
            continue
        if max_tier >= LINE and line_pass():
            state["steps"] += 1
            state["lines"] += 1
            state["maxtier"] = LINE
            note(LINE)
            continue
        break

    solved = all(popcount(m) == 1 for m in cand) and not contradiction()
    if solved:
        # every row and column must really be a permutation that meets its clues
        sol = [only(m) for m in cand]
        for cells, a, b in lines:
            seq = [sol[k] for k in cells]
            if sorted(seq) != list(range(1, n + 1)):
                solved = False
            if clues[a] and visible(seq) != clues[a]:
                solved = False
            if clues[b] and visible(list(reversed(seq))) != clues[b]:
                solved = False
    return Result(solved, cand, order, state["steps"], state["maxtier"], state["lines"])


def grade(res, n, nclues):
    """A difficulty score: deeper deductions and fewer clues are harder."""
    return res.maxtier * 100 + res.linecount * 6 + (4 * n - nclues) * 2 + res.steps
