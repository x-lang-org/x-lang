// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/filter.go
module ast

import go.token
import slices

// export_filter is a special filter function to extract exported nodes.
function export_filter(name: string) -> boolean {
    return is_exported(name)
}

// file_exports trims the AST for a Go source file in place such that
// only exported nodes remain: all top-level identifiers which are not exported
// and their associated information (such as type, initial value, or function
// body) are removed. Non-exported fields and methods of exported types are
// stripped. The `File.comments` list is not changed.
// FileExports reports whether there are exported declarations.
export function file_exports(src: &File) -> boolean {
    return filter_file_inner(src, export_filter, true)
}

// package_exports trims the AST for a Go package in place such that
// only exported nodes remain. The pkg.Files list is not changed, so that
// file names and top-level package comments don't get lost.
// PackageExports reports whether there are exported declarations;
// it returns false otherwise.
// Deprecated: use the type checker [go/types] instead of `Package`;
// see `Object`. Alternatively, use `file_exports`.
export function package_exports(pkg: &Package) -> boolean {
    return filter_package_inner(pkg, export_filter, true)
}

export type Filter = (string) -> boolean

function filter_ident_list(mutable list: [&Ident], f: Filter) -> [&Ident] {
    let mutable j = 0
    for x in list {
        if f(x.name) {
            list[j] = x
            j += 1
        }
    }
    return list[0..<j]
}

// field_name assumes that x is the type of an anonymous field and
// returns the corresponding field name. If x is not an acceptable
// anonymous field, the result is nil.
function field_name(x: Expr) -> &Ident {
    when x is {
        &Ident as t => {
            return t
        }
        &SelectorExpr as t => {
            {
                let (_, ok) = try_as<&Ident>(t.x)
                if ok {
                    return t.sel
                }
            }
        }
        &StarExpr as t => {
            return field_name(t.x)
        }
    }
    return nil
}

function filter_field_list(mutable fields: &FieldList, filter: Filter, export_item: boolean) -> boolean {
    let mutable removed_fields: boolean = false
    if fields == nil {
        return false
    }
    let mutable list = fields.list
    let mutable j = 0
    for f in list {
        let mutable keep_field = false
        if f.names.length() == 0 {
            let name = field_name(f.type)
            keep_field = name != nil and filter(name.name)
        } else {
            let n = f.names.length()
            f.names = filter_ident_list(f.names, filter)
            if f.names.length() < n {
                removed_fields = true
            }
            keep_field = f.names.length() > 0
        }
        if keep_field {
            if export_item {
                filter_type(f.type, filter, export_item)
            }
            list[j] = f
            j += 1
        }
    }
    if j < list.length() {
        removed_fields = true
    }
    fields.list = list[0..<j]
    return removed_fields
}

function filter_composite_lit(mutable lit: &CompositeLit, filter: Filter, export_item: boolean) {
    let n = lit.elts.length()
    lit.elts = filter_expr_list(lit.elts, filter, export_item)
    if lit.elts.length() < n {
        lit.incomplete = true
    }
}

function filter_expr_list(mutable list: [Expr], filter: Filter, export_item: boolean) -> [Expr] {
    let mutable j = 0
    for exp in list {
        when exp is {
            &CompositeLit as x => {
                filter_composite_lit(x, filter, export_item)
            }
            &KeyValueExpr as x => {
                {
                    let (x, ok) = try_as<&Ident>(x.key)
                    if ok and not filter(x.name) {
                        continue
                    }
                }
                {
                    let (x, ok) = try_as<&CompositeLit>(x.value)
                    if ok {
                        filter_composite_lit(x, filter, export_item)
                    }
                }
            }
        }
        list[j] = exp
        j += 1
    }
    return list[0..<j]
}

function filter_param_list(fields: &FieldList, filter: Filter, export_item: boolean) -> boolean {
    if fields == nil {
        return false
    }
    let mutable b: boolean = false
    for f in fields.list {
        if filter_type(f.type, filter, export_item) {
            b = true
        }
    }
    return b
}

function filter_type(typ: Expr, f: Filter, export_item: boolean) -> boolean {
    when typ is {
        &Ident as t => {
            return f(t.name)
        }
        &ParenExpr as t => {
            return filter_type(t.x, f, export_item)
        }
        &ArrayType as t => {
            return filter_type(t.elt, f, export_item)
        }
        &StructType as t => {
            if filter_field_list(t.fields, f, export_item) {
                t.incomplete = true
            }
            return t.fields.list.length() > 0
        }
        &FuncType as t => {
            let b1 = filter_param_list(t.params, f, export_item)
            let b2 = filter_param_list(t.results, f, export_item)
            return b1 or b2
        }
        &InterfaceType as t => {
            if filter_field_list(t.methods, f, export_item) {
                t.incomplete = true
            }
            return t.methods.list.length() > 0
        }
        &MapType as t => {
            let b1 = filter_type(t.key, f, export_item)
            let b2 = filter_type(t.value, f, export_item)
            return b1 or b2
        }
        &ChanType as t => {
            return filter_type(t.value, f, export_item)
        }
    }
    return false
}

function filter_spec(spec: Spec, f: Filter, export_item: boolean) -> boolean {
    when spec is {
        &ValueSpec as s => {
            s.names = filter_ident_list(s.names, f)
            s.values = filter_expr_list(s.values, f, export_item)
            if s.names.length() > 0 {
                if export_item {
                    filter_type(s.type, f, export_item)
                }
                return true
            }
        }
        &TypeSpec as s => {
            if f(s.name.name) {
                if export_item {
                    filter_type(s.type, f, export_item)
                }
                return true
            }
            if not export_item {
                return filter_type(s.type, f, export_item)
            }
        }
    }
    return false
}

function filter_spec_list(mutable list: [Spec], f: Filter, export_item: boolean) -> [Spec] {
    let mutable j = 0
    for s in list {
        if filter_spec(s, f, export_item) {
            list[j] = s
            j += 1
        }
    }
    return list[0..<j]
}

// filter_decl trims the AST for a Go declaration in place by removing
// all names (including struct field and interface method names, but
// not from parameter lists) that don't pass through the filter f.
// FilterDecl reports whether there are any declared names left after
// filtering.
export function filter_decl(decl: Decl, f: Filter) -> boolean {
    return filter_decl_inner(decl, f, false)
}

function filter_decl_inner(decl: Decl, f: Filter, export_item: boolean) -> boolean {
    when decl is {
        &GenDecl as d => {
            d.specs = filter_spec_list(d.specs, f, export_item)
            return d.specs.length() > 0
        }
        &FuncDecl as d => {
            return f(d.name.name)
        }
    }
    return false
}

// filter_file trims the AST for a Go file in place by removing all
// names from top-level declarations (including struct field and
// interface method names, but not from parameter lists) that don't
// pass through the filter f. If the declaration is empty afterwards,
// the declaration is removed from the AST. Import declarations are
// always removed. The `File.comments` list is not changed.
// FilterFile reports whether there are any top-level declarations
// left after filtering.
export function filter_file(src: &File, f: Filter) -> boolean {
    return filter_file_inner(src, f, false)
}

function filter_file_inner(mutable src: &File, f: Filter, export_item: boolean) -> boolean {
    let mutable j = 0
    for d in src.decls {
        if filter_decl_inner(d, f, export_item) {
            src.decls[j] = d
            j += 1
        }
    }
    src.decls = src.decls[0..<j]
    return j > 0
}

// filter_package trims the AST for a Go package in place by removing
// all names from top-level declarations (including struct field and
// interface method names, but not from parameter lists) that don't
// pass through the filter f. If the declaration is empty afterwards,
// the declaration is removed from the AST. The pkg.Files list is not
// changed, so that file names and top-level package comments don't get
// lost.
// FilterPackage reports whether there are any top-level declarations
// left after filtering.
// Deprecated: use the type checker [go/types] instead of `Package`;
// see `Object`. Alternatively, use `filter_file`.
export function filter_package(pkg: &Package, f: Filter) -> boolean {
    return filter_package_inner(pkg, f, false)
}

function filter_package_inner(pkg: &Package, f: Filter, export_item: boolean) -> boolean {
    let mutable has_decls = false
    for src in pkg.files.values() {
        if filter_file_inner(src, f, export_item) {
            has_decls = true
        }
    }
    return has_decls
}

// The MergeMode flags control the behavior of `merge_package_files`.
// Deprecated: use the type checker [go/types] instead of `Package`;
// see `Object`.
export type MergeMode = uint

// If set, duplicate function declarations are excluded.
export const FILTER_FUNC_DUPLICATES: MergeMode = 1

// If set, comments that are not associated with a specific
// AST node (as Doc or Comment) are excluded.
export const FILTER_UNASSOCIATED_COMMENTS: MergeMode = 2

// If set, duplicate import declarations are excluded.
export const FILTER_IMPORT_DUPLICATES: MergeMode = 4

// name_of returns the function (foo) or method name (foo.bar) for
// the given function declaration. If the AST is incorrect for the
// receiver, it assumes a function instead.
function name_of(f: &FuncDecl) -> string {
    {
        let r = f.recv
        if r != nil and r.list.length() == 1 {
            let mutable t = r.list[0].type
            {
                let (p, _) = try_as<&StarExpr>(t)
                if p != nil {
                    t = p.x
                }
            }
            {
                let (p, _) = try_as<&Ident>(t)
                if p != nil {
                    return p.name + "." + f.name.name
                }
            }
        }
    }
    return f.name.name
}

// separator is an empty //-style comment that is interspersed between
// different comment groups when they are concatenated into a single group
let separator = &Comment { slash: token::NO_POS, text: "//" }

// merge_package_files creates a file AST by merging the ASTs of the
// files belonging to a package. The mode flags control merging behavior.
// Deprecated: this function is poorly specified and has unfixable
// bugs; also `Package` is deprecated.
export function merge_package_files(pkg: &Package, mode: MergeMode) -> &File {
    let mutable ndocs = 0
    let mutable ncomments = 0
    let mutable ndecls = 0
    let mutable filenames = ([string])::with_length(pkg.files.length())
    let mutable min_pos: token::Pos = 0
    let mutable max_pos: token::Pos = 0
    let mutable i = 0
    for (filename, f) in pkg.files {
        filenames[i] = filename
        if f.doc != nil {
            ndocs += f.doc.list.length() + 1
        }
        ncomments += f.comments.length()
        ndecls += f.decls.length()
        if i == 0 or f.file_start < min_pos {
            min_pos = f.file_start
        }
        if i == 0 or f.file_end > max_pos {
            max_pos = f.file_end
        }
        i += 1
    }
    slices::sort(filenames)
    let mutable doc: &CommentGroup = nil
    let mutable pos: token::Pos = 0
    if ndocs > 0 {
        let mutable list = ([&Comment])::with_length(ndocs - 1)
        let mutable i = 0
        for filename in filenames {
            let f = pkg.files[filename]
            if f.doc != nil {
                if i > 0 {
                    list[i] = separator
                    i += 1
                }
                for c in f.doc.list {
                    list[i] = c
                    i += 1
                }
                if f.package > pos {
                    pos = f.package
                }
            }
        }
        doc = &CommentGroup { list: list }
    }
    let mutable decls: [Decl] = nil
    if ndecls > 0 {
        decls = ([Decl])::with_length(ndecls)
        let mutable funcs = ({string: integer})::new()
        let mutable i = 0
        let mutable n = 0
        for filename in filenames {
            let f = pkg.files[filename]
            for d in f.decls {
                if mode & FILTER_FUNC_DUPLICATES != 0 {
                    {
                        let (f, is_fun) = try_as<&FuncDecl>(d)
                        if is_fun {
                            let name = name_of(f)
                            {
                                let (j, exists) = funcs[name]
                                if exists {
                                    if decls[j] != nil and (assert_as<&FuncDecl>(decls[j])).doc == nil {
                                        decls[j] = nil
                                    } else {
                                        d = nil
                                    }
                                    n += 1
                                } else {
                                    funcs[name] = i
                                }
                            }
                        }
                    }
                }
                decls[i] = d
                i += 1
            }
        }
        if n > 0 {
            i = 0
            for d in decls {
                if d != nil {
                    decls[i] = d
                    i += 1
                }
            }
            decls = decls[0..<i]
        }
    }
    let mutable imports: [&ImportSpec] = nil
    if mode & FILTER_IMPORT_DUPLICATES != 0 {
        let mutable seen = ({string: boolean})::new()
        for filename in filenames {
            let f = pkg.files[filename]
            for imp in f.imports {
                {
                    let path = imp.path.value
                    if not seen[path] {
                        imports = imports.appending(imp)
                        seen[path] = true
                    }
                }
            }
        }
    } else {
        for filename in filenames {
            let f = pkg.files[filename]
            imports = imports.extend(f.imports)
        }
    }
    let mutable comments: [&CommentGroup] = nil
    if mode & FILTER_UNASSOCIATED_COMMENTS == 0 {
        comments = ([&CommentGroup])::with_length(ncomments)
        let mutable i = 0
        for filename in filenames {
            let f = pkg.files[filename]
            i += comments[i..].copy_from(f.comments)
        }
    }
    return &File {
        doc: doc,
        package: pos,
        name: new_ident(pkg.name),
        decls: decls,
        file_start: min_pos,
        file_end: max_pos,
        scope: pkg.scope,
        imports: imports,
        unresolved: nil,
        comments: comments,
        go_version: "",
    }
}
