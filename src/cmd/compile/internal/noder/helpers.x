// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/helpers.go
module noder

import go.constant
import cmd.compile.internal.ir
import cmd.compile.internal.syntax
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.compile.internal.types2
import cmd.internal.src

export interface ImplicitNode extends ir::Node {
    function set_implicit(x: boolean)
}

// implicit returns n after marking it as Implicit.
export function implicit(n: ImplicitNode) -> ImplicitNode {
    n.set_implicit(true)
    return n
}

// typed returns n after setting its type to typ.
function typed(typ: &types::Type, n: ir::Node) -> ir::Node {
    n.set_type(typ)
    n.set_typecheck(1)
    return n
}

// fix_value returns val after converting and truncating it as
// appropriate for typ.
export function fix_value(mutable typ: &types::Type, mutable val: constant::Value) -> constant::Value {
    assert(typ.kind() != types::TFORW)
    when {
        typ.is_integer() => {
            val = constant::to_int(val)
        }
        typ.is_float() => {
            val = constant::to_float(val)
        }
        typ.is_complex() => {
            val = constant::to_complex(val)
        }
    }
    if not typ.is_untyped() {
        val = typecheck::convert_val(val, typ, false)
    }
    ir::assert_valid_type_for_const(typ, val)
    return val
}

export function addr(pos: src::XPos, x: ir::Node) -> &ir::AddrExpr {
    let n = typecheck::nod_addr_at(pos, x)
    typed(types::new_ptr(x.type()), n)
    return n
}

export function deref(pos: src::XPos, typ: &types::Type, x: ir::Node) -> &ir::StarExpr {
    let n = ir::new_star_expr(pos, x)
    typed(typ, n)
    return n
}

function ideal_type(tv: syntax::TypeAndValue) -> types2::Type {
    let mutable typ = types2::unalias(tv.type)
    {
        let (mutable basic, ok) = try_as<&types2::Basic>(typ)
        if ok and basic.info() & types2::IS_UNTYPED != 0 {
            when basic.kind() is {
                types2::UNTYPED_NIL => {
                }
                types2::UNTYPED_INT | types2::UNTYPED_FLOAT | types2::UNTYPED_COMPLEX => {
                    typ = types2::typ[types2::UINT]
                    if tv.value != nil {
                        let s = constant::to_int(tv.value)
                        assert(s.kind() == constant::INT)
                        if constant::sign(s) < 0 {
                            typ = types2::typ[types2::INT]
                        }
                    }
                }
                types2::UNTYPED_BOOL => {
                    typ = types2::typ[types2::BOOL]
                }
                types2::UNTYPED_STRING => {
                    typ = types2::typ[types2::STRING]
                }
                types2::UNTYPED_RUNE => {
                    typ = types2::typ[types2::INT32]
                }
                _ => {
                    return nil
                }
            }
        }
    }
    return typ
}

function is_type_param(t: types2::Type) -> boolean {
    let (_, ok) = try_as<&types2::TypeParam>(types2::unalias(t))
    return ok
}

// is_not_in_heap reports whether typ is or contains an element of type
// internal/runtime/sys.NotInHeap.
function is_not_in_heap(mutable typ: types2::Type) -> boolean {
    typ = types2::unalias(typ)
    {
        let (mutable named, ok) = try_as<&types2::Named>(typ)
        if ok {
            {
                let mutable obj = named.obj()
                if (obj.name() == "nih" or obj.name() == "Nih") and obj.pkg().path() == "internal/runtime/sys" {
                    return true
                }
            }
            typ = named.underlying()
        }
    }
    when typ is {
        &types2::Array as typ => {
            return is_not_in_heap(typ.elem())
        }
        &types2::Struct as typ => {
            {
                let mutable i = 0
                while i < typ.num_fields() {
                    if is_not_in_heap(typ.field(i).type()) {
                        return true
                    }
                    i += 1
                }
            }
            return false
        }
        _ => {
            return false
        }
    }
}
