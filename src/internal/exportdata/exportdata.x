// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package exportdata implements common utilities for finding
// and reading gc-generated object files.

// X 0.0.1 — src/internal/exportdata/exportdata.x
module exportdata

import bufio
import bytes
import errors
import fmt
import go.build
import internal.saferio
import io
import os
import os.exec
import path.filepath
import runtime
import strings
import sync

// read_unified reads the contents of the unified export data from a reader r
// that contains the contents of a GC-created archive file.
// On success, the reader will be positioned after the end-of-section marker "\n$$\n".
// Supported GC-created archive files have 4 layers of nesting:
// - An archive file containing a package definition file.
// - The package definition file contains headers followed by a data section.
// Headers are lines (≤ 4kb) that do not start with "$$".
// - The data section starts with "$$B\n" followed by export data followed
// by an end of section marker "\n$$\n". (The section start "$$\n" is no
// longer supported.)
// - The export data starts with a format byte ('u') followed by the <data> in
// the given format. (See ReadExportDataHeader for older formats.)
// Putting this together, the bytes in a GC-created archive files are expected
// to look like the following.
// See cmd/internal/archive for more details on ar file headers.
// | <!arch>\n             | ar file signature
// | __.PKGDEF...size...\n | ar header for __.PKGDEF including size.
// | go object <...>\n     | objabi header
// | <optional headers>\n  | other headers such as build id
// | $$B\n                 | binary format marker
// | u<data>\n             | unified export <data>
// | $$\n                  | end-of-section marker
// | [optional padding]    | padding byte (0x0A) if size is odd
// | [ar file header]      | other ar files
// | [ar file data]        |
export function read_unified(mutable r: &bufio::Reader) -> ([byte], Error) {
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    // We historically guaranteed headers at the default buffer size (4096) work.
    // This ensures we can use ReadSlice throughout.
    const MIN_BUFFER_SIZE = 4096
    r = bufio::new_reader_size(r, MIN_BUFFER_SIZE)
    let (size, _re_0_1) = find_package_definition(r)
    err = _re_0_1
    if err != nil {
        return (data, err)
    }
    let mutable n = size
    let (objapi, headers, _re_1_2) = read_object_headers(r)
    err = _re_1_2
    if err != nil {
        return (data, err)
    }
    n -= objapi.length()
    for h in headers {
        n -= h.length()
    }
    let (hdrlen, _re_2_1) = read_export_data_header(r)
    err = _re_2_1
    if err != nil {
        return (data, err)
    }
    n -= hdrlen
    // size also includes the end of section marker. Remove that many bytes from the end.
    const MARKER = "\n$$\n"
    n -= MARKER.length()
    if n < 0 {
        err = fmt::errorf("invalid size (%d) in the archive file: %d bytes remain without section headers (recompile package)", size, n)
        return (data, err)
    }
    (data, err) = saferio::read_data(r, n as uint64)
    if err != nil {
        return (data, err)
    }
    let suffix: [byte; MARKER.length()] = ([byte; 4])::zero()
    (_, err) = io::read_full(r, suffix[..])
    if err != nil {
        return (data, err)
    }
    {
        let s = suffix[..] as string
        if s != MARKER {
            err = fmt::errorf("read %q instead of end-of-section marker (%q)", s, MARKER)
            return (data, err)
        }
    }
    return (data, err)
}

// find_package_definition positions the reader r at the beginning of a package
// definition file ("__.PKGDEF") within a GC-created archive by reading
// from it, and returns the size of the package definition file in the archive.
// The reader must be positioned at the start of the archive file before calling
// this function, and "__.PKGDEF" is assumed to be the first file in the archive.
// See cmd/internal/archive for details on the archive format.
export function find_package_definition(mutable r: &bufio::Reader) -> (integer, Error) {
    let mutable size: integer = 0
    let mutable err: Error = nil
    let (line, _re_3_1) = r.read_slice('\n')
    err = _re_3_1
    if err != nil {
        err = fmt::errorf("can't find export data (%v)", err)
        return (size, err)
    }
    if line as string != "!<arch>\n" {
        err = fmt::errorf("not the start of an archive file (%q)", line)
        return (size, err)
    }
    size = read_archive_header(r, "__.PKGDEF")
    if size <= 0 {
        err = fmt::errorf("not a package file")
        return (size, err)
    }
    return (size, err)
}

// read_object_headers reads object headers from the reader. Object headers are
// lines that do not start with an end-of-section marker "$$". The first header
// is the objabi header. On success, the reader will be positioned at the beginning
// of the end-of-section marker.
// It returns an error if any header does not fit in r.Size() bytes.
export function read_object_headers(mutable r: &bufio::Reader) -> (string, [string], Error) {
    let mutable objapi: string = ""
    let mutable headers: [string] = nil
    let mutable err: Error = nil
    let mutable line: [byte] = nil
    {
        (line, err) = r.read_slice('\n')
        if err != nil {
            err = fmt::errorf("can't find export data (%v)", err)
            return (objapi, headers, err)
        }
    }
    objapi = line as string
    if not strings::has_prefix(objapi, "go object ") {
        err = fmt::errorf("not a go object file: %s", objapi)
        return (objapi, headers, err)
    }
    loop {
        (line, err) = r.peek(2)
        if err != nil {
            return (objapi, headers, err)
        }
        if line as string == "$$" {
            return (objapi, headers, err)
        }
        (line, err) = r.read_slice('\n')
        if err != nil {
            return (objapi, headers, err)
        }
        headers = headers.appending(line as string)
    }
}

// read_export_data_header reads the export data header and format from r.
// It returns the number of bytes read, or an error if the format is no longer
// supported or it failed to read.
// The only currently supported format is binary export data in the
// unified export format.
export function read_export_data_header(mutable r: &bufio::Reader) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (line, _re_4_1) = r.read_slice('\n')
    err = _re_4_1
    if err != nil {
        return (n, err)
    }
    let hdr = line as string
    when hdr is {
        "$$\n" => {
            err = fmt::errorf("old textual export format no longer supported (recompile package)")
            return (n, err)
        }
        "$$B\n" => {
            let mutable format: byte = 0
            (format, err) = r.read_byte()
            if err != nil {
                return (n, err)
            }
            when format is {
                'u' => {
                }
                _ => {
                    err = fmt::errorf("binary export format %q is no longer supported (recompile package)", format)
                    return (n, err)
                }
            }
        }
        _ => {
            err = fmt::errorf("unknown export data header: %q", hdr)
            return (n, err)
        }
    }
    n = hdr.length() + 1
    return (n, err)
}

// find_pkg returns the filename and unique package id for an import
// path based on package information provided by build.Import (using
// the build.Default build.Context). A relative srcDir is interpreted
// relative to the current working directory.
export function find_pkg(path: string, mutable src_dir: string) -> (string, string, Error) {
    let mutable filename: string = ""
    let mutable id: string = ""
    let mutable err: Error = nil
    if path == "" {
        return ("", "", errors::new("path is empty"))
    }
    let mutable noext: string = ""
    when {
        build::is_local_import(path) => {
            noext = filepath::join(src_dir, path)
            id = noext
        }
        filepath::is_abs(path) => {
            noext = path
            id = path
        }
        _ => {
            {
                let (abs, err) = filepath::abs(src_dir)
                if err == nil {
                    src_dir = abs
                }
            }
            let mutable bp: &build::Package = nil
            (bp, err) = build::import_item(path, src_dir, build::FIND_ONLY | build::ALLOW_BINARY)
            if bp.pkg_obj == "" {
                if bp.goroot and bp.dir != "" {
                    (filename, err) = lookup_goroot_export(bp.dir)
                    if err == nil {
                        (_, err) = os::stat(filename)
                    }
                    if err == nil {
                        return (filename, bp.import_path, nil)
                    }
                }
                jump 'notfound
            } else {
                noext = strings::trim_suffix(bp.pkg_obj, ".a")
            }
            id = bp.import_path
        }
    }
    if false {
        if path != id {
            fmt::printf("%s -> %s\n", path, id)
        }
    }
    for ext in pkg_exts {
        filename = noext + ext
        let (f, stat_err) = os::stat(filename)
        if stat_err == nil and not f.is_dir() {
            return (filename, id, nil)
        }
        if err == nil {
            err = stat_err
        }
    }
    label 'notfound:
    if err == nil {
        return ("", path, fmt::errorf("can't find import: %q", path))
    }
    return ("", path, fmt::errorf("can't find import: %q: %w", path, err))
}

let pkg_exts = ([string; 2]) { ".a", ".o" }

let mutable export_map: sync::Map

// lookup_goroot_export returns the location of the export data
// (normally found in the build cache, but located in GOROOT/pkg
// in prior Go releases) for the package located in pkgDir.
// (We use the package's directory instead of its import path
// mainly to simplify handling of the packages in src/vendor
// and cmd/vendor.)
function lookup_goroot_export(pkg_dir: string) -> (string, Error) {
    let (mutable f, ok) = export_map.load(pkg_dir)
    if not ok {
        let mutable list_once = sync::Once {}
        let mutable export_path: string = ""
        let mutable err: Error = nil
        (f, _) = export_map.load_or_store(pkg_dir, function() -> (string, Error) {
            list_once.do(function() {
                let mutable tool = filepath::join(build::default.goroot, "bin", "x")
                if runtime::GOOS == "windows" {
                    tool += ".exe"
                }
                let mutable cmd = exec::command(tool, "list", "-export", "-f", "{{.Export}}", pkg_dir)
                cmd.dir = build::default.goroot
                cmd.env = os::environ().appending_all(["PWD=" + cmd.dir, "GOROOT=" + build::default.goroot])
                let mutable output: [byte] = nil
                (output, err) = cmd.output()
                if err != nil {
                    {
                        let (ee, ok) = try_as<&exec::ExitError>(err)
                        if ok and ee.stderr.length() > 0 {
                            err = errors::new(ee.stderr as string)
                        }
                    }
                    return
                }
                let exports = strings::split(bytes::trim_space(output) as string, "\n")
                if exports.length() != 1 {
                    err = fmt::errorf("x list reported %d exports; expected 1", exports.length())
                    return
                }
                export_path = exports[0]
            })
            return (export_path, err)
        })
    }
    return (assert_as<() -> (string, Error)>(f))()
}
