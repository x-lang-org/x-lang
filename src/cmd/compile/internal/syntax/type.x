// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/type.go
module syntax

import go.constant

// A Type represents a type of Go.
// All types implement the Type interface.
// (This type originally lived in types2. We moved it here
// so we could depend on it from other packages without
// introducing an import cycle.)
export interface Type {
    function underlying() -> Type
    function string() -> string
}

// Expressions in the syntax package provide storage for
// the typechecker to record its results. This interface
// is the mechanism the typechecker uses to record results,
// and clients use to retrieve those results.
interface TypeInfo {
    function set_type_info(_: TypeAndValue)
    function get_type_info() -> TypeAndValue
}

// A TypeAndValue records the type information, constant
// value if known, and various other flags associated with
// an expression.
// This type is similar to types2.TypeAndValue, but exposes
// none of types2's internals.
export struct TypeAndValue {
    export type: Type,
    export value: constant::Value,
    expr_flags: ExprFlags,
}

export function (self_recv: TypeAndValue).addressable() -> boolean {
    return self_recv.expr_flags.addressable()
}

export function (self_recv: TypeAndValue).assignable() -> boolean {
    return self_recv.expr_flags.assignable()
}

export function (self_recv: TypeAndValue).has_ok() -> boolean {
    return self_recv.expr_flags.has_ok()
}

export function (self_recv: TypeAndValue).is_builtin() -> boolean {
    return self_recv.expr_flags.is_builtin()
}

export function (self_recv: TypeAndValue).is_nil() -> boolean {
    return self_recv.expr_flags.is_nil()
}

export function (self_recv: TypeAndValue).is_runtime_helper() -> boolean {
    return self_recv.expr_flags.is_runtime_helper()
}

export function (self_recv: TypeAndValue).is_type() -> boolean {
    return self_recv.expr_flags.is_type()
}

export function (self_recv: TypeAndValue).is_value() -> boolean {
    return self_recv.expr_flags.is_value()
}

export function (self_recv: TypeAndValue).is_void() -> boolean {
    return self_recv.expr_flags.is_void()
}

export function (self_recv: &TypeAndValue).set_addressable() {
    self_recv.expr_flags.set_addressable()
}

export function (self_recv: &TypeAndValue).set_assignable() {
    self_recv.expr_flags.set_assignable()
}

export function (self_recv: &TypeAndValue).set_has_ok() {
    self_recv.expr_flags.set_has_ok()
}

export function (self_recv: &TypeAndValue).set_is_builtin() {
    self_recv.expr_flags.set_is_builtin()
}

export function (self_recv: &TypeAndValue).set_is_nil() {
    self_recv.expr_flags.set_is_nil()
}

export function (self_recv: &TypeAndValue).set_is_runtime_helper() {
    self_recv.expr_flags.set_is_runtime_helper()
}

export function (self_recv: &TypeAndValue).set_is_type() {
    self_recv.expr_flags.set_is_type()
}

export function (self_recv: &TypeAndValue).set_is_value() {
    self_recv.expr_flags.set_is_value()
}

export function (self_recv: &TypeAndValue).set_is_void() {
    self_recv.expr_flags.set_is_void()
}

type ExprFlags = uint16

export function (f: ExprFlags).is_void() -> boolean {
    return f & 1 != 0
}

export function (f: ExprFlags).is_type() -> boolean {
    return f & 2 != 0
}

export function (f: ExprFlags).is_builtin() -> boolean {
    return f & 4 != 0
}

export function (f: ExprFlags).is_value() -> boolean {
    return f & 8 != 0
}

export function (f: ExprFlags).is_nil() -> boolean {
    return f & 16 != 0
}

export function (f: ExprFlags).addressable() -> boolean {
    return f & 32 != 0
}

export function (f: ExprFlags).assignable() -> boolean {
    return f & 64 != 0
}

export function (f: ExprFlags).has_ok() -> boolean {
    return f & 128 != 0
}

export function (f: ExprFlags).is_runtime_helper() -> boolean {
    return f & 256 != 0
}

export function (mutable f: &ExprFlags).set_is_void() {
    *f |= 1
}

export function (mutable f: &ExprFlags).set_is_type() {
    *f |= 2
}

export function (mutable f: &ExprFlags).set_is_builtin() {
    *f |= 4
}

export function (mutable f: &ExprFlags).set_is_value() {
    *f |= 8
}

export function (mutable f: &ExprFlags).set_is_nil() {
    *f |= 16
}

export function (mutable f: &ExprFlags).set_addressable() {
    *f |= 32
}

export function (mutable f: &ExprFlags).set_assignable() {
    *f |= 64
}

export function (mutable f: &ExprFlags).set_has_ok() {
    *f |= 128
}

export function (mutable f: &ExprFlags).set_is_runtime_helper() {
    *f |= 256
}

// a typeAndValue contains the results of typechecking an expression.
// It is embedded in expression nodes.
struct TypeAndValue_inner {
    tv: TypeAndValue,
}

export function (mutable x: &TypeAndValue_inner).set_type_info(tv: TypeAndValue) {
    x.tv = tv
}

export function (x: &TypeAndValue_inner).get_type_info() -> TypeAndValue {
    return x.tv
}
