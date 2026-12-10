# x-haskell — a parallel X compiler in Haskell

A second, independent implementation of the X compiler (the primary one is
the Rust workspace under `../compiler/`). This one is written in Haskell and
favours a small, dependency-light design:

```
source .x
   ↓  src/Lexer.hs      handwritten lexer (tokens, string interpolation pieces)
   ↓  src/Parser.hs     recursive-descent parser → AST (src/Ast.hs)
   ↓  src/TypeCheck.hs  signatures + light fixpoint inference (no HM machinery)
   ↓  src/CodegenC.hs   C99 emission (prelude statements + pure C expressions)
   ↓  runtime/xrt.c     strings, dynamic arrays, I/O, args, backtracking regex
   ↓  cc -O3 -std=c11   native executable
```

The backend strategy differs from the Rust compiler's Zig backend: this
project emits portable C and leans on any system C compiler (`cc`, `gcc`,
`clang`, `zig cc`). That keeps the Haskell code self-contained — only GHC
boot libraries (`base`, `directory`, `filepath`, `process`) are required, no
Hackage packages.

## Build

Requires GHC (tested with 9.14.2) and a C compiler on `PATH`.

```bash
# from x-haskell/
ghc -O2 -isrc src/Main.hs -o xhaskell \
    -package directory -package filepath -package process
```

or, if you have Cabal installed:

```bash
cabal build          # uses x-haskell.cabal; plain GHC works too
```

or simply:

```bash
./build.sh           # builds xhaskell next to the sources
```

## Usage

```bash
./xhaskell check   benchmarks/nbody.x
./xhaskell compile benchmarks/nbody.x -o /tmp/nbody --cc cc
./xhaskell emit-c  benchmarks/nbody.x --emit-c /tmp/nbody.c   # C only, no link
```

`compile` looks for `runtime/xrt.c` relative to the current directory, the
executable, or the repository root; override with `XHASKELL_RUNTIME`.
The C compiler defaults to `$CC`, then `cc`; override with `--cc`.

Run a compiled benchmark (arguments follow the canonical Benchmarks Game):

```bash
/tmp/nbody 1000000
/tmp/binarytrees 16
/tmp/mandelbrot 256 | head -c 32 | xxd
```

## Benchmarks Game suite

All fifteen programs of the Benchmarks Game live in `benchmarks/`:

| Program | Argument | Notes |
|---|---|---|
| `binarytrees` | max depth | `enum Tree` + `when` pattern matching |
| `binarytreesredux` | max depth | same trees built bottom-up with an explicit post-order stack |
| `fannkuchredux` | n | factorial-number-system permutation stepping |
| `fasta` | n | LCG tables, 60-column repeated/random sequences |
| `fastaredux` | n | slot-table random selection, identical output to `fasta` |
| `mandelbrot` | size | P4 bitmap, `print_byte` raw output |
| `meteor` | max solutions | 50-bit board, precomputed piece rotations, island pruning |
| `nbody` | steps | `record Body`, float physics |
| `pidigits` | N | Gibbons' unbounded spigot over a hand-written signed bignum |
| `chameneosredux` | n | sequential balanced-schedule simulation of the meeting place |
| `spectralnorm` | n | float arrays, `sqrt` |
| `revcomp` | stdin FASTA | 60-column wrapping, complement table |
| `regexdna` | stdin FASTA | built-in regex engine (`count_regex`, `regex_replace_all`) |
| `knucleotide` | stdin FASTA | string scanning, insertion sort, `format_float` |
| `threadring` | N | 503-thread ring token passing simulation |

The official correctness inputs from the Benchmarks Game are used for the
programs with published expected outputs: `binarytrees 10` (as in the
download archive; the test suite uses 12), `fasta 1000`, `fastaredux 1000`,
`pidigits 27`, `chameneosredux 600`, `meteor 2098`, `threadring 1000`; their
output is byte-identical to the site's published expected-output files.
(`pidigits` uses a fixed-capacity bignum written in X — sign plus base-10^9
limbs — because the language subset has no arbitrary-precision integers;
`chameneosredux` is single-threaded, so it follows the balanced cyclic
pairing schedule that reproduces the official expected counts exactly;
`meteor` is a direct port of the canonical bitboard solver, including the
row-island pruning tables, and prints the smallest and largest of the 2098
solutions.)

Run the independent-reference test suite (compiles every benchmark, runs it,
and compares against Python re-implementations of the canonical algorithms —
byte-exact for integer/byte programs, tolerance `1e-6` for float programs):

```bash
python tests/benchmark_games_test.py            # all 15
python tests/benchmark_games_test.py --only nbody,meteor --keep
```

Parameters are scaled down (`binarytrees 12`, `fannkuchredux 8`,
`mandelbrot 128`, `nbody 100000`, `spectralnorm 200`, ~25 KB generated
FASTA/DNA inputs) so the suite finishes in seconds while covering every
code path; `meteor` runs its full official 2098-solution search.

## Implemented X subset

Full keywords, declarations and statements:

- `function f(a: T, b: T) -> T { ... }`, expression-bodied functions, tail
  expression as return value
- `let`, `let mutable`, `constant` (top-level `constant` becomes a C global;
  ordinary top-level `let` stays a `main`-local binding)
- `record`, `enum` with payload variants, `Variant(...)` construction,
  `when x is { Pattern => expr }`
- `if`/`else if`/`else`, `while`, `for x in a..b` / `a..=b`, `break`,
  `continue`, compound assignment (`+=`, `-=`, ...)
- `[T]` dynamic arrays and `[T; N]` fixed arrays (approximated as dynamic
  arrays), array literals, indexing, `push`
- strings with interpolation (`"$name"`, `"${expr}"`), `+` concatenation
  with int/float/bool/char coercion
- operators: `+ - * / %`, comparisons, `and`/`or`/`not` and `&&`/`||`/`!`,
  bitwise, shifts, `as` casts, ranges, `|>` pipes
- `print`/`println` families, `format_int`/`format_float`,
  whitespace-insensitive parsing within expressions

Built-in runtime surface (see `src/TypeCheck.hs` and `runtime/xrt.c`):
`print`, `println`, `print_string`, `println_float_prec`, `print_byte`,
`write_string`, `read_all_input`, `arg_count`, `arg_at`, `parse_int`,
`parse_float`, `string_length`, `len`, `substring`, `byte_at`,
`replace_all`, `regex_replace_all`, `count_regex`, `to_uppercase`,
`to_lowercase`, `array_filled_int`, `array_filled_double`, `push`, `sqrt`,
`abs`, `floor`, `pow`, `format_int`, `format_float`.

## Known limitations

This is a benchmark-focused subset, not the full language:

- No classes/objects, modules, generics beyond parsing, lambdas are parsed
  but not code-generated, tuples are parsed but only element access by
  pattern is minimal, `in` operator not implemented.
- Type inference is a light fixpoint over signatures/call sites, not full
  Hindley–Milner; annotations are preferred where inference is ambiguous.
- Fixed-size arrays behave like dynamic arrays (reference semantics).
- Top-level `let` bindings are local to `main`; only `constant` declarations
  are visible inside functions.
- Strings are UTF-8 byte strings; `character` holds a code point.
- The runtime intentionally leaks memory (short-lived benchmark processes),
  mirroring an elided-Perceus drop strategy.

## Relation to the primary compiler

The Rust compiler in `../compiler/` remains the reference implementation
(see `../SPEC.md`, `../DESIGN_GOALS.md`). This project exists to validate the
language definition independently: a second implementation that reaches the
same observable behaviour on the Benchmarks Game exercises the spec, not
just one codebase.
