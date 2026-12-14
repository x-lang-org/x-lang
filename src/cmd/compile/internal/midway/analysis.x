// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/midway/analysis.go
module midway

import cmd.compile.internal.base
import cmd.compile.internal.syntax
import cmd.compile.internal.types2

// Analyzer holds the state for SIMD dependency analysis
export struct Analyzer {
    pkg: &types2::Package,
    info: &types2::Info,
    is_dependent_obj: {types2::Object: boolean},
    is_dependent_method: {types2::Object: boolean},
    has_dependent_method: {types2::Type: boolean},
    visited: {types2::Type: boolean},
    in_simd: boolean,
}

export function new_analyzer(mutable pkg: &types2::Package, info: &types2::Info) -> &Analyzer {
    return &Analyzer {
        pkg: pkg,
        info: info,
        is_dependent_obj: ({types2::Object: boolean})::new(),
        is_dependent_method: ({types2::Object: boolean})::new(),
        has_dependent_method: ({types2::Type: boolean})::new(),
        visited: ({types2::Type: boolean})::new(),
        in_simd: pkg.path() == SIMD_PKG,
    }
}

// Analyzer.analyze builds the set of SIMD-dependent objects
export function (mutable a: &Analyzer).analyze(files: [&syntax::File]) -> boolean {
    let mutable hdmsize = a.has_dependent_method.length()
    loop {
        for obj in a.info.defs.values() {
            if obj != nil {
                a.mark_if_dependent(obj)
            }
        }
        for obj in a.info.uses.values() {
            if obj != nil {
                a.mark_if_dependent(obj)
            }
        }
        if hdmsize == a.has_dependent_method.length() {
            break
        }
        if base::debug.simd > 0 {
            base::warn("hasDependentMethod increased from %d to %d", hdmsize, a.has_dependent_method.length())
        }
        hdmsize = a.has_dependent_method.length()
        a.visited.clear()
    }
    let mutable changed = true
    while changed {
        changed = false
        for file in files {
            for decl in file.decl_list {
                {
                    let (fn, ok) = try_as<&syntax::FuncDecl>(decl)
                    if ok {
                        if fn.name == nil {
                            continue
                        }
                        let obj = a.info.defs[fn.name]
                        if obj == nil or a.is_dependent_obj[obj] {
                            continue
                        }
                        if a.has_body_dependency(fn) {
                            a.is_dependent_obj[obj] = true
                            changed = true
                        }
                    }
                }
            }
        }
    }
    return a.is_dependent_obj.length() > 0
}

function (mutable a: &Analyzer).has_body_dependency(fn: &syntax::FuncDecl) -> boolean {
    if fn.body == nil {
        return false
    }
    let mutable found = false
    syntax::inspect(fn.body, function(n: syntax::Node) -> boolean {
        {
            let (id, ok) = try_as<&syntax::Name>(n)
            if ok {
                let mutable obj = a.info.uses[id]
                if obj == nil {
                    obj = a.info.defs[id]
                }
                if obj != nil {
                    {
                        let (_, is_func) = try_as<&types2::Func>(obj)
                        if not is_func {
                            if a.is_dependent_obj[obj] {
                                found = true
                                return false
                            }
                        } else {
                            let sig = assert_as<&types2::Signature>(obj.type())
                            if a.has_dependent_signature(sig) {
                                found = true
                                return false
                            }
                        }
                    }
                    if a.is_dependent_type(obj.type()) {
                        {
                            let (mutable obj, ok) = try_as<&types2::Var>(obj)
                            if ok and obj.kind() == types2::PACKAGE_VAR {
                                a.is_dependent_obj[obj] = true
                            }
                        }
                        found = true
                        return false
                    }
                    if is_base_simd_type_obj(obj) {
                        found = true
                        return false
                    }
                }
            }
        }
        return true
    })
    return found
}

function (mutable a: &Analyzer).mark_if_dependent(obj: types2::Object) -> boolean {
    if a.is_dependent_obj[obj] {
        return true
    }
    let mutable is_dep = false
    let mutable is_dep_meth = false
    when obj is {
        &types2::Var as obj => {
            if obj.object.pkg() == a.pkg and obj.object.parent() == a.pkg.scope() {
                is_dep = a.is_dependent_type(obj.object.type())
            }
        }
        &types2::TypeName as obj => {
            is_dep = a.is_dependent_type(obj.object.type())
        }
        &types2::Func as obj => {
            let mutable sig = assert_as<&types2::Signature>(obj.object.type())
            if a.has_dependent_signature(sig) {
                {
                    let mutable rcv = sig.recv()
                    if rcv == nil {
                        is_dep = true
                    } else {
                        {
                            let (named, ok) = try_as<&types2::Named>(rcv.object.type())
                            if not ok or not is_base_simd_type(named) {
                                is_dep = true
                                let t = rcv.object.type()
                                if not a.is_dependent_type(t) {
                                    a.mark_has_method(t)
                                }
                                is_dep_meth = true
                            }
                        }
                    }
                }
            }
        }
    }
    if is_base_simd_type_obj(obj) {
        is_dep = true
    }
    if is_dep {
        if base::debug.simd > 0 {
            base::warn("%s: %v is simd-dependent", obj.pos().string(), obj)
        }
        a.is_dependent_obj[obj] = true
    }
    if is_dep_meth {
        if base::debug.simd > 0 {
            base::warn("%s: %v is simd-dependent method", obj.pos().string(), obj)
        }
        a.is_dependent_method[obj] = true
    }
    return is_dep
}

function (mutable a: &Analyzer).is_dependent_type(t: types2::Type) -> boolean {
    return a.check_type_recursive(t)
}

function (mutable a: &Analyzer).check_type_recursive(t: types2::Type) -> boolean {
    if t == nil {
        return false
    }
    if a.has_dependent_method[t] {
        a.visited[t] = true
    }
    {
        let (b, ok) = a.visited[t]
        if ok {
            return b
        }
    }
    a.visited[t] = false
    let memo = function(b: boolean) -> boolean {
        a.visited[t] = b
        return b
    }
    {
        let (mutable named, ok) = try_as<&types2::Named>(t)
        if ok {
            if is_base_simd_type(named) {
                return memo(true)
            }
            if a.check_type_recursive(named.underlying()) {
                return memo(true)
            }
        }
    }
    when t is {
        &types2::Basic => {
            return false
        }
        &types2::Pointer as t => {
            return memo(a.check_type_recursive(t.elem()))
        }
        &types2::Slice as t => {
            return memo(a.check_type_recursive(t.elem()))
        }
        &types2::Array as t => {
            return memo(a.check_type_recursive(t.elem()))
        }
        &types2::Map as t => {
            return memo(a.check_type_recursive(t.key()) or a.check_type_recursive(t.elem()))
        }
        &types2::Chan as t => {
            return memo(a.check_type_recursive(t.elem()))
        }
        &types2::Struct as t => {
            {
                let mutable i = 0
                while i < t.num_fields() {
                    if a.check_type_recursive(t.field(i).object.type()) {
                        return memo(true)
                    }
                    i += 1
                }
            }
        }
        &types2::Signature as t => {
            return memo(a.has_dependent_signature(t))
        }
        &types2::Tuple as t => {
            {
                let mutable i = 0
                while i < t.len() {
                    if a.check_type_recursive(t.at(i).object.type()) {
                        return memo(true)
                    }
                    i += 1
                }
            }
        }
        &types2::Alias as t => {
            return memo(a.check_type_recursive(types2::unalias(t)))
        }
    }
    return false
}

// This attempts to mark types that are not otherwise dependent
// as being dependent, if they have a method with a dependent
// signature.
function (mutable a: &Analyzer).mark_has_method(t: types2::Type) {
    if t == nil {
        return
    }
    if a.has_dependent_method[t] {
        return
    }
    a.has_dependent_method[t] = true
    when t is {
        &types2::Pointer as t => {
            a.mark_has_method(t.elem())
        }
        &types2::Alias as t => {
            a.mark_has_method(t.rhs())
        }
    }
    return
}

function is_base_simd_type(mutable t: &types2::Named) -> boolean {
    return is_base_simd_type_obj(t.obj())
}

function is_base_simd_type_obj(obj: types2::Object) -> boolean {
    if obj == nil or obj.pkg() == nil {
        return false
    }
    if obj.pkg().path() != SIMD_PKG {
        return false
    }
    return is_simd_type_name(obj.name())
}

export function (mutable a: &Analyzer).has_dependent_signature(mutable sig: &types2::Signature) -> boolean {
    return a.is_dependent_type(sig.params()) or a.is_dependent_type(sig.results()) or (sig.recv() != nil and a.is_dependent_type(sig.recv().object.type()))
}
