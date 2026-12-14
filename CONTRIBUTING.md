# Contributing to X

X is an open source programming language project.

We welcome contributions across the compiler, runtime, standard library, and `x` / `xfmt` CLI tooling.

## Before Filing an Issue

If you are unsure whether you have found a bug, check reproducible steps against the current `x0.0.1` toolchain first.

## Filing Issues

The recommended way to file an issue is by running `x bug` or reporting directly in the repository issue tracker.
When filing a bug report, please include:

1. Output of `x version` and `x env`
2. Your operating system and processor architecture
3. Minimal reproduction `.x` code and `x.mod`
4. What you expected to see
5. What you observed instead

## Contributing Code

- Keep X source files readable and formatted with `xfmt`.
- Follow the project guidelines and tests (`x test ...`).
- Unless otherwise noted, source files are distributed under the license found in [`LICENSE`](LICENSE).
