// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// package importer implements package reading for gc-generated object files.

// X 0.0.1 — src/cmd/compile/internal/importer/ureader.x
module importer

import cmp
import slices
import strings
import cmd.compile.internal.base
import cmd.compile.internal.syntax
import cmd.compile.internal.types2
import cmd.internal.src
import internal.pkgbits
import go.constant

struct PkgReader {
    export pkg_decoder: pkgbits::PkgDecoder,
    ctxt: &types2::Context,
    imports: {string: &types2::Package},
    enable_alias: boolean,
    pos_bases: [&syntax::PosBase],
    pkgs: [&types2::Package],
    typs: [types2::Type],
}

export function (self_recv: &PkgReader).abs_idx(k: pkgbits::SectionKind, idx: pkgbits::RelElemIdx) -> integer {
    return self_recv.pkg_decoder.abs_idx(k, idx)
}

export function (self_recv: &PkgReader).data_idx(k: pkgbits::SectionKind, idx: pkgbits::RelElemIdx) -> string {
    return self_recv.pkg_decoder.data_idx(k, idx)
}

export function (self_recv: &PkgReader).fingerprint() -> [byte; 8] {
    return self_recv.pkg_decoder.fingerprint()
}

export function (self_recv: &PkgReader).new_decoder(k: pkgbits::SectionKind, idx: pkgbits::RelElemIdx, marker: pkgbits::SyncMarker) -> pkgbits::Decoder {
    return self_recv.pkg_decoder.new_decoder(k, idx, marker)
}

export function (self_recv: &PkgReader).new_decoder_raw(k: pkgbits::SectionKind, idx: pkgbits::RelElemIdx) -> pkgbits::Decoder {
    return self_recv.pkg_decoder.new_decoder_raw(k, idx)
}

export function (self_recv: &PkgReader).num_elems(k: pkgbits::SectionKind) -> integer {
    return self_recv.pkg_decoder.num_elems(k)
}

export function (self_recv: &PkgReader).peek_obj(idx: pkgbits::RelElemIdx) -> (string, string, pkgbits::CodeObj) {
    return self_recv.pkg_decoder.peek_obj(idx)
}

export function (self_recv: &PkgReader).peek_obj_exported(idx: pkgbits::RelElemIdx) -> (string, string, pkgbits::CodeObj, boolean) {
    return self_recv.pkg_decoder.peek_obj_exported(idx)
}

export function (self_recv: &PkgReader).peek_pkg_path(idx: pkgbits::RelElemIdx) -> string {
    return self_recv.pkg_decoder.peek_pkg_path(idx)
}

export function (self_recv: &PkgReader).pkg_path() -> string {
    return self_recv.pkg_decoder.pkg_path()
}

export function (self_recv: &PkgReader).retire_decoder(d: &pkgbits::Decoder) {
    self_recv.pkg_decoder.retire_decoder(d)
}

export function (self_recv: &PkgReader).string_idx(idx: pkgbits::RelElemIdx) -> string {
    return self_recv.pkg_decoder.string_idx(idx)
}

export function (self_recv: &PkgReader).sync_markers() -> boolean {
    return self_recv.pkg_decoder.sync_markers()
}

export function (self_recv: &PkgReader).temp_decoder(k: pkgbits::SectionKind, idx: pkgbits::RelElemIdx, marker: pkgbits::SyncMarker) -> pkgbits::Decoder {
    return self_recv.pkg_decoder.temp_decoder(k, idx, marker)
}

export function (self_recv: &PkgReader).temp_decoder_raw(k: pkgbits::SectionKind, idx: pkgbits::RelElemIdx) -> pkgbits::Decoder {
    return self_recv.pkg_decoder.temp_decoder_raw(k, idx)
}

export function (self_recv: &PkgReader).total_elems() -> integer {
    return self_recv.pkg_decoder.total_elems()
}

export function read_package(ctxt: &types2::Context, imports: {string: &types2::Package}, mutable input: pkgbits::PkgDecoder) -> &types2::Package {
    let mutable pr = PkgReader {
        pkg_decoder: input,
        ctxt: ctxt,
        imports: imports,
        enable_alias: true,
        pos_bases: ([&syntax::PosBase])::with_length(input.num_elems(pkgbits::SECTION_POS_BASE)),
        pkgs: ([&types2::Package])::with_length(input.num_elems(pkgbits::SECTION_PKG)),
        typs: ([types2::Type])::with_length(input.num_elems(pkgbits::SECTION_TYPE)),
    }
    let mutable r = pr.new_reader(pkgbits::SECTION_META, pkgbits::PUBLIC_ROOT_IDX, pkgbits::SYNC_PUBLIC)
    let mutable pkg = r.pkg()
    if r.decoder.version().has(pkgbits::HAS_INIT) {
        r.decoder.bool()
    }
    {
        let mutable i = 0
        let n = r.decoder.len()
        while i < n {
            r.decoder.sync(pkgbits::SYNC_OBJECT)
            if r.decoder.version().has(pkgbits::DERIVED_FUNC_INSTANCE) {
                assert(not r.decoder.bool())
            }
            r.p.obj_idx(r.decoder.reloc(pkgbits::SECTION_OBJ))
            assert(r.decoder.len() == 0)
            i += 1
        }
    }
    r.decoder.sync(pkgbits::SYNC_EOF)
    pkg.mark_complete()
    return pkg
}

struct Reader {
    export decoder: pkgbits::Decoder,
    p: &PkgReader,
    dict: &ReaderDict,
    delayed: [() -> unit],
}

export function (self_recv: &Reader).bool() -> boolean {
    return self_recv.decoder.bool()
}

export function (self_recv: &Reader).code(mark: pkgbits::SyncMarker) -> integer {
    return self_recv.decoder.code(mark)
}

export function (self_recv: &Reader).int() -> integer {
    return self_recv.decoder.int()
}

export function (self_recv: &Reader).int64() -> int64 {
    return self_recv.decoder.int64()
}

export function (self_recv: &Reader).len() -> integer {
    return self_recv.decoder.len()
}

export function (self_recv: &Reader).reloc(k: pkgbits::SectionKind) -> pkgbits::RelElemIdx {
    return self_recv.decoder.reloc(k)
}

export function (self_recv: &Reader).string() -> string {
    return self_recv.decoder.string()
}

export function (self_recv: &Reader).strings() -> [string] {
    return self_recv.decoder.strings()
}

export function (self_recv: &Reader).sync(m_want: pkgbits::SyncMarker) {
    self_recv.decoder.sync(m_want)
}

export function (self_recv: &Reader).uint() -> uint {
    return self_recv.decoder.uint()
}

export function (self_recv: &Reader).uint64() -> uint64 {
    return self_recv.decoder.uint64()
}

export function (self_recv: &Reader).value() -> constant::Value {
    return self_recv.decoder.value()
}

export function (self_recv: &Reader).version() -> pkgbits::Version {
    return self_recv.decoder.version()
}

struct ReaderDict {
    rtbounds: [TypeInfo],
    rtparams: [&types2::TypeParam],
    tbounds: [TypeInfo],
    tparams: [&types2::TypeParam],
    derived: [DerivedInfo],
    derived_types: [types2::Type],
}

struct ReaderTypeBound {
    derived: boolean,
    bound_idx: integer,
}

function (mutable pr: &PkgReader).new_reader(k: pkgbits::SectionKind, idx: pkgbits::Index, marker: pkgbits::SyncMarker) -> &Reader {
    return &Reader { decoder: pr.pkg_decoder.new_decoder(k, idx, marker), p: pr }
}

function (mutable pr: &PkgReader).temp_reader(k: pkgbits::SectionKind, idx: pkgbits::Index, marker: pkgbits::SyncMarker) -> &Reader {
    return &Reader { decoder: pr.pkg_decoder.temp_decoder(k, idx, marker), p: pr }
}

function (mutable pr: &PkgReader).retire_reader(mutable r: &Reader) {
    pr.pkg_decoder.retire_decoder(&r.decoder)
}

function (mutable r: &Reader).pos() -> syntax::Pos {
    r.decoder.sync(pkgbits::SYNC_POS)
    if not r.decoder.bool() {
        return syntax::Pos {}
    }
    let pos_base = r.pos_base()
    let line = r.decoder.uint()
    let col = r.decoder.uint()
    return syntax::make_pos(pos_base, line, col)
}

function (mutable r: &Reader).pos_base() -> &syntax::PosBase {
    return r.p.pos_base_idx(r.decoder.reloc(pkgbits::SECTION_POS_BASE))
}

function (mutable pr: &PkgReader).pos_base_idx(idx: pkgbits::Index) -> &syntax::PosBase {
    {
        let b = pr.pos_bases[idx]
        if b != nil {
            return b
        }
    }
    let mutable b: &syntax::PosBase = nil
    {
        let mutable r = pr.temp_reader(pkgbits::SECTION_POS_BASE, idx, pkgbits::SYNC_POS_BASE)
        let filename = r.decoder.string()
        if r.decoder.bool() {
            b = syntax::new_trimmed_file_base(filename, true)
        } else {
            let pos = r.pos()
            let line = r.decoder.uint()
            let col = r.decoder.uint()
            b = syntax::new_line_base(pos, filename, true, line, col)
        }
        pr.retire_reader(r)
    }
    pr.pos_bases[idx] = b
    return b
}

function (mutable r: &Reader).pkg() -> &types2::Package {
    r.decoder.sync(pkgbits::SYNC_PKG)
    return r.p.pkg_idx(r.decoder.reloc(pkgbits::SECTION_PKG))
}

function (mutable pr: &PkgReader).pkg_idx(idx: pkgbits::Index) -> &types2::Package {
    {
        let pkg = pr.pkgs[idx]
        if pkg != nil {
            return pkg
        }
    }
    let pkg = pr.new_reader(pkgbits::SECTION_PKG, idx, pkgbits::SYNC_PKG_DEF).do_pkg()
    pr.pkgs[idx] = pkg
    return pkg
}

function (mutable r: &Reader).do_pkg() -> &types2::Package {
    let mutable path = r.decoder.string()
    when path is {
        "" => {
            path = r.p.pkg_decoder.pkg_path()
        }
        "builtin" => {
            return nil
        }
        "unsafe" => {
            return types2::unsafe
        }
    }
    {
        let pkg = r.p.imports[path]
        if pkg != nil {
            return pkg
        }
    }
    let name = r.decoder.string()
    let mutable pkg = types2::new_package(path, name)
    r.p.imports[path] = pkg
    let mutable imports = ([&types2::Package])::with_length(r.decoder.len())
    for i in 0..<imports.length() {
        imports[i] = r.pkg()
    }
    pkg.set_imports(imports)
    return pkg
}

function (mutable r: &Reader).typ() -> types2::Type {
    return r.p.typ_idx(r.typ_info(), r.dict)
}

function (mutable r: &Reader).typ_info() -> TypeInfo {
    r.decoder.sync(pkgbits::SYNC_TYPE)
    if r.decoder.bool() {
        return TypeInfo { idx: r.decoder.len() as pkgbits::Index, derived: true }
    }
    return TypeInfo { idx: r.decoder.reloc(pkgbits::SECTION_TYPE), derived: false }
}

function (mutable pr: &PkgReader).typ_idx(info: TypeInfo, mutable dict: &ReaderDict) -> types2::Type {
    let mutable idx = info.idx
    let mutable where: &types2::Type = nil
    if info.derived {
        where = &dict.derived_types[idx]
        idx = dict.derived[idx].idx
    } else {
        where = &pr.typs[idx]
    }
    {
        let typ = *where
        if typ != nil {
            return typ
        }
    }
    let mutable typ: types2::Type = nil
    {
        let mutable r = pr.temp_reader(pkgbits::SECTION_TYPE, idx, pkgbits::SYNC_TYPE_IDX)
        r.dict = dict
        typ = r.do_typ()
        assert(typ != nil)
        pr.retire_reader(r)
    }
    {
        let prev = *where
        if prev != nil {
            return prev
        }
    }
    *where = typ
    return typ
}

function (mutable r: &Reader).do_typ() -> types2::Type {
    {
        let tag = r.decoder.code(pkgbits::SYNC_TYPE) as pkgbits::CodeType
        when tag is {
            pkgbits::TYPE_BASIC => {
                return types2::typ[r.decoder.len()]
            }
            pkgbits::TYPE_NAMED => {
                let (obj, targs) = r.obj()
                let mutable name = assert_as<&types2::TypeName>(obj)
                if targs.length() != 0 {
                    let (t, _) = types2::instantiate(r.p.ctxt, name.type(), targs, false)
                    return t
                }
                return name.type()
            }
            pkgbits::TYPE_TYPE_PARAM => {
                let n = r.decoder.len()
                if n < r.dict.rtbounds.length() {
                    return r.dict.rtparams[n]
                }
                return r.dict.tparams[n - r.dict.rtbounds.length()]
            }
            pkgbits::TYPE_ARRAY => {
                let len = r.decoder.uint64() as int64
                return types2::new_array(r.typ(), len)
            }
            pkgbits::TYPE_CHAN => {
                let dir = r.decoder.len() as types2::ChanDir
                return types2::new_chan(dir, r.typ())
            }
            pkgbits::TYPE_MAP => {
                return types2::new_map(r.typ(), r.typ())
            }
            pkgbits::TYPE_POINTER => {
                return types2::new_pointer(r.typ())
            }
            pkgbits::TYPE_SIGNATURE => {
                return r.signature(nil, nil, nil)
            }
            pkgbits::TYPE_SLICE => {
                return types2::new_slice(r.typ())
            }
            pkgbits::TYPE_STRUCT => {
                return r.struct_type()
            }
            pkgbits::TYPE_INTERFACE => {
                return r.interface_type()
            }
            pkgbits::TYPE_UNION => {
                return r.union_type()
            }
            _ => {
                base::fatalf_at(src::no_x_pos, "unhandled type tag: %v", tag)
                panic("unreachable")
            }
        }
    }
}

function (mutable r: &Reader).struct_type() -> &types2::Struct {
    let mutable fields = ([&types2::Var])::with_length(r.decoder.len())
    let mutable tags: [string] = nil
    for i in 0..<fields.length() {
        let pos = r.pos()
        let (pkg, name, exp, has_exp) = r.selector_export()
        let ftyp = r.typ()
        let tag = r.decoder.string()
        let embedded = r.decoder.bool()
        let mutable fld = types2::new_field(pos, pkg, name, ftyp, embedded)
        if has_exp {
            fld.set_exported(exp)
        }
        fields[i] = fld
        if tag != "" {
            while tags.length() < i {
                tags = tags.appending("")
            }
            tags = tags.appending(tag)
        }
    }
    return types2::new_struct(fields, tags)
}

function (mutable r: &Reader).union_type() -> &types2::Union {
    let mutable terms = ([&types2::Term])::with_length(r.decoder.len())
    for i in 0..<terms.length() {
        terms[i] = types2::new_term(r.decoder.bool(), r.typ())
    }
    return types2::new_union(terms)
}

function (mutable r: &Reader).interface_type() -> &types2::Interface {
    let mutable methods = ([&types2::Func])::with_length(r.decoder.len())
    let mutable embeddeds = ([types2::Type])::with_length(r.decoder.len())
    let implicit = methods.length() == 0 and embeddeds.length() == 1 and r.decoder.bool()
    for i in 0..<methods.length() {
        let pos = r.pos()
        let (pkg, name, exp, has_exp) = r.selector_export()
        let mtyp = r.signature(nil, nil, nil)
        let mutable fn = types2::new_func(pos, pkg, name, mtyp)
        if has_exp {
            fn.set_exported(exp)
        }
        methods[i] = fn
    }
    for i in 0..<embeddeds.length() {
        embeddeds[i] = r.typ()
    }
    let mutable iface = types2::new_interface_type(methods, embeddeds)
    if implicit {
        iface.mark_implicit()
    }
    return iface
}

function (mutable r: &Reader).signature(recv: &types2::Var, rtparams: [&types2::TypeParam], tparams: [&types2::TypeParam]) -> &types2::Signature {
    r.decoder.sync(pkgbits::SYNC_SIGNATURE)
    let params = r.params()
    let results = r.params()
    let variadic = r.decoder.bool()
    return types2::new_signature_type(recv, rtparams, tparams, params, results, variadic)
}

function (mutable r: &Reader).params() -> &types2::Tuple {
    r.decoder.sync(pkgbits::SYNC_PARAMS)
    let mutable params = ([&types2::Var])::with_length(r.decoder.len())
    for i in 0..<params.length() {
        params[i] = r.param()
    }
    return types2::new_tuple(params...)
}

function (mutable r: &Reader).param() -> &types2::Var {
    r.decoder.sync(pkgbits::SYNC_PARAM)
    let pos = r.pos()
    let (pkg, name) = r.local_ident()
    let typ = r.typ()
    return types2::new_param(pos, pkg, name, typ)
}

function (mutable r: &Reader).obj() -> (types2::Object, [types2::Type]) {
    r.decoder.sync(pkgbits::SYNC_OBJECT)
    if r.decoder.version().has(pkgbits::DERIVED_FUNC_INSTANCE) {
        assert(not r.decoder.bool())
    }
    let (mutable pkg, name) = r.p.obj_idx(r.decoder.reloc(pkgbits::SECTION_OBJ))
    let obj = pkg.scope().lookup(name)
    let mutable targs = ([types2::Type])::with_length(r.decoder.len())
    for i in 0..<targs.length() {
        targs[i] = r.typ()
    }
    return (obj, targs)
}

function (mutable pr: &PkgReader).obj_idx(idx: pkgbits::Index) -> (&types2::Package, string) {
    let mutable obj_pkg: &types2::Package = nil
    let mutable obj_name: string = ""
    let mutable tag: pkgbits::CodeObj = 0
    let mutable obj_exported: boolean = false
    let mutable has_exp: boolean = false
    {
        let mutable rname = pr.temp_reader(pkgbits::SECTION_NAME, idx, pkgbits::SYNC_OBJECT1)
        (obj_pkg, obj_name) = rname.qualified_ident()
        assert(obj_name != "")
        tag = rname.decoder.code(pkgbits::SYNC_CODE_OBJ) as pkgbits::CodeObj
        has_exp = rname.decoder.version().has(pkgbits::EXPLICIT_EXPORT)
        if has_exp {
            obj_exported = rname.decoder.bool()
        }
        pr.retire_reader(rname)
    }
    if tag == pkgbits::OBJ_STUB {
        base::assertf(obj_pkg == nil or obj_pkg == types2::unsafe, "unexpected stub package: %v", obj_pkg)
        return (obj_pkg, obj_name)
    }
    if tag == pkgbits::OBJ_FUNC and strings::contains(obj_name, ".") {
        return (obj_pkg, obj_name)
    }
    obj_pkg.scope().insert_lazy(obj_name, function() -> types2::Object {
        let dict = pr.obj_dict_idx(idx)
        let mutable r = pr.new_reader(pkgbits::SECTION_OBJ, idx, pkgbits::SYNC_OBJECT1)
        r.dict = dict
        let finish = function(o: types2::Object) -> types2::Object {
            if has_exp {
                o.set_exported(obj_exported)
            }
            return o
        }
        when tag is {
            pkgbits::OBJ_ALIAS => {
                let pos = r.pos()
                let mutable tparams: [&types2::TypeParam] = nil
                if r.decoder.version().has(pkgbits::ALIAS_TYPE_PARAM_NAMES) {
                    tparams = r.type_param_names(false, false)
                }
                let typ = r.typ()
                return finish(new_alias_type_name(pr.enable_alias, pos, obj_pkg, obj_name, typ, tparams))
            }
            pkgbits::OBJ_CONST => {
                let pos = r.pos()
                let typ = r.typ()
                let val = r.decoder.value()
                return finish(types2::new_const(pos, obj_pkg, obj_name, typ, val))
            }
            pkgbits::OBJ_FUNC => {
                let pos = r.pos()
                if r.decoder.version().has(pkgbits::GENERIC_METHODS) {
                    assert(not r.decoder.bool())
                }
                let tparams = r.type_param_names(false, false)
                let sig = r.signature(nil, nil, tparams)
                return finish(types2::new_func(pos, obj_pkg, obj_name, sig))
            }
            pkgbits::OBJ_TYPE => {
                let pos = r.pos()
                return finish(types2::new_type_name_lazy(pos, obj_pkg, obj_name, function(_: &types2::Named) -> ([&types2::TypeParam], types2::Type, [&types2::Func], [() -> unit]) {
                    let tparams = r.type_param_names(true, false)
                    let underlying = r.typ().underlying()
                    struct IndexedMethod {
                        index: integer,
                        fn: &types2::Func,
                    }
                    let mutable methods: [IndexedMethod] = nil
                    if r.decoder.version().has(pkgbits::GENERIC_METHODS) {
                        for _ in 0..<r.decoder.len() {
                            let (idx, m) = r.method(true)
                            methods = methods.appending(IndexedMethod { index: idx, fn: m })
                        }
                        for _ in 0..<r.decoder.len() {
                            let idx = r.decoder.reloc(pkgbits::SECTION_OBJ)
                            let mutable t = pr.temp_reader(pkgbits::SECTION_OBJ, idx, pkgbits::SYNC_OBJECT1)
                            t.dict = pr.obj_dict_idx(idx)
                            let pos = t.pos()
                            assert(t.decoder.bool())
                            let (pkg, name, mexp, mhas_exp) = t.selector_export()
                            let rtparams = t.type_param_names(true, true)
                            let recv = t.param()
                            let mutable method_idx = -1
                            if r.decoder.version().has(pkgbits::PRESERVE_METHOD_ORDER) {
                                method_idx = t.decoder.len()
                            }
                            let tparams = t.type_param_names(true, false)
                            let sig = t.signature(recv, rtparams, tparams)
                            r.delayed = r.delayed.extend(t.delayed)
                            pr.retire_reader(t)
                            let mutable mfn = types2::new_func(pos, pkg, name, sig)
                            if mhas_exp {
                                mfn.set_exported(mexp)
                            }
                            methods = methods.appending(IndexedMethod { index: method_idx, fn: mfn })
                        }
                        if r.decoder.version().has(pkgbits::PRESERVE_METHOD_ORDER) {
                            slices::sort_func(methods, function(a: IndexedMethod, b: IndexedMethod) -> integer {
                                return cmp::compare(a.index, b.index)
                            })
                        }
                    } else {
                        for _ in 0..<r.decoder.len() {
                            let (_, m) = r.method(true)
                            methods = methods.appending(IndexedMethod { index: -1, fn: m })
                        }
                    }
                    let mutable funcs = ([&types2::Func])::with_length(methods.length())
                    for (i, m) in methods {
                        funcs[i] = m.fn
                    }
                    return (tparams, underlying, funcs, r.delayed)
                }))
            }
            pkgbits::OBJ_VAR => {
                let pos = r.pos()
                let typ = r.typ()
                return finish(types2::new_var(pos, obj_pkg, obj_name, typ))
            }
            _ => {
                panic("weird")
            }
        }
    })
    return (obj_pkg, obj_name)
}

function (mutable pr: &PkgReader).obj_dict_idx(idx: pkgbits::Index) -> &ReaderDict {
    let mutable dict = ReaderDict {}
    {
        let mutable r = pr.temp_reader(pkgbits::SECTION_OBJ_DICT, idx, pkgbits::SYNC_OBJECT1)
        {
            let implicits = r.decoder.len()
            if implicits != 0 {
                base::fatalf("unexpected object with %v implicit type parameter(s)", implicits)
            }
        }
        let mutable nreceivers = 0
        if r.decoder.version().has(pkgbits::GENERIC_METHODS) {
            nreceivers = r.decoder.len()
        }
        let nexplicits = r.decoder.len()
        dict.rtbounds = ([TypeInfo])::with_length(nreceivers)
        for i in 0..<dict.rtbounds.length() {
            dict.rtbounds[i] = r.typ_info()
        }
        dict.tbounds = ([TypeInfo])::with_length(nexplicits)
        for i in 0..<dict.tbounds.length() {
            dict.tbounds[i] = r.typ_info()
        }
        dict.derived = ([DerivedInfo])::with_length(r.decoder.len())
        dict.derived_types = ([types2::Type])::with_length(dict.derived.length())
        for i in 0..<dict.derived.length() {
            dict.derived[i] = DerivedInfo { idx: r.decoder.reloc(pkgbits::SECTION_TYPE) }
            if r.decoder.version().has(pkgbits::DERIVED_INFO_NEEDED) {
                assert(not r.decoder.bool())
            }
        }
        pr.retire_reader(r)
    }
    return &dict
}

function (mutable r: &Reader).type_param_names(is_lazy: boolean, is_gen_meth: boolean) -> [&types2::TypeParam] {
    r.decoder.sync(pkgbits::SYNC_TYPE_PARAM_NAMES)
    let mutable in: [TypeInfo] = nil
    let mutable out: &[&types2::TypeParam] = nil
    if is_gen_meth {
        in = r.dict.rtbounds
        out = &r.dict.rtparams
    } else {
        in = r.dict.tbounds
        out = &r.dict.tparams
    }
    if in.length() == 0 {
        return nil
    }
    let mutable tparams = ([&types2::TypeParam])::with_length(in.length())
    *out = tparams
    for i in 0..<in.length() {
        let pos = r.pos()
        let (pkg, name) = r.local_ident()
        let tname = types2::new_type_name(pos, pkg, name, nil)
        tparams[i] = types2::new_type_param(tname, nil)
    }
    if is_lazy {
        let mutable types = ([types2::Type])::with_length(in.length())
        for (i, info) in in {
            types[i] = r.p.typ_idx(info, r.dict)
        }
        r.delayed = r.delayed.appending(function() {
            for (i, typ) in types {
                tparams[i].set_constraint(typ)
            }
        })
    } else {
        for (i, info) in in {
            tparams[i].set_constraint(r.p.typ_idx(info, r.dict))
        }
    }
    return tparams
}

function (mutable r: &Reader).method(is_lazy: boolean) -> (integer, &types2::Func) {
    r.decoder.sync(pkgbits::SYNC_METHOD)
    let mutable idx = -1
    if r.decoder.version().has(pkgbits::PRESERVE_METHOD_ORDER) {
        idx = r.decoder.len()
    }
    let pos = r.pos()
    let (pkg, name, exp, has_exp) = r.selector_export()
    let rtparams = r.type_param_names(is_lazy, false)
    let sig = r.signature(r.param(), rtparams, nil)
    _ = r.pos()
    let mutable fn = types2::new_func(pos, pkg, name, sig)
    if has_exp {
        fn.set_exported(exp)
    }
    return (idx, fn)
}

function (mutable r: &Reader).qualified_ident() -> (&types2::Package, string) {
    return r.ident(pkgbits::SYNC_SYM)
}

function (mutable r: &Reader).local_ident() -> (&types2::Package, string) {
    return r.ident(pkgbits::SYNC_LOCAL_IDENT)
}

function (mutable r: &Reader).selector() -> (&types2::Package, string) {
    return r.ident(pkgbits::SYNC_SELECTOR)
}

function (mutable r: &Reader).selector_export() -> (&types2::Package, string, boolean, boolean) {
    let (pkg, name) = r.ident(pkgbits::SYNC_SELECTOR)
    if r.decoder.version().has(pkgbits::EXPLICIT_EXPORT) {
        return (pkg, name, r.decoder.bool(), true)
    }
    return (pkg, name, false, false)
}

function (mutable r: &Reader).ident(marker: pkgbits::SyncMarker) -> (&types2::Package, string) {
    r.decoder.sync(marker)
    return (r.pkg(), r.decoder.string())
}

// new_alias_type_name returns a new TypeName, with a materialized *types2.Alias if supported.
function new_alias_type_name(aliases: boolean, pos: syntax::Pos, pkg: &types2::Package, name: string, rhs: types2::Type, tparams: [&types2::TypeParam]) -> &types2::TypeName {
    if aliases {
        let tname = types2::new_type_name(pos, pkg, name, nil)
        let mutable a = types2::new_alias(tname, rhs)
        a.set_type_params(tparams)
        return tname
    }
    assert(tparams.length() == 0)
    return types2::new_type_name(pos, pkg, name, rhs)
}
