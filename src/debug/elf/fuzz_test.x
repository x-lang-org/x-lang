// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/elf/fuzz_test.go
module elf_test

import bytes
import compress.gzip
import debug.elf
import io
import os
import path.filepath
import testing
import debug.dwarf

export function fuzz_reader(mutable f: &testing::F) {
    if testing::short() {
        f.common.skip("Skipping in short mode")
    }
    let (testdata, err) = os::read_dir("testdata")
    if err != nil {
        f.common.fatalf("failed to read testdata directory: %s", err)
    }
    for de in testdata {
        if de.is_dir() or filepath::ext(de.name()) == ".c" {
            continue
        }
        let (mutable b, err) = os::read_file(filepath::join("testdata", de.name()))
        if err != nil {
            f.common.fatalf("failed to read testdata: %s", err)
        }
        if filepath::ext(de.name()) == ".gz" {
            let (gz, mutable err) = gzip::new_reader(bytes::new_buffer(b))
            if err != nil {
                f.common.fatalf("failed to read gzip testdata: %s", err)
            }
            (b, err) = io::read_all(gz)
            if err != nil {
                f.common.fatalf("failed to read gzip testdata: %s", err)
            }
        }
        f.add(b)
    }
    f.fuzz(function(t: &testing::T, data: [byte]) {
        let (mutable f, mutable err) = elf::new_file(bytes::new_reader(data))
        if err != nil {
            return
        }
        defer f.close()
        f.dyn_string(elf::DT_SONAME)
        f.dyn_string(elf::DT_RPATH)
        f.dyn_value(elf::DT_FLAGS)
        f.dyn_value(elf::DT_VERNEEDNUM)
        f.dynamic_symbols()
        f.dynamic_version_needs()
        f.dynamic_versions()
        f.imported_libraries()
        f.imported_symbols()
        f.section(".data")
        f.section(".text")
        f.section_by_type(elf::SHT_GNU_VERSYM)
        f.symbols()
        let mutable dw: &dwarf::Data = nil
        (dw, err) = f.dwarf()
        if err != nil {
            return
        }
        let mutable dr = dw.reader()
        loop {
            let (e, _) = dr.next()
            if e == nil {
                break
            }
        }
    })
}
