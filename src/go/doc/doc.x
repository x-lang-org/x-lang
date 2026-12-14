// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package doc extracts source code documentation from a Go AST.

// Translated from go1.27.5 src/go/doc/doc.go
module doc

import fmt
import go.ast
import go.doc.comment
import go.token
import strings

// Package is the documentation for an entire package.
export struct Package {
    export doc: string,
    export name: string,
    export import_path: string,
    export imports: [string],
    export filenames: [string],
    export notes: {string: [&Note]},
    export bugs: [string],
    export consts: [&Value],
    export types: [&Type],
    export vars: [&Value],
    export funcs: [&Func],
    export examples: [&Example],
    import_by_name: {string: string},
    syms: {string: boolean},
}

// Value is the documentation for a (possibly grouped) var or const declaration.
export struct Value {
    export doc: string,
    export names: [string],
    export decl: &ast::GenDecl,
    order: integer,
}

// Type is the documentation for a type declaration.
export struct Type {
    export doc: string,
    export name: string,
    export decl: &ast::GenDecl,
    export consts: [&Value],
    export vars: [&Value],
    export funcs: [&Func],
    export methods: [&Func],
    export examples: [&Example],
}

// Func is the documentation for a func declaration.
export struct Func {
    export doc: string,
    export name: string,
    export decl: &ast::FuncDecl,
    export recv: string,
    export orig: string,
    export level: integer,
    export examples: [&Example],
}

// A Note represents a marked comment starting with "MARKER(uid): note body".
// Any note with a marker of 2 or more upper case [A-Z] letters and a uid of
// at least one character is recognized. The ":" following the uid is optional.
// Notes are collected in the Package.Notes map indexed by the notes marker.
export struct Note {
    export pos: token::Pos,
    export end: token::Pos,
    export uid: string,
    export body: string,
}

// Mode values control the operation of `new` and `new_from_files`.
export type Mode = integer

// ALL_DECLS says to extract documentation for all package-level
// declarations, not just exported ones.
export const ALL_DECLS: Mode = 1

// ALL_METHODS says to show all embedded methods, not just the ones of
// invisible (unexported) anonymous fields.
export const ALL_METHODS: Mode = 2

// PRESERVE_AST says to leave the AST unmodified. Originally, pieces of
// the AST such as function bodies were nil-ed out to save memory in
// godoc, but not all programs want that behavior.
export const PRESERVE_AST: Mode = 4

// new computes the package documentation for the given package AST.
// New takes ownership of the AST pkg and may edit or overwrite it.
// To have the `examples` fields populated, use `new_from_files` and include
// the package's _test.go files.
export function new(pkg: &ast::Package, import_path: string, mode: Mode) -> &Package {
    let mutable r = Reader {}
    r.read_package(pkg, mode)
    r.compute_method_sets()
    r.cleanup_types()
    let mutable p = &Package {
        doc: r.doc,
        name: pkg.name,
        import_path: import_path,
        imports: sorted_keys(r.imports),
        filenames: r.filenames,
        notes: r.notes,
        bugs: note_bodies(r.notes["BUG"]),
        consts: sorted_values(r.values, token::CONST),
        types: sorted_types(r.types, mode & ALL_METHODS != 0),
        vars: sorted_values(r.values, token::VAR),
        funcs: sorted_funcs(r.funcs, true),
        import_by_name: r.import_by_name,
        syms: ({string: boolean})::new(),
    }
    p.collect_values(p.consts)
    p.collect_values(p.vars)
    p.collect_types(p.types)
    p.collect_funcs(p.funcs)
    return p
}

function (mutable p: &Package).collect_values(values: [&Value]) {
    for v in values {
        for name in v.names {
            p.syms[name] = true
        }
    }
}

function (mutable p: &Package).collect_types(types: [&Type]) {
    for t in types {
        if p.syms[t.name] {
            continue
        }
        p.syms[t.name] = true
        p.collect_values(t.consts)
        p.collect_values(t.vars)
        p.collect_funcs(t.funcs)
        p.collect_funcs(t.methods)
        p.collect_interface_methods(t)
        p.collect_struct_fields(t)
    }
}

function (mutable p: &Package).collect_funcs(funcs: [&Func]) {
    for f in funcs {
        if f.recv != "" {
            let mutable r = strings::trim_prefix(f.recv, "*")
            {
                let i = strings::index_byte(r, '[')
                if i >= 0 {
                    r = r[..<i]
                }
            }
            p.syms[r + "." + f.name] = true
        } else {
            p.syms[f.name] = true
        }
    }
}

// Package.collect_interface_methods adds methods of interface types within t to p.syms.
// Note that t.Methods will contain methods of non-interface types, but not interface types.
// Adding interface methods to t.Methods might make sense, but would cause us to
// include those methods in the documentation index. Adding interface methods to p.syms
// here allows us to linkify references like [io.Reader.Read] without making any other
// changes to the documentation formatting at this time.
// If we do start adding interface methods to t.Methods in the future,
// collectInterfaceMethods can be dropped as redundant with collectFuncs(t.Methods).
function (mutable p: &Package).collect_interface_methods(t: &Type) {
    for s in t.decl.specs {
        let (spec, ok) = try_as<&ast::TypeSpec>(s)
        if not ok {
            continue
        }
        let (list, is_struct) = fields(spec.type)
        if is_struct {
            continue
        }
        for field in list {
            for name in field.names {
                p.syms[t.name + "." + name.name] = true
            }
        }
    }
}

function (mutable p: &Package).collect_struct_fields(t: &Type) {
    for s in t.decl.specs {
        let (spec, ok) = try_as<&ast::TypeSpec>(s)
        if not ok {
            continue
        }
        let (list, is_struct) = fields(spec.type)
        if not is_struct {
            continue
        }
        for field in list {
            for name in field.names {
                p.syms[t.name + "." + name.name] = true
            }
        }
    }
}

// new_from_files computes documentation for a package.
// The package is specified by a list of *ast.Files and corresponding
// file set, which must not be nil.
// NewFromFiles uses all provided files when computing documentation,
// so it is the caller's responsibility to provide only the files that
// match the desired build context. "go/build".Context.MatchFile can
// be used for determining whether a file matches a build context with
// the desired GOOS and GOARCH values, and other build constraints.
// The import path of the package is specified by importPath.
// Examples found in _test.go files are associated with the corresponding
// type, function, method, or the package, based on their name.
// If the example has a suffix in its name, it is set in the
// `Example.suffix` field. `examples` with malformed names are skipped.
// Optionally, a single extra argument of type `Mode` can be provided to
// control low-level aspects of the documentation extraction behavior.
// NewFromFiles takes ownership of the AST files and may edit them,
// unless the PreserveAST Mode bit is on.
export function new_from_files(mutable fset: &token::FileSet, files: [&ast::File], import_path: string, opts: [any]...) -> (&Package, Error) {
    if fset == nil {
        panic(fmt::errorf("doc.NewFromFiles: no token.FileSet provided (fset == nil)"))
    }
    let mutable mode: Mode = 0
    when opts.length() is {
        0 => {
        }
        1 => {
            let (m, ok) = try_as<Mode>(opts[0])
            if not ok {
                panic(fmt::errorf("doc.NewFromFiles: option argument type must be doc.Mode"))
            }
            mode = m
        }
        _ => {
            panic(fmt::errorf("doc.NewFromFiles: there must not be more than 1 option argument"))
        }
    }
    let mutable pkg_name: string = ""
    let mutable go_files = ({string: &ast::File})::new()
    let mutable test_go_files: [&ast::File] = nil
    for (i, file) in files {
        let mutable f = fset.file(file.pos())
        if f == nil {
            return (nil, fmt::errorf("file files[%d] is not found in the provided file set", i))
        }
        {
            let filename = f.name()
            when {
                strings::has_suffix(filename, "_test.go") => {
                    test_go_files = test_go_files.appending(file)
                }
                strings::has_suffix(filename, ".go") => {
                    pkg_name = file.name.name
                    go_files[filename] = file
                }
                _ => {
                    return (nil, fmt::errorf("file files[%d] filename %q does not have a .go extension", i, filename))
                }
            }
        }
    }
    let pkg = &ast::Package { name: pkg_name, files: go_files }
    let p = new(pkg, import_path, mode)
    classify_examples(p, examples(test_go_files...))
    return (p, nil)
}

// Package.lookup_sym reports whether the package has a given symbol or method.
// If recv == "", HasSym reports whether the package has a top-level
// const, func, type, or var named name.
// If recv != "", HasSym reports whether the package has a type
// named recv with a method named name.
function (p: &Package).lookup_sym(recv: string, name: string) -> boolean {
    if recv != "" {
        return p.syms[recv + "." + name]
    }
    return p.syms[name]
}

// Package.lookup_package returns the import path identified by name
// in the given package. If name uniquely identifies a single import,
// then lookupPackage returns that import.
// If multiple packages are imported as name, importPath returns "", false.
// Otherwise, if name is the name of p itself, importPath returns "", true,
// to signal a reference to p.
// Otherwise, importPath returns "", false.
function (p: &Package).lookup_package(name: string) -> (string, boolean) {
    {
        let (path, ok) = p.import_by_name[name]
        if ok {
            if path == "" {
                return ("", false)
            }
            return (path, true)
        }
    }
    if p.name == name {
        return ("", true)
    }
    return ("", false)
}

// Package.parser returns a doc comment parser configured
// for parsing doc comments from package p.
// Each call returns a new parser, so that the caller may
// customize it before use.
export function (p: &Package).parser() -> &comment::Parser {
    return &comment::Parser { lookup_package: p.lookup_package, lookup_sym: p.lookup_sym }
}

// Package.printer returns a doc comment printer configured
// for printing doc comments from package p.
// Each call returns a new printer, so that the caller may
// customize it before use.
export function (p: &Package).printer() -> &comment::Printer {
    return &comment::Printer {}
}

// Package.html returns formatted HTML for the doc comment text.
// To customize details of the HTML, use `Package.printer`
// to obtain a `comment::Printer`, and configure it
// before calling its HTML method.
export function (mutable p: &Package).html(text: string) -> [byte] {
    return p.printer().html(p.parser().parse(text))
}

// Package.markdown returns formatted Markdown for the doc comment text.
// To customize details of the Markdown, use `Package.printer`
// to obtain a `comment::Printer`, and configure it
// before calling its Markdown method.
export function (mutable p: &Package).markdown(text: string) -> [byte] {
    return p.printer().markdown(p.parser().parse(text))
}

// Package.text returns formatted text for the doc comment text,
// wrapped to 80 Unicode code points and using tabs for
// code block indentation.
// To customize details of the formatting, use `Package.printer`
// to obtain a `comment::Printer`, and configure it
// before calling its Text method.
export function (mutable p: &Package).text(text: string) -> [byte] {
    return p.printer().text(p.parser().parse(text))
}
