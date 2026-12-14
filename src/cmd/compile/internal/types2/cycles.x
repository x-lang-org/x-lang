// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/cycles.go
module types2

import cmd.compile.internal.syntax

// Checker.direct_cycles searches for direct cycles among package level type declarations.
// See directCycle for details.
function (mutable check: &Checker).direct_cycles() {
    let path_idx = ({&TypeName: integer})::new()
    for obj in check.obj_list {
        {
            let (tname, ok) = try_as<&TypeName>(obj)
            if ok {
                check.direct_cycle(tname, path_idx)
            }
        }
    }
}

// Checker.direct_cycle checks if the declaration of the type given by tname contains a direct cycle.
// A direct cycle exists if the path from tname's declaration's RHS leads from type name to
// type name and eventually ends up on that path again, via regular or alias declarations;
// in other words if there are no type literals (or basic types) on the path, and the path
// doesn't end in an undeclared object.
// If a cycle is detected, a cycle error is reported and the type at the start of the cycle
// is marked as invalid.
// The pathIdx map tracks which type names have been processed. An entry can be
// in 1 of 3 states as used in a typical 3-state (white/grey/black) graph marking
// algorithm for cycle detection:
// - entry not found: tname has not been seen before (white)
// - value is >= 0  : tname has been seen but is not done (grey); the value is the path index
// - value is <  0  : tname has been seen and is done (black)
// When directCycle returns, the pathIdx entries for all type names on the path
// that starts at tname are marked black, regardless of whether there was a cycle.
// This ensures that a type name is traversed only once.
function (mutable check: &Checker).direct_cycle(mutable tname: &TypeName, mutable path_idx: {&TypeName: integer}) {
    if DEBUG and check.conf.trace {
        check.trace(tname.object.pos(), "-- check direct cycle for %s", tname)
    }
    let mutable path: [&TypeName] = nil
    loop {
        let (start, found) = path_idx[tname]
        if start < 0 {
            break
        }
        if found {
            tname.object.set_type(typ[INVALID])
            let mutable cycle: [Object] = nil
            for tname in path[start..] {
                cycle = cycle.appending(tname)
            }
            check.cycle_error(cycle, first_in_src(cycle))
            break
        }
        path_idx[tname] = path.length()
        path = path.appending(tname)
        let (rhs, mutable ok) = try_as<&syntax::Name>(check.obj_map[tname].tdecl.type)
        if not ok {
            break
        }
        let mutable tname1: &TypeName = nil
        (tname1, ok) = try_as<&TypeName>(check.pkg.scope_field.lookup(rhs.value))
        if not ok {
            break
        }
        tname = tname1
    }
    for tname in path {
        path_idx[tname] = -1
    }
    if DEBUG {
        for i in path_idx.values() {
            assert(i < 0)
        }
    }
}

// Checker.is_complete returns whether a type is complete (i.e. up to having an underlying type).
// Incomplete types will panic if `Type.underlying` is called on them.
function (mutable check: &Checker).is_complete(t: Type) -> boolean {
    let mutable obj: Object = nil
    let mutable rhs: Type = nil
    when t is {
        &Alias as t => {
            obj = t.obj_field
            rhs = t.from_rhs
        }
        &Named as t => {
            obj = t.obj_field
            rhs = t.from_rhs
        }
        _ => {
            return true
        }
    }
    {
        let (i, found) = check.obj_path_idx[obj]
        if found {
            let cycle = check.obj_path[i..]
            check.cycle_error(cycle, first_in_src(cycle))
            return false
        }
    }
    return check.is_complete(rhs)
}
