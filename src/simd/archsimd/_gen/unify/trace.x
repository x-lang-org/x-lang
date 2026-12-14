// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/trace.go
module unify

import fmt
import io
import strings
import "gopkg.in/yaml.v3"

// debugDotInHTML, if true, includes dot code for all graphs in the HTML. Useful
// for debugging the dot output itself.
const DEBUG_DOT_IN_HTML = false

export let mutable debug = struct { export unify_log: io::Writer, export html: io::Writer } {}

struct Tracer {
    logw: io::Writer,
    enc: YamlEncoder,
    save_tree: boolean,
    path: [string],
    node: &TraceTree,
    trees: [&TraceTree],
}

struct TraceTree {
    label: string,
    v: &Value,
    w: &Value,
    env_in: EnvSet,
    res: &Value,
    env: EnvSet,
    err: Error,
    parent: &TraceTree,
    children: [&TraceTree],
}

struct TracerExit {
    t: &Tracer,
    len: integer,
    node: &TraceTree,
}

function (mutable t: &Tracer).enter(pat: string, vals: [any]...) -> TracerExit {
    if t == nil {
        return TracerExit {}
    }
    let label = fmt::sprintf(pat, vals...)
    let mutable p: &TraceTree = nil
    if t.save_tree {
        p = t.node
        if p != nil {
            t.node = &TraceTree { label: label, parent: p }
            p.children = p.children.appending(t.node)
        }
    }
    t.path = t.path.appending(label)
    return TracerExit { t: t, len: t.path.length() - 1, node: p }
}

function (mutable t: &Tracer).enter_var(id: &Ident, branch: integer) -> TracerExit {
    if t == nil {
        return TracerExit {}
    }
    return t.enter("Var %s br %d", t.enc.idp.unique(id), branch)
}

function (mutable te: TracerExit).exit() {
    if te.t == nil {
        return
    }
    te.t.path = te.t.path[..<te.len]
    te.t.node = te.node
}

function indentf(prefix: string, pat: string, vals: [any]...) -> string {
    let s = fmt::sprintf(pat, vals...)
    if prefix.length() == 0 {
        return s
    }
    if not strings::contains(s, "\n") {
        return prefix + s
    }
    let mutable indent = prefix
    if strings::trim_left(prefix, " ") != "" {
        indent = strings::repeat(" ", prefix.length())
    }
    return prefix + strings::replace_all(s, "\n", "\n" + indent)
}

function yamlf(prefix: string, node: &Node) -> string {
    let (b, err) = yaml.marshal(node)
    if err != nil {
        return fmt::sprintf("<marshal failed: %s>", err)
    }
    return strings::trim_right(indentf(prefix, "%s", b), " \n")
}

function (t: &Tracer).logf(pat: string, vals: [any]...) {
    if t == nil or t.logw == nil {
        return
    }
    let prefix = fmt::sprintf("[%s] ", strings::join(t.path, "/"))
    let mutable s = indentf(prefix, pat, vals...)
    s = strings::trim_right(s, " \n")
    fmt::fprintf(t.logw, "%s\n", s)
}

function (mutable t: &Tracer).trace_unify(v: &Value, w: &Value, e: EnvSet) {
    if t == nil {
        return
    }
    t.enc.e = e
    t.logf("Unify\n%s\nwith\n%s\nin\n%s", yamlf("  ", t.enc.value(v)), yamlf("  ", t.enc.value(w)), yamlf("  ", t.enc.env(e)))
    t.enc.e = EnvSet {}
    if t.save_tree {
        if t.node == nil {
            t.node = &TraceTree {}
            t.trees = t.trees.appending(t.node)
        }
        (t.node.v, t.node.w, t.node.env_in) = (v, w, e)
    }
}

function (mutable t: &Tracer).trace_done(res: &Value, e: EnvSet, err: Error) {
    if t == nil {
        return
    }
    if err != nil {
        t.logf("==> %s", err)
    } else {
        t.logf("==>\n%s", yamlf("  ", t.enc.closure(Closure { val: res, env: e })))
    }
    if t.save_tree {
        let mutable node = t.node
        if node == nil {
            panic("popped top of trace stack")
        }
        (node.res, node.err) = (res, err)
        node.env = e
    }
}
