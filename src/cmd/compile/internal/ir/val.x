// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/val.go
module ir

import go.constant
import cmd.compile.internal.base
import cmd.compile.internal.types

export function const_type(n: Node) -> constant::Kind {
    if n == nil or n.op() != OLITERAL {
        return constant::UNKNOWN
    }
    return n.val().kind()
}

// int_val returns v converted to int64.
// Note: if t is uint64, very large values will be converted to negative int64.
export function int_val(mutable t: &types::Type, v: constant::Value) -> int64 {
    if t.is_unsigned() {
        {
            let (x, ok) = constant::uint64_val(v)
            if ok {
                return x as int64
            }
        }
    } else {
        {
            let (x, ok) = constant::int64_val(v)
            if ok {
                return x
            }
        }
    }
    base::fatalf("%v out of range for %v", v, t)
    panic("unreachable")
}

export function assert_valid_type_for_const(mutable t: &types::Type, v: constant::Value) {
    if not valid_type_for_const(t, v) {
        base::fatalf("%v (%v) does not represent %v (%v)", t, t.kind(), v, v.kind())
    }
}

export function valid_type_for_const(mutable t: &types::Type, v: constant::Value) -> boolean {
    when v.kind() is {
        constant::UNKNOWN => {
            return ok_for_const[t.kind()]
        }
        constant::BOOL => {
            return t.is_boolean()
        }
        constant::STRING => {
            return t.is_string()
        }
        constant::INT => {
            return t.is_integer()
        }
        constant::FLOAT => {
            return t.is_float()
        }
        constant::COMPLEX => {
            return t.is_complex()
        }
    }
    base::fatalf("unexpected constant kind: %v", v)
    panic("unreachable")
}

export let mutable ok_for_const: [boolean; 37] = ([boolean; 37])::zero()

// int64_val returns n as an int64.
// n must be an integer or character constant.
export function int64_val(n: Node) -> int64 {
    if not is_const(n, constant::INT) {
        base::fatalf("Int64Val(%v)", n)
    }
    let (x, ok) = constant::int64_val(n.val())
    if not ok {
        base::fatalf("Int64Val(%v)", n)
    }
    return x
}

// uint64_val returns n as a uint64.
// n must be an integer or character constant.
export function uint64_val(n: Node) -> uint64 {
    if not is_const(n, constant::INT) {
        base::fatalf("Uint64Val(%v)", n)
    }
    let (x, ok) = constant::uint64_val(n.val())
    if not ok {
        base::fatalf("Uint64Val(%v)", n)
    }
    return x
}

// bool_val returns n as a bool.
// n must be a boolean constant.
export function bool_val(n: Node) -> boolean {
    if not is_const(n, constant::BOOL) {
        base::fatalf("BoolVal(%v)", n)
    }
    return constant::bool_val(n.val())
}

// string_val returns the value of a literal string Node as a string.
// n must be a string constant.
export function string_val(n: Node) -> string {
    if not is_const(n, constant::STRING) {
        base::fatalf("StringVal(%v)", n)
    }
    return constant::string_val(n.val())
}
