// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/basic.go
module types2

// BasicKind describes the kind of basic type.
export type BasicKind = integer

export const INVALID: BasicKind = 0

// predeclared types
export const BOOL: BasicKind = 1

export const INT: BasicKind = 2

export const INT8: BasicKind = 3

export const INT16: BasicKind = 4

export const INT32: BasicKind = 5

export const INT64: BasicKind = 6

export const UINT: BasicKind = 7

export const UINT8: BasicKind = 8

export const UINT16: BasicKind = 9

export const UINT32: BasicKind = 10

export const UINT64: BasicKind = 11

export const UINTPTR: BasicKind = 12

export const FLOAT32: BasicKind = 13

export const FLOAT64: BasicKind = 14

export const COMPLEX64: BasicKind = 15

export const COMPLEX128: BasicKind = 16

export const STRING: BasicKind = 17

export const UNSAFE_POINTER: BasicKind = 18

// types for untyped values
export const UNTYPED_BOOL: BasicKind = 19

export const UNTYPED_INT: BasicKind = 20

export const UNTYPED_RUNE: BasicKind = 21

export const UNTYPED_FLOAT: BasicKind = 22

export const UNTYPED_COMPLEX: BasicKind = 23

export const UNTYPED_STRING: BasicKind = 24

export const UNTYPED_NIL: BasicKind = 25

// aliases
export const BYTE = UINT8

export const RUNE = INT32

// BasicInfo is a set of flags describing properties of a basic type.
export type BasicInfo = integer

export const IS_BOOLEAN: BasicInfo = 1

export const IS_INTEGER: BasicInfo = 2

export const IS_UNSIGNED: BasicInfo = 4

export const IS_FLOAT: BasicInfo = 8

export const IS_COMPLEX: BasicInfo = 16

export const IS_STRING: BasicInfo = 32

export const IS_UNTYPED: BasicInfo = 64

export const IS_ORDERED = IS_INTEGER | IS_FLOAT | IS_STRING

export const IS_NUMERIC = IS_INTEGER | IS_FLOAT | IS_COMPLEX

export const IS_CONST_TYPE = IS_BOOLEAN | IS_NUMERIC | IS_STRING

// A Basic represents a basic type.
export struct Basic {
    kind_field: BasicKind,
    info_field: BasicInfo,
    name_field: string,
}

// Basic.kind returns the kind of basic type b.
export function (b: &Basic).kind() -> BasicKind {
    return b.kind_field
}

// Basic.info returns information about properties of basic type b.
export function (b: &Basic).info() -> BasicInfo {
    return b.info_field
}

// Basic.name returns the name of basic type b.
export function (b: &Basic).name() -> string {
    return b.name_field
}

export function (b: &Basic).underlying() -> Type {
    return b
}

export function (b: &Basic).string() -> string {
    return type_string(b, nil)
}
