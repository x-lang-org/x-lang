// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Extract example functions from file ASTs.

// Translated from go1.27.5 src/go/doc/example.go
module doc

import cmp
import go.ast
import go.token
import internal.lazyregexp
import slices
import strconv
import strings
import unicode
import unicode.utf8

// An Example represents an example function found in a test source file.
export struct Example {
    export name: string,
    export suffix: string,
    export doc: string,
    export code: ast::Node,
    export play: &ast::File,
    export comments: [&ast::CommentGroup],
    export output: string,
    export unordered: boolean,
    export empty_output: boolean,
    export order: integer,
}

// examples returns the examples found in testFiles, sorted by Name field.
// The Order fields record the order in which the examples were encountered.
// The Suffix field is not populated when Examples is called directly, it is
// only populated by `new_from_files` for examples it finds in _test.go files.
// Playable Examples must be in a package whose name ends in "_test".
// An Example is "playable" (the Play field is non-nil) in either of these
// circumstances:
// - The example function is self-contained: the function references only
// identifiers from other packages (or predeclared identifiers, such as
// "int") and the test file does not include a dot import.
// - The entire test file is the example: the file contains exactly one
// example function, zero test, fuzz test, or benchmark function, and at
// least one top-level function, type, variable, or constant declaration
// other than the example function.
export function examples(test_files: [&ast::File]...) -> [&Example] {
    let mutable list: [&Example] = nil
    for file in test_files {
        let mutable has_tests = false
        let mutable num_decl = 0
        let mutable flist: [&Example] = nil
        for decl in file.decls {
            {
                let (g, ok) = try_as<&ast::GenDecl>(decl)
                if ok and g.tok != token::IMPORT {
                    num_decl += 1
                    continue
                }
            }
            let (mutable f, ok) = try_as<&ast::FuncDecl>(decl)
            if not ok or f.recv != nil {
                continue
            }
            num_decl += 1
            let name = f.name.name
            if is_test(name, "Test") or is_test(name, "Benchmark") or is_test(name, "Fuzz") {
                has_tests = true
                continue
            }
            if not is_test(name, "Example") {
                continue
            }
            {
                let params = f.type.params
                if params.list.length() != 0 {
                    continue
                }
            }
            {
                let results = f.type.results
                if results != nil and results.list.length() != 0 {
                    continue
                }
            }
            if f.body == nil {
                continue
            }
            let mutable doc: string = ""
            if f.doc != nil {
                doc = f.doc.text()
            }
            let (output, unordered, has_output) = example_output(f.body, file.comments)
            flist = flist.appending(&Example {
                name: name["Example".length()..],
                doc: doc,
                code: f.body,
                play: play_example(file, f),
                comments: file.comments,
                output: output,
                unordered: unordered,
                empty_output: output == "" and has_output,
                order: flist.length(),
            })
        }
        if not has_tests and num_decl > 1 and flist.length() == 1 {
            flist[0].code = file
            flist[0].play = play_example_file(file)
        }
        list = list.extend(flist)
    }
    slices::sort_func(list, function(a: &Example, b: &Example) -> integer {
        return cmp::compare(a.name, b.name)
    })
    return list
}

let mutable output_prefix = lazyregexp::new("(?i)^[[:space:]]*(unordered )?output:")

// Extracts the expected output and whether there was a valid output comment.
function example_output(b: &ast::BlockStmt, comments: [&ast::CommentGroup]) -> (string, boolean, boolean) {
    let mutable unordered: boolean = false
    {
        let (_, mutable last) = last_comment(b, comments)
        if last != nil {
            let mutable text = last.text()
            {
                let loc = output_prefix.find_string_submatch_index(text)
                if loc != nil {
                    if loc[2] != -1 {
                        unordered = true
                    }
                    text = text[loc[1]..]
                    text = strings::trim_left(text, " ")
                    if text.length() > 0 and text[0] == '\n' {
                        text = text[1..]
                    }
                    return (text, unordered, true)
                }
            }
        }
    }
    return ("", false, false)
}

// is_test tells whether name looks like a test, example, fuzz test, or
// benchmark. It is a Test (say) if there is a character after Test that is not
// a lower-case letter. (We don't want Testiness.)
function is_test(name: string, prefix: string) -> boolean {
    if not strings::has_prefix(name, prefix) {
        return false
    }
    if name.length() == prefix.length() {
        return true
    }
    let (rune_val, _) = utf8::decode_rune_in_string(name[prefix.length()..])
    return not unicode::is_lower(rune_val)
}

// play_example synthesizes a new *ast.File based on the provided
// file with the provided function body as the body of main.
function play_example(file: &ast::File, f: &ast::FuncDecl) -> &ast::File {
    let mutable body = f.body
    if not strings::has_suffix(file.name.name, "_test") {
        return nil
    }
    let mutable top_decls = ({&ast::Object: ast::Decl})::new()
    let mutable typ_methods = ({string: [ast::Decl]})::new()
    for decl in file.decls {
        when decl is {
            &ast::FuncDecl as d => {
                if d.recv == nil {
                    top_decls[d.name.obj] = d
                } else {
                    if d.recv.list.length() == 1 {
                        let t = d.recv.list[0].type
                        let (tname, _) = base_type_name(t)
                        typ_methods[tname] = typ_methods[tname].appending(d)
                    }
                }
            }
            &ast::GenDecl as d => {
                for spec in d.specs {
                    when spec is {
                        &ast::TypeSpec as s => {
                            top_decls[s.name.obj] = d
                        }
                        &ast::ValueSpec as s => {
                            for name in s.names {
                                top_decls[name.obj] = d
                            }
                        }
                    }
                }
            }
        }
    }
    let (dep_decls, unresolved) = find_decls_and_unresolved(body, top_decls, typ_methods)
    let mutable named_imports: [ast::Spec] = nil
    let mutable blank_imports: [ast::Spec] = nil
    let group_starts = find_import_group_starts(file.imports)
    let group_start = function(s: &ast::ImportSpec) -> token::Pos {
        for (i, start) in group_starts {
            if s.path.value_pos < start {
                return group_starts[i - 1]
            }
        }
        return group_starts[group_starts.length() - 1]
    }
    for s in file.imports {
        let (p, err) = strconv::unquote(s.path.value)
        if err != nil {
            continue
        }
        if p == "syscall/js" {
            return nil
        }
        let mutable n = assumed_package_name(p)
        if s.name != nil {
            n = s.name.name
            when n is {
                "_" => {
                    blank_imports = blank_imports.appending(s)
                    continue
                }
                "." => {
                    return nil
                }
            }
        }
        if unresolved[n] {
            let mutable spec = *s
            let mutable path = *s.path
            spec.path = &path
            update_basic_lit_pos(spec.path, group_start(&spec))
            named_imports = named_imports.appending(&spec)
            unresolved.remove(n)
        }
    }
    for n in unresolved.keys() {
        if predeclared_types[n] or predeclared_constants[n] or predeclared_funcs[n] {
            unresolved.remove(n)
        }
    }
    if unresolved.length() > 0 {
        return nil
    }
    let mutable comments: [&ast::CommentGroup] = nil
    for s in blank_imports {
        {
            let c = (assert_as<&ast::ImportSpec>(s)).doc
            if c != nil {
                comments = comments.appending(c)
            }
        }
    }
    for c in file.comments {
        if body.pos() <= c.pos() and c.end() <= body.end() {
            comments = comments.appending(c)
        }
    }
    (body, comments) = strip_output_comment(body, comments)
    for d in dep_decls {
        when d is {
            &ast::GenDecl as d => {
                if d.doc != nil {
                    comments = comments.appending(d.doc)
                }
            }
            &ast::FuncDecl as d => {
                if d.doc != nil {
                    comments = comments.appending(d.doc)
                }
            }
        }
    }
    let mutable import_decl = &ast::GenDecl { tok: token::IMPORT, lparen: 1, rparen: 1 }
    import_decl.specs = named_imports.extend(blank_imports)
    let func_decl = &ast::FuncDecl { name: ast::new_ident("main"), type: f.type, body: body }
    let mutable decls = ([ast::Decl])::with_capacity(2 + dep_decls.length())
    decls = decls.appending(import_decl)
    decls = decls.extend(dep_decls)
    decls = decls.appending(func_decl)
    slices::sort_func(decls, function(a: ast::Decl, b: ast::Decl) -> integer {
        return cmp::compare(a.pos(), b.pos())
    })
    slices::sort_func(comments, function(mutable a: &ast::CommentGroup, mutable b: &ast::CommentGroup) -> integer {
        return cmp::compare(a.pos(), b.pos())
    })
    return &ast::File { name: ast::new_ident("main"), decls: decls, comments: comments }
}

// find_decls_and_unresolved returns all the top-level declarations mentioned in
// the body, and a set of unresolved symbols (those that appear in the body but
// have no declaration in the program).
// topDecls maps objects to the top-level declaration declaring them (not
// necessarily obj.Decl, as obj.Decl will be a Spec for GenDecls, but
// topDecls[obj] will be the GenDecl itself).
function find_decls_and_unresolved(body: ast::Node, top_decls: {&ast::Object: ast::Decl}, typ_methods: {string: [ast::Decl]}) -> ([ast::Decl], {string: boolean}) {
    let mutable unresolved = ({string: boolean})::new()
    let mutable dep_decls: [ast::Decl] = nil
    let mutable used_decls = ({ast::Decl: boolean})::new()
    let mutable used_objs = ({&ast::Object: boolean})::new()
    let mutable inspect_func: (ast::Node) -> boolean = nil
    inspect_func = function(n: ast::Node) -> boolean {
        when n is {
            &ast::Ident as e => {
                if e.obj == nil and e.name != "_" {
                    unresolved[e.name] = true
                } else {
                    {
                        let d = top_decls[e.obj]
                        if d != nil {
                            used_objs[e.obj] = true
                            if not used_decls[d] {
                                used_decls[d] = true
                                dep_decls = dep_decls.appending(d)
                            }
                        }
                    }
                }
                return true
            }
            &ast::SelectorExpr as e => {
                ast::inspect(e.x, inspect_func)
                return false
            }
            &ast::KeyValueExpr as e => {
                ast::inspect(e.value, inspect_func)
                return false
            }
        }
        return true
    }
    let inspect_field_list = function(fl: &ast::FieldList) {
        if fl != nil {
            for f in fl.list {
                ast::inspect(f.type, inspect_func)
            }
        }
    }
    ast::inspect(body, inspect_func)
    {
        let mutable i = 0
        while i < dep_decls.length() {
            when dep_decls[i] is {
                &ast::FuncDecl as d => {
                    inspect_field_list(d.type.type_params)
                    inspect_field_list(d.type.params)
                    inspect_field_list(d.type.results)
                    if d.body != nil {
                        ast::inspect(d.body, inspect_func)
                    }
                }
                &ast::GenDecl as d => {
                    for spec in d.specs {
                        when spec is {
                            &ast::TypeSpec as s => {
                                inspect_field_list(s.type_params)
                                ast::inspect(s.type, inspect_func)
                                dep_decls = dep_decls.extend(typ_methods[s.name.name])
                            }
                            &ast::ValueSpec as s => {
                                if s.type != nil {
                                    ast::inspect(s.type, inspect_func)
                                }
                                for val in s.values {
                                    ast::inspect(val, inspect_func)
                                }
                            }
                        }
                    }
                }
            }
            i += 1
        }
    }
    let mutable ds: [ast::Decl] = nil
    for d in dep_decls {
        when d is {
            &ast::FuncDecl as d => {
                ds = ds.appending(d)
            }
            &ast::GenDecl as d => {
                let mutable contains_iota = false
                let mutable specs: [ast::Spec] = nil
                for s in d.specs {
                    when s is {
                        &ast::TypeSpec as s => {
                            if used_objs[s.name.obj] {
                                specs = specs.appending(s)
                            }
                        }
                        &ast::ValueSpec as s => {
                            if not contains_iota {
                                contains_iota = has_iota(s)
                            }
                            if s.names.length() > 1 and s.values.length() == 1 {
                                specs = specs.appending(s)
                                continue
                            }
                            let mutable ns = *s
                            ns.names = nil
                            ns.values = nil
                            for (i, n) in s.names {
                                if used_objs[n.obj] {
                                    ns.names = ns.names.appending(n)
                                    if s.values != nil {
                                        ns.values = ns.values.appending(s.values[i])
                                    }
                                }
                            }
                            if ns.names.length() > 0 {
                                specs = specs.appending(&ns)
                            }
                        }
                    }
                }
                if specs.length() > 0 {
                    if d.tok == token::CONST and contains_iota {
                        ds = ds.appending(d)
                    } else {
                        let mutable nd = *d
                        nd.specs = specs
                        if specs.length() == 1 {
                            nd.lparen = 0
                        }
                        ds = ds.appending(&nd)
                    }
                }
            }
        }
    }
    return (ds, unresolved)
}

function has_iota(s: ast::Spec) -> boolean {
    for n in ast::preorder(s) {
        {
            let (id, ok) = try_as<&ast::Ident>(n)
            if ok and id.name == "iota" and id.obj == nil {
                return true
            }
        }
    }
    return false
}

// find_import_group_starts finds the start positions of each sequence of import
// specs that are not separated by a blank line.
function find_import_group_starts(imps: [&ast::ImportSpec]) -> [token::Pos] {
    let start_imps = find_import_group_starts1(imps)
    let mutable group_starts = ([token::Pos])::with_length(start_imps.length())
    for (i, imp) in start_imps {
        group_starts[i] = imp.pos()
    }
    return group_starts
}

// Helper for findImportGroupStarts to ease testing.
function find_import_group_starts1(orig_imps: [&ast::ImportSpec]) -> [&ast::ImportSpec] {
    let imps = ([&ast::ImportSpec])::with_length(orig_imps.length())
    imps.copy_from(orig_imps)
    slices::sort_func(imps, function(mutable a: &ast::ImportSpec, mutable b: &ast::ImportSpec) -> integer {
        return cmp::compare(a.pos(), b.pos())
    })
    let mutable group_starts: [&ast::ImportSpec] = nil
    let mutable prev_end = (-2) as token::Pos
    for imp in imps {
        if imp.pos() - prev_end > 2 {
            group_starts = group_starts.appending(imp)
        }
        prev_end = imp.end()
        if imp.comment != nil {
            prev_end = imp.comment.end()
        }
    }
    return group_starts
}

// play_example_file takes a whole file example and synthesizes a new *ast.File
// such that the example is function main in package main.
function play_example_file(file: &ast::File) -> &ast::File {
    let mutable comments = file.comments
    if comments.length() > 0 and strings::has_prefix(comments[0].text(), "Copyright") {
        comments = comments[1..]
    }
    let mutable decls: [ast::Decl] = nil
    for d in file.decls {
        {
            let (f, ok) = try_as<&ast::FuncDecl>(d)
            if ok and is_test(f.name.name, "Example") {
                let mutable new_f = *f
                new_f.name = ast::new_ident("main")
                (new_f.body, comments) = strip_output_comment(f.body, comments)
                d = &new_f
            }
        }
        decls = decls.appending(d)
    }
    let mutable f = *file
    f.name = ast::new_ident("main")
    f.decls = decls
    f.comments = comments
    return &f
}

// strip_output_comment finds and removes the "Output:" or "Unordered output:"
// comment from body and comments, and adjusts the body block's end position.
function strip_output_comment(body: &ast::BlockStmt, comments: [&ast::CommentGroup]) -> (&ast::BlockStmt, [&ast::CommentGroup]) {
    let (i, mutable last) = last_comment(body, comments)
    if last == nil or not output_prefix.match_string(last.text()) {
        return (body, comments)
    }
    let new_body = &ast::BlockStmt { lbrace: body.lbrace, list: body.list, rbrace: last.pos() }
    let new_comments = ([&ast::CommentGroup])::with_length(comments.length() - 1)
    new_comments.copy_from(comments[..<i])
    new_comments[i..].copy_from(comments[i + 1..])
    return (new_body, new_comments)
}

// last_comment returns the last comment inside the provided block.
function last_comment(mutable b: &ast::BlockStmt, c: [&ast::CommentGroup]) -> (integer, &ast::CommentGroup) {
    let mutable i: integer = 0
    let mutable last: &ast::CommentGroup = nil
    if b == nil {
        return (i, last)
    }
    let pos = b.pos()
    let end = b.end()
    for (j, cg) in c {
        if cg.pos() < pos {
            continue
        }
        if cg.end() > end {
            break
        }
        (i, last) = (j, cg)
    }
    return (i, last)
}

// classify_examples classifies examples and assigns them to the Examples field
// of the relevant Func, Type, or Package that the example is associated with.
// The classification process is ambiguous in some cases:
// - ExampleFoo_Bar matches a type named Foo_Bar
// or a method named Foo.Bar.
// - ExampleFoo_bar matches a type named Foo_bar
// or Foo (with a "bar" suffix).
// Examples with malformed names are not associated with anything.
function classify_examples(mutable p: &Package, examples: [&Example]) {
    if examples.length() == 0 {
        return
    }
    let mutable ids = ({string: &[&Example]})::new()
    ids[""] = &p.examples
    for f in p.funcs {
        if not token::is_exported(f.name) {
            continue
        }
        ids[f.name] = &f.examples
    }
    for t in p.types {
        if not token::is_exported(t.name) {
            continue
        }
        ids[t.name] = &t.examples
        for f in t.funcs {
            if not token::is_exported(f.name) {
                continue
            }
            ids[f.name] = &f.examples
        }
        for m in t.methods {
            if not token::is_exported(m.name) {
                continue
            }
            ids[strings::trim_prefix(name_without_inst(m.recv), "*") + "_" + m.name] = &m.examples
        }
    }
    for ex in examples {
        {
            let mutable i = ex.name.length()
            while i >= 0 {
                let (prefix, suffix, mutable ok) = split_example_name(ex.name, i)
                if not ok {
                    i = strings::last_index_byte(ex.name[..<i], '_')
                    continue
                }
                let mutable exs: &[&Example] = nil
                (exs, ok) = ids[prefix]
                if not ok {
                    i = strings::last_index_byte(ex.name[..<i], '_')
                    continue
                }
                ex.suffix = suffix
                *exs = (*exs).appending(ex)
                break
                i = strings::last_index_byte(ex.name[..<i], '_')
            }
        }
    }
    for exs in ids.values() {
        slices::sort_func(*exs, function(a: &Example, b: &Example) -> integer {
            return cmp::compare(a.suffix, b.suffix)
        })
    }
}

// name_without_inst returns name if name has no brackets. If name contains
// brackets, then it returns name with all the contents between (and including)
// the outermost left and right bracket removed.
// Adapted from debug/gosym/symtab.go:Sym.nameWithoutInst.
function name_without_inst(name: string) -> string {
    let start = strings::index(name, "[")
    if start < 0 {
        return name
    }
    let end = strings::last_index(name, "]")
    if end < 0 {
        return name
    }
    return name[0..<start] + name[end + 1..]
}

// split_example_name attempts to split example name s at index i,
// and reports if that produces a valid split. The suffix may be
// absent. Otherwise, it must start with a lower-case letter and
// be preceded by '_'.
// One of i == s.length() or s[i] == '_' must be true.
function split_example_name(s: string, i: integer) -> (string, string, boolean) {
    let mutable prefix: string = ""
    let mutable suffix: string = ""
    if i == s.length() {
        return (s, "", true)
    }
    if i == s.length() - 1 {
        return ("", "", false)
    }
    (prefix, suffix) = (s[..<i], s[i + 1..])
    return (prefix, suffix, is_example_suffix(suffix))
}

function is_example_suffix(s: string) -> boolean {
    let (r, size) = utf8::decode_rune_in_string(s)
    return size > 0 and unicode::is_lower(r)
}

// update_basic_lit_pos updates lit.Pos,
// ensuring that lit.End is displaced by the same amount.
// (See https://go.dev/issue/76395.)
function update_basic_lit_pos(mutable lit: &ast::BasicLit, pos: token::Pos) {
    let len = lit.end() - lit.pos()
    lit.value_pos = pos
    if lit.value_end.is_valid() {
        lit.value_end = pos + len
    }
}
