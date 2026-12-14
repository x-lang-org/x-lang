// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package embed provides access to files embedded in the running Go program.
//
// Go source files that import "embed" can use the //go:embed directive
// to initialize a variable of type string, []byte, or [FS] with the contents of
// files read from the package directory or subdirectories at compile time.
//
// For example, here are three ways to embed a file named hello.txt
// and then print its contents at run time.
//
// Embedding one file into a string:
//
//	import _ "embed"
//
//	//go:embed hello.txt
//	var s string
//	print(s)
//
// Embedding one file into a slice of bytes:
//
//	import _ "embed"
//
//	//go:embed hello.txt
//	var b []byte
//	print(string(b))
//
// Embedded one or more files into a file system:
//
//	import "embed"
//
//	//go:embed hello.txt
//	var f embed.FS
//	data, _ := f.ReadFile("hello.txt")
//	print(string(data))
//
// # Directives
//
// A //go:embed directive above a variable declaration specifies which files to embed,
// using one or more path.Match patterns.
//
// The directive must immediately precede a line containing the declaration of a single variable.
// Only blank lines and ‘//’ line comments are permitted between the directive and the declaration.
//
// The type of the variable must be a string type, or a slice of a byte type,
// or [FS] (or an alias of [FS]).
//
// For example:
//
//	package server
//
//	import "embed"
//
//	// content holds our static web server content.
//	//go:embed image/* template/*
//	//go:embed html/index.html
//	var content embed.FS
//
// The Go build system will recognize the directives and arrange for the declared variable
// (in the example above, content) to be populated with the matching files from the file system.
//
// The //go:embed directive accepts multiple space-separated patterns for
// brevity, but it can also be repeated, to avoid very long lines when there are
// many patterns. The patterns are interpreted relative to the package directory
// containing the source file. The path separator is a forward slash, even on
// Windows systems. Patterns may not contain ‘.’ or ‘..’ or empty path elements,
// nor may they begin or end with a slash. To match everything in the current
// directory, use ‘*’ instead of ‘.’. To allow for naming files with spaces in
// their names, patterns can be written as Go double-quoted or back-quoted
// string literals.
//
// If a pattern names a directory, all files in the subtree rooted at that directory are
// embedded (recursively), except that files with names beginning with ‘.’ or ‘_’
// are excluded. So the variable in the above example is almost equivalent to:
//
//	// content is our static web server content.
//	//go:embed image template html/index.html
//	var content embed.FS
//
// The difference is that ‘image/*’ embeds ‘image/.tempfile’ while ‘image’ does not.
// Neither embeds ‘image/dir/.tempfile’.
//
// If a pattern begins with the prefix ‘all:’, then the rule for walking directories is changed
// to include those files beginning with ‘.’ or ‘_’. For example, ‘all:image’ embeds
// both ‘image/.tempfile’ and ‘image/dir/.tempfile’.
//
// The //go:embed directive can be used with both exported and unexported variables,
// depending on whether the package wants to make the data available to other packages.
// It can only be used with variables at package scope, not with local variables.
//
// Patterns must not match files outside the package's module, such as ‘.git/*’, symbolic links,
// 'vendor/', or any directories containing go.mod (these are separate modules).
// Patterns must not match files whose names include the special punctuation characters  " * < > ? ` ' | / \ and :.
// Matches for empty directories are ignored. After that, each pattern in a //go:embed line
// must match at least one file or non-empty directory.
//
// If any patterns are invalid or have invalid matches, the build will fail.
//
// # Strings and Bytes
//
// The //go:embed line for a variable of type string or []byte can have only a single pattern,
// and that pattern can match only a single file. The string or []byte is initialized with
// the contents of that file.
//
// The //go:embed directive requires importing "embed", even when using a string or []byte.
// In source files that don't refer to [embed.FS], use a blank import (import _ "embed").
//
// # File Systems
//
// For embedding a single file, a variable of type string or []byte is often best.
// The [FS] type enables embedding a tree of files, such as a directory of static
// web server content, as in the example above.
//
// FS implements the [io/fs] package's [FS] interface, so it can be used with any package that
// understands file systems, including [net/http], [text/template], and [html/template].
//
// For example, given the content variable in the example above, we can write:
//
//	http.Handle("/static/", http.StripPrefix("/static/", http.FileServer(http.FS(content))))
//
//	template.ParseFS(content, "*.tmpl")
//
// # Tools
//
// To support tools that analyze Go packages, the patterns found in //go:embed lines
// are available in “go list” output. See the EmbedPatterns, TestEmbedPatterns,
// and XTestEmbedPatterns fields in the “go help list” output.

// Translated from go1.27.5 src/embed/embed.go
module embed

import errors
import internal.bytealg
import internal.stringslite
import io
import io.fs
import time

// An FS is a read-only collection of files, usually initialized with a //go:embed directive.
// When declared without a //go:embed directive, an FS is an empty file system.
// An FS is a read-only value, so it is safe to use from multiple tasks
// simultaneously and also safe to assign values of type FS to each other.
// FS implements fs.FS, so it can be used with any package that understands
// file system interfaces, including net/http, text/template, and html/template.
// See the package documentation for more details about initializing an FS.
export struct FS {
    files: &[File],
}

// split splits the name into dir and elem as described in the
// comment in the FS struct above. isDir reports whether the
// final trailing slash was present, indicating that name is a directory.
function split(mutable name: string) -> (string, string, boolean) {
    let mutable is_dir: boolean = false
    (name, is_dir) = stringslite::cut_suffix(name, "/")
    let i = bytealg::last_index_byte_string(name, '/')
    if i < 0 {
        return (".", name, is_dir)
    }
    return (name[..<i], name[i + 1..], is_dir)
}

// A file is a single file in the FS.
// It implements fs.FileInfo and fs.DirEntry.
struct File {
    name_field: string,
    data: string,
    hash: [byte; 16],
}

export function (f: &File).name() -> string {
    let (_, elem, _) = split(f.name_field)
    return elem
}

export function (f: &File).size() -> int64 {
    return f.data.length() as int64
}

export function (f: &File).mod_time() -> time::Time {
    return time::Time {}
}

export function (f: &File).is_dir() -> boolean {
    let (_, _, is_dir) = split(f.name_field)
    return is_dir
}

export function (f: &File).sys() -> any {
    return nil
}

export function (mutable f: &File).type() -> fs::FileMode {
    return f.mode().type()
}

export function (f: &File).info() -> (fs::FileInfo, Error) {
    return (f, nil)
}

export function (mutable f: &File).mode() -> fs::FileMode {
    if f.is_dir() {
        return fs::MODE_DIR | 0o555
    }
    return 0o444
}

export function (f: &File).string() -> string {
    return fs::format_file_info(f)
}

// dot_file is a file for the root directory,
// which is omitted from the files list in a FS.
let dot_file = &File { name_field: "./" }

// FS.lookup returns the named file, or nil if it is not present.
function (f: FS).lookup(name: string) -> &File {
    if not fs::valid_path(name) {
        return nil
    }
    if name == "." {
        return dot_file
    }
    if f.files == nil {
        return nil
    }
    let (dir, elem, _) = split(name)
    let mutable files = *f.files
    let i = sort_search(files.length(), function(i: integer) -> boolean {
        let (idir, ielem, _) = split(files[i].name_field)
        return idir > dir or (idir == dir and ielem >= elem)
    })
    if i < files.length() and stringslite::trim_suffix(files[i].name_field, "/") == name {
        return &files[i]
    }
    return nil
}

// FS.read_dir_inner returns the list of files corresponding to the directory dir.
function (f: FS).read_dir_inner(dir: string) -> [File] {
    if f.files == nil {
        return nil
    }
    let files = *f.files
    let i = sort_search(files.length(), function(i: integer) -> boolean {
        let (idir, _, _) = split(files[i].name_field)
        return idir >= dir
    })
    let j = sort_search(files.length(), function(j: integer) -> boolean {
        let (jdir, _, _) = split(files[j].name_field)
        return jdir > dir
    })
    return files[i..<j]
}

// FS.open opens the named file for reading and returns it as an `fs::File`.
// The returned file implements `io::Seeker` and `io::ReaderAt` when the file is not a directory.
export function (f: FS).open(name: string) -> (fs::File, Error) {
    let mutable file = f.lookup(name)
    if file == nil {
        return (nil, &fs::PathError { op: "open", path: name, err: fs::err_not_exist })
    }
    if file.is_dir() {
        return (&OpenDir { f: file, files: f.read_dir_inner(name), offset: 0 }, nil)
    }
    return (&OpenFile { f: file, offset: 0 }, nil)
}

// FS.read_dir reads and returns the entire named directory.
export function (f: FS).read_dir(name: string) -> ([fs::DirEntry], Error) {
    let (file, err) = f.open(name)
    if err != nil {
        return (nil, err)
    }
    let (mutable dir, ok) = try_as<&OpenDir>(file)
    if not ok {
        return (nil, &fs::PathError { op: "read", path: name, err: errors::new("not a directory") })
    }
    let mutable list = ([fs::DirEntry])::with_length(dir.files.length())
    for i in 0..<list.length() {
        list[i] = &dir.files[i]
    }
    return (list, nil)
}

// FS.read_file reads and returns the content of the named file.
export function (f: FS).read_file(name: string) -> ([byte], Error) {
    let (file, err) = f.open(name)
    if err != nil {
        return (nil, err)
    }
    let (ofile, ok) = try_as<&OpenFile>(file)
    if not ok {
        return (nil, &fs::PathError { op: "read", path: name, err: errors::new("is a directory") })
    }
    return (ofile.f.data as [byte], nil)
}

// An openFile is a regular file open for reading.
struct OpenFile {
    f: &File,
    offset: int64,
}

export function (f: &OpenFile).close() -> Error {
    return nil
}

export function (f: &OpenFile).stat() -> (fs::FileInfo, Error) {
    return (f.f, nil)
}

export function (mutable f: &OpenFile).read(b: [byte]) -> (integer, Error) {
    if f.offset >= f.f.data.length() as int64 {
        return (0, io::eof)
    }
    if f.offset < 0 {
        return (0, &fs::PathError { op: "read", path: f.f.name_field, err: fs::err_invalid })
    }
    let n = b.copy_from(f.f.data[f.offset..])
    f.offset += n as int64
    return (n, nil)
}

export function (mutable f: &OpenFile).seek(mutable offset: int64, whence: integer) -> (int64, Error) {
    when whence is {
        0 => {
        }
        1 => {
            offset += f.offset
        }
        2 => {
            offset += f.f.data.length() as int64
        }
    }
    if offset < 0 or offset > f.f.data.length() as int64 {
        return (0, &fs::PathError { op: "seek", path: f.f.name_field, err: fs::err_invalid })
    }
    f.offset = offset
    return (offset, nil)
}

export function (f: &OpenFile).read_at(b: [byte], offset: int64) -> (integer, Error) {
    if offset < 0 or offset > f.f.data.length() as int64 {
        return (0, &fs::PathError { op: "read", path: f.f.name_field, err: fs::err_invalid })
    }
    let n = b.copy_from(f.f.data[offset..])
    if n < b.length() {
        return (n, io::eof)
    }
    return (n, nil)
}

// An openDir is a directory open for reading.
struct OpenDir {
    f: &File,
    files: [File],
    offset: integer,
}

export function (d: &OpenDir).close() -> Error {
    return nil
}

export function (d: &OpenDir).stat() -> (fs::FileInfo, Error) {
    return (d.f, nil)
}

export function (d: &OpenDir).read(_: [byte]) -> (integer, Error) {
    return (0, &fs::PathError { op: "read", path: d.f.name_field, err: errors::new("is a directory") })
}

export function (mutable d: &OpenDir).read_dir(count: integer) -> ([fs::DirEntry], Error) {
    let mutable n = d.files.length() - d.offset
    if n == 0 {
        if count <= 0 {
            return (nil, nil)
        }
        return (nil, io::eof)
    }
    if count > 0 and n > count {
        n = count
    }
    let mutable list = ([fs::DirEntry])::with_length(n)
    for i in 0..<list.length() {
        list[i] = &d.files[d.offset + i]
    }
    d.offset += n
    return (list, nil)
}

// sort_search is like sort.Search, avoiding an import.
function sort_search(n: integer, f: (integer) -> boolean) -> integer {
    let mutable i = 0
    let mutable j = n
    while i < j {
        let h = (((i + j) as uint) >> 1) as integer
        if not f(h) {
            i = h + 1
        } else {
            j = h
        }
    }
    return i
}
