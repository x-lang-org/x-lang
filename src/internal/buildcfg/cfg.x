// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package buildcfg provides access to the build configuration
// described by the current environment. It is for use by build tools
// such as cmd/go or cmd/compile and for setting up go/build's Default context.
//
// Note that it does NOT provide access to the build configuration used to
// build the currently-running binary. For that, use runtime.GOOS etc
// as well as internal/goexperiment.

// Translated from go1.27.5 src/internal/buildcfg/cfg.go
module buildcfg

import fmt
import os
import path.filepath
import strconv
import strings

export let goroot = os::getenv("GOROOT")

export let goarch = env_or("GOARCH", default_goarch)

export let goos = env_or("GOOS", default_goos)

export let go386 = env_or("GO386", default_go386)

export let goamd64 = goamd64_inner()

export let goarm = goarm_inner()

export let goarm64 = goarm64_inner()

export let gomips = gomips_inner()

export let gomips64 = gomips64_inner()

export let goppc64 = goppc64_inner()

export let goriscv64 = goriscv64_inner()

export let gowasm = gowasm_inner()

export let tool_tags = tool_tags_inner()

export let go_ldso = default_go_ldso

export let gofips140 = gofips140_inner()

export let version = version

// error_val is one of the errors found (if any) in the build configuration.
export let mutable error_val: Error

// check exits the program with a fatal error if Error is non-nil.
export function check() {
    if error_val != nil {
        fmt::fprintf(os::stderr, "%s: %v\n", filepath::base(os::args[0]), error_val)
        os::exit(2)
    }
}

function env_or(key: string, value: string) -> string {
    {
        let x = os::getenv(key)
        if x != "" {
            return x
        }
    }
    return value
}

function goamd64_inner() -> integer {
    {
        let v = env_or("GOAMD64", default_goamd64)
        when v is {
            "v1" => {
                return 1
            }
            "v2" => {
                return 2
            }
            "v3" => {
                return 3
            }
            "v4" => {
                return 4
            }
        }
    }
    error_val = fmt::errorf("invalid GOAMD64: must be v1, v2, v3, v4")
    return (default_goamd64["v".length()] - '0') as integer
}

function gofips140_inner() -> string {
    let v = env_or("GOFIPS140", default_gofips140)
    when v is {
        "off" | "latest" | "inprocess" | "certified" => {
            return v
        }
    }
    if is_fips_version(v) {
        return v
    }
    error_val = fmt::errorf("invalid GOFIPS140: must be off, latest, inprocess, certified, or v1.Y.Z")
    return default_gofips140
}

// is_fips_version reports whether v is a valid FIPS version,
// of the form v1.Y.Z or v1.Y.Z-hhhhhhhh or v1.Y.Z-rcN.
function is_fips_version(mutable v: string) -> boolean {
    let mutable ok: boolean = false
    (v, ok) = strings::cut_prefix(v, "v1.")
    if not ok {
        return false
    }
    {
        (v, ok) = cut_num(v)
        if not ok {
            return false
        }
    }
    {
        (v, ok) = strings::cut_prefix(v, ".")
        if not ok {
            return false
        }
    }
    {
        (v, ok) = cut_num(v)
        if not ok {
            return false
        }
    }
    if v == "" {
        return true
    }
    {
        (v, ok) = strings::cut_prefix(v, "-rc")
        if ok {
            (v, ok) = cut_num(v)
            return ok and v == ""
        }
    }
    {
        (v, ok) = strings::cut_prefix(v, "-")
        if ok {
            return v.length() == 8
        }
    }
    return false
}

// cut_num skips the leading text matching [0-9]+
// in s, returning the rest and whether such text was found.
function cut_num(s: string) -> (string, boolean) {
    let mutable i = 0
    while i < s.length() and '0' <= s[i] and s[i] <= '9' {
        i += 1
    }
    return (s[i..], i > 0)
}

export struct GoarmFeatures {
    export version: integer,
    export soft_float: boolean,
}

export function (g: GoarmFeatures).string() -> string {
    let mutable arm_str = strconv::itoa(g.version)
    if g.soft_float {
        arm_str += ",softfloat"
    } else {
        arm_str += ",hardfloat"
    }
    return arm_str
}

function goarm_inner() -> GoarmFeatures {
    let mutable g = GoarmFeatures {}
    const SOFT_FLOAT_OPT = ",softfloat"
    const HARD_FLOAT_OPT = ",hardfloat"
    let mutable def = default_goarm
    if goos == "android" and goarch == "arm" {
        def = "7"
    }
    let mutable v = env_or("GOARM", def)
    let mutable float_specified = false
    if strings::has_suffix(v, SOFT_FLOAT_OPT) {
        g.soft_float = true
        float_specified = true
        v = v[..<v.length() - SOFT_FLOAT_OPT.length()]
    }
    if strings::has_suffix(v, HARD_FLOAT_OPT) {
        float_specified = true
        v = v[..<v.length() - HARD_FLOAT_OPT.length()]
    }
    when v is {
        "5" => {
            g.version = 5
        }
        "6" => {
            g.version = 6
        }
        "7" => {
            g.version = 7
        }
        _ => {
            error_val = fmt::errorf("invalid GOARM: must start with 5, 6, or 7, and may optionally end in either %q or %q", HARD_FLOAT_OPT, SOFT_FLOAT_OPT)
            g.version = (def[0] - '0') as integer
        }
    }
    if not float_specified and g.version == 5 {
        g.soft_float = true
    }
    return g
}

export struct Goarm64Features {
    export version: string,
    export lse: boolean,
    export crypto: boolean,
}

export function (g: Goarm64Features).string() -> string {
    let mutable arm64_str = g.version
    if g.lse {
        arm64_str += ",lse"
    }
    if g.crypto {
        arm64_str += ",crypto"
    }
    return arm64_str
}

export function parse_goarm64(mutable v: string) -> (Goarm64Features, Error) {
    let mutable g = Goarm64Features {}
    let mutable e: Error = nil
    const LSE_OPT = ",lse"
    const CRYPTO_OPT = ",crypto"
    g.lse = false
    g.crypto = false
    loop {
        if strings::has_suffix(v, LSE_OPT) {
            g.lse = true
            v = v[..<v.length() - LSE_OPT.length()]
            continue
        }
        if strings::has_suffix(v, CRYPTO_OPT) {
            g.crypto = true
            v = v[..<v.length() - CRYPTO_OPT.length()]
            continue
        }
        break
    }
    when v is {
        "v8.0" => {
            g.version = v
        }
        "v8.1" | "v8.2" | "v8.3" | "v8.4" | "v8.5" | "v8.6" | "v8.7" | "v8.8" | "v8.9" | "v9.0" | "v9.1" | "v9.2" | "v9.3" | "v9.4" | "v9.5" => {
            g.version = v
            g.lse = true
        }
        _ => {
            e = fmt::errorf("invalid GOARM64: must start with v8.{0-9} or v9.{0-5} and may optionally end in %q and/or %q", LSE_OPT, CRYPTO_OPT)
            g.version = default_goarm64
        }
    }
    return (g, e)
}

function goarm64_inner() -> Goarm64Features {
    let mutable g = Goarm64Features {}
    (g, error_val) = parse_goarm64(env_or("GOARM64", default_goarm64))
    return g
}

// Returns true if g supports giving ARM64 ISA
// Note that this function doesn't accept / test suffixes (like ",lse" or ",crypto")
export function (g: Goarm64Features).supports(s: string) -> boolean {
    if s.length() != 4 {
        return false
    }
    let major = s[1]
    let minor = s[3]
    if major < '8' or major > '9' or minor < '0' or minor > '9' or s[0] != 'v' or s[2] != '.' {
        return false
    }
    let g_major = g.version[1]
    let g_minor = g.version[3]
    if major == g_major {
        return minor <= g_minor
    } else if g_major == '9' {
        return minor <= g_minor + 5
    } else {
        return false
    }
}

function gomips_inner() -> string {
    {
        let v = env_or("GOMIPS", default_gomips)
        when v is {
            "hardfloat" | "softfloat" => {
                return v
            }
        }
    }
    error_val = fmt::errorf("invalid GOMIPS: must be hardfloat, softfloat")
    return default_gomips
}

function gomips64_inner() -> string {
    {
        let v = env_or("GOMIPS64", default_gomips64)
        when v is {
            "hardfloat" | "softfloat" => {
                return v
            }
        }
    }
    error_val = fmt::errorf("invalid GOMIPS64: must be hardfloat, softfloat")
    return default_gomips64
}

function goppc64_inner() -> integer {
    {
        let v = env_or("GOPPC64", default_goppc64)
        when v is {
            "power8" => {
                return 8
            }
            "power9" => {
                return 9
            }
            "power10" => {
                return 10
            }
        }
    }
    error_val = fmt::errorf("invalid GOPPC64: must be power8, power9, power10")
    return (default_goppc64["power".length()] - '0') as integer
}

function goriscv64_inner() -> integer {
    {
        let v = env_or("GORISCV64", default_goriscv64)
        when v is {
            "rva20u64" => {
                return 20
            }
            "rva22u64" => {
                return 22
            }
            "rva23u64" => {
                return 23
            }
        }
    }
    error_val = fmt::errorf("invalid GORISCV64: must be rva20u64, rva22u64, rva23u64")
    let v = default_goriscv64["rva".length()..]
    let i = strings::index_func(v, function(r: character) -> boolean {
        return r < '0' or r > '9'
    })
    let (year, _) = strconv::atoi(v[..<i])
    return year
}

struct GowasmFeatures {}

export function (f: GowasmFeatures).string() -> string {
    let flags: [string] = nil
    return strings::join(flags, ",")
}

function gowasm_inner() -> GowasmFeatures {
    let f = GowasmFeatures {}
    for opt in strings::split_seq(env_or("GOWASM", ""), ",") {
        when opt is {
            "satconv" => {
            }
            "signext" => {
            }
            "" => {
            }
            _ => {
                error_val = fmt::errorf("invalid GOWASM: no such feature %q", opt)
            }
        }
    }
    return f
}

export function getgoextlinkenabled() -> string {
    return env_or("GO_EXTLINK_ENABLED", default_go_extlink_enabled)
}

function tool_tags_inner() -> [string] {
    let mutable tags = experiment_tags()
    tags = tags.extend(gogoarch_tags())
    return tags
}

function experiment_tags() -> [string] {
    let mutable list: [string] = nil
    for exp in experiment.enabled() {
        list = list.appending("goexperiment." + exp)
    }
    return list
}

// gogoarch returns the name and value of the GO$GOARCH setting.
// For example, if GOARCH is "amd64" it might return "GOAMD64", "v2".
export function gogoarch() -> (string, string) {
    when goarch is {
        "386" => {
            return ("GO386", go386)
        }
        "amd64" => {
            return ("GOAMD64", fmt::sprintf("v%d", goamd64))
        }
        "arm" => {
            return ("GOARM", goarm.string())
        }
        "arm64" => {
            return ("GOARM64", goarm64.string())
        }
        "mips" | "mipsle" => {
            return ("GOMIPS", gomips)
        }
        "mips64" | "mips64le" => {
            return ("GOMIPS64", gomips64)
        }
        "ppc64" | "ppc64le" => {
            return ("GOPPC64", fmt::sprintf("power%d", goppc64))
        }
        "riscv64" => {
            return ("GORISCV64", fmt::sprintf("rva%du64", goriscv64))
        }
        "wasm" => {
            return ("GOWASM", gowasm.string())
        }
    }
    return ("", "")
}

function gogoarch_tags() -> [string] {
    when goarch is {
        "386" => {
            return [goarch + "." + go386]
        }
        "amd64" => {
            let mutable list: [string] = nil
            {
                let mutable i = 1
                while i <= goamd64 {
                    list = list.appending(fmt::sprintf("%s.v%d", goarch, i))
                    i += 1
                }
            }
            return list
        }
        "arm" => {
            let mutable list: [string] = nil
            {
                let mutable i = 5
                while i <= goarm.version {
                    list = list.appending(fmt::sprintf("%s.%d", goarch, i))
                    i += 1
                }
            }
            return list
        }
        "arm64" => {
            let mutable list: [string] = nil
            let major = (goarm64.version[1] - '0') as integer
            let minor = (goarm64.version[3] - '0') as integer
            {
                let mutable i = 0
                while i <= minor {
                    list = list.appending(fmt::sprintf("%s.v%d.%d", goarch, major, i))
                    i += 1
                }
            }
            if major == 9 {
                {
                    let mutable i = 0
                    while i <= minor + 5 and i <= 9 {
                        list = list.appending(fmt::sprintf("%s.v%d.%d", goarch, 8, i))
                        i += 1
                    }
                }
            }
            return list
        }
        "mips" | "mipsle" => {
            return [goarch + "." + gomips]
        }
        "mips64" | "mips64le" => {
            return [goarch + "." + gomips64]
        }
        "ppc64" | "ppc64le" => {
            let mutable list: [string] = nil
            {
                let mutable i = 8
                while i <= goppc64 {
                    list = list.appending(fmt::sprintf("%s.power%d", goarch, i))
                    i += 1
                }
            }
            return list
        }
        "riscv64" => {
            let mutable list = [goarch + "." + "rva20u64"]
            if goriscv64 >= 22 {
                list = list.appending(goarch + "." + "rva22u64")
            }
            if goriscv64 >= 23 {
                list = list.appending(goarch + "." + "rva23u64")
            }
            return list
        }
        "wasm" => {
            let mutable list: [string] = nil
            list = list.appending(goarch + ".satconv")
            list = list.appending(goarch + ".signext")
            return list
        }
    }
    return nil
}
