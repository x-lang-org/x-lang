// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file sets up the universe scope and the unsafe package.

// Translated from go1.27.5 src/cmd/compile/internal/types2/universe.go
module types2

import go.constant
import strings

// The Universe scope contains all predeclared objects of Go.
// It is the outermost scope of any chain of nested scopes.
export let mutable universe: &Scope

// The Unsafe package is the package returned by an importer
// for the import path "unsafe".
export let mutable unsafe: &Package

let mutable universe_iota: Object

let mutable universe_bool: Type

let mutable universe_byte: Type

let mutable universe_rune: Type

let mutable universe_error: Type

let mutable universe_any: Object

let mutable universe_comparable: Object

// typ contains the predeclared *Basic types indexed by their
// corresponding BasicKind.
// The *Basic type for Typ`BYTE` will have the name "uint8".
// Use Universe.Lookup("byte").Type() to obtain the specific
// alias basic type named "byte" (and analogous for "character").
export let typ = ([&Basic; 26]) { &Basic { kind_field: INVALID, info_field: 0, name_field: "invalid type" }, &Basic { kind_field: BOOL, info_field: IS_BOOLEAN, name_field: "bool" }, &Basic { kind_field: INT, info_field: IS_INTEGER, name_field: "int" }, &Basic { kind_field: INT8, info_field: IS_INTEGER, name_field: "int8" }, &Basic { kind_field: INT16, info_field: IS_INTEGER, name_field: "int16" }, &Basic { kind_field: INT32, info_field: IS_INTEGER, name_field: "int32" }, &Basic { kind_field: INT64, info_field: IS_INTEGER, name_field: "int64" }, &Basic { kind_field: UINT, info_field: IS_INTEGER | IS_UNSIGNED, name_field: "uint" }, &Basic { kind_field: UINT8, info_field: IS_INTEGER | IS_UNSIGNED, name_field: "uint8" }, &Basic { kind_field: UINT16, info_field: IS_INTEGER | IS_UNSIGNED, name_field: "uint16" }, &Basic { kind_field: UINT32, info_field: IS_INTEGER | IS_UNSIGNED, name_field: "uint32" }, &Basic { kind_field: UINT64, info_field: IS_INTEGER | IS_UNSIGNED, name_field: "uint64" }, &Basic { kind_field: UINTPTR, info_field: IS_INTEGER | IS_UNSIGNED, name_field: "uintptr" }, &Basic { kind_field: FLOAT32, info_field: IS_FLOAT, name_field: "float32" }, &Basic { kind_field: FLOAT64, info_field: IS_FLOAT, name_field: "float64" }, &Basic { kind_field: COMPLEX64, info_field: IS_COMPLEX, name_field: "complex64" }, &Basic { kind_field: COMPLEX128, info_field: IS_COMPLEX, name_field: "complex128" }, &Basic { kind_field: STRING, info_field: IS_STRING, name_field: "string" }, &Basic { kind_field: UNSAFE_POINTER, info_field: 0, name_field: "Pointer" }, &Basic { kind_field: UNTYPED_BOOL, info_field: IS_BOOLEAN | IS_UNTYPED, name_field: "untyped bool" }, &Basic { kind_field: UNTYPED_INT, info_field: IS_INTEGER | IS_UNTYPED, name_field: "untyped int" }, &Basic { kind_field: UNTYPED_RUNE, info_field: IS_INTEGER | IS_UNTYPED, name_field: "untyped rune" }, &Basic { kind_field: UNTYPED_FLOAT, info_field: IS_FLOAT | IS_UNTYPED, name_field: "untyped float" }, &Basic { kind_field: UNTYPED_COMPLEX, info_field: IS_COMPLEX | IS_UNTYPED, name_field: "untyped complex" }, &Basic { kind_field: UNTYPED_STRING, info_field: IS_STRING | IS_UNTYPED, name_field: "untyped string" }, &Basic { kind_field: UNTYPED_NIL, info_field: IS_UNTYPED, name_field: "untyped nil" } }

let basic_aliases = ([&Basic; 2]) { &Basic { kind_field: BYTE, info_field: IS_INTEGER | IS_UNSIGNED, name_field: "byte" }, &Basic { kind_field: RUNE, info_field: IS_INTEGER, name_field: "rune" } }

function def_predeclared_types() {
    for t in typ {
        def(new_type_name(nopos, nil, t.name_field, t))
    }
    for t in basic_aliases {
        def(new_type_name(nopos, nil, t.name_field, t))
    }
    {
        let obj = new_type_name(nopos, nil, "error", nil)
        let mutable typ_1 = new_named(obj, nil, nil)
        let recv = new_var_inner(RECV_VAR, nopos, nil, "", typ_1)
        let res = new_var_inner(RESULT_VAR, nopos, nil, "", typ[STRING])
        let sig = new_signature_type(recv, nil, nil, nil, new_tuple(res), false)
        let err = new_func(nopos, nil, "Error", sig)
        let ityp = &Interface { methods: [err], complete: true }
        compute_interface_type_set(nil, nopos, ityp)
        typ_1.from_rhs = ityp
        typ_1.underlying()
        def(obj)
    }
    {
        let obj = new_type_name(nopos, nil, "Error", nil)
        let mutable typ_1 = new_named(obj, nil, nil)
        let recv = new_var_inner(RECV_VAR, nopos, nil, "", typ_1)
        let res = new_var_inner(RESULT_VAR, nopos, nil, "", typ[STRING])
        let sig = new_signature_type(recv, nil, nil, nil, new_tuple(res), false)
        let mutable err = new_func(nopos, nil, "error", sig)
        err.object.set_exported(true)
        let ityp = &Interface { methods: [err], complete: true }
        compute_interface_type_set(nil, nopos, ityp)
        typ_1.from_rhs = ityp
        typ_1.underlying()
        universe.insert(obj)
    }
    {
        let obj = new_type_name(nopos, nil, "any", nil)
        new_alias(obj, &empty_interface)
        def(obj)
    }
    {
        let obj = new_type_name(nopos, nil, "comparable", nil)
        new_named(obj, &Interface { complete: true, tset: &TypeSet { methods: nil, terms: all_termlist, comparable: true } }, nil)
        def(obj)
    }
}

let predeclared_consts = ([struct { name: string, kind: BasicKind, val: constant::Value }; 3]) { struct { name: string, kind: BasicKind, val: constant::Value } { name: "true", kind: UNTYPED_BOOL, val: constant::make_bool(true) }, struct { name: string, kind: BasicKind, val: constant::Value } { name: "false", kind: UNTYPED_BOOL, val: constant::make_bool(false) }, struct { name: string, kind: BasicKind, val: constant::Value } { name: "iota", kind: UNTYPED_INT, val: constant::make_int64(0) } }

function def_predeclared_consts() {
    for c in predeclared_consts {
        def(new_const(nopos, nil, c.name, typ[c.kind], c.val))
    }
}

function def_predeclared_nil() {
    def(&Nil { object: Object_inner { name_field: "nil", typ: typ[UNTYPED_NIL] } })
}

// A builtinId is the id of a builtin function.
type BuiltinId = integer

// universe scope
const APPEND: BuiltinId = 0

const CAP: BuiltinId = 1

const CLEAR: BuiltinId = 2

const CLOSE: BuiltinId = 3

const COMPLEX: BuiltinId = 4

const COPY: BuiltinId = 5

const DELETE: BuiltinId = 6

const IMAG: BuiltinId = 7

const LEN: BuiltinId = 8

const MAKE: BuiltinId = 9

const MAX: BuiltinId = 10

const MIN: BuiltinId = 11

const NEW: BuiltinId = 12

const PANIC: BuiltinId = 13

const PRINT: BuiltinId = 14

const PRINTLN: BuiltinId = 15

const REAL: BuiltinId = 16

const RECOVER: BuiltinId = 17

// package unsafe
const ADD: BuiltinId = 18

const ALIGNOF: BuiltinId = 19

const OFFSETOF: BuiltinId = 20

const SIZEOF: BuiltinId = 21

const SLICE: BuiltinId = 22

const SLICE_DATA: BuiltinId = 23

const STRING_inner: BuiltinId = 24

const STRING_DATA: BuiltinId = 25

// testing support
const ASSERT: BuiltinId = 26

const TRACE: BuiltinId = 27

let predeclared_funcs = ([struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind }; 28]) { struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "append",
    nargs: 1,
    variadic: true,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "cap",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "clear",
    nargs: 1,
    variadic: false,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "close",
    nargs: 1,
    variadic: false,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "complex",
    nargs: 2,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "copy",
    nargs: 2,
    variadic: false,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "delete",
    nargs: 2,
    variadic: false,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "imag",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "len",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "make",
    nargs: 1,
    variadic: true,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "max",
    nargs: 1,
    variadic: true,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "min",
    nargs: 1,
    variadic: true,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "new",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "panic",
    nargs: 1,
    variadic: false,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "print",
    nargs: 0,
    variadic: true,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "println",
    nargs: 0,
    variadic: true,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "real",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "recover",
    nargs: 0,
    variadic: false,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "Add",
    nargs: 2,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "Alignof",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "Offsetof",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "Sizeof",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "Slice",
    nargs: 2,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "SliceData",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "String",
    nargs: 2,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "StringData",
    nargs: 1,
    variadic: false,
    kind: EXPRESSION,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "assert",
    nargs: 1,
    variadic: false,
    kind: STATEMENT,
}, struct { name: string, nargs: integer, variadic: boolean, kind: ExprKind } {
    name: "trace",
    nargs: 0,
    variadic: true,
    kind: STATEMENT,
} }

function def_predeclared_funcs() {
    for i in 0..<predeclared_funcs.length() {
        let id = i as BuiltinId
        if id == ASSERT or id == TRACE {
            continue
        }
        def(new_builtin(id))
    }
}

// def_predeclared_test_funcs defines the assert and trace built-ins.
// These built-ins are intended for debugging and testing of this
// package only.
export function def_predeclared_test_funcs() {
    if universe.lookup("assert") != nil {
        return
    }
    def(new_builtin(ASSERT))
    def(new_builtin(TRACE))
}

function init() {
    universe = new_scope(nil, nopos, nopos, "universe")
    unsafe = new_package("unsafe", "unsafe")
    unsafe.complete_field = true
    def_predeclared_types()
    def_predeclared_consts()
    def_predeclared_nil()
    def_predeclared_funcs()
    universe_iota = universe.lookup("iota")
    universe_bool = universe.lookup("bool").type()
    universe_byte = universe.lookup("byte").type()
    universe_rune = universe.lookup("rune").type()
    universe_error = universe.lookup("error").type()
    universe_any = universe.lookup("any")
    universe_comparable = universe.lookup("comparable")
}

// Objects with names containing blanks are internal and not entered into
// a scope. Objects with exported names are inserted in the unsafe package
// scope; other objects are inserted in the universe scope.
function def(obj: Object) {
    assert(obj.type() != nil)
    let name = obj.name()
    if strings::contains(name, " ") {
        return
    }
    {
        let mutable typ = as_named(obj.type())
        if typ != nil {
            typ.obj_field = assert_as<&TypeName>(obj)
        }
    }
    let mutable scope = universe
    if obj.exported() {
        scope = unsafe.scope_field
        when obj is {
            &TypeName as obj => {
                obj.object.pkg_field = unsafe
            }
            &Builtin as obj => {
                obj.object.pkg_field = unsafe
            }
            _ => {
                panic("unreachable")
            }
        }
    }
    if scope.insert(obj) != nil {
        panic("double declaration of predeclared identifier")
    }
}
