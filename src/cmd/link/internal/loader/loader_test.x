// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/loader/loader_test.go
module loader

import bytes
import cmd.internal.goobj
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.sym
import fmt
import testing

// add_dummy_obj_sym adds the named symbol to the loader as if it had been
// read from a Go object file. Note that it allocates a global
// index without creating an associated object reader, so one can't
// do anything interesting with this symbol (such as look at its
// data or relocations).
function add_dummy_obj_sym(t: &testing::T, ldr: &Loader, or_else: &OReader, name: string) -> Sym {
    let idx = ldr.obj_syms.length() as uint32
    let mutable st = LoadState { l: ldr }
    return st.add_sym(name, 0, or_else, idx, NON_PKG_DEF, &goobj::Sym::zero())
}

function mk_loader() -> &Loader {
    let mutable er = ErrorReporter {}
    let ldr = new_loader(0, &er)
    er.ldr = ldr
    return ldr
}

export function test_add_materialized_symbol(mutable t: &testing::T) {
    let mutable ldr = mk_loader()
    let mutable dummy_oreader = OReader { version: -1, syms: ([Sym])::with_length(100) }
    let or_else = &dummy_oreader
    let ts1 = add_dummy_obj_sym(t, ldr, or_else, "type:uint8")
    let ts2 = add_dummy_obj_sym(t, ldr, or_else, "mumble")
    let ts3 = add_dummy_obj_sym(t, ldr, or_else, "type:string")
    let es1 = ldr.lookup_or_create_sym("extnew1", 0)
    if es1 == 0 {
        t.common.fatalf("LookupOrCreateSym failed for extnew1")
    }
    let es1x = ldr.lookup_or_create_sym("extnew1", 0)
    if es1x != es1 {
        t.common.fatalf("LookupOrCreateSym lookup: expected %d got %d for second lookup", es1, es1x)
    }
    let es2 = ldr.lookup_or_create_sym("go:info.type.uint8", 0)
    if es2 == 0 {
        t.common.fatalf("LookupOrCreateSym failed for go.info.type.uint8")
    }
    let es3 = ldr.create_static_sym("")
    if es3 == 0 {
        t.common.fatalf("CreateStaticSym failed for nameless sym")
    }
    let mutable sb1 = ldr.make_symbol_updater(es1)
    let mutable sb2 = ldr.make_symbol_updater(es2)
    let mutable sb3 = ldr.make_symbol_updater(es3)
    {
        let mutable i = 0
        while i < 9999 {
            ldr.create_static_sym("dummy")
            i += 1
        }
    }
    let mutable es3typ = sb3.type()
    if es3typ != sym::SXXX {
        t.common.errorf("SymType(es3): expected %v, got %v", sym::SXXX, es3typ)
    }
    sb3.set_type(sym::SRODATA)
    es3typ = sb3.type()
    if es3typ != sym::SRODATA {
        t.common.errorf("SymType(es3): expected %v, got %v", sym::SRODATA, es3typ)
    }
    es3typ = ldr.sym_type(es3)
    if es3typ != sym::SRODATA {
        t.common.errorf("SymType(es3): expected %v, got %v", sym::SRODATA, es3typ)
    }
    if ldr.attr_reachable(es1) or ldr.attr_reachable(es2) or ldr.attr_reachable(es3) {
        t.common.errorf("newly materialized symbols should not be reachable")
    }
    ldr.set_attr_reachable(es3, true)
    if not ldr.attr_reachable(es3) {
        t.common.errorf("expected reachable symbol after update")
    }
    ldr.set_attr_reachable(es3, false)
    if ldr.attr_reachable(es3) {
        t.common.errorf("expected unreachable symbol after update")
    }
    {
        let mutable idx = 0
        while idx < 36 {
            let es = ldr.lookup_or_create_sym(fmt::sprintf("zext%d", idx), 0)
            if ldr.attr_on_list(es) {
                t.common.errorf("expected OnList after creation")
            }
            ldr.set_attr_on_list(es, true)
            if not ldr.attr_on_list(es) {
                t.common.errorf("expected !OnList after update")
            }
            if ldr.attr_duplicate_ok(es) {
                t.common.errorf("expected DupOK after creation")
            }
            ldr.set_attr_duplicate_ok(es, true)
            if not ldr.attr_duplicate_ok(es) {
                t.common.errorf("expected !DupOK after update")
            }
            idx += 1
        }
    }
    sb1 = ldr.make_symbol_updater(es1)
    sb2 = ldr.make_symbol_updater(es2)
    if ldr.attr_visibility_hidden(es3) {
        t.common.errorf("expected initially not hidden")
    }
    ldr.set_attr_visibility_hidden(es3, true)
    if not ldr.attr_visibility_hidden(es3) {
        t.common.errorf("expected hidden after update")
    }
    let to_test: [Sym] = [ts2, es3]
    for (i, s) in to_test {
        {
            let v = ldr.sym_value(s)
            if v != 0 {
                t.common.errorf("ldr.Value(%d): expected 0 got %d\n", s, v)
            }
        }
        let nv = (i + 101) as int64
        ldr.set_sym_value(s, nv)
        {
            let v = ldr.sym_value(s)
            if v != nv {
                t.common.errorf("ldr.SetValue(%d,%d): expected %d got %d\n", s, nv, nv, v)
            }
        }
    }
    let mutable es3al = ldr.sym_align(es3)
    if es3al != 0 {
        t.common.errorf("SymAlign(es3): expected 0, got %d", es3al)
    }
    ldr.set_sym_align(es3, 128)
    es3al = ldr.sym_align(es3)
    if es3al != 128 {
        t.common.errorf("SymAlign(es3): expected 128, got %d", es3al)
    }
    let (mutable r1, _) = sb1.add_rel(objabi::R_ADDR)
    r1.reloc.set_off(0)
    r1.reloc.set_siz(1)
    r1.set_sym(ts1)
    let (mutable r2, _) = sb1.add_rel(objabi::R_CALL)
    r2.reloc.set_off(3)
    r2.reloc.set_siz(8)
    r2.set_sym(ts2)
    let (mutable r3, _) = sb2.add_rel(objabi::R_USETYPE)
    r3.reloc.set_off(7)
    r3.reloc.set_siz(1)
    r3.set_sym(ts3)
    let d1: [byte] = [1, 2, 3]
    let d2: [byte] = [4, 5, 6, 7]
    sb1.add_bytes(d1)
    sb2.add_bytes(d2)
    let exp_rel: [[Reloc]] = [[r1, r2], [r3]]
    for (k, sb) in [sb1, sb2] {
        let mutable rsl = sb.relocs()
        let exp = exp_rel[k]
        if not same_reloc_slice(&rsl, exp) {
            t.common.errorf("expected relocs %v, got %v", exp, rsl)
        }
    }
    let dat = sb2.data()
    if not bytes::equal(dat, d2) {
        t.common.errorf("expected es2 data %v, got %v", d2, dat)
    }
    let es3name = ldr.sym_name(es3)
    if "" != es3name {
        t.common.errorf("expected es3 name of '', got '%s'", es3name)
    }
    let es1val = sb1.value()
    if 0 != es1val {
        t.common.errorf("expected es1 value of 0, got %v", es1val)
    }
    let irm = ldr.is_reflect_method(es1)
    if 0 != es1val {
        t.common.errorf("expected IsReflectMethod(es1) value of 0, got %v", irm)
    }
}

function same_reloc_slice(mutable s1: &Relocs, mutable s2: [Reloc]) -> boolean {
    if s1.count() != s2.length() {
        return false
    }
    {
        let mutable i = 0
        while i < s1.count() {
            let mutable r1 = s1.at(i)
            let mutable r2 = &s2[i]
            if r1.sym() != r2.sym() or r1.type() != r2.type() or r1.reloc.off() != r2.reloc.off() or r1.reloc.add() != r2.reloc.add() or r1.reloc.siz() != r2.reloc.siz() {
                return false
            }
            i += 1
        }
    }
    return true
}

type AddFunc = (&Loader, Sym, Sym) -> Sym

function mk_reloc(l: &Loader, typ: objabi::RelocType, off: int32, siz: uint8, add: int64, sym: Sym) -> Reloc {
    let mutable r = Reloc { reloc: &goobj::Reloc::zero(), r: l.ext_reader, l: l }
    r.set_type(typ)
    r.reloc.set_off(off)
    r.reloc.set_siz(siz)
    r.reloc.set_add(add)
    r.set_sym(sym)
    return r
}

export function test_add_data_methods(mutable t: &testing::T) {
    let mutable ldr = mk_loader()
    let mutable dummy_oreader = OReader { version: -1, syms: ([Sym])::with_length(100) }
    let or_else = &dummy_oreader
    add_dummy_obj_sym(t, ldr, or_else, "type:uint8")
    ldr.lookup_or_create_sym("hello", 0)
    let arch = sys::arch_amd64
    let testpoints: [struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] }] = [struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] } {
        which: "AddUint8",
        add_data_func: function(mutable l: &Loader, s: Sym, _: Sym) -> Sym {
            let mutable sb = l.make_symbol_updater(s)
            sb.add_uint8('a')
            return s
        },
        exp_data: ['a'],
        exp_kind: sym::SDATA,
    }, struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] } {
        which: "AddUintXX",
        add_data_func: function(mutable l: &Loader, s: Sym, _: Sym) -> Sym {
            let mutable sb = l.make_symbol_updater(s)
            sb.add_uint_xx(arch, 25185, 2)
            return s
        },
        exp_data: ['a', 'b'],
        exp_kind: sym::SDATA,
    }, struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] } {
        which: "SetUint8",
        add_data_func: function(mutable l: &Loader, s: Sym, _: Sym) -> Sym {
            let mutable sb = l.make_symbol_updater(s)
            sb.add_uint8('a')
            sb.add_uint8('b')
            sb.set_uint8(arch, 1, 'c')
            return s
        },
        exp_data: ['a', 'c'],
        exp_kind: sym::SDATA,
    }, struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] } {
        which: "AddString",
        add_data_func: function(mutable l: &Loader, s: Sym, _: Sym) -> Sym {
            let mutable sb = l.make_symbol_updater(s)
            sb.addstring("hello")
            return s
        },
        exp_data: ['h', 'e', 'l', 'l', 'o', 0],
        exp_kind: sym::SNOPTRDATA,
    }, struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] } {
        which: "AddAddrPlus",
        add_data_func: function(mutable l: &Loader, s: Sym, s2: Sym) -> Sym {
            let mutable sb = l.make_symbol_updater(s)
            sb.add_addr_plus(arch, s2, 3)
            return s
        },
        exp_data: [0, 0, 0, 0, 0, 0, 0, 0],
        exp_kind: sym::SDATA,
        exp_rel: [mk_reloc(ldr, objabi::R_ADDR, 0, 8, 3, 6)],
    }, struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] } {
        which: "AddAddrPlus4",
        add_data_func: function(mutable l: &Loader, s: Sym, s2: Sym) -> Sym {
            let mutable sb = l.make_symbol_updater(s)
            sb.add_addr_plus4(arch, s2, 3)
            return s
        },
        exp_data: [0, 0, 0, 0],
        exp_kind: sym::SDATA,
        exp_rel: [mk_reloc(ldr, objabi::R_ADDR, 0, 4, 3, 7)],
    }, struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] } {
        which: "AddCURelativeAddrPlus",
        add_data_func: function(mutable l: &Loader, s: Sym, s2: Sym) -> Sym {
            let mutable sb = l.make_symbol_updater(s)
            sb.add_cu_relative_addr_plus(arch, s2, 7)
            return s
        },
        exp_data: [0, 0, 0, 0, 0, 0, 0, 0],
        exp_kind: sym::SDATA,
        exp_rel: [mk_reloc(ldr, objabi::R_ADDRCUOFF, 0, 8, 7, 8)],
    }, struct { which: string, add_data_func: AddFunc, exp_data: [byte], exp_kind: sym::SymKind, exp_rel: [Reloc] } {
        which: "AddPEImageRelativeAddrPlus",
        add_data_func: function(mutable l: &Loader, s: Sym, s2: Sym) -> Sym {
            let mutable sb = l.make_symbol_updater(s)
            sb.add_pe_image_relative_addr_plus(arch, s2, 3)
            return s
        },
        exp_data: [0, 0, 0, 0],
        exp_kind: sym::SDATA,
        exp_rel: [mk_reloc(ldr, objabi::R_PEIMAGEOFF, 0, 4, 3, 9)],
    }]
    let mutable pmi: Sym = 0
    for (k, tp) in testpoints {
        let name = fmt::sprintf("new%d", k + 1)
        let mutable mi = ldr.lookup_or_create_sym(name, 0)
        if mi == 0 {
            t.common.fatalf("LookupOrCreateSym failed for %q", name)
        }
        mi = tp.add_data_func(ldr, mi, pmi)
        if ldr.sym_type(mi) != tp.exp_kind {
            t.common.errorf("testing Loader.%s: expected kind %s got %s", tp.which, tp.exp_kind, ldr.sym_type(mi))
        }
        if not bytes::equal(ldr.data(mi), tp.exp_data) {
            t.common.errorf("testing Loader.%s: expected data %v got %v", tp.which, tp.exp_data, ldr.data(mi))
        }
        let mutable relocs = ldr.relocs(mi)
        if not same_reloc_slice(&relocs, tp.exp_rel) {
            t.common.fatalf("testing Loader.%s: got relocslice %+v wanted %+v", tp.which, relocs, tp.exp_rel)
        }
        pmi = mi
    }
}

export function test_outer_sub(mutable t: &testing::T) {
    let mutable ldr = mk_loader()
    let mutable dummy_oreader = OReader { version: -1, syms: ([Sym])::with_length(100) }
    let or_else = &dummy_oreader
    add_dummy_obj_sym(t, ldr, or_else, "type:uint8")
    let es1 = ldr.lookup_or_create_sym("outer", 0)
    ldr.make_symbol_updater(es1).set_size(101)
    let es2 = ldr.lookup_or_create_sym("sub1", 0)
    let es3 = ldr.lookup_or_create_sym("sub2", 0)
    let es4 = ldr.lookup_or_create_sym("sub3", 0)
    let es5 = ldr.lookup_or_create_sym("sub4", 0)
    let es6 = ldr.lookup_or_create_sym("sub5", 0)
    if ldr.outer_sym(es1) != 0 {
        t.common.errorf("es1 outer sym set ")
    }
    if ldr.sub_sym(es2) != 0 {
        t.common.errorf("es2 outer sym set ")
    }
    ldr.add_interior_sym(es1, es2)
    if ldr.outer_sym(es1) != 0 {
        t.common.errorf("ldr.OuterSym(es1) got %d wanted %d", ldr.outer_sym(es1), 0)
    }
    if ldr.outer_sym(es2) != es1 {
        t.common.errorf("ldr.OuterSym(es2) got %d wanted %d", ldr.outer_sym(es2), es1)
    }
    if ldr.sub_sym(es1) != es2 {
        t.common.errorf("ldr.SubSym(es1) got %d wanted %d", ldr.sub_sym(es1), es2)
    }
    if ldr.sub_sym(es2) != 0 {
        t.common.errorf("ldr.SubSym(es2) got %d wanted %d", ldr.sub_sym(es2), 0)
    }
    ldr.add_interior_sym(es1, es3)
    if ldr.outer_sym(es1) != 0 {
        t.common.errorf("ldr.OuterSym(es1) got %d wanted %d", ldr.outer_sym(es1), 0)
    }
    if ldr.outer_sym(es2) != es1 {
        t.common.errorf("ldr.OuterSym(es2) got %d wanted %d", ldr.outer_sym(es2), es1)
    }
    if ldr.outer_sym(es3) != es1 {
        t.common.errorf("ldr.OuterSym(es3) got %d wanted %d", ldr.outer_sym(es3), es1)
    }
    if ldr.sub_sym(es1) != es3 {
        t.common.errorf("ldr.SubSym(es1) got %d wanted %d", ldr.sub_sym(es1), es3)
    }
    if ldr.sub_sym(es3) != es2 {
        t.common.errorf("ldr.SubSym(es3) got %d wanted %d", ldr.sub_sym(es3), es2)
    }
    ldr.add_interior_sym(es1, es4)
    ldr.add_interior_sym(es1, es5)
    ldr.add_interior_sym(es1, es6)
    ldr.set_sym_value(es2, 7)
    ldr.set_sym_value(es3, 1)
    ldr.set_sym_value(es4, 13)
    ldr.set_sym_value(es5, 101)
    ldr.set_sym_value(es6, 3)
    let news = ldr.sort_sub(es1)
    if news != es3 {
        t.common.errorf("ldr.SortSub leader got %d wanted %d", news, es3)
    }
    let mutable pv = (-1) as int64
    let mutable count = 0
    {
        let mutable ss = ldr.sub_sym(es1)
        while ss != 0 {
            let v = ldr.sym_value(ss)
            if v <= pv {
                t.common.errorf("ldr.SortSub sortfail at %d: val %d >= prev val %d", ss, v, pv)
            }
            pv = v
            count += 1
            ss = ldr.sub_sym(ss)
        }
    }
    if count != 5 {
        t.common.errorf("expected %d in sub list got %d", 5, count)
    }
}
