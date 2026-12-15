// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/load/flag.x
module load

import cmd.go.internal.base
import cmd.go.internal.modload
import cmd.internal.quoted
import fmt
import strings

export let mutable build_asmflags: PerPackageFlag

export let mutable build_gcflags: PerPackageFlag

export let mutable build_ldflags: PerPackageFlag

export let mutable build_gccgoflags: PerPackageFlag

// A PerPackageFlag is a command-line flag implementation (a flag.Value)
// that allows specifying different effective flags for different packages.
// See 'go help build' for more details about per-package flags.
export struct PerPackageFlag {
    raw: string,
    present_field: boolean,
    values: [PpfValue],
}

// A ppfValue is a single <pattern>=<flags> per-package flag value.
struct PpfValue {
    match: (&modload::Loader, &Package) -> boolean,
    flags: [string],
}

// PerPackageFlag.set is called each time the flag is encountered on the command line.
export function (mutable f: &PerPackageFlag).set(v: string) -> Error {
    return f.set_inner(v, base::cwd())
}

// PerPackageFlag.set_inner is the implementation of Set, taking a cwd (current working directory) for easier testing.
function (mutable f: &PerPackageFlag).set_inner(mutable v: string, cwd: string) -> Error {
    f.raw = v
    f.present_field = true
    let mutable match = function(_: &modload::Loader, p: &Package) -> boolean {
        return p.internal.cmdline_pkg or p.internal.cmdline_files
    }
    v = strings::trim_space(v)
    if v == "" {
        f.values = f.values.appending(PpfValue { match: match, flags: ([string])::with_length(0) })
        return nil
    }
    if not strings::has_prefix(v, "-") {
        let i = strings::index(v, "=")
        if i < 0 {
            return fmt::errorf("missing =<value> in <pattern>=<value>")
        }
        if i == 0 {
            return fmt::errorf("missing <pattern> in <pattern>=<value>")
        }
        if v[0] == '\'' or v[0] == '"' {
            return fmt::errorf("parameter may not start with quote character %c", v[0])
        }
        let pattern = strings::trim_space(v[..<i])
        match = match_package(pattern, cwd)
        v = v[i + 1..]
    }
    let (mutable flags, err) = quoted::split(v)
    if err != nil {
        return err
    }
    if flags == nil {
        flags = ([string])::with_length(0)
    }
    f.values = f.values.appending(PpfValue { match: match, flags: flags })
    return nil
}

export function (f: &PerPackageFlag).string() -> string {
    return f.raw
}

// PerPackageFlag.present reports whether the flag appeared on the command line.
export function (f: &PerPackageFlag).present() -> boolean {
    return f.present_field
}

// PerPackageFlag.for returns the flags to use for the given package.
// The module loader state is used by the matcher to know if certain
// patterns match packages within the state's MainModules.
export function (f: &PerPackageFlag).for(s: &modload::Loader, p: &Package) -> [string] {
    let mutable flags = ([string])::with_length(0)
    for v in f.values {
        if v.match(s, p) {
            flags = v.flags
        }
    }
    return flags
}
