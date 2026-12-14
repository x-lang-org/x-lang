// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/linker.go
module noder

import internal.buildcfg
import internal.pkgbits
import io
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata
import cmd.compile.internal.types
import cmd.internal.goobj
import cmd.internal.obj

// A linker combines a package's stub export data with any referenced
// elements from imported packages into a single, self-contained
//export data file.
struct Linker {
    pw: pkgbits::PkgEncoder,
    pkgs: {string: Index},
    decls: {&types::Sym: Index},
    bodies: {&types::Sym: Index},
}

// Linker.reloc_all ensures that all elements specified by pr and relocs are
// copied into the output export data file, and returns the
// corresponding indices in the output.
function (mutable l: &Linker).reloc_all(pr: &PkgReader, relocs: [pkgbits::RefTableEntry]) -> [pkgbits::RefTableEntry] {
    let mutable res = ([pkgbits::RefTableEntry])::with_length(relocs.length())
    for (i, rent) in relocs {
        rent.idx = l.reloc_idx(pr, rent.kind, rent.idx)
        res[i] = rent
    }
    return res
}

// Linker.reloc_idx ensures a single element is copied into the output export
// data file, and returns the corresponding index in the output.
function (mutable l: &Linker).reloc_idx(mutable pr: &PkgReader, k: pkgbits::SectionKind, idx: Index) -> Index {
    assert(pr != nil)
    let abs_idx = pr.pkg_decoder.abs_idx(k, idx)
    {
        let newidx = pr.newindex[abs_idx]
        if newidx != 0 {
            return ~newidx
        }
    }
    let mutable newidx: Index = 0
    when k is {
        pkgbits::SECTION_STRING => {
            newidx = l.reloc_string(pr, idx)
        }
        pkgbits::SECTION_PKG => {
            newidx = l.reloc_pkg(pr, idx)
        }
        pkgbits::SECTION_OBJ => {
            newidx = l.reloc_obj(pr, idx)
        }
        _ => {
            let w = l.pw.new_encoder_raw(k)
            l.reloc_common(pr, w, k, idx)
            newidx = w.idx
        }
    }
    pr.newindex[abs_idx] = ~newidx
    return newidx
}

// Linker.reloc_string copies the specified string from pr into the output
//export data file, deduplicating it against other strings.
function (mutable l: &Linker).reloc_string(mutable pr: &PkgReader, idx: Index) -> Index {
    return l.pw.string_idx(pr.pkg_decoder.string_idx(idx))
}

// Linker.reloc_pkg copies the specified package from pr into the output
//export data file, rewriting its import path to match how it was
// imported.
// TODO(mdempsky): Since CL 391014, we already have the compilation
// unit's import path, so there should be no need to rewrite packages
// anymore.
function (mutable l: &Linker).reloc_pkg(mutable pr: &PkgReader, idx: Index) -> Index {
    let path = pr.pkg_decoder.peek_pkg_path(idx)
    {
        let (newidx, ok) = l.pkgs[path]
        if ok {
            return newidx
        }
    }
    let mutable r = pr.pkg_decoder.new_decoder(pkgbits::SECTION_PKG, idx, pkgbits::SYNC_PKG_DEF)
    let mutable w = l.pw.new_encoder(pkgbits::SECTION_PKG, pkgbits::SYNC_PKG_DEF)
    l.pkgs[path] = w.idx
    w.relocs = l.reloc_all(pr, r.relocs)
    _ = r.string()
    w.string(path)
    io::copy(&w.data, &r.data)
    return w.flush()
}

// Linker.reloc_obj copies the specified object from pr into the output export
// data file, rewriting its compiler-private extension data (e.g.,
// adding inlining cost and escape analysis results for functions).
function (mutable l: &Linker).reloc_obj(mutable pr: &PkgReader, mutable idx: Index) -> Index {
    let (path, name, tag) = pr.pkg_decoder.peek_obj(idx)
    let sym = types::new_pkg(path, "").lookup(name)
    {
        let (newidx, ok) = l.decls[sym]
        if ok {
            return newidx
        }
    }
    if tag == pkgbits::OBJ_STUB and path != "builtin" and path != "unsafe" {
        let (pri, ok) = obj_reader[sym]
        if not ok {
            base::fatalf("missing reader for %q.%v", path, name)
        }
        assert(ok)
        pr = pri.pr
        idx = pri.idx
        let (path2, name2, tag2) = pr.pkg_decoder.peek_obj(idx)
        let sym2 = types::new_pkg(path2, "").lookup(name2)
        assert(sym == sym2)
        assert(tag2 != pkgbits::OBJ_STUB)
    }
    let w = l.pw.new_encoder_raw(pkgbits::SECTION_OBJ)
    let mutable wext = l.pw.new_encoder_raw(pkgbits::SECTION_OBJ_EXT)
    let wname = l.pw.new_encoder_raw(pkgbits::SECTION_NAME)
    let wdict = l.pw.new_encoder_raw(pkgbits::SECTION_OBJ_DICT)
    l.decls[sym] = w.idx
    assert(wext.idx == w.idx)
    assert(wname.idx == w.idx)
    assert(wdict.idx == w.idx)
    l.reloc_common(pr, w, pkgbits::SECTION_OBJ, idx)
    l.reloc_common(pr, wname, pkgbits::SECTION_NAME, idx)
    l.reloc_common(pr, wdict, pkgbits::SECTION_OBJ_DICT, idx)
    let (mutable obj, _) = try_as<&ir::Name>(sym.def)
    let local = sym.pkg == types::local_pkg
    if local and obj != nil {
        wext.sync(pkgbits::SYNC_OBJECT1)
        when tag is {
            pkgbits::OBJ_FUNC => {
                l.reloc_func_ext(wext, obj)
            }
            pkgbits::OBJ_TYPE => {
                l.reloc_type_ext(wext, obj)
            }
            pkgbits::OBJ_VAR => {
                l.reloc_var_ext(wext, obj)
            }
        }
        wext.flush()
    } else {
        l.reloc_common(pr, wext, pkgbits::SECTION_OBJ_EXT, idx)
    }
    if obj != nil {
        if obj.mini_expr.mini_node.op() == ir::ONAME and obj.class == ir::PFUNC {
            l.export_body(obj, local)
        }
        if obj.mini_expr.mini_node.op() == ir::OTYPE and not obj.alias() {
            {
                let mutable typ = obj.mini_expr.type()
                if not typ.is_interface() {
                    for method in typ.methods() {
                        l.export_body(assert_as<&ir::Name>(method.nname), local)
                    }
                }
            }
        }
    }
    return w.idx
}

// Linker.export_body exports the given function or method's body, if
// appropriate. local indicates whether it's a local function or
// method available on a locally declared type. (Due to cross-package
// type aliases, a method may be imported, but still available on a
// locally declared type.)
function (mutable l: &Linker).export_body(mutable obj: &ir::Name, local: boolean) {
    assert(obj.mini_expr.mini_node.op() == ir::ONAME and obj.class == ir::PFUNC)
    let fn = obj.func
    if fn.inl == nil {
        return
    }
    let export_body = local or fn.inl.have_dcl
    if not export_body {
        return
    }
    let sym = obj.sym()
    {
        let (_, ok) = l.bodies[sym]
        if ok {
            base::assertf_at(obj.mini_expr.type().recv() != nil, obj.mini_expr.mini_node.pos(), "expected method: %v", obj)
            return
        }
    }
    let (pri, ok) = body_reader_for(fn)
    assert(ok)
    l.bodies[sym] = l.reloc_idx(pri.pr, pkgbits::SECTION_BODY, pri.idx)
}

// Linker.reloc_common copies the specified element from pr into w,
// recursively relocating any referenced elements as well.
function (mutable l: &Linker).reloc_common(mutable pr: &PkgReader, mutable w: &pkgbits::Encoder, k: pkgbits::SectionKind, idx: Index) {
    let mutable r = pr.pkg_decoder.new_decoder_raw(k, idx)
    w.relocs = l.reloc_all(pr, r.relocs)
    io::copy(&w.data, &r.data)
    w.flush()
}

function (l: &Linker).pragma_flag(mutable w: &pkgbits::Encoder, pragma: ir::PragmaFlag) {
    w.sync(pkgbits::SYNC_PRAGMA)
    w.int(pragma as integer)
}

function (mutable l: &Linker).reloc_func_ext(mutable w: &pkgbits::Encoder, mutable name: &ir::Name) {
    w.sync(pkgbits::SYNC_FUNC_EXT)
    l.pragma_flag(w, name.func.pragma)
    l.linkname(w, name)
    if buildcfg::goarch == "wasm" {
        if name.func.wasm_import != nil {
            w.string(name.func.wasm_import.module)
            w.string(name.func.wasm_import.name)
        } else {
            w.string("")
            w.string("")
        }
        if name.func.wasm_export != nil {
            w.string(name.func.wasm_export.name)
        } else {
            w.string("")
        }
    }
    w.bool(true)
    w.uint64(name.func.abi as uint64)
    for f in name.mini_expr.type().recv_params() {
        w.string(f.note)
    }
    {
        let inl = name.func.inl
        if w.bool(inl != nil) {
            w.len(inl.cost as integer)
            w.bool(inl.can_delay_results)
            if buildcfg::experiment.flags.new_inliner {
                w.string(inl.properties)
            }
        }
    }
    w.sync(pkgbits::SYNC_EOF)
}

function (mutable l: &Linker).reloc_type_ext(mutable w: &pkgbits::Encoder, mutable name: &ir::Name) {
    w.sync(pkgbits::SYNC_TYPE_EXT)
    let mutable typ = name.mini_expr.type()
    l.pragma_flag(w, name.pragma())
    l.lsym_idx(w, "", reflectdata::type_linksym(typ))
    l.lsym_idx(w, "", reflectdata::type_linksym(typ.ptr_to()))
    if typ.kind() != types::TINTER {
        for method in typ.methods() {
            l.reloc_func_ext(w, assert_as<&ir::Name>(method.nname))
        }
    }
}

function (mutable l: &Linker).reloc_var_ext(mutable w: &pkgbits::Encoder, name: &ir::Name) {
    w.sync(pkgbits::SYNC_VAR_EXT)
    l.linkname(w, name)
}

function (mutable l: &Linker).linkname(mutable w: &pkgbits::Encoder, mutable name: &ir::Name) {
    w.sync(pkgbits::SYNC_LINKNAME)
    let linkname = name.sym().linkname
    if not l.lsym_idx(w, linkname, name.linksym()) {
        w.string(linkname)
        w.bool(name.linksym().attribute.is_linkname_std())
    }
}

function (l: &Linker).lsym_idx(mutable w: &pkgbits::Encoder, linkname: string, mutable lsym: &obj::LSym) -> boolean {
    if lsym.pkg_idx > goobj::PKG_IDX_SELF or (lsym.pkg_idx == goobj::PKG_IDX_INVALID and not lsym.attribute.indexed()) or linkname != "" {
        w.int64(-1)
        return false
    }
    w.int64(lsym.sym_idx as int64)
    return true
}
