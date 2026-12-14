// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Deep equality test via reflection

// Translated from go1.27.5 src/reflect/deepequal.go
module reflect

import internal.bytealg
import unsafe

// During deepValueEqual, must keep track of checks that are
// in progress. The comparison algorithm assumes that all
// checks in progress are true when it reencounters them.
// Visited comparisons are stored in a map indexed by visit.
struct Visit {
    a1: unsafe::Pointer,
    a2: unsafe::Pointer,
    typ: Type,
}

//go:linkname deep_value_equal reflect.deepValueEqual
// Tests for deep equality using reflected types. The map argument tracks
// comparisons that have already been seen, which allows short circuiting on
// recursive types.
function deep_value_equal(v1: Value, v2: Value, mutable visited: {Visit: boolean}) -> boolean {
    if not v1.is_valid() or not v2.is_valid() {
        return v1.is_valid() == v2.is_valid()
    }
    if v1.type() != v2.type() {
        return false
    }
    let hard = function(v1: Value, v2: Value) -> boolean {
        when v1.kind() is {
            POINTER => {
                if not v1.typ().pointers() {
                    return false
                }
                {
                    return not v1.is_nil() and not v2.is_nil()
                }
            }
            MAP | SLICE | INTERFACE => {
                return not v1.is_nil() and not v2.is_nil()
            }
        }
        return false
    }
    if hard(v1, v2) {
        let ptrval = function(v: Value) -> unsafe::Pointer {
            when v.kind() is {
                POINTER | MAP => {
                    return v.pointer_inner()
                }
                _ => {
                    return v.ptr
                }
            }
        }
        let mutable addr1 = ptrval(v1)
        let mutable addr2 = ptrval(v2)
        if addr1 as uintptr > addr2 as uintptr {
            (addr1, addr2) = (addr2, addr1)
        }
        let typ = v1.type()
        let v = Visit { a1: addr1, a2: addr2, typ: typ }
        if visited[v] {
            return true
        }
        visited[v] = true
    }
    when v1.kind() is {
        ARRAY => {
            {
                let mutable i = 0
                while i < v1.len() {
                    if not deep_value_equal(v1.index(i), v2.index(i), visited) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        SLICE => {
            if v1.is_nil() != v2.is_nil() {
                return false
            }
            if v1.len() != v2.len() {
                return false
            }
            if v1.unsafe_pointer() == v2.unsafe_pointer() {
                return true
            }
            if v1.type().elem().kind() == UINT8 {
                return bytealg::equal(v1.bytes(), v2.bytes())
            }
            {
                let mutable i = 0
                while i < v1.len() {
                    if not deep_value_equal(v1.index(i), v2.index(i), visited) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        INTERFACE => {
            if v1.is_nil() or v2.is_nil() {
                return v1.is_nil() == v2.is_nil()
            }
            return deep_value_equal(v1.elem(), v2.elem(), visited)
        }
        POINTER => {
            if v1.unsafe_pointer() == v2.unsafe_pointer() {
                return true
            }
            return deep_value_equal(v1.elem(), v2.elem(), visited)
        }
        STRUCT => {
            {
                let mutable i = 0
                let n = v1.num_field()
                while i < n {
                    if not deep_value_equal(v1.field(i), v2.field(i), visited) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        MAP => {
            if v1.is_nil() != v2.is_nil() {
                return false
            }
            if v1.len() != v2.len() {
                return false
            }
            if v1.unsafe_pointer() == v2.unsafe_pointer() {
                return true
            }
            let mutable iter = v1.map_range()
            while iter.next() {
                let val1 = iter.value()
                let val2 = v2.map_index(iter.key())
                if not val1.is_valid() or not val2.is_valid() or not deep_value_equal(val1, val2, visited) {
                    return false
                }
            }
            return true
        }
        FUNC => {
            if v1.is_nil() and v2.is_nil() {
                return true
            }
            return false
        }
        INT | INT8 | INT16 | INT32 | INT64 => {
            return v1.int() == v2.int()
        }
        UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
            return v1.uint() == v2.uint()
        }
        STRING => {
            return v1.string() == v2.string()
        }
        BOOL => {
            return v1.bool() == v2.bool()
        }
        FLOAT32 | FLOAT64 => {
            return v1.float() == v2.float()
        }
        COMPLEX64 | COMPLEX128 => {
            return v1.complex() == v2.complex()
        }
        _ => {
            return value_interface(v1, false) == value_interface(v2, false)
        }
    }
}

//go:linkname deep_equal reflect.DeepEqual
// deep_equal reports whether x and y are “deeply equal,” defined as follows.
// Two values of identical type are deeply equal if one of the following cases applies.
// Values of distinct types are never deeply equal.
// Array values are deeply equal when their corresponding elements are deeply equal.
// Struct values are deeply equal if their corresponding fields,
// both exported and unexported, are deeply equal.
// Func values are deeply equal if both are nil; otherwise they are not deeply equal.
// Interface values are deeply equal if they hold deeply equal concrete values.
// Map values are deeply equal when all of the following are true:
// they are both nil or both non-nil, they have the same length,
// and either they are the same map object or their corresponding keys
// (matched using Go equality) map to deeply equal values.
// Pointer values are deeply equal if they are equal using Go's == operator
// or if they point to deeply equal values.
// Slice values are deeply equal when all of the following are true:
// they are both nil or both non-nil, they have the same length,
// and either they point to the same initial entry of the same underlying array
// (that is, &x[0] == &y[0]) or their corresponding elements (up to length) are deeply equal.
// Note that a non-nil empty slice and a nil slice (for example, [byte]{} and [byte](nil))
// are not deeply equal.
// Other values - numbers, bools, strings, and channels - are deeply equal
// if they are equal using Go's == operator.
// In general DeepEqual is a recursive relaxation of Go's == operator.
// However, this idea is impossible to implement without some inconsistency.
// Specifically, it is possible for a value to be unequal to itself,
// either because it is of func type (uncomparable in general)
// or because it is a floating-point NaN value (not equal to itself in floating-point comparison),
// or because it is an array, struct, or interface containing
// such a value.
// On the other hand, pointer values are always equal to themselves,
// even if they point at or contain such problematic values,
// because they compare equal using Go's == operator, and that
// is a sufficient condition to be deeply equal, regardless of content.
// DeepEqual has been defined so that the same short-cut applies
// to slices and maps: if x and y are the same slice or the same map,
// they are deeply equal regardless of content.
// As DeepEqual traverses the data values it may find a cycle. The
// second and subsequent times that DeepEqual compares two pointer
// values that have been compared before, it treats the values as
// equal rather than examining the values to which they point.
// This ensures that DeepEqual terminates.
export function deep_equal(x: any, y: any) -> boolean {
    if x == nil or y == nil {
        return x == y
    }
    let v1 = value_of(x)
    let v2 = value_of(y)
    if v1.type() != v2.type() {
        return false
    }
    return deep_value_equal(v1, v2, ({Visit: boolean})::new())
}
