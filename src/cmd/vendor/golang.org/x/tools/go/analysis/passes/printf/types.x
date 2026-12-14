// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/printf/types.go
module printf

import fmt
import go.ast
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/typeparams"

let error_type = assert_as<&types::Interface>(types::universe.lookup("error").type().underlying())

// match_arg_type reports an error if printf verb t is not appropriate for
// operand arg.
// If arg is a type parameter, the verb t must be appropriate for every type in
// the type parameter type set.
function match_arg_type(pass: &analysis::Pass, t: PrintfArgType, arg: ast::Expr) -> (string, boolean) {
    let mutable ok: boolean = false
    if t == ANY_TYPE {
        return ("", true)
    }
    let typ = pass.types_info.types[arg].type
    if typ == nil {
        return ("", true)
    }
    let mutable m = &ArgMatcher { t: t, seen: ({types::Type: boolean})::new() }
    ok = m.match(typ, true)
    return (m.reason, ok)
}

// ArgMatcher recursively matches types against the printfArgType t.
// To short-circuit recursion, it keeps track of types that have already been
// matched (or are in the process of being matched) via the seen map. Recursion
// arises from the compound types {map,chan,slice} which may be printed with %d
// etc. if that is appropriate for their element types, as well as from type
// parameters, which are expanded to the constituents of their type set.
// The reason field may be set to report the cause of the mismatch.
struct ArgMatcher {
    t: PrintfArgType,
    seen: {types::Type: boolean},
    reason: string,
}

// ArgMatcher.match checks if typ matches m's printf arg type. If topLevel is true, typ is
// the actual type of the printf arg, for which special rules apply. As a
// special case, top level type parameters pass topLevel=true when checking for
// matches among the constituents of their type set, as type arguments will
// replace the type parameter at compile time.
function (mutable m: &ArgMatcher).match(mutable typ: types::Type, top_level: boolean) -> boolean {
    if m.t == ARG_ERROR {
        return types::convertible_to(typ, error_type)
    }
    if is_formatter(typ) {
        return true
    }
    if m.t & ARG_STRING != 0 and is_convertible_to_string(typ) {
        return true
    }
    {
        let (typ, _) = try_as<&types::TypeParam>(types::unalias(typ))
        if typ != nil {
            if m.seen[typ] {
                return true
            }
            m.seen[typ] = true
            let (terms, err) = typeparams::structural_terms(typ)
            if err != nil {
                return true
            }
            if terms.length() == 0 {
                if m.t == ANY_TYPE {
                    panic("unexpected printfArgType")
                }
                return false
            }
            let report_reason = m.seen.length() == 1
            for term in terms {
                if not m.match(term.type(), top_level) {
                    if report_reason {
                        if term.tilde() {
                            m.reason = fmt::sprintf("contains ~%s", term.type())
                        } else {
                            m.reason = fmt::sprintf("contains %s", term.type())
                        }
                    }
                    return false
                }
            }
            return true
        }
    }
    typ = typ.underlying()
    if m.seen[typ] {
        return true
    }
    m.seen[typ] = true
    when typ is {
        &types::Signature => {
            return m.t == ARG_POINTER
        }
        &types::Map as typ => {
            if m.t == ARG_POINTER {
                return true
            }
            return m.match(typ.key(), false) and m.match(typ.elem(), false)
        }
        &types::Chan => {
            return m.t & ARG_POINTER != 0
        }
        &types::Array as typ => {
            if types::identical(typ.elem().underlying(), types::typ[types::BYTE]) and m.t & ARG_STRING != 0 {
                return true
            }
            return m.match(typ.elem(), false)
        }
        &types::Slice as typ => {
            if types::identical(typ.elem().underlying(), types::typ[types::BYTE]) and m.t & ARG_STRING != 0 {
                return true
            }
            if m.t == ARG_POINTER {
                return true
            }
            return m.match(typ.elem(), false)
        }
        &types::Pointer as typ => {
            if typ.elem() == types::typ[types::INVALID] {
                return true
            }
            if m.t == ARG_POINTER {
                return true
            }
            if typeparams::is_type_param(typ.elem()) {
                return true
            }
            let under = typ.elem().underlying()
            when under is {
                &types::Struct => {
                }
                &types::Array => {
                }
                &types::Slice => {
                }
                &types::Map => {
                }
                _ => {
                    return m.t & ARG_POINTER != 0
                }
            }
            if not top_level {
                return false
            }
            return m.match(under, false)
        }
        &types::Struct as typ => {
            for typf in typ.fields() {
                if not m.match(typf.object.type(), false) {
                    return false
                }
                if m.t & ARG_STRING != 0 and not typf.object.exported() and is_convertible_to_string(typf.object.type()) {
                    return false
                }
            }
            return true
        }
        &types::Interface => {
            return true
        }
        &types::Basic as typ => {
            when typ.kind() is {
                types::UNTYPED_BOOL | types::BOOL => {
                    return m.t & ARG_BOOL != 0
                }
                types::BYTE => {
                    return m.t & (ARG_INT | ARG_BYTE) != 0
                }
                types::RUNE | types::UNTYPED_RUNE => {
                    return m.t & (ARG_INT | ARG_RUNE) != 0
                }
                types::UNTYPED_INT | types::INT | types::INT8 | types::INT16 | types::INT64 | types::UINT | types::UINT16 | types::UINT32 | types::UINT64 | types::UINTPTR => {
                    return m.t & ARG_INT != 0
                }
                types::UNTYPED_FLOAT | types::FLOAT32 | types::FLOAT64 => {
                    return m.t & ARG_FLOAT != 0
                }
                types::UNTYPED_COMPLEX | types::COMPLEX64 | types::COMPLEX128 => {
                    return m.t & ARG_COMPLEX != 0
                }
                types::UNTYPED_STRING | types::STRING => {
                    return m.t & ARG_STRING != 0
                }
                types::UNSAFE_POINTER => {
                    return m.t & (ARG_POINTER | ARG_INT) != 0
                }
                types::UNTYPED_NIL => {
                    return false
                }
                types::INVALID => {
                    return true
                }
            }
            panic("unreachable")
        }
    }
    return false
}

function is_convertible_to_string(typ: types::Type) -> boolean {
    {
        let (mutable bt, ok) = try_as<&types::Basic>(types::unalias(typ))
        if ok and bt.kind() == types::UNTYPED_NIL {
            return false
        }
    }
    if types::convertible_to(typ, error_type) {
        return true
    }
    {
        let (obj, _, _) = types::lookup_field_or_method(typ, false, nil, "String")
        if obj != nil {
            {
                let (mutable fn, ok) = try_as<&types::Func>(obj)
                if ok {
                    let mutable sig = assert_as<&types::Signature>(fn.object.type())
                    if sig.params().len() == 0 and sig.results().len() == 1 and sig.results().at(0).object.type() == types::typ[types::STRING] {
                        return true
                    }
                }
            }
        }
    }
    return false
}
