// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/data_test.go
module ld

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import internal.buildcfg
import testing

function set_up_context(arch: &sys::Arch, iself: boolean, ht: objabi::HeadType, bm: string, lm: string) -> &Link {
    let mutable ctxt = linknew(arch)
    ctxt.target.head_type = ht
    let mutable er = loader::ErrorReporter {}
    ctxt.loader = loader::new_loader(0, &er)
    ctxt.target.build_mode.set(bm)
    ctxt.target.link_mode.set(lm)
    ctxt.target.is_elf = iself
    ctxt.target.must_set_head_type()
    ctxt.set_arch_syms()
    return ctxt
}

// Make sure the addgotsym properly increases the symbols.
export function test_add_got_sym(mutable t: &testing::T) {
    let tests: [struct { arch: &sys::Arch, ht: objabi::HeadType, bm: string, lm: string, rel: string, relsize: integer, gotsize: integer }] = [struct { arch: &sys::Arch, ht: objabi::HeadType, bm: string, lm: string, rel: string, relsize: integer, gotsize: integer } {
        arch: sys::arch386,
        ht: objabi::HLINUX,
        bm: "pie",
        lm: "internal",
        rel: ".rel",
        relsize: 2 * sys::arch386.ptr_size,
        gotsize: sys::arch386.ptr_size,
    }, struct { arch: &sys::Arch, ht: objabi::HeadType, bm: string, lm: string, rel: string, relsize: integer, gotsize: integer } {
        arch: sys::arch_amd64,
        ht: objabi::HLINUX,
        bm: "pie",
        lm: "internal",
        rel: ".rela",
        relsize: 3 * sys::arch_amd64.ptr_size,
        gotsize: sys::arch_amd64.ptr_size,
    }, struct { arch: &sys::Arch, ht: objabi::HeadType, bm: string, lm: string, rel: string, relsize: integer, gotsize: integer } {
        arch: sys::arch_amd64,
        ht: objabi::HDARWIN,
        bm: "pie",
        lm: "external",
        gotsize: sys::arch_amd64.ptr_size,
    }]
    let orig_arch = buildcfg::goarch
    defer function() {
        buildcfg::goarch = orig_arch
    }()
    for (i, test) in tests {
        let iself = test.rel.length() != 0
        buildcfg::goarch = test.arch.name
        let mutable ctxt = set_up_context(test.arch, iself, test.ht, test.bm, test.lm)
        let mutable foo = ctxt.loader.create_sym_for_update("foo", 0)
        ctxt.loader.create_ext_sym("bar", 0)
        add_got_sym(&ctxt.target, ctxt.loader, &ctxt.arch_syms, foo.sym(), 0)
        if iself {
            let rel = ctxt.loader.lookup(test.rel, 0)
            if rel == 0 {
                t.common.fatalf("[%d] could not find symbol: %q", i, test.rel)
            }
            {
                let s = ctxt.loader.sym_size(rel)
                if s != test.relsize as int64 {
                    t.common.fatalf("[%d] expected ldr.Size(%q) == %v, got %v", i, test.rel, test.relsize, s)
                }
            }
        }
        {
            let s = ctxt.loader.sym_size(ctxt.loader.lookup(".got", 0))
            if s != test.gotsize as int64 {
                t.common.fatalf("[%d] expected ldr.Size(\".got\") == %v, got %v", i, test.gotsize, s)
            }
        }
    }
}

export function test_write_u_leb_fixed_length(mutable t: &testing::T) {
    let flavs: [objabi::RelocType] = [objabi::R_DWTXTADDR_U1, objabi::R_DWTXTADDR_U2, objabi::R_DWTXTADDR_U3, objabi::R_DWTXTADDR_U4]
    let clear: [byte; 7] = ([byte; 7])::zero()
    let mutable scratch: [byte; 7] = ([byte; 7])::zero()
    let tmp = scratch[..]
    for i in 0..<5 {
        for rt in flavs {
            scratch = clear
            let (_, leb128len) = rt.dw_txt_addr_reloc_params()
            let (_, n) = objabi::func_count_to_dw_txt_addr_flavor(i)
            if n > leb128len {
                continue
            }
            let err = write_uleb128_fixed_length(tmp, i as uint64, leb128len)
            if err != nil {
                t.common.errorf("unexpected err %v on val %d flav %s leb128len %d", err, i, rt.string(), leb128len)
                continue
            }
        }
    }
}
