// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/imports.go
module refactor

import go.ast
import go.token
import go.types
import path as pathpkg
import strconv
import "golang.org/x/tools/internal/packagepath"

// add_import returns the prefix (either "pkg." or "") that should be
// used to qualify references to the desired symbol (member) imported
// from the specified package, plus any necessary edits to the file's
// import declaration to add a new import.
// If the import already exists, and is accessible at pos, AddImport
// returns the existing name and no edits. (If the existing import is
// a dot import, the prefix is "".)
// Otherwise, it adds a new import, using a local name derived from
// the preferred name. To request a blank import, use a preferredName
// of "_", and discard the prefix result; member is ignored in this
// case.
// AddImport accepts the caller's implicit claim that the imported
// package declares member.
// AddImport does not mutate its arguments.
export function add_import(mutable info: &types::Info, file: &ast::File, preferred_name: string, pkgpath: string, member: string, pos: token::Pos) -> (string, [Edit]) {
    let mutable prefix: string = ""
    let mutable scope = info.scopes[file].innermost(pos)
    if scope == nil {
        panic("no enclosing lexical block")
    }
    for spec in file.imports {
        let mutable pkgname = info.pkg_name_of(spec)
        if pkgname != nil and pkgname.imported().path() == pkgpath {
            let name = pkgname.object.name()
            if preferred_name == "_" {
                return ("", nil)
            }
            if name == "." {
                {
                    let (s, _) = scope.lookup_parent(member, pos)
                    if s == info.scopes[file] {
                        return ("", nil)
                    }
                }
            } else {
                {
                    let (_, obj) = scope.lookup_parent(name, pos)
                    if obj == pkgname {
                        return (name + ".", nil)
                    }
                }
            }
        }
    }
    let mutable new_name = preferred_name
    if preferred_name != "_" {
        new_name = fresh_name(scope, pos, preferred_name)
        prefix = new_name + "."
    }
    if new_name == preferred_name and new_name == pathpkg::base(pkgpath) {
        new_name = ""
    }
    return (prefix, add_import_edits(file, new_name, pkgpath))
}

// add_import_edits returns the edits to add an import of the specified
// package, without any analysis of whether this is necessary or safe.
// If name is nonempty, it is used as an explicit `ImportSpec.name`.
// A sequence of calls to AddImportEdits that each add the file's
// first import (or in a file that does not have a grouped import) may
// result in multiple import declarations, rather than a single one
// with multiple ImportSpecs. However, a subsequent run of
// x/tools/cmd/goimports ([imports.Process]) will combine them.
// AddImportEdits does not mutate the AST.
export function add_import_edits(file: &ast::File, name: string, pkgpath: string) -> [Edit] {
    let mutable new_text = strconv::quote(pkgpath)
    if name != "" {
        new_text = name + " " + new_text
    }
    let decl0 = file.decls[0]
    let mutable before = decl0.pos()
    when decl0 is {
        &ast::GenDecl as decl0 => {
            if decl0.doc != nil {
                before = decl0.doc.pos()
            }
        }
        &ast::FuncDecl as decl0 => {
            if decl0.doc != nil {
                before = decl0.doc.pos()
            }
        }
    }
    let mutable pos: token::Pos = 0
    {
        let (gd, ok) = try_as<&ast::GenDecl>(decl0)
        if ok and gd.tok == token::IMPORT and gd.rparen.is_valid() {
            if packagepath::is_std_package(pkgpath) and gd.specs.length() > 0 {
                let mutable first = assert_as<&ast::ImportSpec>(gd.specs[0])
                pos = first.pos()
                if not packagepath::is_std_package(first.path.value) {
                    new_text += "\n"
                }
                new_text += "\n\t"
            } else {
                pos = gd.rparen
                new_text = "\t" + new_text + "\n"
            }
        } else {
            pos = before
            new_text = "import " + new_text + "\n\n"
        }
    }
    return [Edit { pos: pos, end: pos, new_text: new_text as [byte] }]
}
