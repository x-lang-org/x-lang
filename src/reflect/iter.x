// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/iter.go
module reflect

import iter

function range_num<T: int8 | int16 | int32 | int64 | integer | uint8 | uint16 | uint32 | uint64 | uint | uintptr, N: int64 | uint64>(num: N, t: Type) -> iter::Seq<Value> {
    return function(yield: (Value) -> boolean) {
        let convert = t.pkg_path() != ""
        {
            let mutable i = 0 as T
            while i < num as T {
                let mutable tmp = value_of(i)
                if convert {
                    tmp = tmp.convert(t)
                }
                if not yield(tmp) {
                    return
                }
                i += 1
            }
        }
    }
}

// Value.seq returns an iter.Seq`Value` that loops over the elements of v.
// If v's kind is `FUNC`, it must be a function that has no results and
// that takes a single argument of type func(T) bool for some type T.
// If v's kind is `POINTER`, the pointer element type must have kind `ARRAY`.
// Otherwise v's kind must be `INT`, `INT8`, `INT16`, `INT32`, `INT64`,
// `UINT`, `UINT8`, `UINT16`, `UINT32`, `UINT64`, `UINTPTR`,
// `ARRAY`, `CHAN`, `MAP`, `SLICE`, or `STRING`.
export function (v: Value).seq() -> iter::Seq<Value> {
    if can_range_func(v.abi_type(), 1) {
        return function(yield: (Value) -> boolean) {
            let rf = make_func(v.type().in(0), function(in: [Value]) -> [Value] {
                return [value_of(yield(in[0]))]
            })
            v.call([rf])
        }
    }
    when v.flag.kind() is {
        INT => {
            return range_num<integer>(v.int(), v.type())
        }
        INT8 => {
            return range_num<int8>(v.int(), v.type())
        }
        INT16 => {
            return range_num<int16>(v.int(), v.type())
        }
        INT32 => {
            return range_num<int32>(v.int(), v.type())
        }
        INT64 => {
            return range_num<int64>(v.int(), v.type())
        }
        UINT => {
            return range_num<uint>(v.uint(), v.type())
        }
        UINT8 => {
            return range_num<uint8>(v.uint(), v.type())
        }
        UINT16 => {
            return range_num<uint16>(v.uint(), v.type())
        }
        UINT32 => {
            return range_num<uint32>(v.uint(), v.type())
        }
        UINT64 => {
            return range_num<uint64>(v.uint(), v.type())
        }
        UINTPTR => {
            return range_num<uintptr>(v.uint(), v.type())
        }
        POINTER => {
            if v.type().elem().kind() != ARRAY {
                break
            }
            let n = v.type().elem().len()
            return function(yield: (Value) -> boolean) {
                for i in 0..<n {
                    if not yield(value_of(i)) {
                        return
                    }
                }
            }
        }
        ARRAY | SLICE => {
            return function(yield: (Value) -> boolean) {
                for i in 0..<v.len() {
                    if not yield(value_of(i)) {
                        return
                    }
                }
            }
        }
        STRING => {
            return function(yield: (Value) -> boolean) {
                for (i, _) in v.string() {
                    if not yield(value_of(i)) {
                        return
                    }
                }
            }
        }
        MAP => {
            return function(yield: (Value) -> boolean) {
                let mutable i = v.map_range()
                while i.next() {
                    if not yield(i.key()) {
                        return
                    }
                }
            }
        }
        CHAN => {
            return function(yield: (Value) -> boolean) {
                {
                    let (mutable value, mutable ok) = v.recv()
                    while ok {
                        if not yield(value) {
                            return
                        }
                        (value, ok) = v.recv()
                    }
                }
            }
        }
    }
    panic("reflect: " + v.type().string() + " cannot produce iter.Seq[Value]")
}

// Value.seq2 returns an iter.Seq2[Value, Value] that loops over the elements of v.
// If v's kind is `FUNC`, it must be a function that has no results and
// that takes a single argument of type func(K, V) bool for some type K, V.
// If v's kind is `POINTER`, the pointer element type must have kind `ARRAY`.
// Otherwise v's kind must be `ARRAY`, `MAP`, `SLICE`, or `STRING`.
export function (mutable v: Value).seq2() -> iter::Seq2<Value, Value> {
    if can_range_func(v.abi_type(), 2) {
        return function(yield: (Value, Value) -> boolean) {
            let rf = make_func(v.type().in(0), function(in: [Value]) -> [Value] {
                return [value_of(yield(in[0], in[1]))]
            })
            v.call([rf])
        }
    }
    when v.kind() is {
        POINTER => {
            if v.elem().flag.kind() != ARRAY {
                break
            }
            return function(yield: (Value, Value) -> boolean) {
                v = v.elem()
                for i in 0..<v.len() {
                    if not yield(value_of(i), v.index(i)) {
                        return
                    }
                }
            }
        }
        ARRAY | SLICE => {
            return function(yield: (Value, Value) -> boolean) {
                for i in 0..<v.len() {
                    if not yield(value_of(i), v.index(i)) {
                        return
                    }
                }
            }
        }
        STRING => {
            return function(yield: (Value, Value) -> boolean) {
                for (i, v) in v.string() {
                    if not yield(value_of(i), value_of(v)) {
                        return
                    }
                }
            }
        }
        MAP => {
            return function(yield: (Value, Value) -> boolean) {
                let mutable i = v.map_range()
                while i.next() {
                    if not yield(i.key(), i.value()) {
                        return
                    }
                }
            }
        }
    }
    panic("reflect: " + v.type().string() + " cannot produce iter.Seq2[Value, Value]")
}
