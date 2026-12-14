// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/pkgbits/codes.go
module pkgbits

// A Code is an enum value that can be encoded into bitstreams.
// Code types are preferable for enum types, because they allow
// Decoder to detect desyncs.
export interface Code {
    function marker() -> SyncMarker
    function value() -> integer
}

// A CodeVal distinguishes among go/constant.Value encodings.
export type CodeVal = integer

export function (c: CodeVal).marker() -> SyncMarker {
    return SYNC_VAL
}

export function (c: CodeVal).value() -> integer {
    return c as integer
}

export const VAL_BOOL: CodeVal = 0

export const VAL_STRING: CodeVal = 1

export const VAL_INT64: CodeVal = 2

export const VAL_BIG_INT: CodeVal = 3

export const VAL_BIG_RAT: CodeVal = 4

export const VAL_BIG_FLOAT: CodeVal = 5

// A CodeType distinguishes among go/types.Type encodings.
export type CodeType = integer

export function (c: CodeType).marker() -> SyncMarker {
    return SYNC_TYPE
}

export function (c: CodeType).value() -> integer {
    return c as integer
}

export const TYPE_BASIC: CodeType = 0

export const TYPE_NAMED: CodeType = 1

export const TYPE_POINTER: CodeType = 2

export const TYPE_SLICE: CodeType = 3

export const TYPE_ARRAY: CodeType = 4

export const TYPE_CHAN: CodeType = 5

export const TYPE_MAP: CodeType = 6

export const TYPE_SIGNATURE: CodeType = 7

export const TYPE_STRUCT: CodeType = 8

export const TYPE_INTERFACE: CodeType = 9

export const TYPE_UNION: CodeType = 10

export const TYPE_TYPE_PARAM: CodeType = 11

// A CodeObj distinguishes among go/types.Object encodings.
export type CodeObj = integer

export function (c: CodeObj).marker() -> SyncMarker {
    return SYNC_CODE_OBJ
}

export function (c: CodeObj).value() -> integer {
    return c as integer
}

export const OBJ_ALIAS: CodeObj = 0

export const OBJ_CONST: CodeObj = 1

export const OBJ_TYPE: CodeObj = 2

export const OBJ_FUNC: CodeObj = 3

export const OBJ_VAR: CodeObj = 4

export const OBJ_STUB: CodeObj = 5
