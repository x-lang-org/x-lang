// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/html.go
module ir

import bufio
import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.src
import crypto.sha256
import encoding.hex
import fmt
import html
import io
import os
import path.filepath
import reflect
import regexp
import strings

// An HTMLWriter dumps IR to multicolumn HTML, similar to what the
// ssa backend does for GOSSAFUNC.  This is not the format used for
// the ast column in GOSSAFUNC output.
export struct HTMLWriter {
    export html_writer_base: HTMLWriterBase,
    export func: &Func,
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

function (self_recv: &HTMLWriter).flush_phases() {
    self_recv.html_writer_base.flush_phases()
}

function (self_recv: &HTMLWriter).indent(n: integer) {
    self_recv.html_writer_base.indent(n)
}

function (self_recv: &HTMLWriter).indent_for_toggle(depth: integer, has_children: boolean) {
    self_recv.html_writer_base.indent_for_toggle(depth, has_children)
}

export struct HTMLWriterBase {
    w: &BufferedWriterCloser,
    canon_id_map: {any: integer},
    prev_canon_id: integer,
    path_field: string,
    prev_hash: [byte],
    pending_phases: [string],
    pending_titles: [string],
    do_dump: (string) -> () -> unit,
}

export function (mutable h: &HTMLWriterBase).init(out: io::WriteCloser, report_path: string, do_dump: (string) -> () -> unit) {
    h.w = new_buffered_writer_closer(out)
    h.canon_id_map = ({any: integer})::new()
    h.path_field = report_path
    h.do_dump = do_dump
}

// BufferedWriterCloser is here to help avoid pre-buffering the whole
// rendered HTML in memory, which can cause problems for large inputs.
export struct BufferedWriterCloser {
    file: io::Closer,
    w: &bufio::Writer,
}

export function (mutable b: &BufferedWriterCloser).write(p: [byte]) -> (integer, Error) {
    return b.w.write(p)
}

export function (mutable b: &BufferedWriterCloser).close() -> Error {
    b.w.flush()
    b.w = nil
    return b.file.close()
}

export function new_buffered_writer_closer(f: io::WriteCloser) -> &BufferedWriterCloser {
    return &BufferedWriterCloser { file: f, w: bufio::new_writer(f) }
}

export function new_html_writer(mutable path: string, f: &Func, cfg_mask: string) -> &HTMLWriter {
    path = strings::replace_all(path, "/", filepath::SEPARATOR as string)
    let (out, err) = os::open_file(path, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o644)
    if err != nil {
        base::fatalf("%v", err)
    }
    let mutable report_path = path
    if not filepath::is_abs(report_path) {
        let (pwd, err) = os::getwd()
        if err != nil {
            base::fatalf("%v", err)
        }
        report_path = filepath::join(pwd, path)
    }
    let mutable h = HTMLWriter { func: f }
    h.html_writer_base.init(out, report_path, h.func_html)
    h.start()
    return &h
}

export function (h: &HTMLWriterBase).path() -> string {
    return h.path_field
}

// HTMLWriterBase.canon_id assigns indices to nodes based on pointer identity.
// this helps ensure that output html files don't gratuitously
// differ from run to run.
export function (mutable h: &HTMLWriterBase).canon_id(n: any) -> integer {
    {
        let id = h.canon_id_map[n]
        if id > 0 {
            return id
        }
    }
    h.prev_canon_id += 1
    h.canon_id_map[n] = h.prev_canon_id
    return h.prev_canon_id
}

// HTMLWriterBase.fatalf reports an error and exits.
export function (w: &HTMLWriterBase).fatalf(msg: string, args: [any]...) {
    base::fatalf_at(src::no_x_pos, msg, args...)
}

export const RIGHT_ARROW = "►"

export const DOWN_ARROW = "▼"

function (mutable w: &HTMLWriter).start() {
    if w == nil {
        return
    }
    let esc_name = html::escape_string(pkg_func_name(w.func))
    w.html_writer_base.print("<!DOCTYPE html>")
    w.html_writer_base.print("<html>")
    w.html_writer_base.printf("<head>\n<meta name=\"generator\" content=\"AST display for %s\">\n<meta http-equiv=\"Content-Type\" content=\"text/html;charset=UTF-8\">\n%s\n%s\n<title>AST display for %s</title>\n</head>", esc_name, CSS, js("bloop", "loopvar", "escape", "slice", "walk"), esc_name)
    w.html_writer_base.print("<body>")
    w.html_writer_base.print("<h1>")
    w.html_writer_base.print(html::escape_string(w.func.sym().name))
    w.html_writer_base.print("</h1>")
    w.html_writer_base.print("\n<a href=\"#\" onclick=\"toggle_visibility('help');return false;\" id=\"helplink\">help</a>\n<div id=\"help\">\n\n<p>\nClick anywhere on a node (with \"cell\" cursor) to outline a node and all of its subtrees.\n</p>\n<p>\nClick on a name (with \"crosshair\" cursor) to highlight every occurrence of a name.\n(Note that all the name nodes are the same node, so those also all outline together).\n</p>\n<p>\nClick on a file, line, or column (with \"crosshair\" cursor) to highlight positions\nin that file, at that file:line, or at that file:line:column, respectively.<br>Inlined\nlocations are not treated as a single location, but as a sequence of locations that\ncan be independently highlighted.\n</p>\n<p>\nClick on a " + DOWN_ARROW + " to collapse a subtree, or on a " + RIGHT_ARROW + " to expand a subtree.\n</p>\n\n\n</div>\n<label for=\"dark-mode-button\" style=\"margin-left: 15px; cursor: pointer;\">darkmode</label>\n<input type=\"checkbox\" onclick=\"toggleDarkMode();\" id=\"dark-mode-button\" style=\"cursor: pointer\" />\n")
    w.html_writer_base.print("<table>")
    w.html_writer_base.print("<tr>")
}

export function (mutable w: &HTMLWriterBase).close(format: string, args: [any]...) {
    if w == nil {
        return
    }
    w.print("</tr>")
    w.print("</table>")
    w.print("</body>")
    w.print("</html>\n")
    w.w.close()
    fmt::fprintf(os::stderr, format, args...)
}

// HTMLWriterBase.write_phase writes f in a column headed by title.
// phase is used for collapsing columns and should be unique across the table.
export function (mutable w: &HTMLWriterBase).write_phase(phase: string, title: string) {
    if w == nil {
        return
    }
    w.pending_phases = w.pending_phases.appending(phase)
    w.pending_titles = w.pending_titles.appending(title)
    w.flush_phases()
}

// HTMLWriterBase.flush_phases collects any pending phases and titles, writes them to the html, and resets the pending slices.
function (mutable w: &HTMLWriterBase).flush_phases() {
    let phase_len = w.pending_phases.length()
    if phase_len == 0 {
        return
    }
    let phases = strings::join(w.pending_phases, "  +  ")
    w.write_multi_title_column(phases, w.pending_titles, "allow-x-scroll", w.do_dump(w.pending_phases[phase_len - 1]))
    w.pending_phases = w.pending_phases[..<0]
    w.pending_titles = w.pending_titles[..<0]
}

export function (mutable w: &HTMLWriterBase).write_multi_title_column(phase: string, titles: [string], class_val: string, write_content: () -> unit) {
    if w == nil {
        return
    }
    let id = strings::replace_all(phase, " ", "-")
    w.printf("<td id=\"%v-col\" class=\"collapsed\"><div>%v</div></td>", id, phase)
    if class_val == "" {
        w.printf("<td id=\"%v-exp\">", id)
    } else {
        w.printf("<td id=\"%v-exp\" class=\"%v\">", id, class_val)
    }
    for title in titles {
        w.print("<h2>" + title + "</h2>")
    }
    write_content()
    w.print("<div class=\"resizer\"></div>")
    w.print("</td>\n")
}

export function (mutable w: &HTMLWriterBase).printf(msg: string, v: [any]...) {
    {
        let (_, err) = fmt::fprintf(w.w, msg, v...)
        if err != nil {
            w.fatalf("%v", err)
        }
    }
}

export function (mutable w: &HTMLWriterBase).print(s: string) {
    {
        let (_, err) = fmt::fprint(w.w, s)
        if err != nil {
            w.fatalf("%v", err)
        }
    }
}

function (w: &HTMLWriterBase).indent(n: integer) {
    indent(w.w, n)
}

export function (mutable w: &HTMLWriter).func_html(phase: string) -> () -> unit {
    return function() {
        w.html_writer_base.print("<pre>")
        w.dump_nodes_html(w.func.body, 1)
        w.html_writer_base.print("</pre>")
    }
}

function (mutable h: &HTMLWriter).dump_nodes_html(list: Nodes, depth: integer) {
    if list.length() == 0 {
        h.html_writer_base.print(" <nil>")
        return
    }
    for n in list {
        h.dump_node_html(n, depth)
    }
}

const INDENT_STRING = ".   "

// indent prints indentation to w.
function (mutable h: &HTMLWriterBase).indent_for_toggle(depth: integer, has_children: boolean) {
    h.print("\n")
    if depth == 0 {
        return
    }
    {
        let mutable i = 0
        while i < depth - 1 {
            h.print(INDENT_STRING)
            i += 1
        }
    }
    if has_children {
        h.print(INDENT_STRING[..<INDENT_STRING.length() - 2])
    } else {
        h.print(INDENT_STRING)
    }
}

function (mutable h: &HTMLWriter).dump_node_html(n: Node, depth: integer) {
    let has_children = node_has_children(n)
    h.html_writer_base.indent_for_toggle(depth, has_children)
    if depth > 40 {
        h.html_writer_base.print("...")
        return
    }
    if n == nil {
        h.html_writer_base.print("NilIrNode")
        return
    }
    h.html_writer_base.printf("<span class=\"n%d outline-node\">", h.html_writer_base.canon_id(n))
    defer h.html_writer_base.printf("</span>")
    if has_children {
        h.html_writer_base.print("<span class=\"toggle\" onclick=\"toggle_node(this)\">" + DOWN_ARROW + "</span> ")
    }
    if n.init().length() != 0 {
        h.html_writer_base.print("<span class=\"node-body\">")
        h.html_writer_base.printf("%+v-init", n.op())
        h.dump_nodes_html(n.init(), depth + 1)
        h.html_writer_base.indent(depth)
        h.html_writer_base.print("</span>")
    }
    when n.op() is {
        OLITERAL => {
            h.html_writer_base.printf("%+v-%v", n.op(), html::escape_string(fmt::sprintf("%v", n.val())))
            h.dump_node_header_html(n)
            return
        }
        ONAME | ONONAME => {
            if n.sym() != nil {
                let name = fmt::sprintf("%v", n.sym())
                let hash = sha256::sum256(name as [byte])
                let sym_id = "sym-" + hex::encode_to_string(hash[..<6])
                h.html_writer_base.printf("%+v-<span class=\"%s variable-name\">%+v</span>", n.op(), sym_id, html::escape_string(name))
            } else {
                h.html_writer_base.printf("%+v", n.op())
            }
            h.dump_node_header_html(n)
            return
        }
        OLINKSYMOFFSET => {
            let mutable n = assert_as<&LinksymOffsetExpr>(n)
            h.html_writer_base.printf("%+v-%v", n.mini_expr.mini_node.op(), html::escape_string(fmt::sprintf("%v", n.linksym)))
            if n.offset_ != 0 {
                h.html_writer_base.printf("%+v", n.offset_)
            }
            h.dump_node_header_html(n)
        }
        OASOP => {
            let mutable n = assert_as<&AssignOpStmt>(n)
            h.html_writer_base.printf("%+v-%+v", n.mini_stmt.mini_node.op(), n.as_op)
            h.dump_node_header_html(n)
        }
        OTYPE => {
            h.html_writer_base.printf("%+v %+v", n.op(), html::escape_string(fmt::sprintf("%v", n.sym())))
            h.dump_node_header_html(n)
            return
        }
        OCLOSURE => {
            h.html_writer_base.printf("%+v", n.op())
            h.dump_node_header_html(n)
        }
        ODCLFUNC => {
            let mutable n = assert_as<&Func>(n)
            h.html_writer_base.printf("%+v", n.mini_node.op())
            h.dump_node_header_html(n)
            if has_children {
                h.html_writer_base.print("<span class=\"node-body\">")
                defer h.html_writer_base.print("</span>")
            }
            let fn = n
            if fn.dcl.length() > 0 {
                h.html_writer_base.indent(depth)
                h.html_writer_base.printf("%+v-Dcl", n.mini_node.op())
                for dcl in n.dcl {
                    h.dump_node_html(dcl, depth + 1)
                }
            }
            if fn.closure_vars.length() > 0 {
                h.html_writer_base.indent(depth)
                h.html_writer_base.printf("%+v-ClosureVars", n.mini_node.op())
                for cv in fn.closure_vars {
                    h.dump_node_html(cv, depth + 1)
                }
            }
            if fn.body.length() > 0 {
                h.html_writer_base.indent(depth)
                h.html_writer_base.printf("%+v-body", n.mini_node.op())
                h.dump_nodes_html(fn.body, depth + 1)
            }
            return
        }
        _ => {
            h.html_writer_base.printf("%+v", n.op())
            h.dump_node_header_html(n)
        }
    }
    if has_children {
        h.html_writer_base.print("<span class=\"node-body\">")
        defer h.html_writer_base.print("</span>")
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
            let mutable name = strings::trim_suffix(tf.name, "_")
            when name is {
                "X" | "Y" | "Index" | "Chan" | "Value" | "Call" => {
                    name = ""
                }
            }
            when vf.interface() is {
                Node as val => {
                    if name != "" {
                        h.html_writer_base.indent(depth)
                        h.html_writer_base.printf("%+v-%s", n.op(), name)
                    }
                    h.dump_node_html(val, depth + 1)
                }
                Nodes as val => {
                    if val.length() == 0 {
                        i += 1
                        continue
                    }
                    if name != "" {
                        h.html_writer_base.indent(depth)
                        h.html_writer_base.printf("%+v-%s", n.op(), name)
                    }
                    h.dump_nodes_html(val, depth + 1)
                }
                _ => {
                    if vf.kind() == reflect::SLICE and vf.type().elem().implements(node_type) {
                        if vf.len() == 0 {
                            i += 1
                            continue
                        }
                        if name != "" {
                            h.html_writer_base.indent(depth)
                            h.html_writer_base.printf("%+v-%s", n.op(), name)
                        }
                        {
                            let mutable i = 0
                            let n = vf.len()
                            while i < n {
                                h.dump_node_html(assert_as<Node>(vf.index(i).interface()), depth + 1)
                                i += 1
                            }
                        }
                    }
                }
            }
            i += 1
        }
    }
}

function node_has_children(n: Node) -> boolean {
    if n == nil {
        return false
    }
    if n.init().length() != 0 {
        return true
    }
    when n.op() is {
        OLITERAL | ONAME | ONONAME | OTYPE => {
            return false
        }
        ODCLFUNC => {
            let n = assert_as<&Func>(n)
            return n.dcl.length() > 0 or n.closure_vars.length() > 0 or n.body.length() > 0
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
                Node => {
                    return true
                }
                Nodes as val => {
                    if val.length() > 0 {
                        return true
                    }
                }
                _ => {
                    if vf.kind() == reflect::SLICE and vf.type().elem().implements(node_type) {
                        if vf.len() > 0 {
                            return true
                        }
                    }
                }
            }
            i += 1
        }
    }
    return false
}

function (mutable h: &HTMLWriter).dump_node_header_html(n: Node) {
    if base::debug.dump_ptrs != 0 {
        h.html_writer_base.printf(" p(%p)", n)
    }
    if base::debug.dump_ptrs != 0 and n.name() != nil and n.name().defn != nil {
        h.html_writer_base.printf(" defn(%p)", n.name().defn)
    }
    if base::debug.dump_ptrs != 0 and n.name() != nil and n.name().curfn != nil {
        h.html_writer_base.printf(" curfn(%p)", n.name().curfn)
    }
    if base::debug.dump_ptrs != 0 and n.name() != nil and n.name().outer != nil {
        h.html_writer_base.printf(" outer(%p)", n.name().outer)
    }
    if esc_fmt != nil {
        {
            let esc = esc_fmt(n)
            if esc != "" {
                h.html_writer_base.printf(" %s", html::escape_string(esc))
            }
        }
    }
    if n.sym() != nil and n.op() != ONAME and n.op() != ONONAME and n.op() != OTYPE {
        h.html_writer_base.printf(" %+v", html::escape_string(fmt::sprintf("%v", n.sym())))
    }
    let mutable v = reflect::value_of(n).elem()
    let mutable t = v.type()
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
            if reflect::BOOL <= k and k <= reflect::COMPLEX128 {
                let name = strings::trim_suffix(tf.name, "_")
                let vf = v.field(i)
                let vfi = vf.interface()
                if (name == "Offset" and vfi == types::BADWIDTH) or (name != "Offset" and vf.is_zero()) {
                    i += 1
                    continue
                }
                if vfi == true {
                    h.html_writer_base.printf(" %s", name)
                } else {
                    h.html_writer_base.printf(" %s:%+v", name, html::escape_string(fmt::sprintf("%v", vf.interface())))
                }
            }
            i += 1
        }
    }
    v = reflect::value_of(n)
    t = v.type()
    let nm = t.num_method()
    {
        let mutable i = 0
        while i < nm {
            let tm = t.method(i)
            if tm.pkg_path != "" {
                i += 1
                continue
            }
            let m = v.method(i)
            let mt = m.type()
            if mt.num_in() == 0 and mt.num_out() == 1 and mt.out(0).kind() == reflect::BOOL {
                function() {
                    defer function() {
                        recover()
                    }()
                    if m.call(nil)[0].bool() {
                        let name = strings::trim_suffix(tm.name, "_")
                        h.html_writer_base.printf(" %s", name)
                    }
                }()
            }
            i += 1
        }
    }
    if n.op() == OCLOSURE {
        let n = assert_as<&ClosureExpr>(n)
        {
            let mutable fn = n.func
            if fn != nil and fn.nname.sym() != nil {
                h.html_writer_base.printf(" fnName(%+v)", html::escape_string(fmt::sprintf("%v", fn.nname.sym())))
            }
        }
    }
    if n.type() != nil {
        if n.op() == OTYPE {
            h.html_writer_base.printf(" type")
        }
        h.html_writer_base.printf(" %+v", html::escape_string(fmt::sprintf("%v", n.type())))
    }
    if n.typecheck() != 0 {
        h.html_writer_base.printf(" tc(%d)", n.typecheck())
    }
    if n.pos().is_known() {
        h.html_writer_base.print(" <span class=\"line-number\">")
        when n.pos().lico.is_stmt() is {
            src::POS_NOT_STMT => {
                h.html_writer_base.print("_")
            }
            src::POS_IS_STMT => {
                h.html_writer_base.print("+")
            }
        }
        let mutable sep = ""
        base::ctxt.all_pos(n.pos(), function(pos: src::Pos) {
            h.html_writer_base.print(sep)
            sep = " "
            let file = pos.filename()
            let hash = sha256::sum256(file as [byte])
            let file_id = "loc-" + hex::encode_to_string(hash[..<6])
            let line_id = fmt::sprintf("%s-L%d", file_id, pos.lico.line())
            let col_id = fmt::sprintf("%s-C%d", line_id, pos.lico.col())
            h.html_writer_base.printf("<span class=\"%s line-number\">%s</span>:", file_id, html::escape_string(filepath::base(file)))
            h.html_writer_base.printf("<span class=\"%s %s line-number\">%d</span>:", line_id, file_id, pos.lico.line())
            h.html_writer_base.printf("<span class=\"%s %s %s line-number\">%d</span>", col_id, line_id, file_id, pos.lico.col())
        })
        h.html_writer_base.print("</span>")
    }
}

export const CSS = "<style>\n\nbody {\n    font-size: 14px;\n    font-family: Arial, sans-serif;\n}\n\nh1 {\n    font-size: 18px;\n    display: inline-block;\n    margin: 0 1em .5em 0;\n}\n\n#helplink {\n    display: inline-block;\n}\n\n#help {\n    display: none;\n}\n\ntable {\n    border: 1px solid black;\n    table-layout: fixed;\n    width: 300px;\n}\n\nth, td {\n    border: 1px solid black;\n    overflow: hidden;\n    width: 400px;\n    vertical-align: top;\n    padding: 5px;\n    position: relative;\n}\n\n.resizer {\n    display: inline-block;\n    background: transparent;\n    width: 10px;\n    height: 100%;\n    position: absolute;\n    right: 0;\n    top: 0;\n    cursor: col-resize;\n    z-index: 100;\n}\n\ntd > h2 {\n    cursor: pointer;\n    font-size: 120%;\n    margin: 5px 0px 5px 0px;\n}\n\ntd.collapsed {\n    font-size: 12px;\n    width: 12px;\n    border: 1px solid white;\n    padding: 2px;\n    cursor: pointer;\n    background: #fafafa;\n}\n\ntd.collapsed div {\n    text-align: right;\n    transform: rotate(180deg);\n    writing-mode: vertical-lr;\n    white-space: pre;\n}\n\npre {\n    font-family: Menlo, monospace;\n    font-size: 12px;\n}\n\npre {\n    -moz-tab-size: 4;\n    -o-tab-size:   4;\n    tab-size:      4;\n}\n\n.allow-x-scroll {\n    overflow-x: scroll;\n}\n\n.outline-node {\n    cursor: cell;\n}\n\n.variable-name {\n    cursor: crosshair;\n}\n\n.line-number {\n    font-size: 11px;\n    cursor: crosshair;\n}\n\nbody.darkmode {\n    background-color: rgb(21, 21, 21);\n    color: rgb(230, 255, 255);\n    opacity: 100%;\n}\n\ntd.darkmode {\n    background-color: rgb(21, 21, 21);\n    border: 1px solid gray;\n}\n\nbody.darkmode table, th {\n    border: 1px solid gray;\n}\n\nbody.darkmode text {\n    fill: white;\n}\n\n.highlight-aquamarine     { background-color: aquamarine; color: black; }\n.highlight-coral          { background-color: coral; color: black; }\n.highlight-lightpink      { background-color: lightpink; color: black; }\n.highlight-lightsteelblue { background-color: lightsteelblue; color: black; }\n.highlight-palegreen      { background-color: palegreen; color: black; }\n.highlight-skyblue        { background-color: skyblue; color: black; }\n.highlight-lightgray      { background-color: lightgray; color: black; }\n.highlight-yellow         { background-color: yellow; color: black; }\n.highlight-lime           { background-color: lime; color: black; }\n.highlight-khaki          { background-color: khaki; color: black; }\n.highlight-aqua           { background-color: aqua; color: black; }\n.highlight-salmon         { background-color: salmon; color: black; }\n\n\n.outline-blue           { outline: #2893ff solid 2px; }\n.outline-red            { outline: red solid 2px; }\n.outline-blueviolet     { outline: blueviolet solid 2px; }\n.outline-darkolivegreen { outline: darkolivegreen solid 2px; }\n.outline-fuchsia        { outline: fuchsia solid 2px; }\n.outline-sienna         { outline: sienna solid 2px; }\n.outline-gold           { outline: gold solid 2px; }\n.outline-orangered      { outline: orangered solid 2px; }\n.outline-teal           { outline: teal solid 2px; }\n.outline-maroon         { outline: maroon solid 2px; }\n.outline-black          { outline: black solid 2px; }\n\n/* Capture alternative for outline-black and ellipse.outline-black when in dark mode */\nbody.darkmode .outline-black        { outline: gray solid 2px; }\n\n.toggle {\n    cursor: pointer;\n    display: inline-block;\n    text-align: center;\n    user-select: none;\n    font-size: 12px; // hand-tweaked\n}\n\n</style>\n"

// safe_phase_name_string is a very conservative limit on phase names
// that can safely be encoded as JavaScript strings by wrapping with
// double-quotes.
let mutable safe_phase_name_string = regexp::must_compile("^[a-zA-Z0-9_ .]+$")

export function js(opened: [string]...) -> string {
    let mutable middle = strings::Builder {}
    for s in opened {
        if not safe_phase_name_string.match_string(s) {
            continue
        }
        middle.write_string("\t\"")
        middle.write_string(s)
        middle.write_string("\",\n")
    }
    return JS1 + middle.string() + JS2
}

export const JS1 = "<script type=\"text/javascript\">\n\n// Contains phase names which are expanded by default. Other columns are collapsed.\nlet expandedDefault = [\n"

export const JS2 = "];\nif (history.state === null) {\n    history.pushState({expandedDefault}, \"\", location.href);\n}\n\n// ordered list of all available highlight colors\nvar highlights = [\n    \"highlight-aquamarine\",\n    \"highlight-coral\",\n    \"highlight-lightpink\",\n    \"highlight-lightsteelblue\",\n    \"highlight-palegreen\",\n    \"highlight-skyblue\",\n    \"highlight-lightgray\",\n    \"highlight-yellow\",\n    \"highlight-lime\",\n    \"highlight-khaki\",\n    \"highlight-aqua\",\n    \"highlight-salmon\"\n];\n\n// state: which value is highlighted this color?\nvar highlighted = {};\nfor (var i = 0; i < highlights.length; i++) {\n    highlighted[highlights[i]] = \"\";\n}\n\n// ordered list of all available outline colors\nvar outlines = [\n    \"outline-blue\",\n    \"outline-red\",\n    \"outline-blueviolet\",\n    \"outline-darkolivegreen\",\n    \"outline-fuchsia\",\n    \"outline-sienna\",\n    \"outline-gold\",\n    \"outline-orangered\",\n    \"outline-teal\",\n    \"outline-maroon\",\n    \"outline-black\"\n];\n\n// state: which value is outlined this color?\nvar outlined = {};\nfor (var i = 0; i < outlines.length; i++) {\n    outlined[outlines[i]] = \"\";\n}\n\nwindow.onload = function() {\n    if (history.state !== null) {\n        expandedDefault = history.state.expandedDefault;\n    }\n    if (window.matchMedia && window.matchMedia(\"(prefers-color-scheme: dark)\").matches) {\n        toggleDarkMode();\n        document.getElementById(\"dark-mode-button\").checked = true;\n    }\n\n    var irElemClicked = function(elem, event, selections, selected) {\n        event.stopPropagation();\n\n        // find all values with the same name\n        var c = elem.classList.item(0);\n        var x = document.getElementsByClassName(c);\n\n        // if selected, remove selections from all of them\n        // otherwise, attempt to add\n\n        var remove = \"\";\n        for (var i = 0; i < selections.length; i++) {\n            var color = selections[i];\n            if (selected[color] == c) {\n                remove = color;\n                break;\n            }\n        }\n\n        if (remove != \"\") {\n            for (var i = 0; i < x.length; i++) {\n                x[i].classList.remove(remove);\n            }\n            selected[remove] = \"\";\n            return;\n        }\n\n        // we're adding a selection\n        // find first available color\n        var avail = \"\";\n        for (var i = 0; i < selections.length; i++) {\n            var color = selections[i];\n            if (selected[color] == \"\") {\n                avail = color;\n                break;\n            }\n        }\n        if (avail == \"\") {\n            alert(\"out of selection colors; go add more\");\n            return;\n        }\n\n        // set that as the selection\n        for (var i = 0; i < x.length; i++) {\n            x[i].classList.add(avail);\n        }\n        selected[avail] = c;\n    };\n\n    var irValueClicked = function(event) {\n        irElemClicked(this, event, highlights, highlighted);\n    };\n\n    var irTreeClicked = function(event) {\n        irElemClicked(this, event, outlines, outlined);\n    };\n\n    var irValues = document.getElementsByClassName(\"outline-node\");\n    for (var i = 0; i < irValues.length; i++) {\n        irValues[i].addEventListener('click', irTreeClicked);\n    }\n\n    var lines = document.getElementsByClassName(\"line-number\");\n    for (var i = 0; i < lines.length; i++) {\n        lines[i].addEventListener('click', irValueClicked);\n    }\n\n    var variableNames = document.getElementsByClassName(\"variable-name\");\n    for (var i = 0; i < variableNames.length; i++) {\n        variableNames[i].addEventListener('click', irValueClicked);\n    }\n\n    function toggler(phase) {\n        return function() {\n            toggle_cell(phase+'-col');\n            toggle_cell(phase+'-exp');\n            const i = expandedDefault.indexOf(phase);\n            if (i !== -1) {\n                expandedDefault.splice(i, 1);\n            } else {\n                expandedDefault.push(phase);\n            }\n            history.pushState({expandedDefault}, \"\", location.href);\n        };\n    }\n\n    function toggle_cell(id) {\n        var e = document.getElementById(id);\n        if (e.style.display == 'table-cell') {\n            e.style.display = 'none';\n        } else {\n            e.style.display = 'table-cell';\n        }\n    }\n\n    // Go through all columns and collapse needed phases.\n    const td = document.getElementsByTagName(\"td\");\n    for (let i = 0; i < td.length; i++) {\n        const id = td[i].id;\n        const phase = id.substr(0, id.length-4);\n        let show = expandedDefault.indexOf(phase) !== -1\n\n        // If show == false, check to see if this is a combined column (multiple phases).\n        // If combined, check each of the phases to see if they are in our expandedDefaults.\n        // If any are found, that entire combined column gets shown.\n        if (!show) {\n            const combined = phase.split('--+--');\n            const len = combined.length;\n            if (len > 1) {\n                for (let i = 0; i < len; i++) {\n                    const num = expandedDefault.indexOf(combined[i]);\n                    if (num !== -1) {\n                        expandedDefault.splice(num, 1);\n                        if (expandedDefault.indexOf(phase) === -1) {\n                            expandedDefault.push(phase);\n                            show = true;\n                        }\n                    }\n                }\n            }\n        }\n        if (id.endsWith(\"-exp\")) {\n            const h2Els = td[i].getElementsByTagName(\"h2\");\n            const len = h2Els.length;\n            if (len > 0) {\n                for (let i = 0; i < len; i++) {\n                    h2Els[i].addEventListener('click', toggler(phase));\n                }\n            }\n        } else {\n            td[i].addEventListener('click', toggler(phase));\n        }\n        if (id.endsWith(\"-col\") && show || id.endsWith(\"-exp\") && !show) {\n            td[i].style.display = 'none';\n            continue;\n        }\n        td[i].style.display = 'table-cell';\n    }\n\n    var resizers = document.getElementsByClassName(\"resizer\");\n    for (var i = 0; i < resizers.length; i++) {\n        var resizer = resizers[i];\n        resizer.addEventListener('mousedown', initDrag, false);\n    }\n};\n\nvar startX, startWidth, resizableCol;\n\nfunction initDrag(e) {\n    resizableCol = this.parentElement;\n    startX = e.clientX;\n    startWidth = parseInt(document.defaultView.getComputedStyle(resizableCol).width, 10);\n    document.documentElement.addEventListener('mousemove', doDrag, false);\n    document.documentElement.addEventListener('mouseup', stopDrag, false);\n}\n\nfunction doDrag(e) {\n    resizableCol.style.width = (startWidth + e.clientX - startX) + 'px';\n}\n\nfunction stopDrag(e) {\n    document.documentElement.removeEventListener('mousemove', doDrag, false);\n    document.documentElement.removeEventListener('mouseup', stopDrag, false);\n}\n\nfunction toggle_visibility(id) {\n    var e = document.getElementById(id);\n    if (e.style.display == 'block') {\n        e.style.display = 'none';\n    } else {\n        e.style.display = 'block';\n    }\n}\n\nfunction toggleDarkMode() {\n    document.body.classList.toggle('darkmode');\n\n    // Collect all of the \"collapsed\" elements and apply dark mode on each collapsed column\n    const collapsedEls = document.getElementsByClassName('collapsed');\n    const len = collapsedEls.length;\n\n    for (let i = 0; i < len; i++) {\n        collapsedEls[i].classList.toggle('darkmode');\n    }\n}\n\nfunction toggle_node(e) {\n    event.stopPropagation();\n    var parent = e.parentNode;\n    var children = parent.children;\n    for (var i = 0; i < children.length; i++) {\n        if (children[i].classList.contains(\"node-body\")) {\n            if (children[i].style.display == \"none\") {\n                children[i].style.display = \"\";\n            } else {\n                children[i].style.display = \"none\";\n            }\n        }\n    }\n    if (e.innerText == \"" + RIGHT_ARROW + "\") {\n        e.innerText = \"" + DOWN_ARROW + "\";\n    } else {\n        e.innerText = \"" + RIGHT_ARROW + "\";\n    }\n}\n\n</script>\n"
