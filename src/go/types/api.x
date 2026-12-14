// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package types declares the data types and implements
// the algorithms for type-checking of Go packages. Use
// [Config.Check] to invoke the type checker for a package.
// Alternatively, create a new type checker with [NewChecker]
// and invoke it incrementally by calling [Checker.Files].
//
// Type-checking consists of several interdependent phases:
//
// Name resolution maps each identifier ([ast.Ident]) in the program
// to the symbol ([Object]) it denotes. Use the Defs and Uses fields
// of [Info] or the [Info.ObjectOf] method to find the symbol for an
// identifier, and use the Implicits field of [Info] to find the
// symbol for certain other kinds of syntax node.
//
// Constant folding computes the exact constant value
// ([constant.Value]) of every expression ([ast.Expr]) that is a
// compile-time constant. Use the Types field of [Info] to find the
// results of constant folding for an expression.
//
// Type deduction computes the type ([Type]) of every expression
// ([ast.Expr]) and checks for compliance with the language
// specification. Use the Types field of [Info] for the results of
// type deduction.
//
// Applications that need to type-check one or more complete packages
// of Go source code may find it more convenient not to invoke the
// type checker directly but instead to use the Load function in
// package [golang.org/x/tools/go/packages].
//
// For a tutorial, see https://go.dev/s/types-tutorial.

// Translated from go1.27.5 src/go/types/api.go
module types

import bytes
import fmt
import go.ast
import go.constant
import go.token
import internal.types.errors as .
import unsafe as _

// An Error describes a type-checking error; it implements the error interface.
// A "soft" error is an error that still permits a valid interpretation of a
// package (such as "unused variable"); "hard" errors may lead to unpredictable
// behavior if ignored.
export struct ErrorValue {
    export fset: &token::FileSet,
    export pos: token::Pos,
    export msg: string,
    export soft: boolean,
    go116code: Code,
    go116start: token::Pos,
    go116end: token::Pos,
}

// ErrorValue.error returns an error string formatted as follows:
// filename:line:column: message
export function (mutable err: ErrorValue).error() -> string {
    return fmt::sprintf("%s: %s", err.fset.position(err.pos), err.msg)
}

// An ArgumentError holds an error associated with an argument index.
export struct ArgumentError {
    export index: integer,
    export err: Error,
}

export function (e: &ArgumentError).error() -> string {
    return e.err.error()
}

export function (e: &ArgumentError).unwrap() -> Error {
    return e.err
}

// An Importer resolves import paths to Packages.
// CAUTION: This interface does not support the import of locally
// vendored packages. See https://golang.org/s/go15vendor.
// If possible, external implementations should implement `ImporterFrom`.
export interface Importer {
    function import(path: string) -> (&Package, Error)
}

// ImportMode is reserved for future use.
export type ImportMode = integer

// An ImporterFrom resolves import paths to packages; it
// supports vendoring per https://golang.org/s/go15vendor.
// Use go/importer to obtain an ImporterFrom implementation.
export interface ImporterFrom extends Importer {
    function import_from(path: string, dir: string, mode: ImportMode) -> (&Package, Error)
}

// A Config specifies the configuration for type checking.
// The zero value for Config is a ready-to-use default configuration.
export struct Config {
    export context: &Context,
    export go_version: string,
    export ignore_func_bodies: boolean,
    export fake_import_c: boolean,
    go115_uses_cgo: boolean,
    trace: boolean,
    export error: (Error) -> unit,
    export importer: Importer,
    export sizes: Sizes,
    export disable_unused_import_check: boolean,
    error_url: string,
}

function srcimporter_set_uses_cgo(mutable conf: &Config) {
    conf.go115_uses_cgo = true
}

// Info holds result type information for a type-checked package.
// Only the information for which a map is provided is collected.
// If the package has type errors, the collected information may
// be incomplete.
export struct Info {
    export types: {ast::Expr: TypeAndValue},
    export instances: {&ast::Ident: Instance},
    export defs: {&ast::Ident: Object},
    export uses: {&ast::Ident: Object},
    export implicits: {ast::Node: Object},
    export selections: {&ast::SelectorExpr: &Selection},
    export scopes: {ast::Node: &Scope},
    export init_order: [&Initializer],
    export file_versions: {&ast::File: string},
}

function (info: &Info).record_types() -> boolean {
    return info.types != nil
}

// Info.type_of returns the type of expression e, or nil if not found.
// Precondition: the Types, Uses and Defs maps are populated.
export function (mutable info: &Info).type_of(e: ast::Expr) -> Type {
    {
        let (t, ok) = info.types[e]
        if ok {
            return t.type
        }
    }
    {
        let (id, _) = try_as<&ast::Ident>(e)
        if id != nil {
            {
                let obj = info.object_of(id)
                if obj != nil {
                    return obj.type()
                }
            }
        }
    }
    return nil
}

// Info.object_of returns the object denoted by the specified id,
// or nil if not found.
// If id is an embedded struct field, `Info.object_of` returns the field (*`Var`)
// it defines, not the type (*`TypeName`) it uses.
// Precondition: the Uses and Defs maps are populated.
export function (info: &Info).object_of(id: &ast::Ident) -> Object {
    {
        let obj = info.defs[id]
        if obj != nil {
            return obj
        }
    }
    return info.uses[id]
}

// Info.pkg_name_of returns the local package name defined by the import,
// or nil if not found.
// For dot-imports, the package name is ".".
// Precondition: the Defs and Implicts maps are populated.
export function (info: &Info).pkg_name_of(imp: &ast::ImportSpec) -> &PkgName {
    let mutable obj: Object = nil
    if imp.name != nil {
        obj = info.defs[imp.name]
    } else {
        obj = info.implicits[imp]
    }
    let (pkgname, _) = try_as<&PkgName>(obj)
    return pkgname
}

// TypeAndValue reports the type and value (for constants)
// of the corresponding expression.
export struct TypeAndValue {
    mode: OperandMode,
    export type: Type,
    export value: constant::Value,
}

// TypeAndValue.is_void reports whether the corresponding expression
// is a function call without results.
export function (tv: TypeAndValue).is_void() -> boolean {
    return tv.mode == NOVALUE
}

// TypeAndValue.is_type reports whether the corresponding expression specifies a type.
export function (tv: TypeAndValue).is_type() -> boolean {
    return tv.mode == TYPEXPR
}

// TypeAndValue.is_builtin reports whether the corresponding expression denotes
// a (possibly parenthesized) built-in function.
export function (tv: TypeAndValue).is_builtin() -> boolean {
    return tv.mode == BUILTIN
}

// TypeAndValue.is_value reports whether the corresponding expression is a value.
// Builtins are not considered values. Constant values have a non-
// nil Value.
export function (tv: TypeAndValue).is_value() -> boolean {
    when tv.mode is {
        CONSTANT_ | VARIABLE | MAPINDEX | VALUE | COMMAOK | COMMAERR => {
            return true
        }
    }
    return false
}

// TypeAndValue.is_nil reports whether the corresponding expression denotes the
// predeclared value nil.
export function (tv: TypeAndValue).is_nil() -> boolean {
    return tv.mode == VALUE and tv.type == typ[UNTYPED_NIL]
}

// TypeAndValue.addressable reports whether the corresponding expression
// is addressable (https://golang.org/ref/spec#Address_operators).
export function (tv: TypeAndValue).addressable() -> boolean {
    return tv.mode == VARIABLE
}

// TypeAndValue.assignable reports whether the corresponding expression
// is assignable to (provided a value of the right type).
export function (tv: TypeAndValue).assignable() -> boolean {
    return tv.mode == VARIABLE or tv.mode == MAPINDEX
}

// TypeAndValue.has_ok reports whether the corresponding expression may be
// used on the rhs of a comma-ok assignment.
export function (tv: TypeAndValue).has_ok() -> boolean {
    return tv.mode == COMMAOK or tv.mode == MAPINDEX
}

// Instance reports the type arguments and instantiated type for type and
// function instantiations. For type instantiations, `Type` will be of dynamic
// type *`Named`. For function instantiations, `Type` will be of dynamic type
// *Signature.
export struct Instance {
    export type_args: &TypeList,
    export type: Type,
}

export function (inst: Instance).string() -> string {
    return fmt::sprintf("%s%s", inst.type_args, inst.type)
}

// An Initializer describes a package-level variable, or a list of variables in case
// of a multi-valued initialization expression, and the corresponding initialization
// expression.
export struct Initializer {
    export lhs: [&Var],
    export rhs: ast::Expr,
}

export function (init: &Initializer).string() -> string {
    let mutable buf = bytes::Buffer {}
    for (i, lhs) in init.lhs {
        if i > 0 {
            buf.write_string(", ")
        }
        buf.write_string(lhs.object.name())
    }
    buf.write_string(" = ")
    write_expr(&buf, init.rhs)
    return buf.string()
}

// Config.check type-checks a package and returns the resulting package object and
// the first error if any. Additionally, if info != nil, Check populates each
// of the non-nil maps in the `Info` struct.
// The package is marked as complete if no errors occurred, otherwise it is
// incomplete. See `Config.error` for controlling behavior in the presence of
// errors.
// The package is specified by a list of *ast.Files and corresponding
// file set, and the package path the package is identified with.
// The clean path must not be empty or dot (".").
export function (conf: &Config).check(path: string, fset: &token::FileSet, files: [&ast::File], info: &Info) -> (&Package, Error) {
    let pkg = new_package(path, "")
    return (pkg, new_checker(conf, fset, pkg, info).files(files))
}

//go:linkname srcimporter_set_uses_cgo go/types.srcimporter_setUsesCgo
