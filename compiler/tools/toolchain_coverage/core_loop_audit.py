#!/usr/bin/env python3
"""Measure the user-approved core-loop coverage (Round 3) per language.

The full tables in ``doc/toolchain-coverage/<lang>.md`` count every option the
reference toolchains expose (including cold, platform-specific and upstream
internal switches).  The user-approved "core-loop scope" (核心闭环口径) is
narrower: for each language, the daily development loop — build, run, test,
format, lint/check, doc, module/manifest, clean, init — plus the
high-frequency options of those commands must be 100% covered by the pure-X
toolchain (native or validated forwarding).  This script defines that fixed
core set explicitly, classifies every member against ``map_<lang>.MAPPING``
and ``x_cli_catalog.CATALOG`` (the same source of truth as the full tables)
and prints reproducible per-language numbers.

Usage:
    python -I compiler/tools/toolchain_coverage/core_loop_audit.py
Exit status 0 only when every language reaches 100% core-loop coverage (or
the remaining items are explicitly non-goal with a reason).
"""

from __future__ import annotations

import sys

if __package__ in (None, ""):
    import pathlib

    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import common
import x_cli_catalog

# Fixed core-loop item keys per language.  Keys are "<group>/<name>" from
# data/<lang>_inventory.json (the same keys used by map_<lang>.py).
CORE_KEYS: dict[str, list[str]] = {
    "c": [
        # core driver + companion tools (native x ar/x nm/x objdump/x strip)
        "clang/clang", "ar/ar", "ranlib/ranlib", "nm/nm", "objdump/objdump", "strip/strip",
        # core driver modes
        "clang/-c", "clang/-S", "clang/-E", "clang/-o", "clang/-g",
        "clang/--target", "clang/-x", "clang/-std", "clang/--version", "clang/-help",
        # high-frequency preprocessor/include/search/macro options
        "clang/-I", "clang/-D", "clang/-U", "clang/-include", "clang/-imacros",
        "clang/-iquote", "clang/-idirafter", "clang/-isystem", "clang/-isystem-after",
        "clang/-isysroot", "clang/-nostdinc", "clang/-nostdlibinc", "clang/-nobuiltininc",
        # high-frequency codegen / link / warnings / sanitizer switches
        "clang/-L", "clang/-march", "clang/-mtune", "clang/-mcpu", "clang/-fvisibility",
        "clang/-W<warning>", "clang/-pedantic", "clang/-pipe", "clang/-w", "clang/-pthread",
        "clang/-fno-builtin", "clang/-fomit-frame-pointer", "clang/-fstack-protector",
        "clang/-fstack-protector-strong", "clang/-fno-stack-protector",
        "clang/-ffunction-sections", "clang/-fdata-sections", "clang/-fno-plt",
        "clang/-fno-common", "clang/-fcommon", "clang/-ffreestanding",
        "clang/-Qunused-arguments", "clang/-Xlinker", "clang/-Wl,<arg>", "clang/-Wa,<arg>",
        "clang/-Wp,<arg>", "clang/-v", "clang/-###", "clang/-fsyntax-only",
        # ar core operations
        "ar/r[ab][f][u]", "ar/t[O][v]", "ar/x[o]", "ar/p", "ar/d", "ar/s", "ar/q[f]",
        "ar/--output", "ar/[D]", "ar/[U]", "ar/[v]",
        # nm core options
        "nm/-a", "nm/-g", "nm/-u", "nm/-U", "nm/-n", "nm/-p", "nm/-S", "nm/--size-sort",
        "nm/-C", "nm/-D", "nm/-j", "nm/-A", "nm/--quiet", "nm/--no-demangle",
        # objdump core options
        "objdump/-h", "objdump/-t", "objdump/-d", "objdump/-D", "objdump/-f", "objdump/-x",
        "objdump/-j",
        # strip core options
        "strip/-g", "strip/-s", "strip/-o", "strip/--keep-section",
    ],
    "go": [
        # core commands (x go driver: native project-state + host forwarding)
        "go/build", "go/run", "go/test", "go/fmt", "go/vet", "go/doc", "go/env",
        "go/version", "go/list", "go/clean", "go/mod", "go/work",
        # high-frequency build flags
        "go build/-o", "go build/-n", "go build/-x", "go build/-v", "go build/-a",
        "go build/-json", "go build/-C", "go build/-trimpath", "go build/-tags",
        "go build/-gcflags", "go build/-ldflags", "go build/-mod",
        # high-frequency test flags
        "go test/-run", "go test/-v", "go test/-json", "go test/-count",
        "go test/-timeout", "go test/-short", "go test/-failfast", "go test/-list",
        "go test/-skip", "go test/-shuffle", "go test/-c", "go test/-o",
        "go test/-exec", "go test/-args", "go test/-parallel", "go test/-p",
        "go test/-vet",
        # high-frequency vet/doc/fmt/env/list/clean/version flags
        "go vet/-json", "go vet/-C", "go fmt/-n", "go fmt/-x",
        "go env/-json", "go list/-json", "go list/-m",
        "go clean/-n", "go clean/-cache", "go version/-json",
        # manifests
        "go.mod/module", "go.mod/go", "go.mod/require", "go.work/use",
    ],
    "zig": [
        # core commands (native init/targets/env/zen/version + forwarding)
        "zig/build", "zig/build-exe", "zig/build-lib", "zig/build-obj", "zig/test",
        "zig/run", "zig/fmt", "zig/init", "zig/targets", "zig/env", "zig/zen",
        "zig/version", "zig/cc", "zig/ar", "zig/test-obj", "zig/objdump",
        "zig/objcopy", "zig/ranlib", "zig/ast-check", "zig/translate-c",
        # high-frequency compile flags
        "zig build-exe/-O", "zig build-exe/-target", "zig build-exe/-femit-bin[=path]",
        "zig build-exe/-femit-asm[=path]", "zig build-exe/-isystem", "zig build-exe/-L[d]",
        "zig build-exe/-I[dir]", "zig build-exe/--name", "zig build-exe/-mcpu",
        "zig build-exe/-x", "zig build-exe/-fstrip", "zig build-exe/-fPIC",
        "zig build-exe/-fPIE", "zig build-exe/-fdata-sections",
        "zig build-exe/-ffunction-sections", "zig build-exe/-fno-omit-frame-pointer",
        "zig build-exe/-fstack-protector", "zig build-exe/-fno-builtin",
        "zig build-exe/--verbose-cc", "zig build-exe/--verbose-link",
        # high-frequency fmt/init flags
        "zig fmt/--check", "zig fmt/--stdin", "zig fmt/--ast-check", "zig init/-m",
    ],
    "rust": [
        # core commands
        "cargo/new", "cargo/init", "cargo/build", "cargo/check", "cargo/run",
        "cargo/test", "cargo/bench", "cargo/doc", "cargo/clean", "cargo/fmt",
        "cargo/clippy", "cargo/tree", "cargo/metadata", "cargo/version", "cargo/help",
        "cargo/add", "cargo/remove", "cargo/update",
        "rustc/rustc", "rustfmt/rustfmt", "rustdoc/rustdoc",
        # high-frequency cargo build flags
        "cargo build/-r", "cargo build/--target", "cargo build/--message-format",
        "cargo build/--profile", "cargo build/-F", "cargo build/--all-features",
        "cargo build/--no-default-features", "cargo build/--offline",
        "cargo build/--locked", "cargo build/--frozen", "cargo build/-m",
        "cargo build/-j", "cargo build/-p", "cargo build/--workspace",
        # high-frequency run/check/test/doc/clean/fmt/clippy flags
        "cargo run/-r", "cargo check/--message-format", "cargo test/--no-fail-fast",
        "cargo doc/--document-private-items", "cargo clean/-n", "cargo fmt/--check",
        "cargo clippy/-h",
        # rustc core flags
        "rustc/-o", "rustc/-O", "rustc/-g", "rustc/--emit", "rustc/--edition",
        "rustc/--target", "rustc/-C", "rustc/-L", "rustc/--extern", "rustc/--cfg",
        "rustc/--crate-type", "rustc/--crate-name",
        # rustfmt / rustdoc core flags
        "rustfmt/--check", "rustfmt/--edition", "rustfmt/--config", "rustfmt/--emit",
        "rustdoc/-o", "rustdoc/--crate-name", "rustdoc/--document-private-items",
        "rustdoc/--test",
    ],
}


def audit(lang: str) -> dict:
    inv = common.load_inventory(lang)
    mapping = common.load_mapping(lang)
    by_key = {common.item_key(it): it for it in inv["items"]}
    catalog = x_cli_catalog.tokens()
    problems: list[str] = []
    covered = gap = non_goal = 0
    gaps: list[str] = []
    for key in CORE_KEYS[lang]:
        if key not in by_key:
            problems.append(f"{lang}: core key not in inventory: {key}")
            continue
        entry = common.normalize_entry(mapping.get(key), key)
        status = entry["status"]
        if status == "covered":
            alts = common.x_alternatives(entry["x"])
            if not alts or any(a not in catalog for a in alts):
                problems.append(f"{lang}: core covered item {key} has unknown/missing token {entry['x']!r}")
            covered += 1
        elif status == "non_goal":
            non_goal += 1
        else:
            gap += 1
            gaps.append(key)
    total = len(CORE_KEYS[lang])
    pct = (100.0 * covered / (covered + gap)) if (covered + gap) else 100.0
    return {
        "lang": lang,
        "total": total,
        "covered": covered,
        "gap": gap,
        "non_goal": non_goal,
        "pct": pct,
        "gaps": gaps,
        "problems": problems,
    }


def main() -> int:
    ok = True
    print("core-loop audit (Round 3 user-approved scope: core subcommands + high-frequency options)")
    for lang in ("c", "go", "zig", "rust"):
        r = audit(lang)
        for p in r["problems"]:
            ok = False
            print(f"  PROBLEM {p}")
        status = "PASS" if r["pct"] >= 100.0 and not r["problems"] else "FAIL"
        if status == "FAIL":
            ok = False
        print(
            f"[{status}] {lang}: core items {r['total']}, covered {r['covered']}, gap {r['gap']}, "
            f"non_goal {r['non_goal']}, core-loop coverage {r['pct']:.2f}%"
        )
        if r["gaps"]:
            print(f"         gaps: {', '.join(r['gaps'])}")
    print("CORE-LOOP AUDIT: " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
