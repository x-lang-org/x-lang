// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/build/constraint/vers.go
module constraint

import strconv
import strings

// go_version returns the minimum Go version implied by a given build expression.
// If the expression can be satisfied without any Go version tags, GoVersion returns an empty string.
// For example:
// GoVersion(linux && go1.22) = "go1.22"
// GoVersion((linux && go1.22) || (windows && go1.20)) = "go1.20" => go1.20
// GoVersion(linux) = ""
// GoVersion(linux || (windows && go1.22)) = ""
// GoVersion(!go1.22) = ""
// GoVersion assumes that any tag or negated tag may independently be true,
// so that its analysis can be purely structural, without SAT solving.
// “Impossible” subexpressions may therefore affect the result.
// For example:
// GoVersion((linux && !linux && go1.20) || go1.21) = "go1.20"
export function go_version(x: Expr) -> string {
    let v = min_version(x, +1)
    if v < 0 {
        return ""
    }
    if v == 0 {
        return "go1"
    }
    return "go1." + strconv::itoa(v)
}

// min_version returns the minimum Go major version (9 for go1.9)
// implied by expression z, or if sign < 0, by expression !z.
function min_version(z: Expr, sign: integer) -> integer {
    when z is {
        _ => {
            return -1
        }
        &AndExpr as z => {
            let mutable op = and_version
            if sign < 0 {
                op = or_version
            }
            return op(min_version(z.x, sign), min_version(z.y, sign))
        }
        &OrExpr as z => {
            let mutable op = or_version
            if sign < 0 {
                op = and_version
            }
            return op(min_version(z.x, sign), min_version(z.y, sign))
        }
        &NotExpr as z => {
            return min_version(z.x, -sign)
        }
        &TagExpr as z => {
            if sign < 0 {
                return -1
            }
            if z.tag == "go1" {
                return 0
            }
            let (_, v, ok) = strings::cut(z.tag, "go1.")
            if not ok {
                return -1
            }
            let (n, err) = strconv::atoi(v)
            if err != nil {
                return -1
            }
            return n
        }
    }
}

// and_version returns the minimum Go version
// implied by the AND of two minimum Go versions,
// which is the max of the versions.
function and_version(x: integer, y: integer) -> integer {
    if x > y {
        return x
    }
    return y
}

// or_version returns the minimum Go version
// implied by the OR of two minimum Go versions,
// which is the min of the versions.
function or_version(x: integer, y: integer) -> integer {
    if x < y {
        return x
    }
    return y
}
