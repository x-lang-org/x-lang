// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package gccgoimporter implements Import for gccgo-generated object files.

// Translated from go1.27.5 src/go/internal/gccgoimporter/importer.go
module gccgoimporter

import bytes
import debug.elf
import fmt
import go.types
import internal.xcoff
import io
import os
import path.filepath
import strings

// A PackageInit describes an imported package that needs initialization.
export struct PackageInit {
    export name: string,
    export init_func: string,
    export priority: integer,
}

// The gccgo-specific init data for a package.
export struct InitData {
    export priority: integer,
    export inits: [PackageInit],
}

// Locate the file from which to read export data.
// This is intended to replicate the logic in gofrontend.
function find_export_file(searchpaths: [string], pkgpath: string) -> (string, Error) {
    for spath in searchpaths {
        let pkgfullpath = filepath::join(spath, pkgpath)
        let (pkgdir, name) = filepath::split(pkgfullpath)
        for filepath in [
            pkgfullpath, pkgfullpath + ".gox", pkgdir + "lib" + name + ".so",
            pkgdir + "lib" + name + ".a", pkgfullpath + ".o"
        ] {
            let (fi, err) = os::stat(filepath)
            if err == nil and not fi.is_dir() {
                return (filepath, nil)
            }
        }
    }
    return ("", fmt::errorf("%s: could not find export data (tried %s)", pkgpath, strings::join(searchpaths, ":")))
}

const GCCGOV1_MAGIC = "v1;\n"

const GCCGOV2_MAGIC = "v2;\n"

const GCCGOV3_MAGIC = "v3;\n"

const GOIMPORTER_MAGIC = "\n$$ "

const ARCHIVE_MAGIC = "!<ar"

const AIXBIGAF_MAGIC = "<big"

// Opens the export data file at the given path. If this is an ELF file,
// searches for and opens the .go_export section. If this is an archive,
// reads the export data from the first member, which is assumed to be an ELF file.
// This is intended to replicate the logic in gofrontend.
function open_export_file(fpath: string) -> (io::ReadSeeker, io::Closer, Error) {
    let mutable reader: io::ReadSeeker = nil
    let mutable closer: io::Closer = nil
    let mutable err: Error = nil
    let mutable f: &os::File = nil
    (f, err) = os::open(fpath)
    if err != nil {
        return (reader, closer, err)
    }
    closer = f
    defer function() {
        if err != nil and closer != nil {
            f.close()
        }
    }()
    let magic: [byte; 4] = ([byte; 4])::zero()
    (_, err) = f.read_at(magic[..], 0)
    if err != nil {
        return (reader, closer, err)
    }
    let mutable objreader: io::ReaderAt = nil
    when magic[..] as string is {
        GCCGOV1_MAGIC | GCCGOV2_MAGIC | GCCGOV3_MAGIC | GOIMPORTER_MAGIC => {
            reader = f
            return (reader, closer, err)
        }
        ARCHIVE_MAGIC | AIXBIGAF_MAGIC => {
            (reader, err) = ar_export_data(f)
            return (reader, closer, err)
        }
        _ => {
            objreader = f
        }
    }
    let mutable ef: &elf::File = nil
    (ef, err) = elf::new_file(objreader)
    if err == nil {
        let mutable sec = ef.section(".go_export")
        if sec == nil {
            err = fmt::errorf("%s: .go_export section not found", fpath)
            return (reader, closer, err)
        }
        reader = sec.open()
        return (reader, closer, err)
    }
    let mutable xf: &xcoff::File = nil
    (xf, err) = xcoff::new_file(objreader)
    if err == nil {
        let sdat = xf.c_sect(".go_export")
        if sdat == nil {
            err = fmt::errorf("%s: .go_export section not found", fpath)
            return (reader, closer, err)
        }
        reader = bytes::new_reader(sdat)
        return (reader, closer, err)
    }
    err = fmt::errorf("%s: unrecognized file format", fpath)
    return (reader, closer, err)
}

// An Importer resolves import paths to Packages. The imports map records
// packages already known, indexed by package path.
// An importer must determine the canonical package path and check imports
// to see if it is already present in the map. If so, the Importer can return
// the map entry. Otherwise, the importer must load the package data for the
// given path into a new *Package, record it in imports map, and return the
// package.
export type Importer = ({string: &types::Package}, string, string, (string) -> (io::ReadCloser, Error)) -> (&types::Package, Error)

export function get_importer(searchpaths: [string], mutable initmap: {&types::Package: InitData}) -> Importer {
    return function(imports: {string: &types::Package}, pkgpath: string, src_dir: string, lookup: (string) -> (io::ReadCloser, Error)) -> (&types::Package, Error) {
        let mutable pkg: &types::Package = nil
        let mutable err: Error = nil
        if pkgpath == "unsafe" {
            return (types::unsafe, nil)
        }
        let mutable reader: io::ReadSeeker = nil
        let mutable fpath: string = ""
        let mutable rc: io::ReadCloser = nil
        if lookup != nil {
            {
                let mutable p = imports[pkgpath]
                if p != nil and p.complete() {
                    return (p, nil)
                }
            }
            (rc, err) = lookup(pkgpath)
            if err != nil {
                return (nil, err)
            }
        }
        if rc != nil {
            defer rc.close()
            let (rs, ok) = try_as<io::ReadSeeker>(rc)
            if not ok {
                return (nil, fmt::errorf("gccgo importer requires lookup to return an io.ReadSeeker, have %T", rc))
            }
            reader = rs
            fpath = "<lookup " + pkgpath + ">"
            {
                let (n, ok) = try_as<interface { function name() -> string }>(rc)
                if ok {
                    fpath = n.name()
                }
            }
        } else {
            (fpath, err) = find_export_file(searchpaths, pkgpath)
            if err != nil {
                return (nil, err)
            }
            let (r, closer, err) = open_export_file(fpath)
            if err != nil {
                return (nil, err)
            }
            if closer != nil {
                defer closer.close()
            }
            reader = r
        }
        let mutable magics: string = ""
        (magics, err) = read_magic(reader)
        if err != nil {
            return (pkg, err)
        }
        if magics == ARCHIVE_MAGIC or magics == AIXBIGAF_MAGIC {
            (reader, err) = ar_export_data(reader)
            if err != nil {
                return (pkg, err)
            }
            (magics, err) = read_magic(reader)
            if err != nil {
                return (pkg, err)
            }
        }
        when magics is {
            GCCGOV1_MAGIC | GCCGOV2_MAGIC | GCCGOV3_MAGIC => {
                let mutable p = Parser {}
                p.init(fpath, reader, imports)
                pkg = p.parse_package()
                if initmap != nil {
                    initmap[pkg] = p.initdata
                }
            }
            _ => {
                err = fmt::errorf("unrecognized magic string: %q", magics)
            }
        }
        return (pkg, err)
    }
}

// read_magic reads the four bytes at the start of a ReadSeeker and
// returns them as a string.
function read_magic(reader: io::ReadSeeker) -> (string, Error) {
    let magic: [byte; 4] = ([byte; 4])::zero()
    {
        let (_, err) = reader.read(magic[..])
        if err != nil {
            return ("", err)
        }
    }
    {
        let (_, err) = reader.seek(0, io::SEEK_START)
        if err != nil {
            return ("", err)
        }
    }
    return (magic[..] as string, nil)
}
