// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements the Import function for tests to use gc-generated object files.

// Translated from go1.27.5 src/cmd/compile/internal/importer/gcimporter.go
module importer

import bufio
import fmt
import internal.exportdata
import internal.pkgbits
import io
import os
import cmd.compile.internal.types2

// import_item imports a gc-generated package given its import path and srcDir, adds
// the corresponding package object to the packages map, and returns the object.
// The packages map must contain all packages already imported.
// This function should only be used in tests.
export function import_item(packages: {string: &types2::Package}, path: string, src_dir: string, lookup: (string) -> (io::ReadCloser, Error)) -> (&types2::Package, Error) {
    let mutable pkg: &types2::Package = nil
    let mutable err: Error = nil
    let mutable rc: io::ReadCloser = nil
    let mutable id: string = ""
    if lookup != nil {
        if path == "unsafe" {
            return (types2::unsafe, nil)
        }
        id = path
        {
            pkg = packages[id]
            if pkg != nil and pkg.complete() {
                return (pkg, err)
            }
        }
        let (f, err) = lookup(path)
        if err != nil {
            return (nil, err)
        }
        rc = f
    } else {
        let mutable filename: string = ""
        (filename, id, err) = exportdata::find_pkg(path, src_dir)
        if filename == "" {
            if path == "unsafe" {
                return (types2::unsafe, nil)
            }
            return (nil, err)
        }
        {
            pkg = packages[id]
            if pkg != nil and pkg.complete() {
                return (pkg, err)
            }
        }
        let (f, mutable err) = os::open(filename)
        if err != nil {
            return (nil, err)
        }
        defer function() {
            if err != nil {
                err = fmt::errorf("%s: %v", filename, err)
            }
        }()
        rc = f
    }
    defer rc.close()
    let buf = bufio::new_reader(rc)
    let mutable data: [byte] = nil
    (data, err) = exportdata::read_unified(buf)
    if err != nil {
        err = fmt::errorf("import %q: %v", path, err)
        return (pkg, err)
    }
    let s = data as string
    let input = pkgbits::new_pkg_decoder(id, s)
    pkg = read_package(nil, packages, input)
    return (pkg, err)
}
