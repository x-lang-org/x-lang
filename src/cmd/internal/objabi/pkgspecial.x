// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/objabi/pkgspecial.go
module objabi

import sync

// PkgSpecial indicates special build properties of a given runtime-related
// package.
export struct PkgSpecial {
    export runtime: boolean,
    export no_instrument: boolean,
    export no_race_func: boolean,
    export allow_asm_abi: boolean,
}

let runtime_pkgs = [
    "runtime", "internal/runtime/atomic", "internal/runtime/cgroup",
    "internal/runtime/exithook", "internal/runtime/gc", "internal/runtime/gc/scan",
    "internal/runtime/maps", "internal/runtime/math", "internal/runtime/sys",
    "internal/runtime/syscall/linux", "internal/runtime/syscall/windows", "internal/abi",
    "internal/bytealg", "internal/byteorder", "internal/chacha8rand",
    "internal/coverage/rtcov", "internal/cpu", "internal/goarch", "internal/godebugs",
    "internal/goexperiment", "internal/goos", "internal/profilerecord", "internal/strconv",
    "internal/stringslite"
]

// extra_no_instrument_pkgs is the set of packages in addition to runtimePkgs that
// should have NoInstrument set.
let extra_no_instrument_pkgs = ["runtime/race", "runtime/msan", "runtime/asan", "-internal/bytealg"]

let no_race_func_pkgs = ["sync", "sync/atomic", "internal/sync", "internal/runtime/atomic"]

let allow_asm_abi_pkgs = [
    "runtime", "reflect", "syscall", "internal/bytealg", "internal/chacha8rand",
    "internal/runtime/syscall/linux", "internal/runtime/syscall/windows",
    "internal/runtime/startlinetest", "internal/runtime/maps"
]

// lookup_pkg_special returns special build properties for the given package path.
export function lookup_pkg_special(pkg_path: string) -> PkgSpecial {
    return pkg_specials_once()[pkg_path]
}

let pkg_specials_once = sync::once_value(function() -> {string: PkgSpecial} {
    let mutable pkg_specials = ({string: PkgSpecial})::new()
    let set = function(elt: string, f: (&PkgSpecial) -> unit) {
        let mutable s = pkg_specials[elt]
        f(&s)
        pkg_specials[elt] = s
    }
    for pkg in runtime_pkgs {
        set(pkg, function(mutable ps: &PkgSpecial) {
            ps.runtime = true
            ps.no_instrument = true
        })
    }
    for pkg in extra_no_instrument_pkgs {
        if pkg[0] == '-' {
            set(pkg[1..], function(mutable ps: &PkgSpecial) {
                ps.no_instrument = false
            })
        } else {
            set(pkg, function(mutable ps: &PkgSpecial) {
                ps.no_instrument = true
            })
        }
    }
    for pkg in no_race_func_pkgs {
        set(pkg, function(mutable ps: &PkgSpecial) {
            ps.no_race_func = true
        })
    }
    for pkg in allow_asm_abi_pkgs {
        set(pkg, function(mutable ps: &PkgSpecial) {
            ps.allow_asm_abi = true
        })
    }
    return pkg_specials
})
