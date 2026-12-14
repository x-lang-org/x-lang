# X Programming Language (`x0.0.1`)

<p align="center">
  <img src="doc/x-logo.svg" alt="X Drone Logo" width="180" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="doc/x-mascot.png" alt="X Teddy Bear Mascot" width="180" />
</p>

**X** is a readable, zero-dependency, fast-compiling, high-performance systems and general-purpose programming language.

---

## Brand & Design Pillars

- **Logo — Quadcopter X Drone** ([`doc/x-logo.svg`](doc/x-logo.svg), [`doc/x-logo.png`](doc/x-logo.png)): An aerodynamic X-shaped quadcopter drone whose **four wings/rotors** represent X's four foundational design goals:
  1. **容易读 (Readable)** — Natural-language clarity comes first; human-readable and machine-parseable in a single pass.
  2. **零依赖 (Zero-Dependency)** — Self-contained compiler, standard library, and native toolchain with minimal external runtime baggage.
  3. **编译快 (Fast Compilation)** — Engineered for rapid iterative build, check, and test loops.
  4. **高性能 (High Performance)** — Native machine code output suitable for systems, infrastructure, services, and CLI tools.
- **Mascot — Teddy Bear** ([`doc/x-mascot.png`](doc/x-mascot.png)): A friendly caramel-brown Teddy Bear wearing cyan tech goggles and carrying the X drone emblem.

---

## Quick Start

```sh
# Check toolchain version
x version

# Inspect X environment settings
x env XROOT XCACHE XVERSION XTOOLCHAIN

# Run an X source file
x run main.x

# Build packages or binaries
x build ./...

# Format X sources
xfmt -w .
# or via CLI subcommand
x fmt ./...

# Run standard library tests
x test errors cmp slices
```

### Key Conventions

| Concept | X (`x0.0.1`) |
|--------|--------------|
| Source extension | `.x` |
| CLI & formatter | `x`, `xfmt` |
| Toolchain & packages | `src/cmd/x`, `src/cmd/xfmt` |
| Module & workspace files | `x.mod` (`x 0.0.1`), `x.sum`, `x.work` |
| Default config file | `x.env` |
| Environment variables | `XROOT`, `XPATH`, `XCACHE`, `XENV`, `XOS`, `XARCH`, `XTOOLCHAIN`, `XPROXY`, `XSUMDB` (with fallback compatibility) |
| Compiler directives | `//x:build`, `//x:embed`, `//x:linkname`, `//x:noinline`, `//x:nosplit` |

---

## Building & Testing

See [`LICENSE`](LICENSE) for licensing terms and [`CONTRIBUTING.md`](CONTRIBUTING.md) for contribution instructions.
