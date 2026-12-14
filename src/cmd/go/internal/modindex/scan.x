// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modindex/scan.go
module modindex

import cmd.go.internal.base
import cmd.go.internal.fsys
import cmd.go.internal.str
import encoding.json
import errors
import fmt
import go.build
import go.doc
import go.scanner
import go.token
import io.fs
import path.filepath
import strings

// module_walk_err returns filepath.SkipDir if the directory isn't relevant
// when indexing a module or generating a filehash, ErrNotIndexed,
// if the module shouldn't be indexed, and nil otherwise.
function module_walk_err(root: string, path: string, d: fs::DirEntry, err: Error) -> Error {
    if err != nil {
        return err_not_indexed
    }
    if d.is_dir() and path != root {
        {
            let (info, err) = fsys::stat(filepath::join(path, "go.mod"))
            if err == nil and not info.is_dir() {
                return filepath::skip_dir
            }
        }
    }
    if d.type() & fs::MODE_SYMLINK != 0 {
        {
            let (target, err) = fsys::stat(path)
            if err == nil and target.is_dir() {
                return err_not_indexed
            }
        }
    }
    return nil
}

// index_module indexes the module at the given directory and returns its
// encoded representation. It returns ErrNotIndexed if the module can't
// be indexed because it contains symlinks.
function index_module(modroot: string) -> ([byte], Error) {
    fsys::trace("indexModule", modroot)
    let mutable packages: [&RawPackage] = nil
    let root = str::with_file_path_separator(modroot)
    let err = fsys::walk_dir(root, function(path: string, d: fs::DirEntry, err: Error) -> Error {
        {
            let err = module_walk_err(root, path, d, err)
            if err != nil {
                return err
            }
        }
        if not d.is_dir() {
            return nil
        }
        if not strings::has_prefix(path, root) {
            panic(fmt::errorf("path %v in walk doesn't have modroot %v as prefix", path, modroot))
        }
        let rel = path[root.length()..]
        packages = packages.appending(import_raw(modroot, rel))
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    return (encode_module_bytes(packages), nil)
}

// index_package indexes the package at the given directory and returns its
// encoded representation. It returns ErrNotIndexed if the package can't
// be indexed.
function index_package(modroot: string, pkgdir: string) -> [byte] {
    fsys::trace("indexPackage", pkgdir)
    let p = import_raw(modroot, rel_path(pkgdir, modroot))
    return encode_package_bytes(p)
}

// RawPackage holds the information from each package that's needed to
// fill a build.Package once the context is available.
struct RawPackage {
    error: string,
    dir: string,
    source_files: [&RawFile],
}

struct ParseError {
    export error_list: &scanner::ErrorList,
    export error_string: string,
}

// parse_error_to_string converts the error from parsing the file into a string
// representation. A nil error is converted to an empty string, and all other
// errors are converted to a JSON-marshaled parseError struct, with ErrorList
// set for errors of type scanner.ErrorList, and ErrorString set to the error's
// string representation for all other errors.
function parse_error_to_string(mutable err: Error) -> string {
    if err == nil {
        return ""
    }
    let mutable p = ParseError {}
    {
        let (mutable errlist, ok) = try_as<scanner::ErrorList>(err)
        if ok {
            p.error_list = &errlist
        } else {
            p.error_string = err.error()
        }
    }
    let mutable s: [byte] = nil
    (s, err) = json::marshal(p)
    if err != nil {
        panic(err)
    }
    return s as string
}

// parse_error_from_string converts a string produced by parseErrorToString back
// to an error.  An empty string is converted to a nil error, and all
// other strings are expected to be JSON-marshaled parseError structs.
// The two functions are meant to preserve the structure of an
// error of type scanner.ErrorList in a round trip, but may not preserve the
// structure of other errors.
function parse_error_from_string(s: string) -> Error {
    if s == "" {
        return nil
    }
    let mutable p = ParseError {}
    {
        let err = json::unmarshal(s as [byte], &p)
        if err != nil {
            base::fatalf("go: invalid parse error value in index: %q. This indicates a corrupted index. Run \"go clean -cache\" to reset the module cache.", s)
        }
    }
    if p.error_list != nil {
        return *p.error_list
    }
    return errors::new(p.error_string)
}

// RawFile is the struct representation of the file holding all
// information in its fields.
struct RawFile {
    error: string,
    parse_error: string,
    name: string,
    synopsis: string,
    pkg_name: string,
    ignore_file: boolean,
    binary_only: boolean,
    cgo_directives: string,
    go_build_constraint: string,
    plus_build_constraints: [string],
    imports: [RawImport],
    embeds: [Embed],
    directives: [build::Directive],
}

struct RawImport {
    path: string,
    position: token::Position,
}

struct Embed {
    pattern: string,
    position: token::Position,
}

// import_raw fills the rawPackage from the package files in srcDir.
// dir is the package's path relative to the modroot.
function import_raw(modroot: string, reldir: string) -> &RawPackage {
    let mutable p = &RawPackage { dir: reldir }
    let absdir = filepath::join(modroot, reldir)
    if not is_dir(absdir) {
        p.error = fmt::errorf("cannot find package in:\n\t%s", absdir).error()
        return p
    }
    let (entries, err) = fsys::read_dir(absdir)
    if err != nil {
        p.error = err.error()
        return p
    }
    let mutable fset = token::new_file_set()
    for d in entries {
        if d.is_dir() {
            continue
        }
        if d.type() & fs::MODE_SYMLINK != 0 {
            if is_dir(filepath::join(absdir, d.name())) {
                continue
            }
        }
        let name = d.name()
        let ext = name_ext(name)
        if strings::has_prefix(name, "_") or strings::has_prefix(name, ".") {
            continue
        }
        let (mutable info, err) = get_file_info(absdir, name, fset)
        if err == err_non_source {
            continue
        } else if err != nil {
            p.source_files = p.source_files.appending(&RawFile { name: name, error: err.error() })
            continue
        } else if info == nil {
            p.source_files = p.source_files.appending(&RawFile { name: name, ignore_file: true })
            continue
        }
        let mutable rf = &RawFile {
            name: name,
            go_build_constraint: info.go_build_constraint,
            plus_build_constraints: info.plus_build_constraints,
            binary_only: info.binary_only,
            directives: info.directives,
        }
        if info.parsed != nil {
            rf.pkg_name = info.parsed.name.name
        }
        p.source_files = p.source_files.appending(rf)
        if ext != ".go" and ext != ".x" {
            continue
        }
        if info.parse_err != nil {
            rf.parse_error = parse_error_to_string(info.parse_err)
        }
        if info.parsed != nil and info.parsed.doc != nil {
            rf.synopsis = doc::synopsis(info.parsed.doc.text())
        }
        let mutable cgo_directives: [string] = nil
        for imp in info.imports {
            if imp.path == "C" {
                cgo_directives = cgo_directives.extend(extract_cgo_directives(imp.doc.text()))
            }
            rf.imports = rf.imports.appending(RawImport { path: imp.path, position: fset.position(imp.pos) })
        }
        rf.cgo_directives = strings::join(cgo_directives, "\n")
        for emb in info.embeds {
            rf.embeds = rf.embeds.appending(Embed { pattern: emb.pattern, position: emb.pos })
        }
    }
    return p
}

// extract_cgo_directives filters only the lines containing #cgo directives from the input,
// which is the comment on import "C".
function extract_cgo_directives(doc: string) -> [string] {
    let mutable out: [string] = nil
    for line in strings::split_seq(doc, "\n") {
        line = strings::trim_space(line)
        if line.length() < 5 or line[..<4] != "#cgo" or (line[4] != ' ' and line[4] != '\t') {
            continue
        }
        out = out.appending(line)
    }
    return out
}
