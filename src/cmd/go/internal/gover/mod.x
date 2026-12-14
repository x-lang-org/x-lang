// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/gover/mod.go
module gover

import sort
import strings
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"

// is_toolchain reports whether the module path corresponds to the
// virtual, non-downloadable module tracking go or toolchain directives in the go.mod file.
// Note that IsToolchain only matches "go" and "toolchain", not the
// real, downloadable module "golang.org/toolchain" containing toolchain files.
// IsToolchain("go") = true
// IsToolchain("toolchain") = true
// IsToolchain("golang.org/x/tools") = false
// IsToolchain("golang.org/toolchain") = false
export function is_toolchain(path: string) -> boolean {
    return path == "go" or path == "toolchain"
}

// mod_compare returns the result of comparing the versions x and y
// for the module with the given path.
// The path is necessary because the "go" and "toolchain" modules
// use a different version syntax and semantics (gover, this package)
// than most modules (semver).
export function mod_compare(path: string, x: string, y: string) -> integer {
    if path == "go" {
        return compare(x, y)
    }
    if path == "toolchain" {
        return compare(maybe_toolchain_version(x), maybe_toolchain_version(y))
    }
    return semver::compare(x, y)
}

// mod_sort is like module.Sort but understands the "go" and "toolchain"
// modules and their version ordering.
export function mod_sort(list: [module_val::Version]) {
    sort::slice(list, function(i: integer, j: integer) -> boolean {
        let mi = list[i]
        let mj = list[j]
        if mi.path != mj.path {
            return mi.path < mj.path
        }
        let mutable vi = mi.version
        let mutable vj = mj.version
        let mutable fi: string = ""
        let mutable fj: string = ""
        {
            let k = strings::index(vi, "/")
            if k >= 0 {
                (vi, fi) = (vi[..<k], vi[k..])
            }
        }
        {
            let k = strings::index(vj, "/")
            if k >= 0 {
                (vj, fj) = (vj[..<k], vj[k..])
            }
        }
        if vi != vj {
            return mod_compare(mi.path, vi, vj) < 0
        }
        return fi < fj
    })
}

// mod_is_valid reports whether vers is a valid version syntax for the module with the given path.
export function mod_is_valid(path: string, vers: string) -> boolean {
    if is_toolchain(path) {
        if path == "toolchain" {
            return is_valid(from_toolchain(vers))
        }
        return is_valid(vers)
    }
    return semver::is_valid(vers)
}

// mod_is_prefix reports whether v is a valid version syntax prefix for the module with the given path.
// The caller is assumed to have checked that ModIsValid(path, vers) is true.
export function mod_is_prefix(path: string, vers: string) -> boolean {
    if is_toolchain(path) {
        if path == "toolchain" {
            return is_lang(from_toolchain(vers))
        }
        return is_lang(vers)
    }
    let mutable dots = 0
    {
        let mutable i = 0
        while i < vers.length() {
            when vers[i] is {
                '-' | '+' => {
                    return false
                }
                '.' => {
                    dots += 1
                    if dots >= 2 {
                        return false
                    }
                }
            }
            i += 1
        }
    }
    return true
}

// mod_is_prerelease reports whether v is a prerelease version for the module with the given path.
// The caller is assumed to have checked that ModIsValid(path, vers) is true.
export function mod_is_prerelease(path: string, vers: string) -> boolean {
    if is_toolchain(path) {
        if path == "toolchain" {
            return is_prerelease(from_toolchain(vers))
        }
        return is_prerelease(vers)
    }
    return semver::prerelease(vers) != ""
}

// mod_major_minor returns the "major.minor" truncation of the version v,
// for use as a prefix in "@patch" queries.
export function mod_major_minor(path: string, vers: string) -> string {
    if is_toolchain(path) {
        if path == "toolchain" {
            return "go" + lang(from_toolchain(vers))
        }
        return lang(vers)
    }
    return semver::major_minor(vers)
}
