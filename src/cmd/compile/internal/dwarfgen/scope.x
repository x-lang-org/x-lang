// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/dwarfgen/scope.go
module dwarfgen

import sort
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.internal.dwarf
import cmd.internal.obj
import cmd.internal.src

// See golang.org/issue/20390.
function xpos_before(p: src::XPos, q: src::XPos) -> boolean {
    return base::ctxt.pos_table.pos(p).before(base::ctxt.pos_table.pos(q))
}

function find_scope(marks: [ir::Mark], pos: src::XPos) -> ir::ScopeID {
    let i = sort::search(marks.length(), function(i: integer) -> boolean {
        return xpos_before(pos, marks[i].pos)
    })
    if i == 0 {
        return 0
    }
    return marks[i - 1].scope
}

function assemble_scopes(mutable fnsym: &obj::LSym, fn: &ir::Func, dwarf_vars: [&dwarf::Var], var_scopes: [ir::ScopeID]) -> [dwarf::Scope] {
    let mutable dwarf_scopes = ([dwarf::Scope])::with_length(1 + fn.parents.length())
    for (i, parent) in fn.parents {
        dwarf_scopes[i + 1].parent = parent as int32
    }
    scope_variables(dwarf_vars, var_scopes, dwarf_scopes, fnsym.attribute.abi() != obj::ABI0)
    if fnsym.func().text != nil {
        scope_p_cs(fnsym, fn.marks, dwarf_scopes)
    }
    return compact_scopes(dwarf_scopes)
}

// scope_variables assigns DWARF variable records to their scopes.
function scope_variables(dwarf_vars: [&dwarf::Var], var_scopes: [ir::ScopeID], mutable dwarf_scopes: [dwarf::Scope], regabi: boolean) {
    if regabi {
        sort::stable(VarsByScope { vars: dwarf_vars, scopes: var_scopes })
    } else {
        sort::stable(VarsByScopeAndOffset { vars: dwarf_vars, scopes: var_scopes })
    }
    let mutable i0 = 0
    for i in 0..<dwarf_vars.length() {
        if var_scopes[i] == var_scopes[i0] {
            continue
        }
        dwarf_scopes[var_scopes[i0]].vars = dwarf_vars[i0..<i]
        i0 = i
    }
    if i0 < dwarf_vars.length() {
        dwarf_scopes[var_scopes[i0]].vars = dwarf_vars[i0..]
    }
}

// scope_p_cs assigns PC ranges to their scopes.
function scope_p_cs(mutable fnsym: &obj::LSym, marks: [ir::Mark], mutable dwarf_scopes: [dwarf::Scope]) {
    if marks.length() == 0 {
        return
    }
    let mutable p0 = fnsym.func().text
    let mutable scope = find_scope(marks, p0.pos)
    {
        let mutable p = p0
        while p != nil {
            if p.pos == p0.pos {
                p = p.link
                continue
            }
            dwarf_scopes[scope].append_range(dwarf::Range { start: p0.pc, end: p.pc })
            p0 = p
            scope = find_scope(marks, p0.pos)
            p = p.link
        }
    }
    if p0.pc < fnsym.size {
        dwarf_scopes[scope].append_range(dwarf::Range { start: p0.pc, end: fnsym.size })
    }
}

function compact_scopes(mutable dwarf_scopes: [dwarf::Scope]) -> [dwarf::Scope] {
    {
        let mutable i = dwarf_scopes.length() - 1
        while i > 0 {
            let s = &dwarf_scopes[i]
            dwarf_scopes[s.parent].unify_ranges(s)
            i -= 1
        }
    }
    return dwarf_scopes
}

struct VarsByScopeAndOffset {
    vars: [&dwarf::Var],
    scopes: [ir::ScopeID],
}

export function (v: VarsByScopeAndOffset).len() -> integer {
    return v.vars.length()
}

export function (v: VarsByScopeAndOffset).less(i: integer, j: integer) -> boolean {
    if v.scopes[i] != v.scopes[j] {
        return v.scopes[i] < v.scopes[j]
    }
    return v.vars[i].stack_offset < v.vars[j].stack_offset
}

export function (mutable v: VarsByScopeAndOffset).swap(i: integer, j: integer) {
    (v.vars[i], v.vars[j]) = (v.vars[j], v.vars[i])
    (v.scopes[i], v.scopes[j]) = (v.scopes[j], v.scopes[i])
}

struct VarsByScope {
    vars: [&dwarf::Var],
    scopes: [ir::ScopeID],
}

export function (v: VarsByScope).len() -> integer {
    return v.vars.length()
}

export function (v: VarsByScope).less(i: integer, j: integer) -> boolean {
    return v.scopes[i] < v.scopes[j]
}

export function (mutable v: VarsByScope).swap(i: integer, j: integer) {
    (v.vars[i], v.vars[j]) = (v.vars[j], v.vars[i])
    (v.scopes[i], v.scopes[j]) = (v.scopes[j], v.scopes[i])
}
