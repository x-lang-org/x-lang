// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/pkid.go
module coverage

let rt_pkgs: [string; 26] = [
    "internal/asan", "internal/byteorder", "internal/coverage/rtcov", "internal/cpu",
    "internal/bytealg", "internal/goarch", "internal/abi", "internal/chacha8rand",
    "internal/godebugs", "internal/goexperiment", "internal/goos", "internal/msan",
    "internal/profilerecord", "internal/race", "internal/runtime/atomic",
    "internal/runtime/exithook", "internal/runtime/gc", "internal/runtime/math",
    "internal/runtime/sys", "internal/runtime/maps", "internal/runtime/syscall/linux",
    "internal/runtime/syscall/windows", "internal/runtime/cgroup", "internal/strconv",
    "internal/stringslite", "runtime"
]

// NOT_HARD_CODED is a package pseudo-ID indicating that a given package
// is not part of the runtime and doesn't require a hard-coded ID.
export const NOT_HARD_CODED = -1

// hard_coded_pkg_id returns the hard-coded ID for the specified package
// path, or -1 if we don't use a hard-coded ID. Hard-coded IDs start
// at -2 and decrease as we go down the list.
export function hard_coded_pkg_id(pkgpath: string) -> integer {
    for (k, p) in rt_pkgs {
        if p == pkgpath {
            return 0 - k - 2
        }
    }
    return NOT_HARD_CODED
}
