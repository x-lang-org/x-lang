// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/pe/fuzz_test.go
module pe_test

import bytes
import debug.pe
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
        let (b, err) = os::read_file(filepath::join("testdata", de.name()))
        if err != nil {
            f.common.fatalf("failed to read testdata: %s", err)
        }
        f.add(b)
    }
    f.fuzz(function(t: &testing::T, data: [byte]) {
        let (mutable f, mutable err) = pe::new_file(bytes::new_reader(data))
        if err != nil {
            return
        }
        defer f.close()
        f.imported_libraries()
        f.imported_symbols()
        f.section(".data")
        f.section(".text")
        for c in f.coff_symbols {
            let (_, err) = c.full_name(f.string_table)
            if err != nil {
                continue
            }
        }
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
