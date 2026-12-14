// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/deadstore.go
module ssa

import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.obj
import unsafe as _

// MAX_SHADOW_RANGES bounds the number of disjoint byte intervals
// we track per pointer to avoid quadratic behaviour.
const MAX_SHADOW_RANGES = 64

// dse does dead-store elimination on the Function.
// Dead stores are those which are unconditionally followed by
// another store to the same location, with no intervening load.
// This implementation only works within a basic block. TODO: use something more global.
function dse(mutable f: &Func) {
    let mutable stores: [&Value] = nil
    let mutable load_use = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(load_use)
    let mutable store_use = f.new_sparse_set(f.num_values())
    defer f.ret_sparse_set(store_use)
    let mutable shadowed = f.new_sparse_map(f.num_values())
    defer f.ret_sparse_map(shadowed)
    let mutable local_addrs = ({any: &Value})::new()
    let mutable shadowed_ranges: [&ShadowRanges] = nil
    for b in f.blocks {
        load_use.clear()
        store_use.clear()
        local_addrs.clear()
        stores = stores[..<0]
        for v in b.values {
            if v.op == OP_PHI {
                continue
            }
            if v.type.is_memory() {
                stores = stores.appending(v)
                for a in v.args {
                    if a.block == b and a.type.is_memory() {
                        store_use.add(a.id)
                        when v.op is {
                            OP_STORE | OP_ZERO | OP_VAR_DEF => {
                            }
                            OP_MOVE => {
                                if v.args[1].op == OP_ADDR and sym_is_ro(aux_to_sym(v.args[1].aux)) {
                                    break
                                }
                                {
                                    load_use.add(a.id)
                                }
                            }
                            _ => {
                                load_use.add(a.id)
                            }
                        }
                    }
                }
            } else {
                if v.op == OP_LOCAL_ADDR {
                    {
                        let (_, ok) = local_addrs[v.aux]
                        if not ok {
                            local_addrs[v.aux] = v
                        }
                    }
                    continue
                }
                if v.op == OP_INL_MARK or v.op == OP_CONVERT {
                    continue
                }
                for a in v.args {
                    if a.block == b and a.type.is_memory() {
                        load_use.add(a.id)
                    }
                }
            }
        }
        if stores.length() == 0 {
            continue
        }
        let mutable last: &Value = nil
        for v in stores {
            if store_use.contains(v.id) {
                continue
            }
            if last != nil {
                b.fatalf("two final stores - simultaneous live stores %s %s", last.long_string(), v.long_string())
            }
            last = v
        }
        if last == nil {
            b.fatalf("no last store found - cycle?")
        }
        shadowed.clear()
        shadowed_ranges = shadowed_ranges[..<0]
        let mutable v = last
        label 'walkloop:
        if load_use.contains(v.id) {
            shadowed.clear()
            shadowed_ranges = shadowed_ranges[..<0]
        }
        if v.op == OP_STORE or v.op == OP_ZERO or v.op == OP_MOVE {
            let mutable ptr = v.args[0]
            let mutable off: int64 = 0
            while ptr.op == OP_OFF_PTR {
                off += ptr.aux_int
                ptr = ptr.args[0]
            }
            let mutable sz: int64 = 0
            when v.op is {
                OP_STORE => {
                    sz = (assert_as<&types::Type>(v.aux)).size()
                }
                OP_ZERO | OP_MOVE => {
                    sz = v.aux_int
                }
            }
            if ptr.op == OP_LOCAL_ADDR {
                {
                    let (la, ok) = local_addrs[ptr.aux]
                    if ok {
                        ptr = la
                    }
                }
            }
            let mutable si: &ShadowRanges = nil
            let (idx, ok) = shadowed.get(ptr.id)
            if ok {
                si = shadowed_ranges[idx - 1]
            }
            if si != nil and si.contains(off, off + sz) {
                if v.op == OP_STORE or v.op == OP_MOVE {
                    v.set_args1(v.args[2])
                } else {
                    v.set_args1(v.args[1])
                }
                v.aux = nil
                v.aux_int = 0
                v.op = OP_COPY
            } else {
                if si == nil {
                    si = &ShadowRanges {}
                    shadowed_ranges = shadowed_ranges.appending(si)
                    shadowed.set(ptr.id, shadowed_ranges.length() as int32)
                }
                si.add(off, off + sz)
            }
        }
        if v.op == OP_PHI {
            continue
        }
        for a in v.args {
            if a.block == b and a.type.is_memory() {
                v = a
                jump 'walkloop
            }
        }
    }
}

// ShadowRange represents a single byte range [lo,hi] that will be written.
struct ShadowRange {
    lo: uint16,
    hi: uint16,
}

// ShadowRanges stores an unordered collection of disjoint byte ranges.
struct ShadowRanges {
    ranges: [ShadowRange],
}

// ShadowRanges.contains reports whether [lo:hi] is completely within sr.
function (sr: &ShadowRanges).contains(lo: int64, hi: int64) -> boolean {
    for r in sr.ranges {
        if lo >= r.lo as int64 and hi <= r.hi as int64 {
            return true
        }
    }
    return false
}

function (mutable sr: &ShadowRanges).add(lo: int64, hi: int64) {
    if lo < 0 or hi > 0xffff or sr.ranges.length() >= MAX_SHADOW_RANGES {
        return
    }
    let mutable nlo = lo
    let mutable nhi = hi
    let mutable out = sr.ranges[..<0]
    for r in sr.ranges {
        if nhi < r.lo as int64 or nlo > r.hi as int64 {
            out = out.appending(r)
            continue
        }
        if r.lo as int64 < nlo {
            nlo = r.lo as int64
        }
        if r.hi as int64 > nhi {
            nhi = r.hi as int64
        }
    }
    sr.ranges = out.appending(ShadowRange { lo: nlo as uint16, hi: nhi as uint16 })
}

//go:linkname elim_dead_autos_generic cmd/compile/internal/ssa.elimDeadAutosGeneric
// elim_dead_autos_generic deletes autos that are never accessed. To achieve this
// we track the operations that the address of each auto reaches and if it only
// reaches stores then we delete all the stores. The other operations will then
// be eliminated by the dead code elimination pass.
function elim_dead_autos_generic(f: &Func) {
    let mutable addr = ({&Value: &ir::Name})::new()
    let mutable elim = ({&Value: &ir::Name})::new()
    let mutable move = ({&ir::Name: ir::NameSet})::new()
    let mutable used: ir::NameSet = nil
    let mutable used_add: (&ir::Name) -> boolean = nil
    used_add = function(n: &ir::Name) -> boolean {
        if used.has(n) {
            return false
        }
        used.add(n)
        {
            let s = move[n]
            if s != nil {
                move.remove(n)
                for n in s.keys() {
                    used_add(n)
                }
            }
        }
        return true
    }
    let visit = function(mutable v: &Value) -> boolean {
        let mutable changed: boolean = false
        let mutable args = v.args
        when v.op is {
            OP_ADDR | OP_LOCAL_ADDR => {
                let (n, ok) = try_as<&ir::Name>(v.aux)
                if not ok or (n.class != ir::PAUTO and not is_abi_internal_param(f, n)) {
                    return changed
                }
                if addr[v] == nil {
                    addr[v] = n
                    changed = true
                }
                return changed
            }
            OP_VAR_DEF => {
                let (n, ok) = try_as<&ir::Name>(v.aux)
                if not ok or (n.class != ir::PAUTO and not is_abi_internal_param(f, n)) {
                    return changed
                }
                if elim[v] == nil {
                    elim[v] = n
                    changed = true
                }
                return changed
            }
            OP_VAR_LIVE => {
                let (n, ok) = try_as<&ir::Name>(v.aux)
                if not ok or (n.class != ir::PAUTO and not is_abi_internal_param(f, n)) {
                    return changed
                }
                changed = used_add(n) or changed
                return changed
            }
            OP_STORE | OP_MOVE | OP_ZERO => {
                let (n, ok) = addr[args[0]]
                if ok and elim[v] == nil {
                    elim[v] = n
                    changed = true
                }
                args = args[1..]
            }
        }
        if v.op.sym_effect() != SYM_NONE and v.op != OP_ARG {
            panic("unhandled op with sym effect")
        }
        if (v.uses == 0 and v.op != OP_NIL_CHECK and not v.op.is_call() and not v.op.has_side_effects()) or args.length() == 0 {
            return changed
        }
        if v.type.is_memory() or v.type.is_flags() or v.op == OP_PHI or v.op == OP_COND_SELECT or v.memory_arg() != nil {
            for a in args {
                {
                    let (n, ok) = addr[a]
                    if ok {
                        {
                            let (nam, ok) = elim[v]
                            if ok and v.op == OP_MOVE and not used.has(nam) {
                                if used.has(n) {
                                    continue
                                }
                                let mutable s = move[nam]
                                if s == nil {
                                    s = ir::NameSet::new()
                                    move[nam] = s
                                }
                                s.add(n)
                                continue
                            }
                        }
                        changed = used_add(n) or changed
                    }
                }
            }
            return changed
        }
        let mutable node: &ir::Name = nil
        for a in args {
            {
                let (n, ok) = addr[a]
                if ok {
                    if node == nil {
                        if not used.has(n) {
                            node = n
                        }
                    } else {
                        if node == n {
                            continue
                        }
                        changed = used_add(n) or changed
                    }
                }
            }
        }
        if node == nil {
            return changed
        }
        if addr[v] == nil {
            addr[v] = node
            changed = true
            return changed
        }
        if addr[v] != node {
            changed = used_add(node) or changed
        }
        return changed
    }
    let mutable iterations = 0
    loop {
        if iterations == 4 {
            return
        }
        iterations += 1
        let mutable changed = false
        for b in f.blocks {
            for v in b.values {
                changed = visit(v) or changed
            }
            for c in b.control_values() {
                {
                    let (n, ok) = addr[c]
                    if ok {
                        changed = used_add(n) or changed
                    }
                }
            }
        }
        if not changed {
            break
        }
    }
    for (v, n) in elim {
        if used.has(n) {
            continue
        }
        v.set_args1(v.memory_arg())
        v.aux = nil
        v.aux_int = 0
        v.op = OP_COPY
    }
}

//go:linkname elim_unread_autos cmd/compile/internal/ssa.elimUnreadAutos
// elim_unread_autos deletes stores (and associated bookkeeping ops VarDef and VarKill)
// to autos that are never read from.
function elim_unread_autos(f: &Func) {
    let mutable seen: ir::NameSet = nil
    let mutable stores: [&Value] = nil
    for b in f.blocks {
        for v in b.values {
            let (n, ok) = try_as<&ir::Name>(v.aux)
            if not ok {
                continue
            }
            if n.class != ir::PAUTO and not is_abi_internal_param(f, n) {
                continue
            }
            let effect = v.op.sym_effect()
            when effect is {
                SYM_NONE | SYM_WRITE => {
                    if not seen.has(n) {
                        stores = stores.appending(v)
                    }
                }
                _ => {
                    if v.uses > 0 {
                        seen.add(n)
                    }
                }
            }
        }
    }
    for store in stores {
        let (n, _) = try_as<&ir::Name>(store.aux)
        if seen.has(n) {
            continue
        }
        store.set_args1(store.memory_arg())
        store.aux = nil
        store.aux_int = 0
        store.op = OP_COPY
    }
}

//go:linkname is_abi_internal_param cmd/compile/internal/ssa.isABIInternalParam
// is_abi_internal_param returns whether n is a parameter of an ABIInternal
// function. For dead store elimination, we can treat parameters the same
// way as autos. Storing to a parameter can be removed if it is not read
// or address-taken.
// We check ABI here because for a cgo_unsafe_arg function (which is ABI0),
// all the args are effectively address-taken, but not necessarily have
// an Addr or LocalAddr op. We could probably just check for cgo_unsafe_arg,
// but ABIInternal is mostly what matters.
function is_abi_internal_param(mutable f: &Func, n: &ir::Name) -> boolean {
    return n.class == ir::PPARAM and f.abi_self.which() == obj::ABI_INTERNAL
}
