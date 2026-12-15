// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/internal/gcimporter/ureader.x
module gcimporter

import cmp
import go.token
import go.types
import internal.pkgbits
import slices
import strings
import go.constant

// A pkgReader holds the shared state for reading a unified IR package
// description.
struct PkgReader {
    export pkg_decoder: pkgbits::PkgDecoder,
    fake: FakeFileSet,
    ctxt: &types::Context,
    imports: {string: &types::Package},
    pos_bases: [string],
    pkgs: [&types::Package],
    typs: [types::Type],
    later_fns: [() -> unit],
    ifaces: [&types::Interface],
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

// PkgReader.later adds a function to be invoked at the end of import reading.
function (mutable pr: &PkgReader).later(fn: () -> unit) {
    pr.later_fns = pr.later_fns.appending(fn)
}

// read_unified_package reads a package description from the given
// unified IR export data decoder.
function read_unified_package(fset: &token::FileSet, ctxt: &types::Context, imports: {string: &types::Package}, mutable input: pkgbits::PkgDecoder) -> &types::Package {
    let mutable pr = PkgReader {
        pkg_decoder: input,
        fake: FakeFileSet { fset: fset, files: ({string: &FileInfo})::new() },
        ctxt: ctxt,
        imports: imports,
        pos_bases: ([string])::with_length(input.num_elems(pkgbits::SECTION_POS_BASE)),
        pkgs: ([&types::Package])::with_length(input.num_elems(pkgbits::SECTION_PKG)),
        typs: ([types::Type])::with_length(input.num_elems(pkgbits::SECTION_TYPE)),
    }
    defer pr.fake.set_lines()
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
    for fn in pr.later_fns {
        fn()
    }
    for iface in pr.ifaces {
        iface.complete()
    }
    let mutable imps: [&types::Package] = nil
    for imp in pr.pkgs {
        if imp != nil and imp != pkg {
            imps = imps.appending(imp)
        }
    }
    slices::sort_func(imps, function(mutable a: &types::Package, mutable b: &types::Package) -> integer {
        return strings::compare(a.path(), b.path())
    })
    pkg.set_imports(imps)
    pkg.mark_complete()
    return pkg
}

// A reader holds the state for reading a single unified IR element
// within a package.
struct Reader {
    export decoder: pkgbits::Decoder,
    p: &PkgReader,
    dict: &ReaderDict,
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

// A readerDict holds the state for type parameters that parameterize
// the current unified IR element.
struct ReaderDict {
    rtbounds: [TypeInfo],
    rtparams: [&types::TypeParam],
    tbounds: [TypeInfo],
    tparams: [&types::TypeParam],
    derived: [DerivedInfo],
    derived_types: [types::Type],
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

function (mutable r: &Reader).pos() -> token::Pos {
    r.decoder.sync(pkgbits::SYNC_POS)
    if not r.decoder.bool() {
        return token::NO_POS
    }
    let pos_base = r.pos_base()
    let line = r.decoder.uint()
    let col = r.decoder.uint()
    return r.p.fake.pos(pos_base, line as integer, col as integer)
}

function (mutable r: &Reader).pos_base() -> string {
    return r.p.pos_base_idx(r.decoder.reloc(pkgbits::SECTION_POS_BASE))
}

function (mutable pr: &PkgReader).pos_base_idx(idx: pkgbits::Index) -> string {
    {
        let b = pr.pos_bases[idx]
        if b != "" {
            return b
        }
    }
    let mutable filename: string = ""
    {
        let mutable r = pr.temp_reader(pkgbits::SECTION_POS_BASE, idx, pkgbits::SYNC_POS_BASE)
        filename = r.decoder.string()
        if r.decoder.bool() {
        } else {
            let pos = r.pos()
            let line = r.decoder.uint()
            let col = r.decoder.uint()
            (_, _, _) = (pos, line, col)
        }
        pr.retire_reader(r)
    }
    let b = filename
    pr.pos_bases[idx] = b
    return b
}

function (mutable r: &Reader).pkg() -> &types::Package {
    r.decoder.sync(pkgbits::SYNC_PKG)
    return r.p.pkg_idx(r.decoder.reloc(pkgbits::SECTION_PKG))
}

function (mutable pr: &PkgReader).pkg_idx(idx: pkgbits::Index) -> &types::Package {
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

function (mutable r: &Reader).do_pkg() -> &types::Package {
    let mutable path = r.decoder.string()
    when path is {
        "" => {
            path = r.p.pkg_decoder.pkg_path()
        }
        "builtin" => {
            return nil
        }
        "unsafe" => {
            return types::unsafe
        }
    }
    {
        let pkg = r.p.imports[path]
        if pkg != nil {
            return pkg
        }
    }
    let name = r.decoder.string()
    let pkg = types::new_package(path, name)
    r.p.imports[path] = pkg
    return pkg
}

function (mutable r: &Reader).typ() -> types::Type {
    return r.p.typ_idx(r.typ_info(), r.dict)
}

function (mutable r: &Reader).typ_info() -> TypeInfo {
    r.decoder.sync(pkgbits::SYNC_TYPE)
    if r.decoder.bool() {
        return TypeInfo { idx: r.decoder.len() as pkgbits::Index, derived: true }
    }
    return TypeInfo { idx: r.decoder.reloc(pkgbits::SECTION_TYPE), derived: false }
}

function (mutable pr: &PkgReader).typ_idx(info: TypeInfo, mutable dict: &ReaderDict) -> types::Type {
    let mutable idx = info.idx
    let mutable where: &types::Type = nil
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
    let mutable typ: types::Type = nil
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

function (mutable r: &Reader).do_typ() -> types::Type {
    {
        let tag = r.decoder.code(pkgbits::SYNC_TYPE) as pkgbits::CodeType
        when tag is {
            pkgbits::TYPE_BASIC => {
                return types::typ[r.decoder.len()]
            }
            pkgbits::TYPE_NAMED => {
                let (obj, targs) = r.obj()
                let mutable name = assert_as<&types::TypeName>(obj)
                if targs.length() != 0 {
                    let (t, _) = types::instantiate(r.p.ctxt, name.type(), targs, false)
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
                return types::new_array(r.typ(), len)
            }
            pkgbits::TYPE_CHAN => {
                let dir = r.decoder.len() as types::ChanDir
                return types::new_chan(dir, r.typ())
            }
            pkgbits::TYPE_MAP => {
                return types::new_map(r.typ(), r.typ())
            }
            pkgbits::TYPE_POINTER => {
                return types::new_pointer(r.typ())
            }
            pkgbits::TYPE_SIGNATURE => {
                return r.signature(nil, nil, nil)
            }
            pkgbits::TYPE_SLICE => {
                return types::new_slice(r.typ())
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
                errorf("unhandled type tag: %v", tag)
                panic("unreachable")
            }
        }
    }
}

function (mutable r: &Reader).struct_type() -> &types::Struct {
    let mutable fields = ([&types::Var])::with_length(r.decoder.len())
    let mutable tags: [string] = nil
    for i in 0..<fields.length() {
        let pos = r.pos()
        let (pkg, name, exported) = r.selector()
        let ftyp = r.typ()
        let tag = r.decoder.string()
        let embedded = r.decoder.bool()
        let fld = types::new_field(pos, pkg, name, ftyp, embedded)
        types::set_object_exported(fld, exported)
        fields[i] = fld
        if tag != "" {
            while tags.length() < i {
                tags = tags.appending("")
            }
            tags = tags.appending(tag)
        }
    }
    return types::new_struct(fields, tags)
}

function (mutable r: &Reader).union_type() -> &types::Union {
    let mutable terms = ([&types::Term])::with_length(r.decoder.len())
    for i in 0..<terms.length() {
        terms[i] = types::new_term(r.decoder.bool(), r.typ())
    }
    return types::new_union(terms)
}

function (mutable r: &Reader).interface_type() -> &types::Interface {
    let mutable methods = ([&types::Func])::with_length(r.decoder.len())
    let mutable embeddeds = ([types::Type])::with_length(r.decoder.len())
    let implicit = methods.length() == 0 and embeddeds.length() == 1 and r.decoder.bool()
    for i in 0..<methods.length() {
        let pos = r.pos()
        let (pkg, name, exported) = r.selector()
        let mtyp = r.signature(nil, nil, nil)
        let fn = types::new_func(pos, pkg, name, mtyp)
        types::set_object_exported(fn, exported)
        methods[i] = fn
    }
    for i in 0..<embeddeds.length() {
        embeddeds[i] = r.typ()
    }
    let mutable iface = types::new_interface_type(methods, embeddeds)
    if implicit {
        iface.mark_implicit()
    }
    r.p.ifaces = r.p.ifaces.appending(iface)
    return iface
}

function (mutable r: &Reader).signature(recv: &types::Var, rtparams: [&types::TypeParam], tparams: [&types::TypeParam]) -> &types::Signature {
    r.decoder.sync(pkgbits::SYNC_SIGNATURE)
    let params = r.params(types::PARAM_VAR)
    let results = r.params(types::RESULT_VAR)
    let variadic = r.decoder.bool()
    return types::new_signature_type(recv, rtparams, tparams, params, results, variadic)
}

function (mutable r: &Reader).params(kind: types::VarKind) -> &types::Tuple {
    r.decoder.sync(pkgbits::SYNC_PARAMS)
    let mutable params = ([&types::Var])::with_length(r.decoder.len())
    for i in 0..<params.length() {
        params[i] = r.param(kind)
    }
    return types::new_tuple(params...)
}

function (mutable r: &Reader).param(kind: types::VarKind) -> &types::Var {
    r.decoder.sync(pkgbits::SYNC_PARAM)
    let pos = r.pos()
    let (pkg, name) = r.local_ident()
    let typ = r.typ()
    let mutable param = types::new_param(pos, pkg, name, typ)
    param.set_kind(kind)
    return param
}

function (mutable r: &Reader).obj() -> (types::Object, [types::Type]) {
    r.decoder.sync(pkgbits::SYNC_OBJECT)
    if r.decoder.version().has(pkgbits::DERIVED_FUNC_INSTANCE) {
        assert(not r.decoder.bool())
    }
    let (pkg, name) = r.p.obj_idx(r.decoder.reloc(pkgbits::SECTION_OBJ))
    let obj = pkg_scope(pkg).lookup(name)
    let mutable targs = ([types::Type])::with_length(r.decoder.len())
    for i in 0..<targs.length() {
        targs[i] = r.typ()
    }
    return (obj, targs)
}

function (mutable pr: &PkgReader).obj_idx(idx: pkgbits::Index) -> (&types::Package, string) {
    let mutable obj_pkg: &types::Package = nil
    let mutable obj_name: string = ""
    let mutable tag: pkgbits::CodeObj = 0
    let mutable obj_exported = false
    let mutable has_obj_exported = false
    {
        let mutable rname = pr.temp_reader(pkgbits::SECTION_NAME, idx, pkgbits::SYNC_OBJECT1)
        (obj_pkg, obj_name) = rname.qualified_ident()
        assert(obj_name != "")
        tag = rname.decoder.code(pkgbits::SYNC_CODE_OBJ) as pkgbits::CodeObj
        if rname.decoder.version().has(pkgbits::EXPLICIT_EXPORT) {
            obj_exported = rname.decoder.bool()
            has_obj_exported = true
        }
        pr.retire_reader(rname)
    }
    if tag == pkgbits::OBJ_STUB {
        assert(obj_pkg == nil or obj_pkg == types::unsafe)
        return (obj_pkg, obj_name)
    }
    {
        let (_, suffix) = split_vargen_suffix(obj_name)
        if suffix != "" {
            return (obj_pkg, obj_name)
        }
    }
    if strings::contains(obj_name, ".") {
        return (obj_pkg, obj_name)
    }
    if obj_pkg.scope().lookup(obj_name) == nil {
        let dict = pr.obj_dict_idx(idx)
        let mutable r = pr.new_reader(pkgbits::SECTION_OBJ, idx, pkgbits::SYNC_OBJECT1)
        r.dict = dict
        let declare = function(obj: types::Object) {
            if has_obj_exported {
                types::set_object_exported(obj, obj_exported)
            }
            obj_pkg.scope().insert(obj)
        }
        when tag is {
            pkgbits::OBJ_ALIAS => {
                let pos = r.pos()
                let mutable tparams: [&types::TypeParam] = nil
                if r.decoder.version().has(pkgbits::ALIAS_TYPE_PARAM_NAMES) {
                    tparams = r.type_param_names(false)
                }
                let typ = r.typ()
                declare(new_alias_type_name(pos, obj_pkg, obj_name, typ, tparams))
            }
            pkgbits::OBJ_CONST => {
                let pos = r.pos()
                let typ = r.typ()
                let val = r.decoder.value()
                declare(types::new_const(pos, obj_pkg, obj_name, typ, val))
            }
            pkgbits::OBJ_FUNC => {
                let pos = r.pos()
                if r.decoder.version().has(pkgbits::GENERIC_METHODS) {
                    assert(not r.decoder.bool())
                }
                let tparams = r.type_param_names(false)
                let sig = r.signature(nil, nil, tparams)
                declare(types::new_func(pos, obj_pkg, obj_name, sig))
            }
            pkgbits::OBJ_TYPE => {
                let pos = r.pos()
                let obj = types::new_type_name(pos, obj_pkg, obj_name, nil)
                let mutable named = types::new_named(obj, nil, nil)
                declare(obj)
                named.set_type_params(r.type_param_names(false))
                let mutable underlying = r.typ().underlying()
                {
                    let (mutable iface, ok) = try_as<&types::Interface>(underlying)
                    if ok and iface.num_explicit_methods() != 0 {
                        let mutable methods = ([&types::Func])::with_length(iface.num_explicit_methods())
                        for i in 0..<methods.length() {
                            let mutable fn = iface.explicit_method(i)
                            let mutable sig = fn.signature()
                            let mutable recv = types::new_var(fn.pos(), fn.pkg(), "", named)
                            recv.set_kind(types::RECV_VAR)
                            let m = types::new_func(fn.pos(), fn.pkg(), fn.name(), types::new_signature(recv, sig.params(), sig.results(), sig.variadic()))
                            types::set_object_exported(m, fn.exported())
                            methods[i] = m
                        }
                        let mutable embeds = ([types::Type])::with_length(iface.num_embeddeds())
                        for i in 0..<embeds.length() {
                            embeds[i] = iface.embedded_type(i)
                        }
                        let new_iface = types::new_interface_type(methods, embeds)
                        r.p.ifaces = r.p.ifaces.appending(new_iface)
                        underlying = new_iface
                    }
                }
                named.set_underlying(underlying)
                if r.decoder.version().has(pkgbits::GENERIC_METHODS) {
                    // V4 (go1.27.0) emitted all non-generic methods
                    // before all generic ones, discarding source
                    // order: a bug (go.dev/issue/81188).
                    // V5 (go1.27.x) fixes it by emitting an explicit
                    // index along with each method.
                    struct IndexedMethod {
                        index: integer,
                        fn: &types::Func,
                    }
                    let mutable methods: [IndexedMethod] = nil
                    for _ in 0..<r.decoder.len() {
                        let (idx, m) = r.method()
                        methods = methods.appending(IndexedMethod { index: idx, fn: m })
                    }
                    for _ in 0..<r.decoder.len() {
                        let idx = r.decoder.reloc(pkgbits::SECTION_OBJ)
                        let mutable r = pr.temp_reader(pkgbits::SECTION_OBJ, idx, pkgbits::SYNC_OBJECT1)
                        r.dict = pr.obj_dict_idx(idx)
                        let pos = r.pos()
                        assert(r.decoder.bool())
                        let (pkg, name, exported) = r.selector()
                        let rtparams = r.type_param_names(true)
                        let recv = r.param(types::RECV_VAR)
                        let mutable method_idx = -1
                        if r.decoder.version().has(pkgbits::PRESERVE_METHOD_ORDER) {
                            method_idx = r.decoder.len()
                        }
                        let tparams = r.type_param_names(false)
                        let sig = r.signature(recv, rtparams, tparams)
                        pr.retire_reader(r)
                        let fn = types::new_func(pos, pkg, name, sig)
                        types::set_object_exported(fn, exported)
                        methods = methods.appending(IndexedMethod { index: method_idx, fn: fn })
                    }
                    if r.decoder.version().has(pkgbits::PRESERVE_METHOD_ORDER) {
                        slices::sort_func(methods, function(a: IndexedMethod, b: IndexedMethod) -> integer {
                            return cmp::compare(a.index, b.index)
                        })
                    }
                    for m in methods {
                        named.add_method(m.fn)
                    }
                } else {
                    for _ in 0..<r.decoder.len() {
                        let (_, m) = r.method()
                        named.add_method(m)
                    }
                }
            }
            pkgbits::OBJ_VAR => {
                let pos = r.pos()
                let typ = r.typ()
                declare(types::new_var(pos, obj_pkg, obj_name, typ))
            }
            _ => {
                panic("weird")
            }
        }
    }
    return (obj_pkg, obj_name)
}

function (mutable pr: &PkgReader).obj_dict_idx(idx: pkgbits::Index) -> &ReaderDict {
    let mutable dict = ReaderDict {}
    {
        let mutable r = pr.temp_reader(pkgbits::SECTION_OBJ_DICT, idx, pkgbits::SYNC_OBJECT1)
        {
            let implicits = r.decoder.len()
            if implicits != 0 {
                errorf("unexpected object with %v implicit type parameter(s)", implicits)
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
        dict.derived_types = ([types::Type])::with_length(dict.derived.length())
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

function (mutable r: &Reader).type_param_names(is_gen_meth: boolean) -> [&types::TypeParam] {
    r.decoder.sync(pkgbits::SYNC_TYPE_PARAM_NAMES)
    let mutable in: [TypeInfo] = nil
    let mutable out: &[&types::TypeParam] = nil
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
    let mutable tparams = ([&types::TypeParam])::with_length(in.length())
    *out = tparams
    for i in 0..<in.length() {
        let pos = r.pos()
        let (pkg, name) = r.local_ident()
        let tname = types::new_type_name(pos, pkg, name, nil)
        tparams[i] = types::new_type_param(tname, nil)
    }
    let mutable types = ([types::Type])::with_length(in.length())
    for (i, info) in in {
        types[i] = r.p.typ_idx(info, r.dict)
    }
    r.p.later(function() {
        for (i, typ) in types {
            tparams[i].set_constraint(typ)
        }
    })
    return tparams
}

function (mutable r: &Reader).method() -> (integer, &types::Func) {
    r.decoder.sync(pkgbits::SYNC_METHOD)
    let mutable idx = -1
    if r.decoder.version().has(pkgbits::PRESERVE_METHOD_ORDER) {
        idx = r.decoder.len()
    }
    let pos = r.pos()
    let (pkg, name, exported) = r.selector()
    let rparams = r.type_param_names(false)
    let sig = r.signature(r.param(types::RECV_VAR), rparams, nil)
    _ = r.pos()
    let fn = types::new_func(pos, pkg, name, sig)
    types::set_object_exported(fn, exported)
    return (idx, fn)
}

function (mutable r: &Reader).qualified_ident() -> (&types::Package, string) {
    return r.ident(pkgbits::SYNC_SYM)
}

function (mutable r: &Reader).local_ident() -> (&types::Package, string) {
    return r.ident(pkgbits::SYNC_LOCAL_IDENT)
}

function (mutable r: &Reader).selector() -> (&types::Package, string, boolean) {
    let (pkg, name) = r.ident(pkgbits::SYNC_SELECTOR)
    if r.decoder.version().has(pkgbits::EXPLICIT_EXPORT) {
        let exported = r.decoder.bool()
        return (pkg, name, exported)
    }
    return (pkg, name, token::is_exported(name))
}

function (mutable r: &Reader).ident(marker: pkgbits::SyncMarker) -> (&types::Package, string) {
    r.decoder.sync(marker)
    return (r.pkg(), r.decoder.string())
}

// pkg_scope returns pkg.Scope().
// If pkg is nil, it returns types.Universe instead.
// TODO(mdempsky): Remove after x/tools can depend on Go 1.19.
function pkg_scope(mutable pkg: &types::Package) -> &types::Scope {
    if pkg != nil {
        return pkg.scope()
    }
    return types::universe
}

// new_alias_type_name returns a new TypeName, with a materialized *types.Alias if supported.
function new_alias_type_name(pos: token::Pos, pkg: &types::Package, name: string, rhs: types::Type, tparams: [&types::TypeParam]) -> &types::TypeName {
    let tname = types::new_type_name(pos, pkg, name, nil)
    let mutable a = types::new_alias(tname, rhs)
    a.set_type_params(tparams)
    return tname
}
