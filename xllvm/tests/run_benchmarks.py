#!/usr/bin/env python3
"""Benchmarks Game acceptance tests for the xllvm parallel compiler.

Builds the compiler with Bazel, compiles each benchmark in benchmarks/
(source written in the X subset documented in ../README.md), runs it,
and compares the output against an independent Python oracle that
recomputes the expected result from the algorithm definition (not from
the compiler's own output).

Usage:  python tests/run_benchmarks.py [--keep-going]
Exit code 0 means every benchmark matched its oracle.
"""

import math
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # xllvm/
XLLVM = os.path.join(ROOT, "bazel-bin", "xllvm.exe")
if not os.path.exists(XLLVM):
    XLLVM = os.path.join(ROOT, "bazel-bin", "xllvm")


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def compile_x(src, out):
    proc = run([XLLVM, "compile", src, "-o", out], cwd=ROOT)
    if proc.returncode != 0:
        raise RuntimeError(f"compile failed for {src}:\n{proc.stdout}\n{proc.stderr}")
    return out


def run_prog(exe, *args):
    proc = run([exe, *args])
    if proc.returncode != 0:
        raise RuntimeError(f"{exe} {args} exited {proc.returncode}: {proc.stderr}")
    return proc.stdout


def close(a, b, tol=1e-8):
    return abs(a - b) <= tol * max(1.0, abs(a), abs(b))


# ---------------------------------------------------------------- oracles

def oracle_n_body(steps):
    mu = 39.47841760435743

    def cv(r):
        return math.sqrt(mu / r)

    # [x,y,z,vx,vy,vz,mass] -- mirrors benchmarks/n_body.x initialisation,
    # including the Sun's counter-momentum.
    bodies = [
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, mu],
        [5.2, 0.0, 0.0, 0.0, cv(5.2), 0.0, mu * 9.547919384243266e-4],
        [0.0, 9.5, 0.0, -cv(9.5), 0.0, 0.0, mu * 2.85885948e-4],
        [-19.2, 0.0, 0.0, 0.0, -cv(19.2), 0.0, mu * 4.366244e-5],
        [0.0, -30.1, 0.0, cv(30.1), 0.0, 0.0, mu * 5.151389e-5],
    ]
    px = sum(b[6] * b[3] for b in bodies[1:])
    py = sum(b[6] * b[4] for b in bodies[1:])
    pz = sum(b[6] * b[5] for b in bodies[1:])
    bodies[0][3] = -px / bodies[0][6]
    bodies[0][4] = -py / bodies[0][6]
    bodies[0][5] = -pz / bodies[0][6]

    def energy():
        e = 0.0
        for i in range(5):
            bi = bodies[i]
            e += 0.5 * bi[6] * (bi[3] ** 2 + bi[4] ** 2 + bi[5] ** 2)
            for j in range(i + 1, 5):
                bj = bodies[j]
                dx, dy, dz = bi[0] - bj[0], bi[1] - bj[1], bi[2] - bj[2]
                e -= bi[6] * bj[6] / math.sqrt(dx * dx + dy * dy + dz * dz)
        return e

    def advance(dt):
        for i in range(5):
            for j in range(i + 1, 5):
                bi, bj = bodies[i], bodies[j]
                dx, dy, dz = bi[0] - bj[0], bi[1] - bj[1], bi[2] - bj[2]
                d2 = dx * dx + dy * dy + dz * dz
                mag = dt / (d2 * math.sqrt(d2))
                bi[3] -= dx * bj[6] * mag
                bi[4] -= dy * bj[6] * mag
                bi[5] -= dz * bj[6] * mag
                bj[3] += dx * bi[6] * mag
                bj[4] += dy * bi[6] * mag
                bj[5] += dz * bi[6] * mag
        for b in bodies:
            b[0] += b[3] * dt
            b[1] += b[4] * dt
            b[2] += b[5] * dt

    out = [energy()]
    for _ in range(steps):
        advance(0.01)
    out.append(energy())
    return out


def oracle_spectral(n):
    def a(i, j):
        return 1.0 / ((i + j) * (i + j + 1) // 2 + 1)

    def matvec(u, transposed):
        x = [0.0] * n
        for i in range(n):
            s = 0.0
            for j in range(n):
                s += (a(j, i) if transposed else a(i, j)) * u[j]
            x[i] = s
        return x

    u = [1.0] * n
    v = [0.0] * n
    for _ in range(10):
        v = matvec(u, False)
        u = matvec(v, True)
    v = matvec(u, False)
    u = matvec(v, True)
    return math.sqrt(sum(x * y for x, y in zip(u, v)) / sum(x * x for x in u))


def oracle_mandelbrot(size):
    lines = []
    for y in range(size):
        row = []
        for x in range(size):
            cr = (x * 2.0 / size) - 1.5
            ci = (y * 2.0 / size) - 1.0
            zr = zi = 0.0
            it = 0
            while it < 50:
                nzr = zr * zr - zi * zi + cr
                zi = 2.0 * zr * zi + ci
                zr = nzr
                if zr * zr + zi * zi > 4.0:
                    break
                it += 1
            row.append("*" if it == 50 else " ")
        lines.append("".join(row))
    return "\n".join(lines) + "\n"


def oracle_binary_trees(max_depth):
    import sys as _s
    _s.setrecursionlimit(10000)

    def make(depth, item):
        if depth > 0:
            return (make(depth - 1, 2 * item - 1), make(depth - 1, 2 * item), item)
        return (None, None, item)

    def check(node):
        left, right, item = node
        if left is None:
            return item
        return item - check(left) + check(right)

    lines = []
    lines.append(f"stretch tree of depth {max_depth + 1}\t check: {check(make(max_depth + 1, 0))}")
    long_lived = make(max_depth, 0)
    depth = 4
    while depth <= max_depth:
        iterations = 1 << (max_depth - depth)
        total = 0
        for item in range(1, iterations + 1):
            total += check(make(depth, item))
            total += check(make(depth, -item))
        lines.append(f"{iterations * 2}\t trees of depth {depth}\t check: {total}")
        depth += 2
    lines.append(f"long lived tree of depth {max_depth}\t check: {check(long_lived)}")
    return "\n".join(lines) + "\n"


# ---------------------------------------------------------------- checks

def check(name, fn):
    try:
        fn()
        print(f"PASS {name}")
        return True
    except Exception as exc:  # noqa: BLE001 - test harness reports any failure
        print(f"FAIL {name}: {exc}")
        return False


def main():
    if not os.path.exists(XLLVM):
        print(f"xllvm binary not found at {XLLVM}; run: bazel build //:xllvm", file=sys.stderr)
        return 2

    tmp = tempfile.mkdtemp(prefix="xllvm-bench-")
    results = []

    def bench_n_body():
        exe = compile_x(os.path.join(ROOT, "benchmarks", "n_body.x"), os.path.join(tmp, "nbody"))
        got = [float(v) for v in run_prog(exe, "50").split()]
        want = oracle_n_body(50)
        assert len(got) == 2 and all(close(g, w, 1e-9) for g, w in zip(got, want)), (got, want)

    def bench_spectral():
        exe = compile_x(os.path.join(ROOT, "benchmarks", "spectral_norm.x"), os.path.join(tmp, "spec"))
        got = float(run_prog(exe, "128").split()[0])
        want = oracle_spectral(128)
        assert close(got, want, 1e-9), (got, want)

    def bench_mandelbrot():
        exe = compile_x(os.path.join(ROOT, "benchmarks", "mandelbrot.x"), os.path.join(tmp, "mb"))
        got = run_prog(exe, "64")
        want = oracle_mandelbrot(64)
        assert got == want, "mandelbrot bitmap mismatch"

    def bench_binary_trees():
        exe = compile_x(os.path.join(ROOT, "benchmarks", "binary_trees.x"), os.path.join(tmp, "bt"))
        got = run_prog(exe, "10")
        want = oracle_binary_trees(10)
        assert got == want, (got, want)

    def smoke_hello():
        exe = compile_x(os.path.join(ROOT, "..", "examples", "hello.x"), os.path.join(tmp, "hello"))
        assert run_prog(exe) == "Hello, World!\n"

    def smoke_fib():
        src = os.path.join(HERE, "smoke_fib.x")
        exe = compile_x(src, os.path.join(tmp, "fib"))
        assert run_prog(exe) == "55\n"

    for name, fn in [
        ("n-body(50)", bench_n_body),
        ("spectral-norm(128)", bench_spectral),
        ("mandelbrot(64)", bench_mandelbrot),
        ("binary-trees(10)", bench_binary_trees),
        ("smoke hello.x", smoke_hello),
        ("smoke fib recursion", smoke_fib),
    ]:
        results.append(check(name, fn))

    print(f"{sum(results)}/{len(results)} checks passed (artifacts in {tmp})")
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
