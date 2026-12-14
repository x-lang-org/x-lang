// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/doc/pkg.go
module doc

import bufio
import bytes
import fmt
import go.ast
import go.doc
import go.format
import go.parser
import go.printer
import go.token
import io
import io.fs
import log
import path.filepath
import strings
import unicode
import unicode.utf8
import cmd.go.internal.cfg
import cmd.go.internal.load

const PUNCHED_CARD_WIDTH = 80

const INDENT = "    "

export struct Package {
    writer: io::Writer,
    name: string,
    user_path: string,
    pkg: &ast::Package,
    file: &ast::File,
    doc: &doc::Package,
    build: &load::Package,
    typed_value: {&doc::Value: boolean},
    constructor: {&doc::Func: boolean},
    fs: &token::FileSet,
    buf: PkgBuffer,
}

export function (mutable pkg: &Package).to_text(w: io::Writer, text: string, prefix: string, code_prefix: string) {
    let d = pkg.doc.parser().parse(text)
    let mutable pr = pkg.doc.printer()
    pr.text_prefix = prefix
    pr.text_code_prefix = code_prefix
    w.write(pr.text(d))
}

// PkgBuffer is a wrapper for bytes.Buffer that prints a package clause the
// first time Write is called.
struct PkgBuffer {
    pkg: &Package,
    printed: boolean,
    export buffer: bytes::Buffer,
}

export function (self_recv: &PkgBuffer).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: &PkgBuffer).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: &PkgBuffer).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: &PkgBuffer).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: &PkgBuffer).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: &PkgBuffer).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: &PkgBuffer).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: &PkgBuffer).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: &PkgBuffer).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: &PkgBuffer).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: &PkgBuffer).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: &PkgBuffer).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: &PkgBuffer).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: &PkgBuffer).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: &PkgBuffer).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: &PkgBuffer).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: &PkgBuffer).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: &PkgBuffer).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: &PkgBuffer).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: &PkgBuffer).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: &PkgBuffer).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: &PkgBuffer).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (self_recv: &PkgBuffer).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.buffer.write_to(w)
}

export function (mutable pb: &PkgBuffer).write(p: [byte]) -> (integer, Error) {
    pb.package_clause()
    return pb.buffer.write(p)
}

function (mutable pb: &PkgBuffer).package_clause() {
    if not pb.printed {
        pb.printed = true
        if pb.pkg.pkg.name != "main" or show_cmd {
            pb.pkg.package_clause()
        }
    }
}

export type PackageError = string

export function (p: PackageError).error() -> string {
    return p as string
}

// Package.pretty_path returns a version of the package path that is suitable for an
// error message. It obeys the import comment if present. Also, since
// pkg.build.ImportPath is sometimes the unhelpful "" or ".", it looks for a
// directory name in GOROOT or GOPATH if that happens.
function (pkg: &Package).pretty_path() -> string {
    let mutable path = pkg.build.package_public.import_comment
    if path == "" {
        path = pkg.build.package_public.import_path
    }
    if path != "." and path != "" {
        return path
    }
    path = filepath::clean(filepath::to_slash(pkg.build.package_public.dir))
    if cfg::goroot != "" {
        let goroot = filepath::join(cfg::goroot, "src")
        {
            let (p, ok) = trim(path, filepath::to_slash(goroot))
            if ok {
                return p
            }
        }
    }
    for gopath in split_gopath() {
        {
            let (p, ok) = trim(path, filepath::to_slash(gopath))
            if ok {
                return p
            }
        }
    }
    return path
}

// trim trims the directory prefix from the path, paying attention
// to the path separator. If they are the same string or the prefix
// is not present the original is returned. The boolean reports whether
// the prefix is present. That path and prefix have slashes for separators.
function trim(path: string, prefix: string) -> (string, boolean) {
    if not strings::has_prefix(path, prefix) {
        return (path, false)
    }
    if path == prefix {
        return (path, true)
    }
    if path[prefix.length()] == '/' {
        return (path[prefix.length() + 1..], true)
    }
    return (path, false)
}

// pkg.Fatalf is like log.Fatalf, but panics so it can be recovered in the
// main do function, so it doesn't cause an exit. Allows testing to work
// without running a subprocess. The log prefix will be added when
// logged in main; it is not added here.
export function (pkg: &Package).fatalf(format: string, args: [any]...) {
    panic(fmt::sprintf(format, args...) as PackageError)
}

// parse_package turns the build package we found into a parsed package
// we can then use to generate documentation.
function parse_package(writer: io::Writer, pkg: &load::Package, user_path: string) -> &Package {
    let include = function(info: fs::FileInfo) -> boolean {
        let files: [[string]] = [pkg.package_public.go_files, pkg.package_public.cgo_files, pkg.package_public.test_go_files, pkg.package_public.x_test_go_files]
        for f in files {
            for name in f {
                if name == info.name() {
                    return true
                }
            }
        }
        return false
    }
    let fset = token::new_file_set()
    let (pkgs, mutable err) = parser::parse_dir(fset, pkg.package_public.dir, include, parser::PARSE_COMMENTS)
    if err != nil {
        log::fatal(err)
    }
    if pkgs.length() == 0 {
        log::fatalf("no source-code package in directory %s", pkg.package_public.dir)
    }
    let ast_pkg = pkgs[pkg.package_public.name]
    let mutable mode = doc::ALL_DECLS
    if show_src {
        mode |= doc::PRESERVE_AST
    }
    let mutable all_go_files: [&ast::File] = nil
    for p in pkgs.values() {
        for f in p.files.values() {
            all_go_files = all_go_files.appending(f)
        }
    }
    let mutable doc_pkg: &doc::Package = nil
    (doc_pkg, err) = doc::new_from_files(fset, all_go_files, pkg.package_public.import_path, mode)
    if err != nil {
        log::fatal(err)
    }
    let mutable typed_value = ({&doc::Value: boolean})::new()
    let mutable constructor = ({&doc::Func: boolean})::new()
    for typ in doc_pkg.types {
        doc_pkg.consts = doc_pkg.consts.extend(typ.consts)
        doc_pkg.vars = doc_pkg.vars.extend(typ.vars)
        doc_pkg.funcs = doc_pkg.funcs.extend(typ.funcs)
        if is_exported(typ.name) {
            for value in typ.consts {
                typed_value[value] = true
            }
            for value in typ.vars {
                typed_value[value] = true
            }
            for fun in typ.funcs {
                constructor[fun] = true
            }
        }
    }
    let mutable p = &Package {
        writer: writer,
        name: pkg.package_public.name,
        user_path: user_path,
        pkg: ast_pkg,
        file: ast::merge_package_files(ast_pkg, 0),
        doc: doc_pkg,
        typed_value: typed_value,
        constructor: constructor,
        build: pkg,
        fs: fset,
    }
    p.buf.pkg = p
    return p
}

export function (mutable pkg: &Package).printf(format: string, args: [any]...) {
    fmt::fprintf(&pkg.buf, format, args...)
}

function (mutable pkg: &Package).flush() {
    let (_, err) = pkg.writer.write(pkg.buf.buffer.bytes())
    if err != nil {
        log::fatal(err)
    }
    pkg.buf.buffer.reset()
}

let newline_bytes = "\n\n" as [byte]

// Package.newlines guarantees there are n newlines at the end of the buffer.
function (mutable pkg: &Package).newlines(n: integer) {
    while not bytes::has_suffix(pkg.buf.buffer.bytes(), newline_bytes[..<n]) {
        pkg.buf.buffer.write_rune('\n')
    }
}

// Package.emit prints the node. If showSrc is true, it ignores the provided comment,
// assuming the comment is in the node itself. Otherwise, the go/doc package
// clears the stuff we don't want to print anyway. It's a bit of a magic trick.
function (mutable pkg: &Package).emit(comment: string, node: ast::Node) {
    if node != nil {
        let mutable arg: any = node
        if show_src {
            arg = &printer::CommentedNode { node: node, comments: pkg.file.comments }
        }
        let err = format::node(&pkg.buf, pkg.fs, arg)
        if err != nil {
            log::fatal(err)
        }
        if comment != "" and not show_src {
            pkg.newlines(1)
            pkg.to_text(&pkg.buf, comment, INDENT, INDENT + INDENT)
            pkg.newlines(2)
        } else {
            pkg.newlines(1)
        }
    }
}

// Package.one_line_node returns a one-line summary of the given input node.
function (mutable pkg: &Package).one_line_node(node: ast::Node) -> string {
    const MAX_DEPTH = 10
    return pkg.one_line_node_depth(node, MAX_DEPTH)
}

// Package.one_line_node_depth returns a one-line summary of the given input node.
// The depth specifies the maximum depth when traversing the AST.
function (mutable pkg: &Package).one_line_node_depth(node: ast::Node, mutable depth: integer) -> string {
    const DOT_DOT_DOT = "..."
    if depth == 0 {
        return DOT_DOT_DOT
    }
    depth -= 1
    when node is {
        nil => {
            return ""
        }
        &ast::GenDecl as n => {
            let mutable trailer = ""
            if n.specs.length() > 1 {
                trailer = " " + DOT_DOT_DOT
            }
            let mutable typ = ""
            for (i, spec) in n.specs {
                let value_spec = assert_as<&ast::ValueSpec>(spec)
                if value_spec.type != nil {
                    typ = fmt::sprintf(" %s", pkg.one_line_node_depth(value_spec.type, depth))
                } else if value_spec.values.length() > 0 {
                    typ = ""
                }
                if not is_exported(value_spec.names[0].name) {
                    continue
                }
                let mutable val = ""
                if i < value_spec.values.length() and value_spec.values[i] != nil {
                    val = fmt::sprintf(" = %s", pkg.one_line_node_depth(value_spec.values[i], depth))
                }
                return fmt::sprintf("%s %s%s%s%s", n.tok, value_spec.names[0], typ, val, trailer)
            }
            return ""
        }
        &ast::FuncDecl as n => {
            let name = n.name.name
            let mutable recv = pkg.one_line_node_depth(n.recv, depth)
            if recv.length() > 0 {
                recv = "(" + recv + ") "
            }
            let mutable fnc = pkg.one_line_node_depth(n.type, depth)
            fnc = strings::trim_prefix(fnc, "func")
            return fmt::sprintf("func %s%s%s", recv, name, fnc)
        }
        &ast::TypeSpec as n => {
            let mutable sep = " "
            if n.assign.is_valid() {
                sep = " = "
            }
            let tparams = pkg.format_type_params(n.type_params, depth)
            return fmt::sprintf("type %s%s%s%s", n.name.name, tparams, sep, pkg.one_line_node_depth(n.type, depth))
        }
        &ast::FuncType as n => {
            let mutable params: [string] = nil
            if n.params != nil {
                for field in n.params.list {
                    params = params.appending(pkg.one_line_field(field, depth))
                }
            }
            let mutable need_parens = false
            let mutable results: [string] = nil
            if n.results != nil {
                need_parens = need_parens or n.results.list.length() > 1
                for field in n.results.list {
                    need_parens = need_parens or field.names.length() > 0
                    results = results.appending(pkg.one_line_field(field, depth))
                }
            }
            let tparam = pkg.format_type_params(n.type_params, depth)
            let param = join_strings(params)
            if results.length() == 0 {
                return fmt::sprintf("func%s(%s)", tparam, param)
            }
            let result = join_strings(results)
            if not need_parens {
                return fmt::sprintf("func%s(%s) %s", tparam, param, result)
            }
            return fmt::sprintf("func%s(%s) (%s)", tparam, param, result)
        }
        &ast::StructType as n => {
            if n.fields == nil or n.fields.list.length() == 0 {
                return "struct{}"
            }
            return "struct{ ... }"
        }
        &ast::InterfaceType as n => {
            if n.methods == nil or n.methods.list.length() == 0 {
                return "interface{}"
            }
            return "interface{ ... }"
        }
        &ast::FieldList as n => {
            if n == nil or n.list.length() == 0 {
                return ""
            }
            if n.list.length() == 1 {
                return pkg.one_line_field(n.list[0], depth)
            }
            return DOT_DOT_DOT
        }
        &ast::FuncLit as n => {
            return pkg.one_line_node_depth(n.type, depth) + " { ... }"
        }
        &ast::CompositeLit as n => {
            let typ = pkg.one_line_node_depth(n.type, depth)
            if n.elts.length() == 0 {
                return fmt::sprintf("%s{}", typ)
            }
            return fmt::sprintf("%s{ %s }", typ, DOT_DOT_DOT)
        }
        &ast::ArrayType as n => {
            let length = pkg.one_line_node_depth(n.len, depth)
            let element = pkg.one_line_node_depth(n.elt, depth)
            return fmt::sprintf("[%s]%s", length, element)
        }
        &ast::MapType as n => {
            let key = pkg.one_line_node_depth(n.key, depth)
            let value = pkg.one_line_node_depth(n.value, depth)
            return fmt::sprintf("map[%s]%s", key, value)
        }
        &ast::CallExpr as n => {
            let fnc = pkg.one_line_node_depth(n.fun, depth)
            let mutable args: [string] = nil
            for arg in n.args {
                args = args.appending(pkg.one_line_node_depth(arg, depth))
            }
            return fmt::sprintf("%s(%s)", fnc, join_strings(args))
        }
        &ast::UnaryExpr as n => {
            return fmt::sprintf("%s%s", n.op, pkg.one_line_node_depth(n.x, depth))
        }
        &ast::Ident as n => {
            return n.name
        }
        _ => {
            let mutable buf = &strings::Builder {}
            format::node(buf, pkg.fs, node)
            let s = buf.string()
            if strings::contains(s, "\n") {
                return DOT_DOT_DOT
            }
            return s
        }
    }
}

function (mutable pkg: &Package).format_type_params(mutable list: &ast::FieldList, depth: integer) -> string {
    if list.num_fields() == 0 {
        return ""
    }
    let mutable tparams: [string] = nil
    for field in list.list {
        tparams = tparams.appending(pkg.one_line_field(field, depth))
    }
    return "[" + join_strings(tparams) + "]"
}

// Package.one_line_field returns a one-line summary of the field.
function (mutable pkg: &Package).one_line_field(field: &ast::Field, depth: integer) -> string {
    let mutable names: [string] = nil
    for name in field.names {
        names = names.appending(name.name)
    }
    if names.length() == 0 {
        return pkg.one_line_node_depth(field.type, depth)
    }
    return join_strings(names) + " " + pkg.one_line_node_depth(field.type, depth)
}

// join_strings formats the input as a comma-separated list,
// but truncates the list at some reasonable length if necessary.
function join_strings(mutable ss: [string]) -> string {
    let mutable n: integer = 0
    for (i, s) in ss {
        n += s.length() + ", ".length()
        if n > PUNCHED_CARD_WIDTH {
            ss = ss[..<i].clip().appending("...")
            break
        }
    }
    return strings::join(ss, ", ")
}

// Package.print_header prints a header for the section named s, adding a blank line on each side.
function (mutable pkg: &Package).print_header(s: string) {
    pkg.printf("\n%s\n\n", s)
}

// Package.consts_doc prints all const documentation, if any, including a header.
// The one argument is the valueDoc registry.
function (mutable pkg: &Package).consts_doc(printed: {&ast::GenDecl: boolean}) {
    let mutable header: boolean = false
    for value in pkg.doc.consts {
        for name in value.names {
            if is_exported(name) and not pkg.typed_value[value] {
                if not header {
                    pkg.print_header("CONSTANTS")
                    header = true
                }
                pkg.value_doc(value, printed)
                break
            }
        }
    }
}

// Package.vars_doc prints all var documentation, if any, including a header.
// Printed is the valueDoc registry.
function (mutable pkg: &Package).vars_doc(printed: {&ast::GenDecl: boolean}) {
    let mutable header: boolean = false
    for value in pkg.doc.vars {
        for name in value.names {
            if is_exported(name) and not pkg.typed_value[value] {
                if not header {
                    pkg.print_header("VARIABLES")
                    header = true
                }
                pkg.value_doc(value, printed)
                break
            }
        }
    }
}

// Package.funcs_doc prints all func documentation, if any, including a header.
function (mutable pkg: &Package).funcs_doc() {
    let mutable header: boolean = false
    for fun in pkg.doc.funcs {
        if is_exported(fun.name) and not pkg.constructor[fun] {
            if not header {
                pkg.print_header("FUNCTIONS")
                header = true
            }
            pkg.emit(fun.doc, fun.decl)
        }
    }
}

// Package.types_doc prints all type documentation, if any, including a header.
function (mutable pkg: &Package).types_doc() {
    let mutable header: boolean = false
    for typ in pkg.doc.types {
        if is_exported(typ.name) {
            if not header {
                pkg.print_header("TYPES")
                header = true
            }
            pkg.type_doc(typ)
        }
    }
}

// Package.package_doc prints the docs for the package.
function (mutable pkg: &Package).package_doc() {
    pkg.printf("")
    if show_all or not short {
        pkg.to_text(&pkg.buf, pkg.doc.doc, "", INDENT)
        pkg.newlines(1)
    }
    when {
        show_all => {
            let printed = ({&ast::GenDecl: boolean})::new()
            pkg.consts_doc(printed)
            pkg.vars_doc(printed)
            pkg.funcs_doc()
            pkg.types_doc()
        }
        pkg.pkg.name == "main" and not show_cmd => {
            return
        }
        _ => {
            if not short {
                pkg.newlines(2)
            }
            pkg.value_summary(pkg.doc.consts, false)
            pkg.value_summary(pkg.doc.vars, false)
            pkg.func_summary(pkg.doc.funcs, false)
            pkg.type_summary()
            pkg.example_summary(pkg.doc.examples, false)
        }
    }
    if not short {
        pkg.bugs()
    }
}

// Package.package_clause prints the package clause.
function (mutable pkg: &Package).package_clause() {
    if short {
        return
    }
    let mutable import_path = pkg.build.package_public.import_comment
    if import_path == "" {
        import_path = pkg.build.package_public.import_path
    }
    if using_modules {
        for root in code_roots() {
            if pkg.build.package_public.dir == root.dir {
                import_path = root.import_path
                break
            }
            if strings::has_prefix(pkg.build.package_public.dir, root.dir + (filepath::SEPARATOR as string)) {
                let suffix = filepath::to_slash(pkg.build.package_public.dir[root.dir.length() + 1..])
                if root.import_path == "" {
                    import_path = suffix
                } else {
                    import_path = root.import_path + "/" + suffix
                }
                break
            }
        }
    }
    pkg.printf("package %s // import %q\n\n", pkg.name, import_path)
    if not using_modules and import_path != pkg.build.package_public.import_path {
        pkg.printf("WARNING: package source is installed in %q\n", pkg.build.package_public.import_path)
    }
}

// Package.value_summary prints a one-line summary for each set of values and constants.
// If all the types in a constant or variable declaration belong to the same
// type they can be printed by typeSummary, and so can be suppressed here.
function (mutable pkg: &Package).value_summary(values: [&doc::Value], show_grouped: boolean) {
    let mutable is_grouped: {&doc::Value: boolean} = nil
    if not show_grouped {
        is_grouped = ({&doc::Value: boolean})::new()
        for typ in pkg.doc.types {
            if not is_exported(typ.name) {
                continue
            }
            for c in typ.consts {
                is_grouped[c] = true
            }
            for v in typ.vars {
                is_grouped[v] = true
            }
        }
    }
    for value in values {
        if not is_grouped[value] {
            {
                let decl = pkg.one_line_node(value.decl)
                if decl != "" {
                    pkg.printf("%s\n", decl)
                }
            }
        }
    }
}

// Package.func_summary prints a one-line summary for each function. Constructors
// are printed by typeSummary, below, and so can be suppressed here.
function (mutable pkg: &Package).func_summary(funcs: [&doc::Func], show_constructors: boolean) {
    for fun in funcs {
        if is_exported(fun.name) {
            if show_constructors or not pkg.constructor[fun] {
                pkg.printf("%s\n", pkg.one_line_node(fun.decl))
                if show_ex {
                    pkg.example_summary(fun.examples, false)
                }
            }
        }
    }
}

// Package.example_summary prints a one-line summary for each example.
function (mutable pkg: &Package).example_summary(exs: [&doc::Example], show_doc: boolean) {
    if not show_ex {
        return
    }
    for ex in exs {
        pkg.printf(INDENT + "func Example%s()\n", ex.name)
        if show_doc and ex.doc != "" {
            pkg.to_text(&pkg.buf, ex.doc, INDENT + INDENT, INDENT + INDENT)
        }
    }
}

// Package.type_summary prints a one-line summary for each type, followed by its constructors.
function (mutable pkg: &Package).type_summary() {
    for typ in pkg.doc.types {
        for spec in typ.decl.specs {
            let type_spec = assert_as<&ast::TypeSpec>(spec)
            if is_exported(type_spec.name.name) {
                pkg.printf("%s\n", pkg.one_line_node(type_spec))
                for c in typ.consts {
                    {
                        let decl = pkg.one_line_node(c.decl)
                        if decl != "" {
                            pkg.printf(INDENT + "%s\n", decl)
                        }
                    }
                }
                for v in typ.vars {
                    {
                        let decl = pkg.one_line_node(v.decl)
                        if decl != "" {
                            pkg.printf(INDENT + "%s\n", decl)
                        }
                    }
                }
                for constructor in typ.funcs {
                    if is_exported(constructor.name) {
                        pkg.printf(INDENT + "%s\n", pkg.one_line_node(constructor.decl))
                        pkg.example_summary(constructor.examples, false)
                    }
                }
                pkg.example_summary(typ.examples, false)
            }
        }
    }
}

// Package.bugs prints the BUGS information for the package.
// TODO: Provide access to TODOs and NOTEs as well (very noisy so off by default)?
function (mutable pkg: &Package).bugs() {
    if pkg.doc.notes["BUG"] == nil {
        return
    }
    pkg.printf("\n")
    for note in pkg.doc.notes["BUG"] {
        pkg.printf("%s: %v\n", "BUG", note.body)
    }
}

// Package.find_values finds the doc.Values that describe the symbol.
function (pkg: &Package).find_values(symbol: string, doc_values: [&doc::Value]) -> [&doc::Value] {
    let mutable values: [&doc::Value] = nil
    for value in doc_values {
        for name in value.names {
            if match(symbol, name) {
                values = values.appending(value)
            }
        }
    }
    return values
}

// Package.find_funcs finds the doc.Funcs that describes the symbol.
function (pkg: &Package).find_funcs(symbol: string) -> [&doc::Func] {
    let mutable funcs: [&doc::Func] = nil
    for fun in pkg.doc.funcs {
        if match(symbol, fun.name) {
            funcs = funcs.appending(fun)
        }
    }
    return funcs
}

// Package.find_types finds the doc.Types that describes the symbol.
// If symbol is empty, it finds all exported types.
function (pkg: &Package).find_types(symbol: string) -> [&doc::Type] {
    let mutable types: [&doc::Type] = nil
    for typ in pkg.doc.types {
        if (symbol == "" and is_exported(typ.name)) or match(symbol, typ.name) {
            types = types.appending(typ)
        }
    }
    return types
}

// Package.find_examples finds any examples that describe the symbol.
function (pkg: &Package).find_examples(mutable symbol: string) -> [&doc::Example] {
    let mutable examples: [&doc::Example] = nil
    if not strings::has_prefix(symbol, "Example") {
        return examples
    }
    symbol = strings::trim_prefix(symbol, "Example")
    let mutable all: [&doc::Example] = nil
    all = all.extend(pkg.doc.examples)
    for typ in pkg.doc.types {
        all = all.extend(typ.examples)
        for fun in typ.funcs {
            all = all.extend(fun.examples)
        }
        for fun in typ.methods {
            all = all.extend(fun.examples)
        }
    }
    for fun in pkg.doc.funcs {
        all = all.extend(fun.examples)
    }
    let u = unexported
    unexported = true
    for ex in all {
        if match(symbol, ex.name) {
            examples = examples.appending(ex)
        }
    }
    unexported = u
    return examples
}

// Package.find_type_spec returns the ast.TypeSpec within the declaration that defines the symbol.
// The name must match exactly.
function (pkg: &Package).find_type_spec(decl: &ast::GenDecl, symbol: string) -> &ast::TypeSpec {
    for spec in decl.specs {
        let type_spec = assert_as<&ast::TypeSpec>(spec)
        if symbol == type_spec.name.name {
            return type_spec
        }
    }
    return nil
}

// Package.symbol_doc prints the docs for symbol. There may be multiple matches.
// If symbol matches a type, output includes its methods factories and associated constants.
// If there is no top-level symbol, symbolDoc looks for methods that match.
function (mutable pkg: &Package).symbol_doc(symbol: string) -> boolean {
    let mutable found = false
    for fun in pkg.find_funcs(symbol) {
        let decl = fun.decl
        found = true
        if short {
            pkg.printf("%s\n", pkg.one_line_node(decl))
            pkg.example_summary(fun.examples, false)
            continue
        }
        pkg.emit(fun.doc, decl)
        pkg.example_summary(fun.examples, true)
    }
    for ex in pkg.find_examples(symbol) {
        pkg.emit_example(ex)
        found = true
    }
    let mutable values = pkg.find_values(symbol, pkg.doc.consts)
    values = values.extend(pkg.find_values(symbol, pkg.doc.vars))
    let printed = ({&ast::GenDecl: boolean})::new()
    for value in values {
        pkg.value_doc(value, printed)
        found = true
    }
    for typ in pkg.find_types(symbol) {
        pkg.type_doc(typ)
        found = true
    }
    if not found {
        if not pkg.print_method_doc("", symbol) {
            return false
        }
    }
    return true
}

// Package.value_doc prints the docs for a constant or variable. The printed map records
// which values have been printed already to avoid duplication. Otherwise, a
// declaration like:
// const ( c = 1; C = 2 )
// … could be printed twice if the -u flag is set, as it matches twice.
function (mutable pkg: &Package).value_doc(mutable value: &doc::Value, mutable printed: {&ast::GenDecl: boolean}) {
    if printed[value.decl] {
        return
    }
    let mutable specs = ([ast::Spec])::with_capacity(value.decl.specs.length())
    let mutable typ: ast::Expr = nil
    for spec in value.decl.specs {
        let mutable vspec = assert_as<&ast::ValueSpec>(spec)
        if vspec.type != nil {
            typ = vspec.type
        }
        for ident in vspec.names {
            if show_src or is_exported(ident.name) {
                if vspec.type == nil and vspec.values == nil and typ != nil {
                    vspec.type = &ast::Ident { name: pkg.one_line_node(typ), name_pos: vspec.end() - 1 }
                }
                specs = specs.appending(vspec)
                typ = nil
                break
            }
        }
    }
    if specs.length() == 0 {
        return
    }
    value.decl.specs = specs
    printed[value.decl] = true
    if short {
        pkg.printf("%s\n", pkg.one_line_node(value.decl))
        return
    }
    pkg.emit(value.doc, value.decl)
}

// Package.type_doc prints the docs for a type, including constructors and other items
// related to it.
function (mutable pkg: &Package).type_doc(typ: &doc::Type) {
    let mutable decl = typ.decl
    let spec = pkg.find_type_spec(decl, typ.name)
    trim_unexported_elems(spec)
    if decl.specs.length() > 1 {
        decl.specs = [spec]
    }
    if short {
        pkg.printf("%s\n", pkg.one_line_node(spec))
        return
    }
    pkg.emit(typ.doc, decl)
    pkg.newlines(2)
    if show_all {
        let printed = ({&ast::GenDecl: boolean})::new()
        let mutable values = typ.consts
        values = values.extend(typ.vars)
        for value in values {
            for name in value.names {
                if is_exported(name) {
                    pkg.value_doc(value, printed)
                    break
                }
            }
        }
        let mutable funcs = typ.funcs
        funcs = funcs.extend(typ.methods)
        for fun in funcs {
            if is_exported(fun.name) {
                pkg.emit(fun.doc, fun.decl)
                if fun.doc == "" {
                    pkg.newlines(2)
                }
            }
        }
    } else {
        pkg.value_summary(typ.consts, true)
        pkg.value_summary(typ.vars, true)
        pkg.func_summary(typ.funcs, true)
        pkg.example_summary(typ.examples, false)
        pkg.func_summary(typ.methods, true)
    }
}

// trim_unexported_elems modifies spec in place to elide unexported fields from
// structs and methods from interfaces (unless the unexported flag is set or we
// are asked to show the original source).
function trim_unexported_elems(spec: &ast::TypeSpec) {
    if show_src {
        return
    }
    when spec.type is {
        &ast::StructType as typ => {
            typ.fields = trim_unexported_fields(typ.fields, false)
        }
        &ast::InterfaceType as typ => {
            typ.methods = trim_unexported_fields(typ.methods, true)
        }
    }
}

// trim_unexported_fields returns the field list trimmed of unexported fields.
function trim_unexported_fields(fields: &ast::FieldList, is_interface: boolean) -> &ast::FieldList {
    let mutable what = "methods"
    if not is_interface {
        what = "fields"
    }
    let mutable trimmed = false
    let mutable list = ([&ast::Field])::with_capacity(fields.list.length())
    for field in fields.list {
        if field.doc != nil {
            let mutable doc = field.doc
            let mutable text = doc.text()
            let trailing_blank_line = doc.list[doc.list.length() - 1].text.length() == 2
            if not trailing_blank_line {
                let lt = text.length()
                if lt > 0 and text[lt - 1] == '\n' {
                    text = text[..<lt - 1]
                }
            }
            let start = doc.list[0].slash
            doc.list = doc.list[..<0]
            for line in strings::split_seq(text, "\n") {
                let mutable prefix = "// "
                if line.length() > 0 and line[0] == '\t' {
                    prefix = "//"
                }
                doc.list = doc.list.appending(&ast::Comment { text: prefix + line })
            }
            doc.list[0].slash = start
        }
        let mutable names = field.names
        if names.length() == 0 {
            let mutable ty = field.type
            {
                let (se, ok) = try_as<&ast::StarExpr>(field.type)
                if not is_interface and ok {
                    ty = se.x
                }
            }
            let mutable constraint = false
            when ty is {
                &ast::Ident as ident => {
                    if is_interface and ident.obj == nil and (ident.name == "error" or ident.name == "comparable") {
                        list = list.appending(field)
                        continue
                    }
                    names = [ident]
                }
                &ast::SelectorExpr as ident => {
                    names = [ident.sel]
                }
                _ => {
                    constraint = true
                }
            }
            if names == nil and not constraint {
                log::print("invalid program: unexpected type for embedded field")
            }
        }
        let mutable ok = true
        if not unexported {
            for name in names {
                if not is_exported(name.name) {
                    trimmed = true
                    ok = false
                    break
                }
            }
        }
        if ok {
            list = list.appending(field)
        }
    }
    if not trimmed {
        return fields
    }
    let unexported_field = &ast::Field { type: &ast::Ident { name: "", name_pos: fields.closing - 1 }, comment: &ast::CommentGroup { list: [&ast::Comment { text: fmt::sprintf("// Has unexported %s.\n", what) }] } }
    return &ast::FieldList { opening: fields.opening, list: list.appending(unexported_field), closing: fields.closing }
}

// Package.print_method_doc prints the docs for matches of symbol.method.
// If symbol is empty, it prints all methods for any concrete type
// that match the name. It reports whether it found any methods.
function (mutable pkg: &Package).print_method_doc(symbol: string, method: string) -> boolean {
    let types = pkg.find_types(symbol)
    if types == nil {
        if symbol == "" {
            return false
        }
        pkg.fatalf("symbol %s is not a type in package %s installed in %q", symbol, pkg.name, pkg.build.package_public.import_path)
    }
    let mutable found = false
    for typ in types {
        if typ.methods.length() > 0 {
            for meth in typ.methods {
                if match(method, meth.name) {
                    let decl = meth.decl
                    pkg.emit(meth.doc, decl)
                    pkg.example_summary(meth.examples, true)
                    found = true
                }
            }
            continue
        }
        if symbol == "" {
            continue
        }
        let spec = pkg.find_type_spec(typ.decl, typ.name)
        let (mutable inter, ok) = try_as<&ast::InterfaceType>(spec.type)
        if not ok {
            continue
        }
        let mutable methods: [&ast::Field] = nil
        for i_method in inter.methods.list {
            if i_method.names.length() == 0 {
                continue
            }
            let name = i_method.names[0].name
            if match(method, name) {
                methods = methods.appending(i_method)
                found = true
            }
        }
        if found {
            pkg.printf("type %s ", spec.name)
            (inter.methods.list, methods) = (methods, inter.methods.list)
            let err = format::node(&pkg.buf, pkg.fs, inter)
            if err != nil {
                log::fatal(err)
            }
            pkg.newlines(1)
            inter.methods.list = methods
        }
    }
    return found
}

// Package.print_field_doc prints the docs for matches of symbol.fieldName.
// It reports whether it found any field.
// Both symbol and fieldName must be non-empty or it returns false.
function (mutable pkg: &Package).print_field_doc(symbol: string, field_name: string) -> boolean {
    if symbol == "" or field_name == "" {
        return false
    }
    let types = pkg.find_types(symbol)
    if types == nil {
        pkg.fatalf("symbol %s is not a type in package %s installed in %q", symbol, pkg.name, pkg.build.package_public.import_path)
    }
    let mutable found = false
    let mutable num_unmatched = 0
    for typ in types {
        let spec = pkg.find_type_spec(typ.decl, typ.name)
        let (struct_type, ok) = try_as<&ast::StructType>(spec.type)
        if not ok {
            continue
        }
        for field in struct_type.fields.list {
            for name in field.names {
                if not match(field_name, name.name) {
                    num_unmatched += 1
                    continue
                }
                if not found {
                    pkg.printf("type %s struct {\n", typ.name)
                }
                if field.doc != nil {
                    let doc_buf = &bytes::Buffer {}
                    pkg.to_text(doc_buf, field.doc.text(), "", INDENT)
                    let mutable scanner = bufio::new_scanner(doc_buf)
                    while scanner.scan() {
                        fmt::fprintf(&pkg.buf, "%s// %s\n", INDENT, scanner.bytes())
                    }
                }
                let s = pkg.one_line_node(field.type)
                let mutable line_comment = ""
                if field.comment != nil {
                    line_comment = fmt::sprintf("  %s", field.comment.list[0].text)
                }
                pkg.printf("%s%s %s%s\n", INDENT, name, s, line_comment)
                found = true
            }
        }
    }
    if found {
        if num_unmatched > 0 {
            pkg.printf("\n    // ... other fields elided ...\n")
        }
        pkg.printf("}\n")
    }
    return found
}

// match reports whether the user's symbol matches the program's.
// A lower-case character in the user's string matches either case in the program's.
// The program string must be exported.
function match(user: string, mutable program: string) -> boolean {
    if not is_exported(program) {
        return false
    }
    if match_case {
        return user == program
    }
    for u in user {
        let (p, w) = utf8::decode_rune_in_string(program)
        program = program[w..]
        if u == p {
            continue
        }
        if unicode::is_lower(u) and simple_fold(u) == simple_fold(p) {
            continue
        }
        return false
    }
    return program == ""
}

// simple_fold returns the minimum character equivalent to r
// under Unicode-defined simple case folding.
function simple_fold(mutable r: character) -> character {
    loop {
        let r1 = unicode::simple_fold(r)
        if r1 <= r {
            return r1
        }
        r = r1
    }
}

// Package.emit_example prints an example and its output.
function (mutable pkg: &Package).emit_example(ex: &doc::Example) {
    pkg.buf.printed = true
    let mutable err: Error = nil
    if ex.play != nil {
        err = format::node(&pkg.buf, pkg.fs, ex.play)
    } else {
        let (b, ok) = try_as<&ast::BlockStmt>(ex.code)
        if not ok {
            err = format::node(&pkg.buf, pkg.fs, ex.code)
        } else {
            err = format::node(&pkg.buf, pkg.fs, b.list)
        }
    }
    if err != nil {
        log::fatal(err)
    }
    if ex.output != "" {
        pkg.newlines(2)
        pkg.printf("Output: ")
        if strings::count(ex.output, "\n") > 1 {
            pkg.newlines(1)
        }
        pkg.printf("%s", ex.output)
    }
    pkg.newlines(1)
}
