// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/reflectlite/swapper.go
module reflectlite

import internal.goarch
import internal.unsafeheader
import unsafe

//go:linkname swapper internal/reflectlite.Swapper
// swapper returns a function that swaps the elements in the provided
// slice.
// Swapper panics if the provided interface is not a slice.
export function swapper(slice: any) -> (integer, integer) -> unit {
    let v = value_of(slice)
    if v.kind() != SLICE {
        panic(&ValueError { method: "Swapper", kind: v.kind() })
    }
    when v.len() is {
        0 => {
            return function(i: integer, j: integer) {
                panic("reflect: slice index out of range")
            }
        }
        1 => {
            return function(i: integer, j: integer) {
                if i != 0 or j != 0 {
                    panic("reflect: slice index out of range")
                }
            }
        }
    }
    let mutable typ = v.type().elem().common()
    let size = typ.size()
    let has_ptr = typ.pointers()
    if has_ptr {
        if size == goarch::PTR_SIZE {
            let mutable ps = *(v.ptr as &[unsafe::Pointer])
            return function(i: integer, j: integer) {
                (ps[i], ps[j]) = (ps[j], ps[i])
            }
        }
        if typ.kind() == STRING {
            let mutable ss = *(v.ptr as &[string])
            return function(i: integer, j: integer) {
                (ss[i], ss[j]) = (ss[j], ss[i])
            }
        }
    } else {
        when size is {
            8 => {
                let mutable is = *(v.ptr as &[int64])
                return function(i: integer, j: integer) {
                    (is[i], is[j]) = (is[j], is[i])
                }
            }
            4 => {
                let mutable is = *(v.ptr as &[int32])
                return function(i: integer, j: integer) {
                    (is[i], is[j]) = (is[j], is[i])
                }
            }
            2 => {
                let mutable is = *(v.ptr as &[int16])
                return function(i: integer, j: integer) {
                    (is[i], is[j]) = (is[j], is[i])
                }
            }
            1 => {
                let mutable is = *(v.ptr as &[int8])
                return function(i: integer, j: integer) {
                    (is[i], is[j]) = (is[j], is[i])
                }
            }
        }
    }
    let s = v.ptr as &unsafeheader::Slice
    let tmp = unsafe_new(typ)
    return function(i: integer, j: integer) {
        if i as uint >= s.len as uint or j as uint >= s.len as uint {
            panic("reflect: slice index out of range")
        }
        let val1 = array_at(s.data, i, size, "i < s.Len")
        let val2 = array_at(s.data, j, size, "j < s.Len")
        typedmemmove(typ, tmp, val1)
        typedmemmove(typ, val1, val2)
        typedmemmove(typ, val2, tmp)
    }
}
