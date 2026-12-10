#!/usr/bin/env python3
"""Run the LangArena benchmark checksums through the xllvm compiler.

LangArena (https://github.com/tsoding/LangArena, MIT) defines 50 benchmark
configurations in run.js, each with a uint32 checksum.  This runner compiles
one X source per kernel family with xllvm and compares the checksum the
program prints with the value in run.js.

Usage:
    python xllvm/tests/langarena/run.py [--only SUBSTRING]
"""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
XLLVM = ROOT.parents[1] / "bazel-bin" / "xllvm.exe"

# Implemented kernels: task name from run.js -> X source in src/.
TASKS = {
    "Binarytrees::Obj": "binarytrees.x",
    "Binarytrees::Arena": "binarytrees.x",
    "CLBG::Fannkuchredux": "fannkuchredux.x",
    "Etc::Sieve": "sieve.x",
    "Matmul::Single": "matmul.x",
    "Matmul::T4": "matmul.x",
    "Matmul::T8": "matmul.x",
    "Matmul::T16": "matmul.x",
    "Sort::Quick": "sort.x",
    "Sort::Merge": "sort.x",
    "Sort::Self": "sort.x",
    "Hash::CRC32": "crc32.x",
    "Hash::SHA256": "sha256.x",
    "Brainfuck::Array": "brainfuck.x",
    "Brainfuck::Recursion": "brainfuck.x",
    "CLBG::Mandelbrot": "mandelbrot.x",
    "CLBG::Nbody": "nbody.x",
    "CLBG::Spectralnorm": "spectralnorm.x",
    "Base64::Encode": "base64_encode.x",
    "Base64::Decode": "base64_decode.x",
    "Distance::Jaro": "jaro.x",
    "Distance::NGram": "ngram.x",
    "CSV::Parse": "csv.x",
    "Etc::Words": "words.x",
    "Etc::LogParser": "logparser.x",
    "Json::Generate": "json_generate.x",
    "Json::ParseDom": "json_parsedom.x",
    "Json::ParseMapping": "json_parsemapping.x",
    "Template::Regex": "template.x",
    "Template::Parse": "template.x",
    "Calculator::Ast": "calculator_ast.x",
    "Calculator::Interpreter": "calculator_interp.x",
    "Graph::BFS": "graph_bfs.x",
    "Graph::DFS": "graph_dfs.x",
    "Graph::AStar": "graph_astar.x",
    "Maze::Generator": "maze_generator.x",
    "Maze::BFS": "maze_bfs.x",
    "Maze::AStar": "maze_astar.x",
    "Etc::CacheSimulation": "cache.x",
    "Etc::GameOfLife": "game_of_life.x",
    "Etc::NeuralNet": "neuralnet.x",
    "Etc::TextRaytracer": "raytracer.x",
    "Compress::BWTEncode": "bwt_encode.x",
    "Compress::BWTDecode": "bwt_decode.x",
    "Compress::HuffEncode": "huff_encode.x",
    "Compress::HuffDecode": "huff_decode.x",
    "Compress::ArithEncode": "arith_encode.x",
    "Compress::ArithDecode": "arith_decode.x",
    "Compress::LZWEncode": "lzw_encode.x",
    "Compress::LZWDecode": "lzw_decode.x",
}


def load_config():
    src = (ROOT / "run.js").read_text(encoding="utf-8")
    return json.loads(src[src.find("["): src.rfind("]") + 1])


def build(source: Path, out: Path):
    proc = subprocess.run(
        [str(XLLVM), "compile", str(source), "-o", str(out)],
        capture_output=True, text=True,
    )
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or proc.stdout.strip())


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="only tasks containing this substring")
    args = ap.parse_args()

    config = load_config()
    expected = {t["name"]: t["checksum"] for t in config}
    selected = [t["name"] for t in config
                if t["name"] in TASKS and args.only.lower() in t["name"].lower()]

    passed = failed = 0
    with tempfile.TemporaryDirectory(prefix="langarena-") as tmp:
        tmpdir = Path(tmp)
        built = {}
        for name in selected:
            source = ROOT / "src" / TASKS[name]
            if source not in built:
                exe = tmpdir / (source.stem + ".exe")
                try:
                    build(source, exe)
                    built[source] = exe
                except RuntimeError as exc:
                    print(f"FAIL {name}: compile error")
                    print("  " + "\n  ".join(str(exc).splitlines()[-6:]))
                    failed += 1
                    continue
            proc = subprocess.run([str(built[source])], capture_output=True, text=True)
            actual = proc.stdout.strip()
            want = str(expected[name])
            if proc.returncode == 0 and actual == want:
                print(f"ok   {name}: {actual}")
                passed += 1
            else:
                print(f"FAIL {name}: got {actual!r} want {want} (exit {proc.returncode})")
                if proc.stderr.strip():
                    print("  " + proc.stderr.strip().splitlines()[-1])
                failed += 1

    implemented = sum(1 for t in config if t["name"] in TASKS)
    print(f"\n{passed} passed, {failed} failed, "
          f"{len(selected)} selected, {implemented}/{len(config)} tasks implemented")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
