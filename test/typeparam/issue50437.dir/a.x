// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50437.dir/a.x
module a

export struct MarshalOptions {
    typed_arshalers: &TypedArshalers<MarshalOptions>,
}

function (self_recv: MarshalOptions).lookup(fnc: (MarshalOptions) -> Error) -> ((MarshalOptions) -> Error, boolean) {
    return self_recv.typed_arshalers.lookup(fnc)
}

export function marshal(in: any) -> ([byte], Error) {
    return MarshalOptions {}.marshal(in)
}

export function (mo: MarshalOptions).marshal(in: any) -> ([byte], Error) {
    let mutable err: Error = nil
    err = mo.marshal_next(in)
    return (nil, err)
}

export function (mo: MarshalOptions).marshal_next(in: any) -> Error {
    let mutable a = &Arshaler {}
    a.marshal = function(_: MarshalOptions) -> Error {
        return nil
    }
    return a.marshal(mo)
}

struct Arshaler {
    marshal: (MarshalOptions) -> Error,
}

struct TypedArshalers<Options> {
    m: M,
}

function (mutable a: &TypedArshalers<Options>).lookup(fnc: (Options) -> Error) -> ((Options) -> Error, boolean) {
    a.m.load(nil)
    return (fnc, false)
}

export struct M {}

export function (m: &M).load(key: any) -> (any, boolean) {
    let value: any = nil
    let ok: boolean = false
    return (value, ok)
}
