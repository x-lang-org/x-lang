// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/base/goflags.x
module base

import flag
import fmt
import runtime
import strings
import cmd.go.internal.cfg
import cmd.internal.quoted

let mutable goflags_inner: [string]

// goflags returns the flags from $GOFLAGS.
// The list can be assumed to contain one string per flag,
// with each string either beginning with -name or --name.
export function goflags() -> [string] {
    init_goflags()
    return goflags_inner
}

// init_goflags initializes the goflags list from $GOFLAGS.
// If goflags is already initialized, it does nothing.
export function init_goflags() {
    if goflags_inner != nil {
        return
    }
    let hide_errors = cfg::cmd_name == "env" or cfg::cmd_name == "bug"
    let mutable err: Error = nil
    (goflags_inner, err) = quoted::split(cfg::getenv("GOFLAGS"))
    if err != nil {
        if hide_errors {
            return
        }
        fatalf("go: parsing $GOFLAGS: %v", err)
    }
    if goflags_inner.length() == 0 {
        goflags_inner = ([string])::with_length(0)
        return
    }
    for f in goflags_inner {
        if not strings::has_prefix(f, "-") or f == "-" or f == "--" or strings::has_prefix(f, "---") or strings::has_prefix(f, "-=") or strings::has_prefix(f, "--=") {
            if hide_errors {
                continue
            }
            fatalf("go: parsing $GOFLAGS: non-flag %q", f)
        }
        let mutable name = f[1..]
        if name[0] == '-' {
            name = name[1..]
        }
        {
            let i = strings::index(name, "=")
            if i >= 0 {
                name = name[..<i]
            }
        }
        if not has_flag(go, name) {
            if hide_errors {
                continue
            }
            fatalf("go: parsing $GOFLAGS: unknown flag -%s", name)
        }
    }
}

// BoolFlag is the optional interface for flag.Value known to the flag package.
// (It is not clear why package flag does not export this interface.)
interface BoolFlag extends flag::Value {
    function is_bool_flag() -> boolean
}

// set_from_goflags sets the flags in the given flag set using settings in $GOFLAGS.
export function set_from_goflags(mutable flags: &flag::FlagSet) {
    init_goflags()
    let mutable where = "$GOFLAGS"
    if runtime::GOOS == "windows" {
        where = "%GOFLAGS%"
    }
    for goflag in goflags_inner {
        let mutable name = goflag
        let mutable value = ""
        let mutable has_value = false
        {
            let i = strings::index(goflag, "=")
            if i == 0 {
                continue
            } else if i > 0 {
                (name, value, has_value) = (goflag[..<i], goflag[i + 1..], true)
            }
        }
        if strings::has_prefix(name, "--") {
            name = name[1..]
        }
        let f = flags.lookup(name[1..])
        if f == nil {
            continue
        }
        {
            let (fb, ok) = try_as<BoolFlag>(f.value)
            if ok and fb.is_bool_flag() {
                if has_value {
                    {
                        let err = flags.set(f.name, value)
                        if err != nil {
                            fmt::fprintf(flags.output(), "go: invalid boolean value %q for flag %s (from %s): %v\n", value, name, where, err)
                            flags.usage()
                        }
                    }
                } else {
                    {
                        let err = flags.set(f.name, "true")
                        if err != nil {
                            fmt::fprintf(flags.output(), "go: invalid boolean flag %s (from %s): %v\n", name, where, err)
                            flags.usage()
                        }
                    }
                }
            } else {
                if not has_value {
                    fmt::fprintf(flags.output(), "go: flag needs an argument: %s (from %s)\n", name, where)
                    flags.usage()
                }
                {
                    let err = flags.set(f.name, value)
                    if err != nil {
                        fmt::fprintf(flags.output(), "go: invalid value %q for flag %s (from %s): %v\n", value, name, where, err)
                        flags.usage()
                    }
                }
            }
        }
    }
}

// in_goflags returns whether GOFLAGS contains the given flag, such as "-mod".
export function in_goflags(flag: string) -> boolean {
    for goflag in goflags() {
        let mutable name = goflag
        if strings::has_prefix(name, "--") {
            name = name[1..]
        }
        {
            let i = strings::index(name, "=")
            if i >= 0 {
                name = name[..<i]
            }
        }
        if name == flag {
            return true
        }
    }
    return false
}
