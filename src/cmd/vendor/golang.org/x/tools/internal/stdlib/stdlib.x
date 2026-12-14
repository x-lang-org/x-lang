// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run generate.go
// Package stdlib provides a table of all exported symbols in the
// standard library, along with the version at which they first
// appeared. It also provides the import graph of std packages.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/stdlib/stdlib.go
module stdlib

import fmt
import strings

export struct Symbol {
    export name: string,
    export kind: Kind,
    export version: Version,
    export signature: string,
}

// A Kind indicates the kind of a symbol:
// function, variable, constant, type, and so on.
export type Kind = int8

export const INVALID: Kind = 0

export const TYPE: Kind = 1

export const FUNC: Kind = 2

export const VAR: Kind = 3

export const CONST: Kind = 4

export const FIELD: Kind = 5

export const METHOD: Kind = 6

export function (kind: Kind).string() -> string {
    return ["invalid", "type", "func", "var", "const", "field", "method"][kind]
}

// A Version represents a version of Go of the form "go1.%d".
export type Version = int8

// Version.string returns a version string of the form "go1.23", without allocating.
export function (v: Version).string() -> string {
    return versions[v]
}

let mutable versions: [string; 30] = ([string; 30])::zero()

function init() {
    for i in 0..<versions.length() {
        versions[i] = fmt::sprintf("go1.%d", i)
    }
}

// has_package reports whether the specified package path is part of
// the standard library's public API.
export function has_package(path: string) -> boolean {
    let (_, ok) = package_symbols[path]
    return ok
}

// Symbol.split_field splits the field symbol name into type and field
// components. It must be called only on Field symbols.
// Example: "File.Package" -> ("File", "Package")
export function (sym: &Symbol).split_field() -> (string, string) {
    let mutable typename: string = ""
    let mutable name: string = ""
    if sym.kind != FIELD {
        panic("not a field")
    }
    (typename, name, _) = strings::cut(sym.name, ".")
    return (typename, name)
}

// Symbol.split_method splits the method symbol name into pointer, receiver,
// and method components. It must be called only on Method symbols.
// Example: "(*Buffer).Grow" -> (true, "Buffer", "Grow")
export function (sym: &Symbol).split_method() -> (boolean, string, string) {
    let mutable ptr: boolean = false
    let mutable recv: string = ""
    let mutable name: string = ""
    if sym.kind != METHOD {
        panic("not a method")
    }
    (recv, name, _) = strings::cut(sym.name, ".")
    recv = recv["(".length()..<recv.length() - ")".length()]
    ptr = recv[0] == '*'
    if ptr {
        recv = recv["*".length()..]
    }
    return (ptr, recv, name)
}
