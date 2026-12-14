// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/example_filesystem_test.go
module http_test

import io
import io.fs
import log
import net.http
import strings

// contains_dot_file reports whether name contains a path element starting with a period.
// The name is assumed to be a delimited by forward slashes, as guaranteed
// by the http.FileSystem interface.
function contains_dot_file(name: string) -> boolean {
    let parts = strings::split(name, "/")
    for part in parts {
        if strings::has_prefix(part, ".") {
            return true
        }
    }
    return false
}

// DotFileHidingFile is the http.File use in dotFileHidingFileSystem.
// It is used to wrap the Readdir method of http.File so that we can
// remove files and directories that start with a period from its output.
struct DotFileHidingFile {
    export file: http::File,
}

export function (self_recv: DotFileHidingFile).close() -> Error {
    return self_recv.file.close()
}

export function (self_recv: DotFileHidingFile).read(p: [byte]) -> (integer, Error) {
    return self_recv.file.read(p)
}

export function (self_recv: DotFileHidingFile).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.file.seek(offset, whence)
}

export function (self_recv: DotFileHidingFile).stat() -> (fs::FileInfo, Error) {
    return self_recv.file.stat()
}

// DotFileHidingFile.readdir is a wrapper around the Readdir method of the embedded File
// that filters out all files that start with a period in their name.
export function (f: DotFileHidingFile).readdir(n: integer) -> ([fs::FileInfo], Error) {
    let mutable fis: [fs::FileInfo] = nil
    let mutable err: Error = nil
    let mutable files: [fs::FileInfo] = nil
    (files, err) = f.file.readdir(n)
    for file in files {
        if not strings::has_prefix(file.name(), ".") {
            fis = fis.appending(file)
        }
    }
    if err == nil and n > 0 and fis.length() == 0 {
        err = io::eof
    }
    return (fis, err)
}

// DotFileHidingFileSystem is an http.FileSystem that hides
// hidden "dot files" from being served.
struct DotFileHidingFileSystem {
    export file_system: http::FileSystem,
}

// DotFileHidingFileSystem.open is a wrapper around the Open method of the embedded FileSystem
// that serves a 403 permission error when name has a file or directory
// with whose name starts with a period in its path.
export function (fsys: DotFileHidingFileSystem).open(name: string) -> (http::File, Error) {
    if contains_dot_file(name) {
        return (nil, fs::err_permission)
    }
    let (file, err) = fsys.file_system.open(name)
    if err != nil {
        return (nil, err)
    }
    return (DotFileHidingFile { file: file }, nil)
}

export function example_file_server_dot_file_hiding() {
    let fsys = DotFileHidingFileSystem { file_system: "." as http::Dir }
    http::handle("/", http::file_server(fsys))
    log::fatal(http::listen_and_serve(":8080", nil))
}
