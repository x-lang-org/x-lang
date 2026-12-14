// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/internal.go
module internal

import errors

// NotForPublicUse is a marker type that an API is for internal use only.
// It does not perfectly prevent usage of that API, but helps to restrict usage.
// Anything with this marker is not covered by the Go compatibility agreement.
export struct NotForPublicUse {}

// allow_internal_use is passed from "json" to "jsontext" to authenticate
// that the caller can have access to internal functionality.
export let mutable allow_internal_use = NotForPublicUse {}

export let err_cycle = errors::new("encountered a cycle")

export let err_non_nil_reference = errors::new("value must be passed as a non-nil pointer reference")

export let err_nil_interface = errors::new("cannot derive concrete type for nil interface with finite type set")

// ValueError wraps the error with a Go value relevant to the error.
// This is only used for v1 compatibility purposes.
export struct ValueError {
    export val: any,
    export err: Error,
}

export function (ve: &ValueError).error() -> string {
    return ve.err.error()
}

export function (ve: &ValueError).unwrap() -> Error {
    return ve.err
}

// transform_marshal_error converts a v2 error into a v1 error.
// It is called only at the top-level of a Marshal function.
export let mutable transform_marshal_error: (any, Error) -> Error = nil

// new_marshaler_error constructs a jsonv1.MarshalerError.
// It is called after a user-defined Marshal method/function fails.
export let mutable new_marshaler_error: (any, Error, string) -> Error = nil

// transform_unmarshal_error converts a v2 error into a v1 error.
// It is called only at the top-level of an Unmarshal function.
export let mutable transform_unmarshal_error: (any, Error) -> Error = nil

// new_raw_number returns new(jsonv1.Number).
export let mutable new_raw_number: () -> any = nil

// raw_number_of returns jsonv1.Number(b).
export let mutable raw_number_of: ([byte]) -> any = nil
