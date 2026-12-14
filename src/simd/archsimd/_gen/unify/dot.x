// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/dot.go
module unify

import bytes
import fmt
import html
import io
import os
import os.exec
import strings

const MAX_NODES = 30

struct DotEncoder {
    w: &bytes::Buffer,
    id_gen: integer,
    val_limit: integer,
    idp: IdentPrinter,
}

function new_dot_encoder() -> &DotEncoder {
    return &DotEncoder { w: &bytes::Buffer {} }
}

function (mutable enc: &DotEncoder).clear() {
    enc.w.reset()
    enc.id_gen = 0
}

function (mutable enc: &DotEncoder).write_to(w: io::Writer) {
    fmt::fprintln(w, "digraph {")
    fmt::fprintln(w, "newrank=true;")
    fmt::fprintln(w, "node [shape=box, ordering=out];")
    w.write(enc.w.bytes())
    fmt::fprintln(w, "}")
}

function (mutable enc: &DotEncoder).write_svg(w: io::Writer) -> Error {
    let mutable cmd = exec::command("dot", "-Tsvg")
    let (in, mutable err) = cmd.stdin_pipe()
    if err != nil {
        return err
    }
    let mutable out = bytes::Buffer {}
    cmd.stdout = &out
    cmd.stderr = os::stderr
    {
        let err = cmd.start()
        if err != nil {
            return err
        }
    }
    enc.write_to(in)
    in.close()
    {
        let err = cmd.wait()
        if err != nil {
            return err
        }
    }
    let mutable svg = out.bytes()
    {
        let i = bytes::index(svg, "<svg " as [byte])
        if i >= 0 {
            svg = svg[i..]
        }
    }
    (_, err) = w.write(svg)
    return err
}

function (mutable enc: &DotEncoder).new_id(f: string) -> string {
    let id = fmt::sprintf(f, enc.id_gen)
    enc.id_gen += 1
    return id
}

function (mutable enc: &DotEncoder).node(label: string, sublabel: string) -> string {
    let id = enc.new_id("n%d")
    let mutable l = html::escape_string(label)
    if sublabel != "" {
        l += fmt::sprintf("<BR ALIGN=\"CENTER\"/><FONT POINT-SIZE=\"10\">%s</FONT>", html::escape_string(sublabel))
    }
    fmt::fprintf(enc.w, "%s [label=<%s>];\n", id, l)
    return id
}

function (enc: &DotEncoder).edge(from: string, to: string, label: string, args: [any]...) {
    let l = fmt::sprintf(label, args...)
    fmt::fprintf(enc.w, "%s -> %s [label=%q];\n", from, to, l)
}

function (mutable enc: &DotEncoder).value_subgraph(v: &Value) {
    enc.val_limit = MAX_NODES
    let c_id = enc.new_id("cluster_%d")
    fmt::fprintf(enc.w, "subgraph %s {\n", c_id)
    fmt::fprintf(enc.w, "style=invis;")
    let v_id = enc.value(v)
    fmt::fprintf(enc.w, "}\n")
    (_, _) = (c_id, v_id)
}

function (mutable enc: &DotEncoder).value(v: &Value) -> string {
    if enc.val_limit <= 0 {
        let id = enc.new_id("n%d")
        fmt::fprintf(enc.w, "%s [label=\"...\", shape=triangle];\n", id)
        return id
    }
    enc.val_limit -= 1
    {
        let vd = v.domain
        when vd is {
            _ => {
                panic(fmt::sprintf("unknown domain type %T", vd))
            }
            nil => {
                return enc.node("_|_", "")
            }
            Top => {
                return enc.node("_", "")
            }
            Def as vd => {
                let node = enc.node("Def", "")
                for (k, v) in vd.all() {
                    enc.edge(node, enc.value(v), "%s", k)
                    if enc.val_limit <= 0 {
                        break
                    }
                }
                return node
            }
            Tuple as vd => {
                if vd.repeat == nil {
                    let label = "Tuple"
                    let node = enc.node(label, "")
                    for (i, elt) in vd.vs {
                        enc.edge(node, enc.value(elt), "%d", i)
                        if enc.val_limit <= 0 {
                            break
                        }
                    }
                    return node
                } else {
                    return enc.node("TODO: Repeat", "")
                }
            }
            StringValue as vd => {
                when vd.kind is {
                    STRING_EXACT => {
                        return enc.node(fmt::sprintf("%q", vd.exact_field), "")
                    }
                    STRING_REGEX => {
                        let mutable parts: [string] = nil
                        for re in vd.re {
                            parts = parts.appending(fmt::sprintf("%q", re))
                        }
                        return enc.node(strings::join(parts, "&"), "")
                    }
                }
                panic("bad String kind")
            }
            Var as vd => {
                return enc.node(fmt::sprintf("Var %s", enc.idp.unique(vd.id)), "")
            }
        }
    }
}

function (mutable enc: &DotEncoder).env_subgraph(e: EnvSet) {
    enc.val_limit = MAX_NODES
    let c_id = enc.new_id("cluster_%d")
    fmt::fprintf(enc.w, "subgraph %s {\n", c_id)
    fmt::fprintf(enc.w, "style=invis;")
    let v_id = enc.env(e.root)
    fmt::fprintf(enc.w, "}\n")
    (_, _) = (c_id, v_id)
}

function (mutable enc: &DotEncoder).env(e: &EnvExpr) -> string {
    when e.kind is {
        ENV_ZERO => {
            return enc.node("0", "")
        }
        ENV_UNIT => {
            return enc.node("1", "")
        }
        ENV_BINDING => {
            let node = enc.node(fmt::sprintf("%q :", enc.idp.unique(e.id)), "")
            enc.edge(node, enc.value(e.val), "")
            return node
        }
        ENV_PRODUCT => {
            let node = enc.node("⨯", "")
            for op in e.operands {
                enc.edge(node, enc.env(op), "")
            }
            return node
        }
        ENV_SUM => {
            let node = enc.node("+", "")
            for op in e.operands {
                enc.edge(node, enc.env(op), "")
            }
            return node
        }
        _ => {
            panic("bad kind")
        }
    }
}
