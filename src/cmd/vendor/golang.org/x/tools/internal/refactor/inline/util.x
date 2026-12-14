// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/inline/util.go
module inline

import go.ast
import go.constant
import go.token
import go.types
import reflect
import strings
import "golang.org/x/tools/internal/typeparams"

function is<T>(x: any) -> boolean {
    let (_, ok) = try_as<T>(x)
    return ok
}

function btoi(b: boolean) -> integer {
    if b {
        return 1
    } else {
        return 0
    }
}

function offset_of(mutable fset: &token::FileSet, pos: token::Pos) -> integer {
    return fset.position_for(pos, false).offset
}

// object_kind returns an object's kind (e.g. var, func, const, typename).
function object_kind(obj: types::Object) -> string {
    return strings::trim_prefix(strings::to_lower(reflect::type_of(obj).string()), "*types.")
}

// within reports whether pos is within the half-open interval [n.Pos, n.End).
function within(pos: token::Pos, n: ast::Node) -> boolean {
    return n.pos() <= pos and pos < n.end()
}

// trivial_conversion reports whether it is safe to omit the implicit
// value-to-variable conversion that occurs in argument passing or
// result return. The only case currently allowed is converting from
// untyped constant to its default type (e.g. 0 to int).
// The reason for this check is that converting from A to B to C may
// yield a different result than converting A directly to C: consider
// 0 to int32 to any.
// trivialConversion under-approximates trivial conversions, as unfortunately
// go/types does not record the type of an expression *before* it is implicitly
// converted, and therefore it cannot distinguish typed constant
// expressions from untyped constant expressions. For example, in the
// expression `c + 2`, where c is a uint32 constant, trivialConversion does not
// detect that the default type of this expression is actually uint32, not untyped
// int.
// We could, of course, do better here by reverse engineering some of go/types'
// constant handling. That may or may not be worthwhile.
// Example: in func f() int32 { return 0 },
// the type recorded for 0 is int32, not untyped int;
// although it is Identical to the result var,
// the conversion is non-trivial.
function trivial_conversion(from_value: constant::Value, from: types::Type, to: types::Type) -> boolean {
    if from_value != nil {
        let mutable default_type: types::Type = nil
        when from_value.kind() is {
            constant::BOOL => {
                default_type = types::typ[types::BOOL]
            }
            constant::STRING => {
                default_type = types::typ[types::STRING]
            }
            constant::INT => {
                default_type = types::typ[types::INT]
            }
            constant::FLOAT => {
                default_type = types::typ[types::FLOAT64]
            }
            constant::COMPLEX => {
                default_type = types::typ[types::COMPLEX128]
            }
            _ => {
                return false
            }
        }
        return types::identical(default_type, to)
    }
    return types::identical(from, to)
}

function check_info_fields(info: &types::Info) {
    assert(info.defs != nil, "types.Info.Defs is nil")
    assert(info.implicits != nil, "types.Info.Implicits is nil")
    assert(info.scopes != nil, "types.Info.Scopes is nil")
    assert(info.selections != nil, "types.Info.Selections is nil")
    assert(info.types != nil, "types.Info.Types is nil")
    assert(info.uses != nil, "types.Info.Uses is nil")
    assert(info.file_versions != nil, "types.Info.FileVersions is nil")
}

// intersects reports whether the maps' key sets intersect.
function intersects<K: Comparable, T1, T2>(x: {K: T1}, y: {K: T2}) -> boolean {
    if x.length() > y.length() {
        return intersects(y, x)
    }
    for k in x.keys() {
        {
            let (_, ok) = y[k]
            if ok {
                return true
            }
        }
    }
    return false
}

// convert returns syntax for the conversion T(x).
function convert(mutable t: ast::Expr, x: ast::Expr) -> &ast::CallExpr {
    {
        let (ch, ok) = try_as<&ast::ChanType>(t)
        if ok and ch.dir == ast::RECV {
            t = &ast::ParenExpr { x: t }
        }
    }
    return &ast::CallExpr { fun: t, args: [x] }
}

// is_pointer reports whether t's core type is a pointer.
function is_pointer(t: types::Type) -> boolean {
    return is<&types::Pointer>(typeparams::core_type(t))
}

// indirect_selection is like seln.Indirect() without bug #8353.
function indirect_selection(mutable seln: &types::Selection) -> boolean {
    if seln.kind() == types::METHOD_VAL {
        let (t_arg, indirect) = effective_receiver(seln)
        if indirect {
            return true
        }
        let t_param = (assert_as<&types::Signature>(seln.obj().type().underlying())).recv().object.type()
        return is_pointer(t_arg) and not is_pointer(t_param)
    }
    return seln.indirect()
}

// effective_receiver returns the effective type of the method
// receiver after all implicit field selections (but not implicit * or
// & operations) have been applied.
// The boolean indicates whether any implicit field selection was indirect.
function effective_receiver(mutable seln: &types::Selection) -> (types::Type, boolean) {
    assert(seln.kind() == types::METHOD_VAL, "not MethodVal")
    let mutable t = seln.recv()
    let indices = seln.index()
    let mutable indirect = false
    for index in indices[..<indices.length() - 1] {
        if is_pointer(t) {
            indirect = true
            t = typeparams::must_deref(t)
        }
        t = (assert_as<&types::Struct>(typeparams::core_type(t))).field(index).object.type()
    }
    return (t, indirect)
}
