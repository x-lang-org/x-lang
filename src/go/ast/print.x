// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains printing support for ASTs.

// X 0.0.1 — src/go/ast/print.x
module ast

import fmt
import go.token
import io
import os
import reflect

// A FieldFilter may be provided to `fprint` to control the output.
export type FieldFilter = (string, reflect::Value) -> boolean

// not_nil_filter is a `FieldFilter` that returns true for field values
// that are not nil; it returns false otherwise.
export function not_nil_filter(_: string, v: reflect::Value) -> boolean {
    when v.kind() is {
        reflect::CHAN | reflect::FUNC | reflect::INTERFACE | reflect::MAP | reflect::POINTER | reflect::SLICE => {
            return not v.is_nil()
        }
    }
    return true
}

// fprint prints the (sub-)tree starting at AST node x to w.
// If fset != nil, position information is interpreted relative
// to that file set. Otherwise positions are printed as integer
// values (file set specific offsets).
// A non-nil `FieldFilter` f may be provided to control the output:
// struct fields for which f(fieldname, fieldvalue) is true are
// printed; all others are filtered from the output. Unexported
// struct fields are never printed.
export function fprint(w: io::Writer, fset: &token::FileSet, x: any, f: FieldFilter) -> Error {
    return fprint_inner(w, fset, x, f)
}

function fprint_inner(w: io::Writer, fset: &token::FileSet, x: any, f: FieldFilter) -> (mutable err: Error) {
    let mutable p = Printer { output: w, fset: fset, filter: f, ptrmap: ({any: integer})::new(), last: '\n' }
    defer function() {
        {
            let e = recover()
            if e != nil {
                err = (assert_as<LocalError>(e)).err
            }
        }
    }()
    if x == nil {
        p.printf("nil\n")
        return
    }
    p.print(reflect::value_of(x))
    p.printf("\n")
    return
}

// print prints x to standard output, skipping nil fields.
// Print(fset, x) is the same as Fprint(os.Stdout, fset, x, NotNilFilter).
export function print(fset: &token::FileSet, x: any) -> Error {
    return fprint(os::stdout, fset, x, not_nil_filter)
}

struct Printer {
    output: io::Writer,
    fset: &token::FileSet,
    filter: FieldFilter,
    ptrmap: {any: integer},
    indent: integer,
    last: byte,
    line: integer,
}

let indent = ".  " as [byte]

export function (mutable p: &Printer).write(data: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable m: integer = 0
    for (i, b) in data {
        if b == '\n' {
            (m, err) = p.output.write(data[n..<i + 1])
            n += m
            if err != nil {
                return (n, err)
            }
            p.line += 1
        } else if p.last == '\n' {
            (_, err) = fmt::fprintf(p.output, "%6d  ", p.line)
            if err != nil {
                return (n, err)
            }
            {
                let mutable j = p.indent
                while j > 0 {
                    (_, err) = p.output.write(indent)
                    if err != nil {
                        return (n, err)
                    }
                    j -= 1
                }
            }
        }
        p.last = b
    }
    if data.length() > n {
        (m, err) = p.output.write(data[n..])
        n += m
    }
    return (n, err)
}

// LocalError wraps locally caught errors so we can distinguish
// them from genuine panics which we don't want to return as errors.
struct LocalError {
    err: Error,
}

// Printer.printf is a convenience wrapper that takes care of print errors.
function (p: &Printer).printf(format: string, args: [any]...) {
    {
        let (_, err) = fmt::fprintf(p, format, args...)
        if err != nil {
            panic(LocalError { err: err })
        }
    }
}

function (mutable p: &Printer).print(x: reflect::Value) {
    if not not_nil_filter("", x) {
        p.printf("nil")
        return
    }
    when x.kind() is {
        reflect::INTERFACE => {
            p.print(x.elem())
        }
        reflect::MAP => {
            p.printf("%s (len = %d) {", x.type(), x.len())
            if x.len() > 0 {
                p.indent += 1
                p.printf("\n")
                for key in x.map_keys() {
                    p.print(key)
                    p.printf(": ")
                    p.print(x.map_index(key))
                    p.printf("\n")
                }
                p.indent -= 1
            }
            p.printf("}")
        }
        reflect::POINTER => {
            p.printf("*")
            let ptr = x.interface()
            {
                let (line, exists) = p.ptrmap[ptr]
                if exists {
                    p.printf("(obj @ %d)", line)
                } else {
                    p.ptrmap[ptr] = p.line
                    p.print(x.elem())
                }
            }
        }
        reflect::ARRAY => {
            p.printf("%s {", x.type())
            if x.len() > 0 {
                p.indent += 1
                p.printf("\n")
                {
                    let mutable i = 0
                    let n = x.len()
                    while i < n {
                        p.printf("%d: ", i)
                        p.print(x.index(i))
                        p.printf("\n")
                        i += 1
                    }
                }
                p.indent -= 1
            }
            p.printf("}")
        }
        reflect::SLICE => {
            {
                let (s, ok) = try_as<[byte]>(x.interface())
                if ok {
                    p.printf("%#q", s)
                    return
                }
            }
            p.printf("%s (len = %d) {", x.type(), x.len())
            if x.len() > 0 {
                p.indent += 1
                p.printf("\n")
                {
                    let mutable i = 0
                    let n = x.len()
                    while i < n {
                        p.printf("%d: ", i)
                        p.print(x.index(i))
                        p.printf("\n")
                        i += 1
                    }
                }
                p.indent -= 1
            }
            p.printf("}")
        }
        reflect::STRUCT => {
            let t = x.type()
            p.printf("%s {", t)
            p.indent += 1
            let mutable first = true
            {
                let mutable i = 0
                let n = t.num_field()
                while i < n {
                    {
                        let field = t.field(i)
                        let name = field.name
                        if field.is_exported() {
                            let value = x.field(i)
                            if p.filter == nil or p.filter(name, value) {
                                if first {
                                    p.printf("\n")
                                    first = false
                                }
                                p.printf("%s: ", name)
                                p.print(value)
                                p.printf("\n")
                            }
                        }
                    }
                    i += 1
                }
            }
            p.indent -= 1
            p.printf("}")
        }
        _ => {
            let v = x.interface()
            when v is {
                string as v => {
                    p.printf("%q", v)
                    return
                }
                token::Pos as v => {
                    if p.fset != nil {
                        p.printf("%s", p.fset.position(v))
                        return
                    }
                }
            }
            p.printf("%v", v)
        }
    }
}
