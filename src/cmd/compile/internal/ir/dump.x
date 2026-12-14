// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements textual dumping of arbitrary data structures
// for debugging purposes. The code is customized for Node graphs
// and may be used for an alternative view of the node structure.

// Translated from go1.27.5 src/cmd/compile/internal/ir/dump.go
module ir

import crypto.sha256
import encoding.hex
import fmt
import io
import net.url
import os
import reflect
import regexp
import strings
import sync
import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.src

// dump_any is like FDumpAny but prints to stderr.
export function dump_any(root: any, filter: string, depth: integer) {
    f_dump_any(os::stderr, root, filter, depth)
}

// f_dump_any prints the structure of a rooted data structure
// to w by depth-first traversal of the data structure.
// The filter parameter is a regular expression. If it is
// non-empty, only struct fields whose names match filter
// are printed.
// The depth parameter controls how deep traversal recurses
// before it returns (higher value means greater depth).
// If an empty field filter is given, a good depth default value
// is 4. A negative depth means no depth limit, which may be fine
// for small data structures or if there is a non-empty filter.
// In the output, Node structs are identified by their Op name
// rather than their type; struct fields with zero values or
// non-matching field names are omitted, and "…" means recursion
// depth has been reached or struct fields have been omitted.
export function f_dump_any(w: io::Writer, root: any, mutable filter: string, depth: integer) {
    if root == nil {
        fmt::fprintln(w, "nil")
        return
    }
    if filter == "" {
        filter = ".*"
    }
    let mutable p = Dumper { output: w, fieldrx: regexp::must_compile(filter), ptrmap: ({uintptr: integer})::new(), last: '\n' }
    p.dump(reflect::value_of(root), depth)
    p.printf("\n")
}

// match_ast_dump returns true if the fn matches the value
// of the astdump debug flag.  Fn matches in the following
// cases:
// - astdump == name(fn)
// - astdump == pkgname(fn).name(fn)
// - astdump == afterslash(pkgname(fn)).name(fn)
// - astdump begins with a "~" and what follows "~" is a
// regular expression matching pkgname(fn).name(fn)
// If MatchAstDump returns true, it also prints to os.Stderr
// \nir.Match(<fn>, <astdump>) for <where>\n
export function match_ast_dump(fn: &Func, where: string) -> boolean {
    if base::debug.ast_dump.length() == 0 {
        return false
    }
    return match_for_dump(fn, base::ctxt.pkgpath, where)
}

// match_for_dump is marked noinline to ensure that the exported
// function MatchAstDump IS inlineable and is also small, because
// common case is AstDump is not set.
//go:noinline
function match_for_dump(fn: &Func, pkg_path: string, where: string) -> boolean {
    return match_pkg_fn(pkg_path, func_name(fn), base::debug.ast_dump)
}

// match_pkg_fn returns true if pkg and fnName "match" toMatch.
// "~REGEXP" matches REGEXP against pkgName + "." + fnName
// "aFunc" matches "aFunc" (in any package)
// "aPkg.aFunc" matches "aPkg.aFunc"
// "aPkg/subPkg.aFunc" matches "subPkg.aFunc"
export function match_pkg_fn(pkg_name: string, fn_name: string, to_match: string) -> boolean {
    if to_match[0] == '~' {
        let mutable dbg_re = regexp::must_compile(to_match[1..])
        return dbg_re.match_string(pkg_name + "." + fn_name)
    }
    if fn_name == to_match {
        return true
    }
    let match_pkg_dot_name = function(pkg: string) -> boolean {
        return to_match.length() == pkg.length() + 1 + fn_name.length() and strings::has_prefix(to_match, pkg) and to_match[pkg.length()] == '.' and strings::has_suffix(to_match, fn_name)
    }
    if match_pkg_dot_name(pkg_name) {
        return true
    }
    {
        let l = strings::last_index_byte(pkg_name, '/')
        if l > 0 and match_pkg_dot_name(pkg_name[l + 1..]) {
            return true
        }
    }
    return false
}

// ast_dump appends the ast dump for fn to the ast dump file for fn.
// The generated file name is
// url.PathEscape(PkgFuncName(fn)) + ".ast"
// It also prints
// Writing ast output to <astfilename>\n
// to os.Stderr.
export function ast_dump(fn: &Func, mutable why: string) {
    let err = with_lock_and_file(fn, function(w: io::Writer) {
        f_dump(w, why, fn)
    })
    let comma = strings::index(why, ",")
    if comma > 0 {
        why = why[..<comma]
    }
    dump_node_html(fn, why, fn)
    if err != nil {
        fmt::fprintf(os::stderr, "Dump returned error %v\n", err)
    }
}

let mutable mu: sync::Mutex

let mutable ast_dump_files = ({string: boolean})::new()

function escaped_file_name_inner(fn: &Func, suffix: string) -> string {
    return escaped_file_name(pkg_func_name(fn), suffix)
}

// escaped_file_name constructs a file name from fn and suffix,
// url-path-escaping the function part of the name and replacing it
// with a hash if it is too long.  The suffix is neither escaped
// nor including in the length calculation, so an excessively
// creative suffix will result in problems.
export function escaped_file_name(fn: string, suffix: string) -> string {
    let mutable name = url::path_escape(fn)
    if name.length() > 125 {
        let hash = sha256::sum256(name as [byte])
        name = hex::encode_to_string(hash[..<8])
    }
    return name + suffix
}

// with_lock_and_file manages ast dump files for various function names
// and invokes a dumping function to write output, under a lock.
function with_lock_and_file(fn: &Func, dump: (io::Writer) -> unit) -> Error {
    let mutable err: Error = nil
    let name = escaped_file_name_inner(fn, ".ast")
    mu.lock()
    defer mu.unlock()
    let mutable mode = os::O_APPEND | os::O_RDWR
    if not ast_dump_files[name] {
        ast_dump_files[name] = true
        mode = os::O_CREATE | os::O_TRUNC | os::O_RDWR
        fmt::fprintf(os::stderr, "Writing text ast output for %s to %s\n", pkg_func_name(fn), name)
    }
    let mutable fi: &os::File = nil
    (fi, err) = os::open_file(name, mode, 0o777)
    if err != nil {
        return err
    }
    defer function() {
        err = fi.close()
    }()
    dump(fi)
    return err
}

let mutable html_writers = ({&Func: &HTMLWriter})::new()

let mutable ordered_funcs: [&Func] = []

// dump_node_html dumps the node n to the HTML writer for fn.
// It uses the same phase name as the text dump.
export function dump_node_html(fn: &Func, why: string, n: Node) {
    mu.lock()
    defer mu.unlock()
    let (mutable w, ok) = html_writers[fn]
    if not ok {
        let name = escaped_file_name_inner(fn, ".html")
        w = new_html_writer(name, fn, "")
        html_writers[fn] = w
        ordered_funcs = ordered_funcs.appending(fn)
    }
    w.html_writer_base.write_phase(why, why)
}

// close_html_writers closes the HTML writer for fn, if one exists.
export function close_html_writers() {
    mu.lock()
    defer mu.unlock()
    for fn in ordered_funcs {
        {
            let (mutable w, ok) = html_writers[fn]
            if ok {
                w.html_writer_base.close("Writing html ast output for %s to %s\n", pkg_func_name(w.func), w.html_writer_base.path_field)
                html_writers.remove(fn)
            }
        }
    }
    ordered_funcs = nil
}

struct Dumper {
    output: io::Writer,
    fieldrx: &regexp::Regexp,
    ptrmap: {uintptr: integer},
    lastadr: string,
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

// Dumper.printf is a convenience wrapper.
function (p: &Dumper).printf(format: string, args: [any]...) {
    {
        let (_, err) = fmt::fprintf(p, format, args...)
        if err != nil {
            panic(err)
        }
    }
}

// Dumper.addr returns the (hexadecimal) address string of the object
// represented by x (or "?" if x is not addressable), with the
// common prefix between this and the prior address replaced by
// "0x…" to make it easier to visually match addresses.
function (mutable p: &Dumper).addr(x: reflect::Value) -> string {
    if not x.can_addr() {
        return "?"
    }
    let adr = fmt::sprintf("%p", x.addr().interface())
    let mutable s = adr
    {
        let i = common_prefix_len(p.lastadr, adr)
        if i > 0 {
            s = "0x…" + adr[i..]
        }
    }
    p.lastadr = adr
    return s
}

// Dumper.dump prints the contents of x.
function (mutable p: &Dumper).dump(x: reflect::Value, depth: integer) {
    if depth == 0 {
        p.printf("…")
        return
    }
    {
        let (pos, ok) = try_as<src::XPos>(x.interface())
        if ok {
            p.printf("%s", base::fmt_pos(pos))
            return
        }
    }
    when x.kind() is {
        reflect::STRING => {
            p.printf("%q", x.interface())
        }
        reflect::INTERFACE => {
            if x.is_nil() {
                p.printf("nil")
                return
            }
            p.dump(x.elem(), depth - 1)
        }
        reflect::PTR => {
            if x.is_nil() {
                p.printf("nil")
                return
            }
            p.printf("*")
            let ptr = x.pointer()
            {
                let (line, exists) = p.ptrmap[ptr]
                if exists {
                    p.printf("(@%d)", line)
                    return
                }
            }
            p.ptrmap[ptr] = p.line
            p.dump(x.elem(), depth)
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
                        p.dump(x.index(i), depth - 1)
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
            let mutable is_node = false
            {
                let (n, ok) = try_as<Node>(x.interface())
                if ok {
                    is_node = true
                    p.printf("%s %s {", n.op().string(), p.addr(x))
                } else {
                    p.printf("%s {", typ)
                }
            }
            p.indent += 1
            let mutable first = true
            let mutable omitted = false
            {
                let mutable i = 0
                let n = typ.num_field()
                while i < n {
                    {
                        let name = typ.field(i).name
                        if types::is_exported(name) {
                            if not p.fieldrx.match_string(name) {
                                omitted = true
                                i += 1
                                continue
                            }
                            if is_node and name == "Op" {
                                omitted = true
                                i += 1
                                continue
                            }
                            let x = x.field(i)
                            if x.is_zero() {
                                omitted = true
                                i += 1
                                continue
                            }
                            {
                                let (n, ok) = try_as<Nodes>(x.interface())
                                if ok and n.length() == 0 {
                                    omitted = true
                                    i += 1
                                    continue
                                }
                            }
                            if first {
                                p.printf("\n")
                                first = false
                            }
                            p.printf("%s: ", name)
                            p.dump(x, depth - 1)
                            p.printf("\n")
                        }
                    }
                    i += 1
                }
            }
            if omitted {
                p.printf("…\n")
            }
            p.indent -= 1
            p.printf("}")
        }
        _ => {
            p.printf("%v", x.interface())
        }
    }
}

function common_prefix_len(a: string, b: string) -> integer {
    let mutable i: integer = 0
    while i < a.length() and i < b.length() and a[i] == b[i] {
        i += 1
    }
    return i
}
