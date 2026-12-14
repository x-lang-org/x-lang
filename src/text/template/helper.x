// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Helper functions to make constructing templates easier.

// Translated from go1.27.5 src/text/template/helper.go
module template

import fmt
import io.fs
import os
import path
import path.filepath

// must is a helper that wraps a call to a function returning (`&Template`, error)
// and panics if the error is non-nil. It is intended for use in variable
// initializations such as
// var t = template.Must(template.New("name").Parse("text"))
export function must(t: &Template, err: Error) -> &Template {
    if err != nil {
        panic(err)
    }
    return t
}

// parse_files creates a new `Template` and parses the template definitions from
// the named files. The returned template's name will have the base name and
// parsed contents of the first file. There must be at least one file.
// If an error occurs, parsing stops and the returned *Template is nil.
// When parsing multiple files with the same name in different directories,
// the last one mentioned will be the one that results.
// For instance, ParseFiles("a/foo", "b/foo") stores "b/foo" as the template
// named "foo", while "a/foo" is unavailable.
export function parse_files(filenames: [string]...) -> (&Template, Error) {
    return parse_files_inner(nil, read_file_os, filenames...)
}

// Template.parse_files parses the named files and associates the resulting templates with
// t. If an error occurs, parsing stops and the returned template is nil;
// otherwise it is t. There must be at least one file.
// Since the templates created by ParseFiles are named by the base
// (see `filepath::base`) names of the argument files, t should usually have the
// name of one of the (base) names of the files. If it does not, depending on
// t's contents before calling ParseFiles, t.Execute may fail. In that
// case use t.ExecuteTemplate to execute a valid template.
// When parsing multiple files with the same name in different directories,
// the last one mentioned will be the one that results.
export function (mutable t: &Template).parse_files(filenames: [string]...) -> (&Template, Error) {
    t.init()
    return parse_files_inner(t, read_file_os, filenames...)
}

// parse_files_inner is the helper for the method and function. If the argument
// template is nil, it is created from the first file.
function parse_files_inner(mutable t: &Template, read_file: (string) -> (string, [byte], Error), filenames: [string]...) -> (&Template, Error) {
    if filenames.length() == 0 {
        return (nil, fmt::errorf("template: no files named in call to ParseFiles"))
    }
    for filename in filenames {
        let (name, b, mutable err) = read_file(filename)
        if err != nil {
            return (nil, err)
        }
        let s = b as string
        let mutable tmpl: &Template = nil
        if t == nil {
            t = new(name)
        }
        if name == t.name() {
            tmpl = t
        } else {
            tmpl = t.new(name)
        }
        (_, err) = tmpl.parse(s)
        if err != nil {
            return (nil, err)
        }
    }
    return (t, nil)
}

// parse_glob creates a new `Template` and parses the template definitions from
// the files identified by the pattern. The files are matched according to the
// semantics of `filepath::match`, and the pattern must match at least one file.
// The returned template will have the `filepath::base` name and (parsed)
// contents of the first file matched by the pattern. ParseGlob is equivalent to
// calling `parse_files` with the list of files matched by the pattern.
// When parsing multiple files with the same name in different directories,
// the last one mentioned will be the one that results.
export function parse_glob(pattern: string) -> (&Template, Error) {
    return parse_glob_inner(nil, pattern)
}

// Template.parse_glob parses the template definitions in the files identified by the
// pattern and associates the resulting templates with t. The files are matched
// according to the semantics of `filepath::match`, and the pattern must match at
// least one file. ParseGlob is equivalent to calling `Template.parse_files` with
// the list of files matched by the pattern.
// When parsing multiple files with the same name in different directories,
// the last one mentioned will be the one that results.
export function (mutable t: &Template).parse_glob(pattern: string) -> (&Template, Error) {
    t.init()
    return parse_glob_inner(t, pattern)
}

// parse_glob_inner is the implementation of the function and method ParseGlob.
function parse_glob_inner(t: &Template, pattern: string) -> (&Template, Error) {
    let (filenames, err) = filepath::glob(pattern)
    if err != nil {
        return (nil, err)
    }
    if filenames.length() == 0 {
        return (nil, fmt::errorf("template: pattern matches no files: %#q", pattern))
    }
    return parse_files_inner(t, read_file_os, filenames...)
}

// parse_fs is like `Template.parse_files` or `Template.parse_glob` but reads from the file system fsys
// instead of the host operating system's file system.
// It accepts a list of glob patterns (see `path::match`).
// (Note that most file names serve as glob patterns matching only themselves.)
export function parse_fs(fsys: fs::FS, patterns: [string]...) -> (&Template, Error) {
    return parse_fs_inner(nil, fsys, patterns)
}

// Template.parse_fs is like `Template.parse_files` or `Template.parse_glob` but reads from the file system fsys
// instead of the host operating system's file system.
// It accepts a list of glob patterns (see `path::match`).
// (Note that most file names serve as glob patterns matching only themselves.)
export function (mutable t: &Template).parse_fs(fsys: fs::FS, patterns: [string]...) -> (&Template, Error) {
    t.init()
    return parse_fs_inner(t, fsys, patterns)
}

function parse_fs_inner(t: &Template, fsys: fs::FS, patterns: [string]) -> (&Template, Error) {
    let mutable filenames: [string] = nil
    for pattern in patterns {
        let (list, err) = fs::glob(fsys, pattern)
        if err != nil {
            return (nil, err)
        }
        if list.length() == 0 {
            return (nil, fmt::errorf("template: pattern matches no files: %#q", pattern))
        }
        filenames = filenames.extend(list)
    }
    return parse_files_inner(t, read_file_fs(fsys), filenames...)
}

function read_file_os(file: string) -> (string, [byte], Error) {
    let mutable name: string = ""
    let mutable b: [byte] = nil
    let mutable err: Error = nil
    name = filepath::base(file)
    (b, err) = os::read_file(file)
    return (name, b, err)
}

function read_file_fs(fsys: fs::FS) -> (string) -> (string, [byte], Error) {
    return function(file: string) -> (string, [byte], Error) {
        let mutable name: string = ""
        let mutable b: [byte] = nil
        let mutable err: Error = nil
        name = path::base(file)
        (b, err) = fs::read_file(fsys, file)
        return (name, b, err)
    }
}
