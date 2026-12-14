// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// Mkzip writes a zoneinfo.zip with the content of the current directory
// and its subdirectories, with no compression, suitable for package time.
//
// Usage:
//
//	go run ../../mkzip.go ../../zoneinfo.zip
//
// We use this program instead of 'zip -0 -r ../../zoneinfo.zip *' to get
// a reproducible generator that does not depend on which version of the
// external zip tool is used or the ordering of file names in a directory
// or the current time.

// Translated from go1.27.5 lib/time/mkzip.go
module main

import archive.zip
import bytes
import flag
import fmt
import hash.crc32
import io.fs
import log
import os
import path.filepath
import strings
import io

function usage() {
    fmt::fprintf(os::stderr, "usage: go run mkzip.go zoneinfo.zip\n")
    os::exit(2)
}

function main() {
    log::set_prefix("mkzip: ")
    log::set_flags(0)
    flag::usage = usage
    flag::parse()
    let args = flag::args()
    if args.length() != 1 or not strings::has_suffix(args[0], ".zip") {
        usage()
    }
    let mutable zb = bytes::Buffer {}
    let mutable zw = zip::new_writer(&zb)
    let mutable seen = ({string: boolean})::new()
    let err = filepath::walk_dir(".", function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if d.is_dir() {
            return nil
        }
        let mutable data: [byte] = nil
        (data, err) = os::read_file(path)
        if err != nil {
            log::fatal(err)
        }
        if strings::has_suffix(path, ".zip") {
            log::fatalf("unexpected file during walk: %s", path)
        }
        let name = filepath::to_slash(path)
        let mutable w: io::Writer = nil
        (w, err) = zw.create_raw(&zip::FileHeader {
            name: name,
            method: zip::STORE,
            compressed_size64: data.length() as uint64,
            uncompressed_size64: data.length() as uint64,
            crc32: crc32::checksum_ieee(data),
        })
        if err != nil {
            log::fatal(err)
        }
        {
            let (_, err) = w.write(data)
            if err != nil {
                log::fatal(err)
            }
        }
        seen[name] = true
        return nil
    })
    if err != nil {
        log::fatal(err)
    }
    {
        let err = zw.close()
        if err != nil {
            log::fatal(err)
        }
    }
    if seen.length() == 0 {
        log::fatalf("did not find any files to add")
    }
    if not seen["US/Eastern"] {
        log::fatalf("did not find US/Eastern to add")
    }
    {
        let err = os::write_file(args[0], zb.bytes(), 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
}
