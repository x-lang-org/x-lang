#!/usr/bin/env python3
"""Benchmarks Game validation for the Haskell X compiler (x-haskell).

Every benchmark program in ../benchmarks is compiled with the Haskell
compiler (which emits C via runtime/xrt.c) and run.  Its output is then
compared against an independent Python reference that re-implements the
canonical Benchmarks Game algorithm directly:

  binarytrees    literal make/check recursion                       (n=12)
  binarytreesredux same trees built with an explicit post-order stack (n=12)
  fannkuchredux  direct factorial-index construction               (n=8)
  fasta          canonical LCG tables, byte-exact                  (n=1000)
  fastaredux     canonical LCG tables, byte-exact                  (n=1000)
  mandelbrot     per-pixel escape iteration, byte-exact P4          (128)
  meteor         official 2098-solution boards, byte-exact         (2098)
  nbody          independent integrator, float tolerance            (100k steps)
  pidigits       Gibbons spigot vs Python big ints, byte-exact      (N=27)
  chameneosredux balanced meeting schedule, official output         (N=600)
  spectralnorm   independent power iteration, float tolerance       (n=200)
  revcomp        canonical complement table, 60-column wrap         (random fasta)
  regexdna       Python `re` counts + IUPAC substitutions           (random dna)
  knucleotide    canonical frame frequencies + target counts        (random fasta)
  threadring     503-thread ring simulation                         (N=1000)

Parameters are scaled down from the canonical defaults so the suite
finishes in seconds while still exercising every code path of the
benchmark sources.  Exit code is non-zero if any benchmark fails.

Usage:
  python tests/benchmark_games_test.py [--only binarytrees,nbody]
                                       [--compiler path] [--cc cc]
                                       [--keep]
"""

import argparse
import bisect
import math
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BENCH_DIR = ROOT / "benchmarks"
IS_WINDOWS = os.name == "nt"


class Failure(AssertionError):
    pass


# --------------------------------------------------------------------------
# compiler plumbing
# --------------------------------------------------------------------------

def ensure_compiler(explicit):
    """Return path to xhaskell binary, rebuilding with ghc if stale/missing."""
    if explicit:
        p = Path(explicit)
        if not p.exists():
            raise Failure(f"--compiler {explicit} does not exist")
        return p
    exe = ROOT / ("xhaskell.exe" if IS_WINDOWS else "xhaskell")
    srcs = list((ROOT / "src").glob("*.hs"))
    newest_src = max((s.stat().st_mtime for s in srcs), default=0)
    if exe.exists() and exe.stat().st_mtime >= newest_src:
        return exe
    ghc = shutil.which("ghc") or str(
        Path.home() / "scoop" / "apps" / "haskell" / "current" / "bin" / "ghc.exe"
    )
    if not Path(ghc).exists() and ghc == shutil.which("ghc"):
        raise Failure("ghc not found on PATH; cannot build xhaskell")
    cmd = [
        ghc, "-O2", "-isrc", "src/Main.hs", "-o", str(exe),
        "-package", "directory", "-package", "filepath", "-package", "process",
    ]
    print(f"building compiler: {' '.join(cmd)}", flush=True)
    r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=900)
    if r.returncode != 0:
        raise Failure(f"ghc build failed:\n{r.stdout[-2000:]}\n{r.stderr[-2000:]}")
    return exe


def compile_benchmark(name, compiler, cc, workdir):
    src = BENCH_DIR / f"{name}.x"
    out_base = workdir / name
    c_file = workdir / f"{name}.c"
    env = dict(os.environ)
    env["XHASKELL_RUNTIME"] = str(ROOT / "runtime" / "xrt.c")
    cmd = [str(compiler), "compile", str(src), "-o", str(out_base),
           "--emit-c", str(c_file), "--cc", cc]
    r = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True,
                       text=True, timeout=300)
    if r.returncode != 0:
        raise Failure(
            f"compiling {name}.x failed (exit {r.returncode}):\n"
            f"{(r.stdout + r.stderr)[-3000:]}"
        )
    exe = Path(str(out_base) + ".exe") if IS_WINDOWS else out_base
    if not exe.exists():
        exe = out_base
    if not exe.exists():
        raise Failure(f"compiler produced no executable for {name}")
    return exe


def run_exe(exe, args=(), stdin=b"", timeout=120):
    try:
        r = subprocess.run([str(exe), *map(str, args)], input=stdin,
                           capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        raise Failure(f"{exe.name} timed out after {timeout}s (args={args})")
    if r.returncode != 0:
        raise Failure(
            f"{exe.name} exited {r.returncode} (args={args}):\n"
            f"{r.stderr.decode('utf-8', 'replace')[-2000:]}"
        )
    return r.stdout


# --------------------------------------------------------------------------
# comparisons
# --------------------------------------------------------------------------

def assert_bytes_equal(got, expected, what):
    if got == expected:
        return
    n = min(len(got), len(expected))
    idx = next((i for i in range(n) if got[i] != expected[i]), n)
    lo = max(0, idx - 60)
    raise Failure(
        f"{what}: byte mismatch at offset {idx} "
        f"(got {len(got)} bytes, expected {len(expected)} bytes)\n"
        f"  got:      {got[lo:idx + 60]!r}\n"
        f"  expected: {expected[lo:idx + 60]!r}"
    )


def assert_floats_close(got_text, expected_values, tol, what):
    try:
        got_values = [float(tok) for tok in got_text.decode().split()]
    except Exception as e:
        raise Failure(f"{what}: cannot parse float output {got_text!r}: {e}")
    if len(got_values) != len(expected_values):
        raise Failure(f"{what}: got values {got_values}, expected {expected_values}")
    for g, e in zip(got_values, expected_values):
        if abs(g - e) > tol:
            raise Failure(
                f"{what}: value {g} differs from reference {e} by "
                f"{abs(g - e):.3e} (tolerance {tol:g})"
            )


# --------------------------------------------------------------------------
# independent references (transcribed from the canonical algorithms)
# --------------------------------------------------------------------------

def ref_binarytrees(n):
    def make(i, d):
        if d == 0:
            return (i, None, None)
        return (i, make(2 * i - 1, d - 1), make(2 * i, d - 1))

    def check(t):
        v, l, r = t
        return v if l is None else v + check(l) - check(r)

    min_depth = 4
    max_depth = max(min_depth + 2, n)
    stretch = max_depth + 1
    lines = [f"stretch tree of depth {stretch}\t check: {check(make(0, stretch))}"]
    long_lived = make(0, max_depth)
    mmd = max_depth + min_depth
    for d in range(min_depth, stretch, 2):
        # canonical: i = 2**(mmd-d) pairs (k,-k), i.e. 2*i trees printed
        trees = 1 << (mmd - d)
        cs = 0
        for k in range(1, trees + 1):
            cs += check(make(k, d)) + check(make(-k, d))
        lines.append(f"{trees * 2}\t trees of depth {d}\t check: {cs}")
    lines.append(f"long lived tree of depth {max_depth}\t check: {check(long_lived)}")
    return ("\n".join(lines) + "\n").encode()


def ref_fannkuchredux(n):
    # The canonical generator enumerates permutations in factorial-number
    # -system index order (NOT lexicographic): index digits d_i (i=n-1..1,
    # d_i = idx // i! mod (i+1)) successively rotate the prefix.  The X
    # program instead steps this order incrementally with
    # next_permutation, so constructing each permutation directly from
    # its index here is an independent implementation of the same order.
    factorials = [1] * (n + 1)
    for i in range(1, n + 1):
        factorials[i] = factorials[i - 1] * i

    def perm_at(idx):
        p = list(range(n))
        for i in range(n - 1, 0, -1):
            d = idx // factorials[i]
            idx %= factorials[i]
            if d:
                p[:i + 1] = p[d:i + 1] + p[:d]
        return p

    def flips_of(perm):
        data = list(perm)
        flips = 0
        f = data[0]
        while f > 0:
            data[:f + 1] = data[:f + 1][::-1]
            flips += 1
            f = data[0]
        return flips

    checksum = 0
    maxflips = 0
    for idx in range(factorials[n]):
        f = flips_of(perm_at(idx))
        maxflips = max(maxflips, f)
        checksum += f if idx % 2 == 0 else -f
    return f"{checksum}\nPfannkuchen({n}) = {maxflips}\n".encode()


FASTA_ALU = (
    "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGG"
    "GAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGA"
    "CCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAAT"
    "ACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCA"
    "GCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGG"
    "AGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCC"
    "AGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"
)
FASTA_IUB = list(zip("acgtBDHKMNRSVWY", [0.27, 0.12, 0.12, 0.27] + [0.02] * 11))
FASTA_HOMO = [
    ("a", 0.3029549426680),
    ("c", 0.1979883004921),
    ("g", 0.1975473066391),
    ("t", 0.3015094502008),
]


def ref_fasta(n):
    # Transcription of the canonical fasta program: one LCG stream shared
    # by both random sections, cumulative tables scanned with bisect_right.
    seed = [42]

    def gen_random():
        seed[0] = (seed[0] * 3877 + 29573) % 139968
        return seed[0] / 139968.0

    def make_cumulative(table):
        probs, chars = [], []
        prob = 0.0
        for char, p in table:
            prob += p
            probs.append(prob)
            chars.append(char)
        return probs, chars

    out = []

    def repeat_fasta(src, chars):
        width = 60
        r = len(src)
        s = src + src + src[:chars % r]
        for j in range(chars // width):
            i = j * width % r
            out.append(s[i:i + width])
        if chars % width:
            out.append(s[-(chars % width):])

    def random_fasta(table, chars):
        width = 60
        probs, letters = make_cumulative(table)

        def next_letter():
            return letters[bisect.bisect_right(probs, gen_random())]

        for _ in range(chars // width):
            out.append("".join(next_letter() for _ in range(width)))
        if chars % width:
            out.append("".join(next_letter() for _ in range(chars % width)))

    out.append(">ONE Homo sapiens alu")
    repeat_fasta(FASTA_ALU, n * 2)
    out.append(">TWO IUB ambiguity codes")
    random_fasta(FASTA_IUB, n * 3)
    out.append(">THREE Homo sapiens frequency")
    random_fasta(FASTA_HOMO, n * 5)
    return ("\n".join(out) + "\n").encode()


def ref_pidigits(n):
    # Gibbons' unbounded spigot with Python's arbitrary-precision integers;
    # formatting matches the canonical "%010d\t:%d" / ljust output.
    a, b, d = 0, 2, 1
    z = (1, 0, 0, 1)

    def compose(q1, q2):
        a1, b1, c1, d1 = q1
        a2, b2, c2, d2 = q2
        return (a1 * a2, a1 * b2 + b1 * d2, c1 * a2 + d1 * c2, c1 * b2 + d1 * d2)

    def extract(q, j):
        a1, b1, c1, d1 = q
        return (a1 * j + b1) // (c1 * j + d1)

    digits = []
    while len(digits) < n:
        y = extract(z, 3)
        while y != extract(z, 4):
            a += 1
            b += 4
            d += 2
            z = compose(z, (a, b, 0, d))
            y = extract(z, 3)
        z = compose((10, -10 * y, 0, 1), z)
        digits.append(str(y))

    out = []
    for i in range(10, n + 1, 10):
        out.append("".join(digits[i - 10:i]) + "\t:" + str(i))
    if n % 10:
        out.append("".join(digits[-(n % 10):]).ljust(10) + "\t:" + str(n))
    return ("\n".join(out) + "\n").encode()


def ref_chameneosredux(n):
    # The balanced cyclic schedule pairs (2m, 2m+1) mod c, so every
    # creature meets 2n/c times and no creature ever meets itself; this
    # reproduces the official expected output for N = 600.
    names = ["blue", "red", "yellow"]
    table = {
        (0, 0): 0, (0, 1): 2, (0, 2): 1,
        (1, 0): 2, (1, 1): 1, (1, 2): 0,
        (2, 0): 1, (2, 1): 0, (2, 2): 2,
    }
    words = "zero one two three four five six seven eight nine".split()

    def spell(v):
        return "".join(" " + words[int(ch)] for ch in str(v))

    out = []
    for c1 in range(3):
        for c2 in range(3):
            out.append(f"{names[c1]} + {names[c2]} -> {names[table[(c1, c2)]]}")
    out.append("")

    def run_game(zoo):
        c = len(zoo)
        if (2 * n) % c != 0:
            raise Failure(f"chameneosredux: {2 * n} meetings unbalanced over {c}")
        out.append("".join(" " + names[x] for x in zoo))
        for _ in range(c):
            out.append(f"{(2 * n) // c} zero")
        out.append(spell(2 * n))
        out.append("")

    run_game([0, 1, 2])
    run_game([0, 1, 2, 1, 2, 0, 1, 2, 1, 0])
    return ("\n".join(out) + "\n").encode()


def ref_mandelbrot(size):
    # Mirrors benchmarks/mandelbrot.x exactly: sequential zr/zi update and
    # squared-magnitude escape test (recomputing |z| instead could differ
    # on boundary pixels, so the reference stays formula-identical).
    out = bytearray(f"P4\n{size} {size}\n".encode())
    for y in range(size):
        ci = 2.0 * y / size - 1.0
        byte_acc = 0
        bit_num = 7
        for x in range(size):
            cr = 2.0 * x / size - 1.5
            zr = zi = 0.0
            escaped = False
            for _ in range(50):
                nzr = zr * zr - zi * zi + cr
                nzi = 2.0 * zr * zi + ci
                zr, zi = nzr, nzi
                if zr * zr + zi * zi >= 4.0:
                    escaped = True
                    break
            if not escaped:
                byte_acc += 1 << bit_num
            if bit_num == 0:
                out.append(byte_acc)
                byte_acc = 0
                bit_num = 7
            else:
                bit_num -= 1
        if bit_num != 7:
            out.append(byte_acc)
    return bytes(out)


def ref_nbody(steps):
    pi = 3.141592653589793
    solar_mass = 4.0 * pi * pi
    dpy = 365.24
    dt = 0.01
    bodies = [
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, solar_mass],
        [4.84143144246472090, -1.16032004402742839, -1.03622044471123109e-01,
         1.66007664274403694e-03 * dpy, 7.69901118419740425e-03 * dpy,
         -6.90460016972063023e-05 * dpy, 9.54791938424326609e-04 * solar_mass],
        [8.34336671824457987, 4.12479856412430479, -4.03523417114321381e-01,
         -2.76742510726862411e-03 * dpy, 4.99852801234917238e-03 * dpy,
         2.30417297573763929e-05 * dpy, 2.85885980666130812e-04 * solar_mass],
        [1.28943695621391310e+01, -1.51111514016986312e+01, -2.23307578892655734e-01,
         2.96460137564761618e-03 * dpy, 2.37847173959480950e-03 * dpy,
         -2.96589568540237556e-05 * dpy, 4.36624404335156298e-05 * solar_mass],
        [1.53796971148509165e+01, -2.59193146099879641e+01, 1.79258772950371181e-01,
         2.68067772490389322e-03 * dpy, 1.62824170038242295e-03 * dpy,
         -9.51592254519715870e-05 * dpy, 5.15138902046611451e-05 * solar_mass],
    ]

    def energy():
        e = 0.0
        for i in range(5):
            bi = bodies[i]
            for j in range(i + 1, 5):
                bj = bodies[j]
                dx = bi[0] - bj[0]
                dy = bi[1] - bj[1]
                dz = bi[2] - bj[2]
                e -= (bi[6] * bj[6]) / math.sqrt(dx * dx + dy * dy + dz * dz)
        for b in bodies:
            e += b[6] * (b[3] * b[3] + b[4] * b[4] + b[5] * b[5]) / 2.0
        return e

    # offset_momentum: give the sun the negative total momentum
    px = py = pz = 0.0
    for b in bodies:
        px -= b[3] * b[6]
        py -= b[4] * b[6]
        pz -= b[5] * b[6]
    bodies[0][3] = px / bodies[0][6]
    bodies[0][4] = py / bodies[0][6]
    bodies[0][5] = pz / bodies[0][6]

    e0 = energy()
    for _ in range(steps):
        for i in range(5):
            bi = bodies[i]
            for j in range(i + 1, 5):
                bj = bodies[j]
                dx = bi[0] - bj[0]
                dy = bi[1] - bj[1]
                dz = bi[2] - bj[2]
                mag = dt * math.pow(dx * dx + dy * dy + dz * dz, -1.5)
                bi_m = bi[6] * mag
                bj_m = bj[6] * mag
                bi[3] -= dx * bj_m
                bi[4] -= dy * bj_m
                bi[5] -= dz * bj_m
                bj[3] += dx * bi_m
                bj[4] += dy * bi_m
                bj[5] += dz * bi_m
        for b in bodies:
            b[0] += dt * b[3]
            b[1] += dt * b[4]
            b[2] += dt * b[5]
    return [e0, energy()]


def ref_spectralnorm(n):
    def mul_transpose(u, v):
        for i in range(n):
            s = 0.0
            for j in range(n):
                s += u[j] * (1.0 / (((i + j) * (i + j + 1) // 2) + i + 1))
            v[i] = s

    def mul(v, w):
        for j in range(n):
            s = 0.0
            for i in range(n):
                s += v[i] * (1.0 / (((i + j) * (i + j + 1) // 2) + i + 1))
            w[j] = s

    u = [1.0] * n
    v = [0.0] * n
    w = [0.0] * n
    for _ in range(10):
        mul_transpose(u, v)
        mul(v, w)
        mul_transpose(w, v)
        mul(v, u)
    numerator = sum(u[i] * w[i] for i in range(n))
    denominator = sum(w[i] * w[i] for i in range(n))
    return math.sqrt(numerator / denominator)


REVCOMP_FROM = "ACBDGHKMNSRUTWVYacbdghkmnsrutwvy"
REVCOMP_TO = "TGVHCDMKNSYAAWBRTGVHCDMKNSYAAWBR"


def ref_revcomp(text):
    table = str.maketrans(REVCOMP_FROM, REVCOMP_TO)
    out_lines = []
    header = None
    seq_parts = []

    def flush():
        if header is None:
            return
        seq = "".join(seq_parts).translate(table)[::-1]
        out_lines.append(header)
        for i in range(0, len(seq), 60):
            out_lines.append(seq[i:i + 60])

    for line in text.splitlines():
        if line.startswith(">") or line.startswith(";"):
            flush()
            header = line
            seq_parts = []
        else:
            seq_parts.append(line)
    flush()
    return ("\n".join(out_lines) + "\n").encode()


REGEX_VARIANTS = [
    "agggtaaa|tttaccct",
    "[cgt]gggtaaa|tttaccc[acg]",
    "a[act]ggtaaa|tttacc[agt]t",
    "ag[act]gtaaa|tttac[agt]ct",
    "agg[act]taaa|ttta[agt]cct",
    "aggg[acg]aaa|ttt[cgt]ccct",
    "agggt[cgt]aa|tt[acg]accct",
    "agggta[cgt]a|t[acg]taccct",
    "agggtaa[cgt]|[acg]ttaccct",
]
REGEX_SUBST = [
    ("B", "(c|g|t)"), ("D", "(a|g|t)"), ("H", "(a|c|t)"), ("K", "(g|t)"),
    ("M", "(a|c)"), ("N", "(a|c|g|t)"), ("R", "(a|g)"), ("S", "(c|g)"),
    ("V", "(a|c|g)"), ("W", "(a|t)"), ("Y", "(c|t)"),
]


def ref_regexdna(text):
    ilen = len(text)
    seq = re.sub(r">.*\n|\n", "", text)
    clen = len(seq)
    lines = [f"{p} {len(re.findall(p, seq))}" for p in REGEX_VARIANTS]
    for letter, repl in REGEX_SUBST:
        seq = re.sub(letter, repl, seq)
    lines += ["", str(ilen), str(clen), str(len(seq))]
    return ("\n".join(lines) + "\n").encode()


def ref_knucleotide(text):
    lines = text.splitlines()
    i = 0
    while i < len(lines) and not lines[i].startswith(">TH"):
        i += 1
    i += 1  # skip the >TH... header itself
    seq_parts = []
    while i < len(lines) and not lines[i].startswith(">") and not lines[i].startswith(";"):
        seq_parts.append(lines[i])
        i += 1
    seq = "".join(seq_parts).upper()

    out = []

    def print_freqs(frame):
        total = len(seq) + 1 - frame
        counts = {}
        for k in range(total):
            key = seq[k:k + frame]
            counts[key] = counts.get(key, 0) + 1
        for key, cnt in sorted(counts.items(), key=lambda kv: (kv[1], kv[0]), reverse=True):
            out.append(f"{key} {100.0 * cnt / total:.3f}")
        out.append("")

    print_freqs(1)
    print_freqs(2)
    for target in ["GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT"]:
        cnt = 0
        start = seq.find(target)
        while start != -1:
            cnt += 1
            start = seq.find(target, start + 1)
        out.append(f"{cnt}\t{target}")
    return ("\n".join(out) + "\n").encode()


def ref_threadring(n):
    """Simulate the canonical ring: 503 threads pass a token n times."""
    ring = 503
    pos = 0
    for _ in range(n):
        pos = (pos + 1) % ring
    return f"{pos + 1}\n".encode()


# Official expected output for meteor 2098, from the Benchmarks Game
# download archive (meteor-output.txt, line endings normalised to LF).
METEOR_EXPECTED = (
    '2098 solutions found\n\n0 0 0 0 1 \n 2 2 2 0 1 \n2 6 6 1 1 \n 2 6 1 5 5 '
    '\n8 6 5 5 5 \n 8 6 3 3 3 \n4 8 8 9 3 \n 4 4 8 9 3 \n4 7 4 7 9 '
    '\n 7 7 7 9 9 \n\n9 9 9 9 8 \n 9 6 6 8 5 \n6 6 8 8 5 \n 6 8 2 5 5 '
    '\n7 7 7 2 5 \n 7 4 7 2 0 \n1 4 2 2 0 \n 1 4 4 0 3 \n1 4 0 0 3 '
    '\n 1 1 3 3 3 \n\n'
).encode()


# --------------------------------------------------------------------------
# generated inputs
# --------------------------------------------------------------------------

def wrap60(seq, rng=None, max_width=60):
    """Wrap a sequence into lines (deterministic random widths if rng given)."""
    lines = []
    i = 0
    while i < len(seq):
        w = rng.randint(1, max_width) if rng else 60
        lines.append(seq[i:i + w])
        i += w
    return "\n".join(lines)


def gen_revcomp_input():
    rng = random.Random(20240607)
    segments = [
        (">alpha some description", 5173),
        (";beta comment-style header", 1234),
        (">gamma", 61),
        (">delta exact multiple", 120),
    ]
    parts = []
    for header, length in segments:
        seq = "".join(rng.choice(REVCOMP_FROM) for _ in range(length))
        parts.append(header + "\n" + wrap60(seq, rng, 79) + "\n")
    return "".join(parts)


def gen_regexdna_input():
    rng = random.Random(987654321)
    n = 24000
    seq = [rng.choice("ACGT") for _ in range(n)]
    # sprinkle lowercase bases and IUPAC ambiguity letters
    for _ in range(n // 20):
        seq[rng.randrange(n)] = rng.choice("acgt")
    for _ in range(n // 80):
        seq[rng.randrange(n)] = rng.choice("BDHKMNRSVWY")
    # plant one concrete hit per variant (and its reverse complement look)
    instances = [
        "agggtaaa", "tttaccct",
        "cgggtaaa", "tttaccca",
        "acggtaaa", "tttaccat",
        "agagtaaa", "tttacgct",
        "aggataaa", "tttaacct",
        "aggggaaa", "tttgccct",
        "agggtgaa", "ttcaccct",
        "agggtaca", "tgtaccct",
        "agggtaac", "cttaccct",
    ] * 3
    for k, inst in enumerate(instances):
        pos = 500 + k * 613
        seq[pos:pos + len(inst)] = list(inst)
    body = "".join(seq)
    return ">regexdna test sequence\n" + wrap60(body) + "\n"


def gen_knucleotide_input():
    rng = random.Random(424242)
    pre = "".join(rng.choice("ACGT") for _ in range(800))
    core = [rng.choice("ACGT") for _ in range(24000)]
    for _ in range(2400):
        core[rng.randrange(len(core))] = rng.choice("acgt")
    body = "".join(core)
    for target in ["GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT"]:
        p = 1000 + len(target) * 977
        body = body[:p] + target + body[p + len(target):]
    post = "".join(rng.choice("ACGT") for _ in range(500))
    return (
        ">ONE\n" + wrap60(pre) + "\n"
        ">TWO\n" + wrap60(pre[::-1]) + "\n"
        ">THREE test\n" + wrap60(body) + "\n"
        ">FOUR\n" + wrap60(post) + "\n"
    )


# --------------------------------------------------------------------------
# per-benchmark runners
# --------------------------------------------------------------------------

def test_binarytrees(exe):
    n = 12
    got = run_exe(exe, [n])
    assert_bytes_equal(got, ref_binarytrees(n), "binarytrees")
    return f"n={n} exact match"


def test_binarytreesredux(exe):
    # The redux variant builds the same trees bottom-up; output is identical.
    n = 12
    got = run_exe(exe, [n])
    assert_bytes_equal(got, ref_binarytrees(n), "binarytreesredux")
    return f"n={n} exact match (stack-built trees)"


def test_fannkuchredux(exe):
    n = 8
    got = run_exe(exe, [n])
    assert_bytes_equal(got, ref_fannkuchredux(n), "fannkuchredux")
    return f"n={n} exact match"


def test_fasta(exe):
    n = 1000
    got = run_exe(exe, [n])
    assert_bytes_equal(got, ref_fasta(n), "fasta")
    return f"n={n} exact match ({len(got)} bytes)"


def test_fastaredux(exe):
    # Redux uses a slot table but must emit exactly the same fasta output.
    n = 1000
    got = run_exe(exe, [n])
    assert_bytes_equal(got, ref_fasta(n), "fastaredux")
    return f"n={n} exact match ({len(got)} bytes, slot table)"


def test_pidigits(exe):
    n = 27
    got = run_exe(exe, [n])
    assert_bytes_equal(got, ref_pidigits(n), "pidigits")
    return f"N={n} digits exact match"


def test_chameneosredux(exe):
    n = 600
    got = run_exe(exe, [n])
    assert_bytes_equal(got, ref_chameneosredux(n), "chameneosredux")
    return f"N={n} exact match"


def test_mandelbrot(exe):
    size = 128
    got = run_exe(exe, [size], timeout=120)
    assert_bytes_equal(got, ref_mandelbrot(size), "mandelbrot")
    return f"size={size} byte-exact P4 ({len(got)} bytes)"


def test_meteor(exe):
    n = 2098
    got = run_exe(exe, [n], timeout=300)
    assert_bytes_equal(got, METEOR_EXPECTED, "meteor")
    return f"N={n} official output exact match ({len(got)} bytes)"


def test_nbody(exe):
    steps = 100000
    got = run_exe(exe, [steps])
    assert_floats_close(got, ref_nbody(steps), 1e-6, "nbody")
    vals = got.decode().split()
    return f"steps={steps} energies {vals[0]} / {vals[1]} within 1e-6"


def test_spectralnorm(exe):
    n = 200
    got = run_exe(exe, [n], timeout=120)
    assert_floats_close(got, [ref_spectralnorm(n)], 1e-6, "spectralnorm")
    return f"n={n} value {got.decode().strip()} within 1e-6"


def test_revcomp(exe):
    text = gen_revcomp_input()
    got = run_exe(exe, stdin=text.encode())
    assert_bytes_equal(got, ref_revcomp(text), "revcomp")
    return f"{len(text)} bytes of generated fasta exact match"


def test_regexdna(exe):
    text = gen_regexdna_input()
    got = run_exe(exe, stdin=text.encode(), timeout=300)
    assert_bytes_equal(got, ref_regexdna(text), "regexdna")
    return f"{len(text)} bytes generated dna exact match"


def test_knucleotide(exe):
    text = gen_knucleotide_input()
    got = run_exe(exe, stdin=text.encode(), timeout=300)
    assert_bytes_equal(got, ref_knucleotide(text), "knucleotide")
    return f"{len(text)} bytes generated fasta exact match"


def test_threadring(exe):
    n = 1000
    got = run_exe(exe, [n])
    assert_bytes_equal(got, ref_threadring(n), "threadring")
    return f"N={n} exact match"


TESTS = {
    "binarytrees": test_binarytrees,
    "binarytreesredux": test_binarytreesredux,
    "fannkuchredux": test_fannkuchredux,
    "fasta": test_fasta,
    "fastaredux": test_fastaredux,
    "mandelbrot": test_mandelbrot,
    "meteor": test_meteor,
    "nbody": test_nbody,
    "pidigits": test_pidigits,
    "chameneosredux": test_chameneosredux,
    "spectralnorm": test_spectralnorm,
    "revcomp": test_revcomp,
    "regexdna": test_regexdna,
    "knucleotide": test_knucleotide,
    "threadring": test_threadring,
}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--only", help="comma-separated benchmark names to run")
    ap.add_argument("--compiler", help="path to xhaskell binary (default: build if stale)")
    ap.add_argument("--cc", default=os.environ.get("CC", "cc"),
                    help="C compiler passed to xhaskell compile (default: $CC or cc)")
    ap.add_argument("--keep", action="store_true",
                    help="keep the temporary work directory")
    args = ap.parse_args(argv)

    names = list(TESTS)
    if args.only:
        names = [n.strip() for n in args.only.split(",") if n.strip()]
        unknown = [n for n in names if n not in TESTS]
        if unknown:
            print(f"unknown benchmark(s): {', '.join(unknown)}", file=sys.stderr)
            return 2

    try:
        compiler = ensure_compiler(args.compiler)
    except Failure as e:
        print(f"FAIL setup: {e}", file=sys.stderr)
        return 1
    print(f"compiler: {compiler}")
    print(f"cc:       {args.cc}")

    tmp = None
    try:
        if args.keep:
            tmp = Path(tempfile.mkdtemp(prefix="xhaskell-bench-"))
            workdir = tmp
            print(f"workdir:  {workdir} (kept)")
            ctx = ("keep", None)
        else:
            ctx_obj = tempfile.TemporaryDirectory(prefix="xhaskell-bench-")
            workdir = Path(ctx_obj.name)
            ctx = ("tmp", ctx_obj)

        passed = failed = 0
        for name in names:
            t0 = time.time()
            try:
                exe = compile_benchmark(name, compiler, args.cc, workdir)
                detail = TESTS[name](exe)
                dt = time.time() - t0
                print(f"PASS {name} ({dt:.1f}s) -- {detail}", flush=True)
                passed += 1
            except Failure as e:
                print(f"FAIL {name}: {e}", flush=True)
                failed += 1
            except Exception as e:  # keep going: report every benchmark
                print(f"FAIL {name}: unexpected harness error: {e!r}", flush=True)
                failed += 1
        print(f"\n{passed}/{passed + failed} benchmarks passed")
        return 0 if failed == 0 else 1
    finally:
        if ctx[0] == "tmp":
            ctx[1].cleanup()


if __name__ == "__main__":
    sys.exit(main())
