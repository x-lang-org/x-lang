// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/html.go
module noder

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.syntax
import cmd.compile.internal.types2
import crypto.sha256
import encoding.hex
import fmt
import html
import os
import path.filepath
import reflect
import strings
import io

// An HTMLWriter dumps syntax nodes to multicolumn HTML, similar to what the
// ssa backend does for GOSSAFUNC.
export struct HTMLWriter {
    export html_writer_base: ir::HTMLWriterBase,
    export decl: &syntax::FuncDecl,
    pkg: &types2::Package,
    file: &syntax::File,
    info: &types2::Info,
}

export function (self_recv: &HTMLWriter).canon_id(n: any) -> integer {
    return self_recv.html_writer_base.canon_id(n)
}

export function (self_recv: &HTMLWriter).close(format: string, args: any...) {
    self_recv.html_writer_base.close(format, args...)
}

export function (self_recv: &HTMLWriter).fatalf(msg: string, args: any...) {
    self_recv.html_writer_base.fatalf(msg, args...)
}

export function (self_recv: &HTMLWriter).init(out: io::WriteCloser, report_path: string, do_dump: (string) -> () -> unit) {
    self_recv.html_writer_base.init(out, report_path, do_dump)
}

export function (self_recv: &HTMLWriter).path() -> string {
    return self_recv.html_writer_base.path()
}

export function (self_recv: &HTMLWriter).print(s: string) {
    self_recv.html_writer_base.print(s)
}

export function (self_recv: &HTMLWriter).printf(msg: string, v: any...) {
    self_recv.html_writer_base.printf(msg, v...)
}

export function (self_recv: &HTMLWriter).write_multi_title_column(phase: string, titles: [string], class_val: string, write_content: () -> unit) {
    self_recv.html_writer_base.write_multi_title_column(phase, titles, class_val, write_content)
}

export function (self_recv: &HTMLWriter).write_phase(phase: string, title: string) {
    self_recv.html_writer_base.write_phase(phase, title)
}

export function new_html_writer(pkg: &types2::Package, file: &syntax::File, info: &types2::Info, mutable path: string, decl: &syntax::FuncDecl, cfg_mask: string) -> &HTMLWriter {
    path = strings::replace_all(path, "/", filepath::SEPARATOR as string)
    let (out, err) = os::open_file(path, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o644)
    if err != nil {
        panic(err)
    }
    let mutable report_path = path
    if not filepath::is_abs(report_path) {
        let (pwd, err) = os::getwd()
        if err != nil {
            panic(err)
        }
        report_path = filepath::join(pwd, path)
    }
    let mutable h = HTMLWriter { pkg: pkg, file: file, info: info, decl: decl }
    h.html_writer_base.init(out, report_path, h.decl_html)
    h.start()
    return &h
}

function (mutable w: &HTMLWriter).pkg_func_name() -> string {
    let mutable p = w.pkg.path()
    if p == "" {
        p = base::ctxt.pkgpath
    }
    return p + "." + w.decl.name.value
}

function (mutable w: &HTMLWriter).start() {
    if w == nil {
        return
    }
    let esc_name = html::escape_string(w.pkg_func_name())
    w.html_writer_base.print("<!DOCTYPE html>")
    w.html_writer_base.print("<html>")
    w.html_writer_base.printf("<head>\n<meta name=\"generator\" content=\"AST display for %s\">\n<meta http-equiv=\"Content-Type\" content=\"text/html;charset=UTF-8\">\n%s\n%s\n<title>AST display for %s</title>\n</head>", esc_name, ir::CSS, ir::js("checked", "rangefunc"), esc_name)
    w.html_writer_base.print("<body>")
    w.html_writer_base.print("<h1>")
    w.html_writer_base.print(esc_name)
    w.html_writer_base.print("</h1>")
    w.html_writer_base.print("\n<a href=\"#\" onclick=\"toggle_visibility('help');return false;\" id=\"helplink\">help</a>\n<div id=\"help\">\n\n<p>\nClick anywhere on a node (with \"cell\" cursor) to outline a node and all of its subtrees.\n</p>\n<p>\nClick on a name (with \"crosshair\" cursor) to highlight every occurrence of a name.\n(Note that all the name nodes are the same node, so those also all outline together).\n</p>\n<p>\nClick on a file, line, or column (with \"crosshair\" cursor) to highlight positions\nin that file, at that file:line, or at that file:line:column, respectively.<br>Inlined\nlocations are not treated as a single location, but as a sequence of locations that\ncan be independently highlighted.\n</p>\n<p>\nClick on a " + ir::DOWN_ARROW + " to collapse a subtree, or on a " + ir::RIGHT_ARROW + " to expand a subtree.\n</p>\n<p>\nNon-tree attributes, like scope and type lookups, are displayed in italics.  Those may\nalso be clicked to highlight identity relationships within and between phases.\n</p>\n\n</div>\n<label for=\"dark-mode-button\" style=\"margin-left: 15px; cursor: pointer;\">darkmode</label>\n<input type=\"checkbox\" onclick=\"toggleDarkMode();\" id=\"dark-mode-button\" style=\"cursor: pointer\" />\n")
    w.html_writer_base.print("<table>")
    w.html_writer_base.print("<tr>")
}

export function (mutable w: &HTMLWriter).decl_html(phase: string) -> () -> unit {
    return function() {
        w.html_writer_base.print("<pre>")
        w.dump_scope_html(w.pkg.scope(), 1, false)
        w.dump_scope_html(w.info.scopes[w.file], 1, false)
        w.dump_node_html(w.decl, 1, "")
        w.html_writer_base.print("</pre>")
    }
}

function (mutable h: &HTMLWriter).dump_nodes_html(list: [syntax::Node], depth: integer) {
    if list.length() == 0 {
        h.html_writer_base.print(" <nil>")
        return
    }
    for n in list {
        h.dump_node_html(n, depth, "")
    }
}

function is_valid(t: types2::Type) -> boolean {
    return t != nil and types2::unalias(t) != types2::typ[types2::INVALID]
}

const INDENT_STRING = ".  "

function (mutable w: &HTMLWriter).indent(n: integer) {
    w.html_writer_base.print("\n")
    for _ in 0..<n {
        w.html_writer_base.print(INDENT_STRING)
    }
}

// HTMLWriter.indent_for_toggle prints indentation to w.
function (mutable h: &HTMLWriter).indent_for_toggle(depth: integer, has_children: boolean) {
    h.html_writer_base.print("\n")
    if depth == 0 {
        return
    }
    for _ in 0..<depth - 1 {
        h.html_writer_base.print(INDENT_STRING)
    }
    if has_children {
        h.html_writer_base.print(INDENT_STRING[..<INDENT_STRING.length() - 2])
    } else {
        h.html_writer_base.print(INDENT_STRING)
    }
}

// HTMLWriter.dump_scope_html writes a string representation of the scope to w,
// with the scope elements sorted by name.
// The level of indentation is controlled by n >= 0, with
// n == 0 for no indentation.
// If recurse is set, it also writes nested (children) scopes.
function (mutable h: &HTMLWriter).dump_scope_html(mutable s: &types2::Scope, depth: integer, recur: boolean) {
    let has_children = true
    h.indent_for_toggle(depth, has_children)
    if has_children {
        h.html_writer_base.printf("<span class=\"n%d scope\">", h.html_writer_base.canon_id(s))
        defer h.html_writer_base.printf("</span>")
        h.html_writer_base.print("<span class=\"toggle\" onclick=\"toggle_node(this)\">" + ir::DOWN_ARROW + "</span> ")
    }
    h.html_writer_base.printf("scope %s %p", html::escape_string(s.comment()), s)
    if has_children {
        h.html_writer_base.print("<span class=\"node-body\">")
        defer h.html_writer_base.print("</span>")
        for name in s.names() {
            let obj = s.lookup(name)
            h.dump_outline_node_html(depth + 1, "", obj)
        }
        if recur {
            for i in 0..<s.num_children() {
                let c = s.child(i)
                h.dump_scope_html(c, depth + 1, recur)
            }
        }
    }
}

function (mutable h: &HTMLWriter).dump_outline_node_html(depth: integer, pfx: string, obj: fmt::Stringer) {
    h.indent_for_toggle(depth, false)
    h.html_writer_base.printf("<span class=\"n%d outline-node\" style=\"font-style: italic;\">%s%s</span>", h.html_writer_base.canon_id(obj), pfx, html::escape_string(obj.string()))
}

function (mutable h: &HTMLWriter).dump_node_html(n: syntax::Node, depth: integer, prefix: string) {
    let has_children = h.node_has_children(n)
    h.indent_for_toggle(depth, has_children)
    if depth > 40 {
        h.html_writer_base.print("...")
        return
    }
    if n == nil {
        h.html_writer_base.print("NilSyntaxNode")
        return
    }
    h.html_writer_base.printf("<span class=\"n%d outline-node\">", h.html_writer_base.canon_id(n))
    defer h.html_writer_base.printf("</span>")
    if has_children {
        h.html_writer_base.print("<span class=\"toggle\" onclick=\"toggle_node(this)\">" + ir::DOWN_ARROW + "</span> ")
    }
    let op_name = strings::trim_prefix(fmt::sprintf("%T", n), "*syntax.")
    if prefix != "" {
        h.html_writer_base.printf("%s", html::escape_string(prefix))
    }
    {
        let n = n
        when n is {
            &syntax::BasicLit as n => {
                h.html_writer_base.printf("%s-%v", op_name, html::escape_string(n.value))
                h.dump_node_header_html(n)
                return
            }
            &syntax::Name as n => {
                let name = n.value
                let hash = sha256::sum256(name as [byte])
                let sym_id = "sym-" + hex::encode_to_string(hash[..<6])
                h.html_writer_base.printf("%s-<span class=\"%s variable-name\">%s</span>", op_name, sym_id, html::escape_string(name))
                h.dump_node_header_html(n)
                if has_children {
                    h.html_writer_base.print("<span class=\"node-body\">")
                    defer h.html_writer_base.print("</span>")
                    {
                        let obj = h.info.object_of(n)
                        if obj != nil {
                            h.dump_outline_node_html(depth + 1, "objectOf=", obj)
                        }
                    }
                    {
                        let typ = h.info.type_of(n)
                        if is_valid(typ) {
                            h.dump_outline_node_html(depth + 1, "typeOf=", typ)
                        }
                    }
                }
                return
            }
            syntax::Expr as n => {
                h.html_writer_base.printf("%s", op_name)
                h.dump_node_header_html(n)
                if has_children {
                    h.html_writer_base.print("<span class=\"node-body\">")
                    defer h.html_writer_base.print("</span>")
                    {
                        let typ = h.info.type_of(n)
                        if is_valid(typ) {
                            h.dump_outline_node_html(depth + 1, "typeOf=", typ)
                        }
                    }
                }
            }
            _ => {
                h.html_writer_base.printf("%s", op_name)
                h.dump_node_header_html(n)
                if has_children {
                    h.html_writer_base.print("<span class=\"node-body\">")
                    defer h.html_writer_base.print("</span>")
                }
            }
        }
    }
    {
        let mutable s = h.info.scopes[n]
        if s != nil and s.len() > 0 {
            h.dump_scope_html(s, depth + 1, false)
        }
    }
    let v = reflect::value_of(n).elem()
    let t = v.type()
    let nf = t.num_field()
    {
        let mutable i = 0
        while i < nf {
            let tf = t.field(i)
            let vf = v.field(i)
            if tf.pkg_path != "" {
                i += 1
                continue
            }
            when tf.type.kind() is {
                reflect::INTERFACE | reflect::PTR | reflect::SLICE => {
                    if vf.is_nil() {
                        i += 1
                        continue
                    }
                }
            }
            let name = strings::trim_suffix(tf.name, "_")
            when vf.interface() is {
                syntax::Node as val => {
                    if name != "" {
                        h.dump_node_html(val, depth + 1, name + ": ")
                    } else {
                        h.dump_node_html(val, depth + 1, "")
                    }
                }
                _ => {
                    if vf.kind() == reflect::SLICE and vf.type().elem().implements(node_type) {
                        if vf.len() == 0 {
                            i += 1
                            continue
                        }
                        if name != "" {
                            for i in 0..<vf.len() {
                                h.dump_node_html(assert_as<syntax::Node>(vf.index(i).interface()), depth + 1, fmt::sprintf("%s[%d]: ", name, i))
                            }
                        } else {
                            for i in 0..<vf.len() {
                                h.dump_node_html(assert_as<syntax::Node>(vf.index(i).interface()), depth + 1, "")
                            }
                        }
                    }
                }
            }
            i += 1
        }
    }
}

let node_type = reflect::type_for<syntax::Node>()

function (mutable h: &HTMLWriter).node_has_children(n: syntax::Node) -> boolean {
    if n == nil {
        return false
    }
    when n is {
        &syntax::BasicLit => {
            return false
        }
        &syntax::Name as x => {
            return h.info.object_of(x) != nil or is_valid(h.info.type_of(x))
        }
        syntax::Expr as x => {
            if is_valid(h.info.type_of(x)) {
                return true
            }
        }
    }
    let v = reflect::value_of(n).elem()
    let t = reflect::type_of(n).elem()
    let nf = t.num_field()
    {
        let mutable i = 0
        while i < nf {
            let tf = t.field(i)
            let vf = v.field(i)
            if tf.pkg_path != "" {
                i += 1
                continue
            }
            when tf.type.kind() is {
                reflect::INTERFACE | reflect::PTR | reflect::SLICE => {
                    if vf.is_nil() {
                        i += 1
                        continue
                    }
                }
            }
            when vf.interface() is {
                syntax::Node => {
                    return true
                }
                _ => {
                    if vf.kind() == reflect::SLICE and vf.type().elem().implements(node_type) and vf.len() > 0 {
                        return true
                    }
                }
            }
            i += 1
        }
    }
    return false
}

function (mutable h: &HTMLWriter).dump_node_header_html(n: syntax::Node) {
    let v = reflect::value_of(n).elem()
    let t = v.type()
    let nf = t.num_field()
    {
        let mutable i = 0
        while i < nf {
            let tf = t.field(i)
            if tf.pkg_path != "" {
                i += 1
                continue
            }
            let k = tf.type.kind()
            if (reflect::BOOL <= k and k <= reflect::COMPLEX128) or k == reflect::STRING {
                let name = strings::trim_suffix(tf.name, "_")
                if name == "Value" {
                    i += 1
                    continue
                }
                let vf = v.field(i)
                let vfi = vf.interface()
                if vf.is_zero() {
                    i += 1
                    continue
                }
                if vfi == true {
                    h.html_writer_base.printf(" %s", name)
                } else {
                    h.html_writer_base.printf(" %s:%+v", name, html::escape_string(fmt::sprint(vf.interface())))
                }
            }
            i += 1
        }
    }
    if n.pos().is_known() {
        h.html_writer_base.print(" <span class=\"line-number\">")
        let file = n.pos().base().filename()
        if file != "" {
            let hash = sha256::sum256(file as [byte])
            let file_id = "loc-" + hex::encode_to_string(hash[..<6])
            let line_id = fmt::sprintf("%s-L%d", file_id, n.pos().line())
            let col_id = fmt::sprintf("%s-C%d", line_id, n.pos().col())
            h.html_writer_base.printf("<span class=\"%s line-number\">%s</span>:", file_id, html::escape_string(filepath::base(file)))
            h.html_writer_base.printf("<span class=\"%s %s line-number\">%d</span>:", line_id, file_id, n.pos().line())
            h.html_writer_base.printf("<span class=\"%s %s %s line-number\">%d</span>", col_id, line_id, file_id, n.pos().col())
        } else {
            h.html_writer_base.printf("%v", html::escape_string(n.pos().string()))
        }
        h.html_writer_base.print("</span>")
    }
}
