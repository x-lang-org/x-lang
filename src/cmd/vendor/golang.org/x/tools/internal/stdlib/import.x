// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/stdlib/import.go
module stdlib

import encoding.binary
import iter
import slices
import strings

// imports returns the sequence of packages directly imported by the
// named standard packages, in name order.
// The imports of an unknown package are the empty set.
// The graph is built into the application and may differ from the
// graph in the Go source tree being analyzed by the application.
export function imports(pkgs: [string]...) -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        for pkg in pkgs {
            {
                let (i, ok) = find(pkg)
                if ok {
                    let mutable dep_index: uint64 = 0
                    {
                        let mutable data = deps[i].deps as [byte]
                        while data.length() > 0 {
                            let (delta, n) = binary::uvarint(data)
                            dep_index += delta
                            if not yield(deps[dep_index].name) {
                                return
                            }
                            data = data[n..]
                        }
                    }
                }
            }
        }
    }
}

// dependencies returns the set of all dependencies of the named
// standard packages, including the initial package,
// in a deterministic topological order.
// The dependencies of an unknown package are the empty set.
// The graph is built into the application and may differ from the
// graph in the Go source tree being analyzed by the application.
export function dependencies(pkgs: [string]...) -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        for pkg in pkgs {
            {
                let (i, ok) = find(pkg)
                if ok {
                    let mutable seen: [byte; 1 + deps.length() / 8] = ([byte; 48])::zero()
                    let mutable visit: (integer) -> boolean = nil
                    visit = function(i: integer) -> boolean {
                        let bit = (1 as byte) << (i % 8)
                        if seen[i / 8] & bit == 0 {
                            seen[i / 8] |= bit
                            let mutable dep_index: uint64 = 0
                            {
                                let mutable data = deps[i].deps as [byte]
                                while data.length() > 0 {
                                    let (delta, n) = binary::uvarint(data)
                                    dep_index += delta
                                    if not visit(dep_index as integer) {
                                        return false
                                    }
                                    data = data[n..]
                                }
                            }
                            if not yield(deps[i].name) {
                                return false
                            }
                        }
                        return true
                    }
                    if not visit(i) {
                        return
                    }
                }
            }
        }
    }
}

// find returns the index of pkg in the deps table.
function find(pkg: string) -> (integer, boolean) {
    return slices::binary_search_func(deps[..], pkg, function(p: Pkginfo, n: string) -> integer {
        return strings::compare(p.name, n)
    })
}

// is_bootstrap_package reports whether pkg is one of the low-level
// packages in the Go distribution that must compile with the older
// language version specified by `BOOTSTRAP_VERSION` during toolchain
// bootstrapping; see golang.org/s/go15bootstrap.
export function is_bootstrap_package(pkg: string) -> boolean {
    return bootstrap[pkg]
}
