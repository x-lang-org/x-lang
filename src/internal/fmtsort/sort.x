// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fmtsort provides a general stable ordering mechanism
// for maps, on behalf of the fmt and text/template packages.
// It is not guaranteed to be efficient and works only for types
// that are valid map keys.

// X 0.0.3 — src/internal/fmtsort/sort.x
module fmtsort

import cmp
import reflect
import slices

// SortedMap is a slice of KeyValue pairs that simplifies sorting
// and iterating over map entries.
// Each KeyValue pair contains a map key and its corresponding value.
export type SortedMap = [KeyValue]

// KeyValue holds a single key and value pair found in a map.
export struct KeyValue {
    export key: reflect::Value,
    export value: reflect::Value,
}

// sort accepts a map and returns a SortedMap that has the same keys and
// values but in a stable sorted order according to the keys, modulo issues
// raised by unorderable key values such as NaNs.
// The ordering rules are more general than with Go's < operator:
// - when applicable, nil compares low
// - ints, floats, and strings order by <
// - NaN compares less than non-NaN floats
// - bool compares false before true
// - complex compares real, then imag
// - pointers compare by machine address
// - channel values compare by machine address
// - structs compare each field in turn
// - arrays compare each element in turn.
// Otherwise identical arrays compare by length.
// - interface values compare first by reflect.Type describing the concrete type
// and then by concrete value as described in the previous rules.
export function sort(map_value: reflect::Value) -> SortedMap {
    if map_value.type().kind() != reflect::MAP {
        return nil
    }
    let n = map_value.len()
    let mutable sorted = SortedMap::with_capacity(n)
    let mutable iter = map_value.map_range()
    while iter.next() {
        sorted = sorted.appending(KeyValue { key: iter.key(), value: iter.value() })
    }
    slices::sort_stable_func(sorted, function(a: KeyValue, b: KeyValue) -> integer {
        return compare_inner(a.key, b.key)
    })
    return sorted
}

// compare_inner compares two values of the same type. It returns -1, 0, 1
// according to whether a > b (1), a == b (0), or a < b (-1).
// If the types differ, it returns -1.
// See the comment on Sort for the comparison rules.
function compare_inner(a_val: reflect::Value, b_val: reflect::Value) -> integer {
    let a_type = a_val.type()
    let b_type = b_val.type()
    if a_type != b_type {
        return -1
    }
    when a_val.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return cmp::compare(a_val.int(), b_val.int())
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return cmp::compare(a_val.uint(), b_val.uint())
        }
        reflect::STRING => {
            return cmp::compare(a_val.string(), b_val.string())
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return cmp::compare(a_val.float(), b_val.float())
        }
        reflect::COMPLEX64 | reflect::COMPLEX128 => {
            let a = a_val.complex()
            let b = b_val.complex()
            {
                let c = cmp::compare(a.real(), b.real())
                if c != 0 {
                    return c
                }
            }
            return cmp::compare(a.imag(), b.imag())
        }
        reflect::BOOL => {
            let a = a_val.bool()
            let b = b_val.bool()
            when {
                a == b => {
                    return 0
                }
                a => {
                    return 1
                }
                _ => {
                    return -1
                }
            }
        }
        reflect::POINTER | reflect::UNSAFE_POINTER => {
            return cmp::compare(a_val.pointer(), b_val.pointer())
        }
        reflect::CHAN => {
            {
                let (c, ok) = nil_compare(a_val, b_val)
                if ok {
                    return c
                }
            }
            return cmp::compare(a_val.pointer(), b_val.pointer())
        }
        reflect::STRUCT => {
            {
                let mutable i = 0
                while i < a_val.num_field() {
                    {
                        let c = compare_inner(a_val.field(i), b_val.field(i))
                        if c != 0 {
                            return c
                        }
                    }
                    i += 1
                }
            }
            return 0
        }
        reflect::ARRAY => {
            {
                let mutable i = 0
                while i < a_val.len() {
                    {
                        let c = compare_inner(a_val.index(i), b_val.index(i))
                        if c != 0 {
                            return c
                        }
                    }
                    i += 1
                }
            }
            return 0
        }
        reflect::INTERFACE => {
            {
                let (c, ok) = nil_compare(a_val, b_val)
                if ok {
                    return c
                }
            }
            let c = compare_inner(reflect::value_of(a_val.elem().type()), reflect::value_of(b_val.elem().type()))
            if c != 0 {
                return c
            }
            return compare_inner(a_val.elem(), b_val.elem())
        }
        _ => {
            panic("bad type in compare: " + a_type.string())
        }
    }
}

// nil_compare checks whether either value is nil. If not, the boolean is false.
// If either value is nil, the boolean is true and the integer is the comparison
// value. The comparison is defined to be 0 if both are nil, otherwise the one
// nil value compares low. Both arguments must represent a chan, func,
// interface, map, pointer, or slice.
function nil_compare(a_val: reflect::Value, b_val: reflect::Value) -> (integer, boolean) {
    if a_val.is_nil() {
        if b_val.is_nil() {
            return (0, true)
        }
        return (-1, true)
    }
    if b_val.is_nil() {
        return (1, true)
    }
    return (0, false)
}
