// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package astutil contains common utilities for working with the Go AST.

// X 0.0.1 — src/cmd/compile/internal/ssa/_gen/vendor/golang.org/x/tools/go/ast/astutil/imports.x
module astutil

import fmt
import go.ast
import go.token
import strconv
import strings

// add_import adds the import path to the file f, if absent.
export function add_import(fset: &token::FileSet, f: &ast::File, path: string) -> boolean {
    return add_named_import(fset, f, "", path)
}

// add_named_import adds the import with the given name and path to the file f, if absent.
// If name is not empty, it is used to rename the import.
// For example, calling
// AddNamedImport(fset, f, "pathpkg", "path")
// adds
// import pathpkg "path"
export function add_named_import(mutable fset: &token::FileSet, mutable f: &ast::File, name: string, path: string) -> boolean {
    if imports_inner(f, name, path) {
        return false
    }
    let mutable new_import = &ast::ImportSpec { path: &ast::BasicLit { kind: token::STRING, value: strconv::quote(path) } }
    if name != "" {
        new_import.name = &ast::Ident { name: name }
    }
    let mutable best_match = -1
    let mutable last_import = -1
    let mutable imp_decl: &ast::GenDecl = nil
    let mutable imp_index = -1
    let is_third_party_path = is_third_party(path)
    for (i, decl) in f.decls {
        let (gen, ok) = try_as<&ast::GenDecl>(decl)
        if ok and gen.tok == token::IMPORT {
            last_import = i
            if decl_imports(gen, "C") {
                continue
            }
            if gen.specs.length() == 0 and best_match == -1 {
                imp_decl = gen
            }
            let mutable seen_any_third_party = false
            for (j, spec) in gen.specs {
                let impspec = assert_as<&ast::ImportSpec>(spec)
                let p = import_path(impspec)
                let n = match_len(p, path)
                if n > best_match or (best_match == 0 and not seen_any_third_party and is_third_party_path) {
                    best_match = n
                    imp_decl = gen
                    imp_index = j
                }
                seen_any_third_party = seen_any_third_party or is_third_party(p)
            }
        }
    }
    if imp_decl == nil {
        imp_decl = &ast::GenDecl { tok: token::IMPORT }
        if last_import >= 0 {
            imp_decl.tok_pos = f.decls[last_import].end()
        } else {
            imp_decl.tok_pos = f.package
            let mutable file = fset.file(f.package)
            let pkg_line = file.line(f.package)
            for c in f.comments {
                if file.line(c.pos()) > pkg_line {
                    break
                }
                imp_decl.tok_pos = c.end() + 2
            }
        }
        f.decls = f.decls.appending(nil)
        f.decls[last_import + 2..].copy_from(f.decls[last_import + 1..])
        f.decls[last_import + 1] = imp_decl
    }
    let mutable insert_at = 0
    if imp_index >= 0 {
        insert_at = imp_index + 1
    }
    imp_decl.specs = imp_decl.specs.appending(nil)
    imp_decl.specs[insert_at + 1..].copy_from(imp_decl.specs[insert_at..])
    imp_decl.specs[insert_at] = new_import
    let mutable pos = imp_decl.pos()
    if insert_at > 0 {
        {
            let (mutable spec, ok) = try_as<&ast::ImportSpec>(imp_decl.specs[insert_at - 1])
            if ok and spec.comment != nil {
                pos = spec.comment.end()
            } else {
                pos = imp_decl.specs[insert_at - 1].pos()
            }
        }
    }
    if new_import.name != nil {
        new_import.name.name_pos = pos
    }
    new_import.path.value_pos = pos
    new_import.end_pos = pos
    if imp_decl.specs.length() == 1 {
        imp_decl.lparen = token::NO_POS
    } else if not imp_decl.lparen.is_valid() {
        imp_decl.lparen = imp_decl.specs[0].pos()
    }
    f.imports = f.imports.appending(new_import)
    if f.decls.length() <= 1 {
        return true
    }
    let mutable first: &ast::GenDecl = nil
    {
        let mutable i = 0
        while i < f.decls.length() {
            let decl = f.decls[i]
            let (gen, ok) = try_as<&ast::GenDecl>(decl)
            if not ok or gen.tok != token::IMPORT or decl_imports(gen, "C") {
                i += 1
                continue
            }
            if first == nil {
                first = gen
                i += 1
                continue
            }
            first.lparen = first.pos()
            for spec in gen.specs {
                (assert_as<&ast::ImportSpec>(spec)).path.value_pos = first.pos()
                first.specs = first.specs.appending(spec)
            }
            f.decls = f.decls[..<i].extend(f.decls[i + 1..])
            i -= 1
            i += 1
        }
    }
    return true
}

function is_third_party(import_path: string) -> boolean {
    return strings::contains(import_path, ".")
}

// delete_import deletes the import path from the file f, if present.
// If there are duplicate import declarations, all matching ones are deleted.
export function delete_import(fset: &token::FileSet, f: &ast::File, path: string) -> boolean {
    return delete_named_import(fset, f, "", path)
}

// delete_named_import deletes the import with the given name and path from the file f, if present.
// If there are duplicate import declarations, all matching ones are deleted.
export function delete_named_import(mutable fset: &token::FileSet, mutable f: &ast::File, name: string, path: string) -> boolean {
    let mutable deleted: boolean = false
    let mutable delspecs: [&ast::ImportSpec] = nil
    let mutable delcomments: [&ast::CommentGroup] = nil
    {
        let mutable i = 0
        while i < f.decls.length() {
            let decl = f.decls[i]
            let (mutable gen, ok) = try_as<&ast::GenDecl>(decl)
            if not ok or gen.tok != token::IMPORT {
                i += 1
                continue
            }
            {
                let mutable j = 0
                while j < gen.specs.length() {
                    let spec = gen.specs[j]
                    let mutable impspec = assert_as<&ast::ImportSpec>(spec)
                    if import_name(impspec) != name or import_path(impspec) != path {
                        j += 1
                        continue
                    }
                    delspecs = delspecs.appending(impspec)
                    deleted = true
                    gen.specs[j..].copy_from(gen.specs[j + 1..])
                    gen.specs = gen.specs[..<gen.specs.length() - 1]
                    if gen.specs.length() == 0 {
                        f.decls[i..].copy_from(f.decls[i + 1..])
                        f.decls = f.decls[..<f.decls.length() - 1]
                        i -= 1
                        break
                    } else if gen.specs.length() == 1 {
                        if impspec.doc != nil {
                            delcomments = delcomments.appending(impspec.doc)
                        }
                        if impspec.comment != nil {
                            delcomments = delcomments.appending(impspec.comment)
                        }
                        for cg in f.comments {
                            if cg.end() < impspec.pos() and fset.position(cg.end()).line == fset.position(impspec.pos()).line {
                                delcomments = delcomments.appending(cg)
                                break
                            }
                        }
                        let mutable spec = assert_as<&ast::ImportSpec>(gen.specs[0])
                        if spec.doc != nil {
                            while fset.position(gen.tok_pos).line + 1 < fset.position(spec.doc.pos()).line {
                                fset.file(gen.tok_pos).merge_line(fset.position(gen.tok_pos).line)
                            }
                        }
                        for cg in f.comments {
                            if cg.end() < spec.pos() and fset.position(cg.end()).line == fset.position(spec.pos()).line {
                                while fset.position(gen.tok_pos).line + 1 < fset.position(spec.pos()).line {
                                    fset.file(gen.tok_pos).merge_line(fset.position(gen.tok_pos).line)
                                }
                                break
                            }
                        }
                    }
                    if j > 0 {
                        let last_impspec = assert_as<&ast::ImportSpec>(gen.specs[j - 1])
                        let last_line = fset.position_for(last_impspec.path.value_pos, false).line
                        let line = fset.position_for(impspec.path.value_pos, false).line
                        if line - last_line > 1 or not gen.rparen.is_valid() {
                        } else if line != fset.file(gen.rparen).line_count() {
                            fset.file(gen.rparen).merge_line(line)
                        }
                    }
                    j -= 1
                    j += 1
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < f.imports.length() {
            let imp = f.imports[i]
            for (j, del) in delspecs {
                if imp == del {
                    f.imports[i..].copy_from(f.imports[i + 1..])
                    f.imports = f.imports[..<f.imports.length() - 1]
                    delspecs[j..].copy_from(delspecs[j + 1..])
                    delspecs = delspecs[..<delspecs.length() - 1]
                    i -= 1
                    break
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < f.comments.length() {
            let cg = f.comments[i]
            for (j, del) in delcomments {
                if cg == del {
                    f.comments[i..].copy_from(f.comments[i + 1..])
                    f.comments = f.comments[..<f.comments.length() - 1]
                    delcomments[j..].copy_from(delcomments[j + 1..])
                    delcomments = delcomments[..<delcomments.length() - 1]
                    i -= 1
                    break
                }
            }
            i += 1
        }
    }
    if delspecs.length() > 0 {
        panic(fmt::sprintf("deleted specs from Decls but not Imports: %v", delspecs))
    }
    return deleted
}

// rewrite_import rewrites any import of path oldPath to path newPath.
export function rewrite_import(fset: &token::FileSet, f: &ast::File, old_path: string, new_path: string) -> boolean {
    let mutable rewrote: boolean = false
    for imp in f.imports {
        if import_path(imp) == old_path {
            rewrote = true
            imp.end_pos = imp.end()
            imp.path.value = strconv::quote(new_path)
        }
    }
    return rewrote
}

// uses_import reports whether a given import is used.
// The provided File must have been parsed with syntactic object resolution
// (not using go/parser.SkipObjectResolution).
export function uses_import(f: &ast::File, path: string) -> boolean {
    let mutable used: boolean = false
    if f.scope == nil {
        panic("file f was not parsed with syntactic object resolution")
    }
    let mutable spec = import_spec(f, path)
    if spec == nil {
        return used
    }
    let mutable name = spec.name.string()
    when name is {
        "<nil>" => {
            let last_slash = strings::last_index(path, "/")
            if last_slash == -1 {
                name = path
            } else {
                name = path[last_slash + 1..]
            }
        }
        "_" | "." => {
            return true
        }
    }
    ast::walk(function(n: ast::Node) {
        let (sel, ok) = try_as<&ast::SelectorExpr>(n)
        if ok and is_top_name(sel.x, name) {
            used = true
        }
    } as VisitFn, f)
    return used
}

type VisitFn = (ast::Node) -> unit

export function (fn: VisitFn).visit(node: ast::Node) -> ast::Visitor {
    fn(node)
    return fn
}

// imports_inner reports whether f has an import with the specified name and path.
function imports_inner(f: &ast::File, name: string, path: string) -> boolean {
    for s in f.imports {
        if import_name(s) == name and import_path(s) == path {
            return true
        }
    }
    return false
}

// import_spec returns the import spec if f imports path,
// or nil otherwise.
function import_spec(f: &ast::File, path: string) -> &ast::ImportSpec {
    for s in f.imports {
        if import_path(s) == path {
            return s
        }
    }
    return nil
}

// import_name returns the name of s,
// or "" if the import is not named.
function import_name(s: &ast::ImportSpec) -> string {
    if s.name == nil {
        return ""
    }
    return s.name.name
}

// import_path returns the unquoted import path of s,
// or "" if the path is not properly quoted.
function import_path(s: &ast::ImportSpec) -> string {
    let (t, err) = strconv::unquote(s.path.value)
    if err != nil {
        return ""
    }
    return t
}

// decl_imports reports whether gen contains an import of path.
function decl_imports(gen: &ast::GenDecl, path: string) -> boolean {
    if gen.tok != token::IMPORT {
        return false
    }
    for spec in gen.specs {
        let impspec = assert_as<&ast::ImportSpec>(spec)
        if import_path(impspec) == path {
            return true
        }
    }
    return false
}

// match_len returns the length of the longest path segment prefix shared by x and y.
function match_len(x: string, y: string) -> integer {
    let mutable n = 0
    {
        let mutable i = 0
        while i < x.length() and i < y.length() and x[i] == y[i] {
            if x[i] == '/' {
                n += 1
            }
            i += 1
        }
    }
    return n
}

// is_top_name returns true if n is a top-level unresolved identifier with the given name.
function is_top_name(n: ast::Expr, name: string) -> boolean {
    let (id, ok) = try_as<&ast::Ident>(n)
    return ok and id.name == name and id.obj == nil
}

// imports returns the file imports grouped by paragraph.
export function imports(mutable fset: &token::FileSet, f: &ast::File) -> [[&ast::ImportSpec]] {
    let mutable groups: [[&ast::ImportSpec]] = nil
    for decl in f.decls {
        let (gen_decl, ok) = try_as<&ast::GenDecl>(decl)
        if not ok or gen_decl.tok != token::IMPORT {
            break
        }
        let mutable group = ([&ast::ImportSpec])::with_length(0)
        let mutable last_line: integer = 0
        for spec in gen_decl.specs {
            let import_spec = assert_as<&ast::ImportSpec>(spec)
            let pos = import_spec.path.value_pos
            let line = fset.position(pos).line
            if last_line > 0 and pos > 0 and line - last_line > 1 {
                groups = groups.appending(group)
                group = ([&ast::ImportSpec])::with_length(0)
            }
            group = group.appending(import_spec)
            last_line = line
        }
        groups = groups.appending(group)
    }
    return groups
}
