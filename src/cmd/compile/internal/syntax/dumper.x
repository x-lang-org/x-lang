// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements printing of syntax tree structures.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/dumper.go
module syntax

import fmt
import io
import reflect
import unicode
import unicode.utf8

// fdump dumps the structure of the syntax tree rooted at n to w.
// It is intended for debugging purposes; no specific output format
// is guaranteed.
export function fdump(w: io::Writer, n: Node) -> Error {
    let mutable err: Error = nil
    let mutable p = Dumper { output: w, ptrmap: ({Node: integer})::new(), last: '\n' }
    defer function() {
        {
            let e = recover()
            if e != nil {
                err = (assert_as<WriteError>(e)).err
            }
        }
    }()
    if n == nil {
        p.printf("nil\n")
        return err
    }
    p.dump(reflect::value_of(n), n)
    p.printf("\n")
    return err
}

struct Dumper {
    output: io::Writer,
    ptrmap: {Node: integer},
    indent: integer,
    last: byte,
    line: integer,
}

let indent_bytes = ".  " as [byte]

export function (mutable p: &Dumper).write(data: [byte]) -> (integer, Error) {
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
        } else if p.last == '\n' {
            p.line += 1
            (_, err) = fmt::fprintf(p.output, "%6d  ", p.line)
            if err != nil {
                return (n, err)
            }
            {
                let mutable j = p.indent
                while j > 0 {
                    (_, err) = p.output.write(indent_bytes)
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

// WriteError wraps locally caught write errors so we can distinguish
// them from genuine panics which we don't want to return as errors.
struct WriteError {
    err: Error,
}

// Dumper.printf is a convenience wrapper that takes care of print errors.
function (p: &Dumper).printf(format: string, args: [any]...) {
    {
        let (_, err) = fmt::fprintf(p, format, args...)
        if err != nil {
            panic(WriteError { err: err })
        }
    }
}

// Dumper.dump prints the contents of x.
// If x is the reflect.Value of a struct s, where &s
// implements Node, then &s should be passed for n -
// this permits printing of the unexported span and
// comments fields of the embedded isNode field by
// calling the Span() and Comment() instead of using
// reflection.
function (mutable p: &Dumper).dump(x: reflect::Value, mutable n: Node) {
    when x.kind() is {
        reflect::INTERFACE => {
            if x.is_nil() {
                p.printf("nil")
                return
            }
            p.dump(x.elem(), nil)
        }
        reflect::PTR => {
            if x.is_nil() {
                p.printf("nil")
                return
            }
            {
                let (mutable x, ok) = try_as<&Name>(x.interface())
                if ok {
                    p.printf("%s @ %v", x.value, x.expr.node.pos())
                    return
                }
            }
            p.printf("*")
            {
                let (ptr, ok) = try_as<Node>(x.interface())
                if ok {
                    {
                        let (line, exists) = p.ptrmap[ptr]
                        if exists {
                            p.printf("(Node @ %d)", line)
                            return
                        }
                    }
                    p.ptrmap[ptr] = p.line
                    n = ptr
                }
            }
            p.dump(x.elem(), n)
        }
        reflect::SLICE => {
            if x.is_nil() {
                p.printf("nil")
                return
            }
            p.printf("%s (%d entries) {", x.type(), x.len())
            if x.len() > 0 {
                p.indent += 1
                p.printf("\n")
                {
                    let mutable i = 0
                    let n = x.len()
                    while i < n {
                        p.printf("%d: ", i)
                        p.dump(x.index(i), nil)
                        p.printf("\n")
                        i += 1
                    }
                }
                p.indent -= 1
            }
            p.printf("}")
        }
        reflect::STRUCT => {
            let typ = x.type()
            p.printf("%s {", typ)
            p.indent += 1
            let mutable first = true
            if n != nil {
                p.printf("\n")
                first = false
            }
            {
                let mutable i = 0
                let n = typ.num_field()
                while i < n {
                    {
                        let name = typ.field(i).name
                        if is_exported(name) {
                            if first {
                                p.printf("\n")
                                first = false
                            }
                            p.printf("%s: ", name)
                            p.dump(x.field(i), nil)
                            p.printf("\n")
                        }
                    }
                    i += 1
                }
            }
            p.indent -= 1
            p.printf("}")
        }
        _ => {
            {
                let x = x.interface()
                when x is {
                    string as x => {
                        p.printf("%q", x)
                    }
                    _ => {
                        p.printf("%v", x)
                    }
                }
            }
        }
    }
}

function is_exported(name: string) -> boolean {
    let (ch, _) = utf8::decode_rune_in_string(name)
    return unicode::is_upper(ch)
}
