// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/debug/pe/symbols_test.x
module pe

import fmt
import testing

struct Testpoint {
    name: string,
    ok: boolean,
    err: string,
    auxstr: string,
}

export function test_read_coff_symbol_aux_info(mutable t: &testing::T) {
    let testpoints: {integer: Testpoint} = {
        39: Testpoint { name: ".rdata$.refptr.__native_startup_lock", ok: true, auxstr: "{size:8 num_relocs:1 num_line_numbers:0 checksum:0 sec_num:16 selection:2 _:[0 0 0]}" },
        81: Testpoint { name: ".debug_line", ok: true, auxstr: "{size:994 num_relocs:1 num_line_numbers:0 checksum:1624223678 sec_num:32 selection:0 _:[0 0 0]}" },
        155: Testpoint { name: ".file", ok: false, err: "incorrect symbol storage class" },
    }
    let (mutable f, err) = open("testdata/llvm-mingw-20211002-msvcrt-x86_64-crt2")
    if err != nil {
        t.errorf("open failed with %v", err)
    }
    defer f.close()
    for k in 0..<f.coff_symbols.length() {
        let (tp, ok) = testpoints[k]
        if not ok {
            continue
        }
        let mutable sym = &f.coff_symbols[k]
        if sym.number_of_aux_symbols == 0 {
            t.errorf("expected aux symbols for sym %d", k)
            continue
        }
        let (name, nerr) = sym.full_name(f.string_table)
        if nerr != nil {
            t.errorf("FullName(%d) failed with %v", k, nerr)
            continue
        }
        if name != tp.name {
            t.errorf("name check for %d, got %s want %s", k, name, tp.name)
            continue
        }
        let (ap, err) = f.coff_symbol_read_section_def_aux(k)
        if tp.ok {
            if err != nil {
                t.errorf("unexpected failure on %d, got error %v", k, err)
                continue
            }
            let got = fmt::sprintf("%+v", *ap)
            if got != tp.auxstr {
                t.errorf("COFFSymbolReadSectionDefAux on %d bad return, got:\n%s\nwant:\n%s\n", k, got, tp.auxstr)
                continue
            }
        } else {
            if err == nil {
                t.errorf("unexpected non-failure on %d", k)
                continue
            }
            let got = fmt::sprintf("%v", err)
            if got != tp.err {
                t.errorf("COFFSymbolReadSectionDefAux %d wrong error, got %q want %q", k, got, tp.err)
                continue
            }
        }
    }
}
