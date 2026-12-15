// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Runtime type representation.

// X 0.0.3 — src/runtime/type.x
module runtime

import internal.abi
import internal.goarch
import internal.runtime.atomic
import unsafe

//x:linkname maps_type_string internal/runtime/maps.typeString
function maps_type_string(typ: &abi::Type) -> string {
    return to_r_type(typ).string()
}

alias NameOff = abi::NameOff

alias TypeOff = abi::TypeOff

alias TextOff = abi::TextOff

alias Type = abi::Type

// Rtype is a wrapper that allows us to define additional methods.
struct Rtype {
    export type: &abi::Type,
}

export function (self_recv: Rtype).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: Rtype).array_type() -> &abi::ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: Rtype).chan_dir() -> abi::ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: Rtype).chan_type() -> &abi::ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: Rtype).common() -> &abi::Type {
    return self_recv.type.common()
}

export function (self_recv: Rtype).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: Rtype).elem() -> &abi::Type {
    return self_recv.type.elem()
}

export function (self_recv: Rtype).exported_methods() -> [abi::Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: Rtype).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: Rtype).func_type() -> &abi::FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: Rtype).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: Rtype).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: Rtype).interface_type() -> &abi::InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: Rtype).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: Rtype).key() -> &abi::Type {
    return self_recv.type.key()
}

export function (self_recv: Rtype).kind() -> abi::Kind {
    return self_recv.type.kind()
}

export function (self_recv: Rtype).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: Rtype).map_type() -> &abi::MapType {
    return self_recv.type.map_type()
}

export function (self_recv: Rtype).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: Rtype).pointer_type() -> &abi::PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: Rtype).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: Rtype).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: Rtype).slice_type() -> &abi::SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: Rtype).struct_type() -> &abi::StructType {
    return self_recv.type.struct_type()
}

function (t: Rtype).string() -> string {
    let s = t.name_off(t.type.str).name()
    if t.type.t_flag & abi::T_FLAG_EXTRA_STAR != 0 {
        return s[1..]
    }
    return s
}

function (mutable t: Rtype).uncommon() -> &Uncommontype {
    return t.type.uncommon()
}

function (t: Rtype).name() -> string {
    if t.type.t_flag & abi::T_FLAG_NAMED == 0 {
        return ""
    }
    let s = t.string()
    let mutable i = s.length() - 1
    let mutable sq_brackets = 0
    while i >= 0 and (s[i] != '.' or sq_brackets != 0) {
        when s[i] is {
            ']' => {
                sq_brackets += 1
            }
            '[' => {
                sq_brackets -= 1
            }
        }
        i -= 1
    }
    return s[i + 1..]
}

// Rtype.pkgpath returns the path of the package where t was defined, if
// available. This is not the same as the reflect package's PkgPath
// method, in that it returns the package path for struct and interface
// types, not just named types.
function (mutable t: Rtype).pkgpath() -> string {
    {
        let u = t.uncommon()
        if u != nil {
            return t.name_off(u.pkg_path).name()
        }
    }
    when t.type.kind() is {
        abi::STRUCT => {
            let st = t.type as unsafe::Pointer as &Structtype
            return st.pkg_path.name()
        }
        abi::INTERFACE => {
            let it = t.type as unsafe::Pointer as &Interfacetype
            return it.pkg_path.name()
        }
    }
    return ""
}

//x:linkname get_gc_mask runtime.getGCMask
// get_gc_mask returns the pointer/nonpointer bitmask for type t.
// nosplit because it is used during write barriers and must not be preempted.
//x:nosplit
function get_gc_mask(t: &Type) -> &byte {
    if t.t_flag & abi::T_FLAG_GC_MASK_ON_DEMAND != 0 {
        return get_gc_mask_on_demand(t)
    }
    return t.gc_data
}

//x:linkname in_progress runtime.inProgress
// in_progress is a byte whose address is a sentinel indicating that
// some thread is currently building the GC bitmask for a type.
let mutable in_progress: byte

//x:linkname get_gc_mask_on_demand runtime.getGCMaskOnDemand
// nosplit because it is used during write barriers and must not be preempted.
//x:nosplit
function get_gc_mask_on_demand(t: &Type) -> &byte {
    let mutable addr = t.gc_data as unsafe::Pointer
    if GOOS == "aix" {
        addr = add(addr, firstmoduledata.data - aix_static_data_base)
    }
    loop {
        let mutable p = atomic::loadp(addr) as &byte
        when p is {
            &in_progress => {
                osyield()
                continue
            }
            nil => {
                if not atomic::casp1(addr as &unsafe::Pointer, nil, (&in_progress) as unsafe::Pointer) {
                    continue
                }
                let bytes = goarch::PTR_SIZE * div_round_up(t.ptr_bytes / goarch::PTR_SIZE, 8 * goarch::PTR_SIZE)
                p = persistentalloc(bytes, goarch::PTR_SIZE, &memstats.other_sys) as &byte
                systemstack(function() {
                    build_gc_mask(t, BitCursor_inner { ptr: p, n: 0 })
                })
                atomic::storep_no_wb(addr, p as unsafe::Pointer)
                return p
            }
            _ => {
                return p
            }
        }
    }
}

// A bitCursor is a simple cursor to memory to which we
// can write a set of bits.
struct BitCursor_inner {
    ptr: &byte,
    n: uintptr,
}

// Write to b cnt bits starting at bit 0 of data.
// Requires cnt>0.
function (b: BitCursor_inner).write(mutable data: &byte, mutable cnt: uintptr) {
    let mutable p = addb(b.ptr, b.n / 8)
    let mutable n = b.n % 8
    let mutable buf = ((*p) as uintptr) & ((1 << n) - 1)
    while cnt > 8 {
        buf |= ((*data) as uintptr) << n
        n += 8
        data = addb(data, 1)
        cnt -= 8
        *p = buf as byte
        buf >>= 8
        n -= 8
        p = addb(p, 1)
    }
    buf |= (((*data) as uintptr) & ((1 << cnt) - 1)) << n
    n += cnt
    if n > 8 {
        *p = buf as byte
        buf >>= 8
        n -= 8
        p = addb(p, 1)
    }
    *p &= ~((1 << n) - 1)
    *p |= buf as byte
}

function (b: BitCursor_inner).offset(cnt: uintptr) -> BitCursor_inner {
    return BitCursor_inner { ptr: b.ptr, n: b.n + cnt }
}

//x:linkname build_gc_mask runtime.buildGCMask
// build_gc_mask writes the ptr/nonptr bitmap for t to dst.
// t must have a pointer.
function build_gc_mask(mutable t: &Type, mutable dst: BitCursor_inner) {
    label 'top:
    if t.ptr_bytes == 0 {
        throw("pointerless type")
    }
    if t.t_flag & abi::T_FLAG_GC_MASK_ON_DEMAND == 0 {
        dst.write(t.gc_data, t.ptr_bytes / goarch::PTR_SIZE)
        return
    }
    when t.kind() is {
        abi::ARRAY => {
            let a = t.array_type()
            if a.len == 1 {
                t = a.elem
                jump 'top
            }
            let e = a.elem
            {
                let mutable i = 0 as uintptr
                while i < a.len {
                    build_gc_mask(e, dst)
                    dst = dst.offset(e.size_ / goarch::PTR_SIZE)
                    i += 1
                }
            }
        }
        abi::STRUCT => {
            let s = t.struct_type()
            let mutable big_field = abi::StructField {}
            for f in s.fields {
                let mutable ft = f.typ
                if not ft.pointers() {
                    continue
                }
                if ft.size_ > t.size_ / 2 {
                    big_field = f
                    continue
                }
                build_gc_mask(ft, dst.offset(f.offset / goarch::PTR_SIZE))
            }
            if big_field.typ != nil {
                t = big_field.typ
                dst = dst.offset(big_field.offset / goarch::PTR_SIZE)
                jump 'top
            }
        }
        _ => {
            throw("unexpected kind")
        }
    }
}

//x:linkname reflect_offs runtime.reflectOffs
// reflect_offs holds type offsets defined at run time by the reflect package.
// When a type is defined at run time, its *rtype data lives on the heap.
// There are a wide range of possible addresses the heap may use, that
// may not be representable as a 32-bit offset. Moreover the GC may
// one day start moving heap memory, in which case there is no stable
// offset that can be defined.
// To provide stable offsets, we add pin *rtype objects in a global map
// and treat the offset as an identifier. We use negative offsets that
// do not overlap with any compile-time module offsets.
// Entries are created by reflect.addReflectOff.
let mutable reflect_offs: struct { lock: Mutex_inner, next: int32, m: {int32: unsafe::Pointer}, minv: {unsafe::Pointer: int32} }

//x:linkname reflect_offs_lock runtime.reflectOffsLock
function reflect_offs_lock() {
    lock_inner(&reflect_offs.lock)
    if RACEENABLED_inner {
        raceacquire((&reflect_offs.lock) as unsafe::Pointer)
    }
}

//x:linkname reflect_offs_unlock runtime.reflectOffsUnlock
function reflect_offs_unlock() {
    if RACEENABLED_inner {
        racerelease((&reflect_offs.lock) as unsafe::Pointer)
    }
    unlock_inner(&reflect_offs.lock)
}

//x:linkname resolve_name_off runtime.resolveNameOff
function resolve_name_off(ptr_in_module: unsafe::Pointer, off: NameOff) -> Name {
    if off == 0 {
        return Name {}
    }
    let base = ptr_in_module as uintptr
    {
        let mutable md = &firstmoduledata
        while md != nil {
            if base >= md.types and base < md.etypes {
                let res = md.types + (off as uintptr)
                if res > md.etypes {
                    println("runtime: nameOff", off as hex, "out of range", md.types as hex, "-", md.etypes as hex)
                    throw("runtime: name offset out of range")
                }
                return Name { bytes: res as unsafe::Pointer as &byte }
            }
            md = md.next
        }
    }
    reflect_offs_lock()
    let (res, found) = reflect_offs.m[off as int32]
    reflect_offs_unlock()
    if not found {
        println("runtime: nameOff", off as hex, "base", base as hex, "not in ranges:")
        {
            let mutable next = &firstmoduledata
            while next != nil {
                println("\ttypes", next.types as hex, "etypes", next.etypes as hex)
                next = next.next
            }
        }
        throw("runtime: name offset base pointer out of range")
    }
    return Name { bytes: res as &byte }
}

function (t: Rtype).name_off(off: NameOff) -> Name {
    return resolve_name_off(t.type as unsafe::Pointer, off)
}

//x:linkname resolve_type_off runtime.resolveTypeOff
function resolve_type_off(ptr_in_module: unsafe::Pointer, off: TypeOff) -> &Type {
    if off == 0 or off == -1 {
        return nil
    }
    let base = ptr_in_module as uintptr
    let mutable md: &Moduledata = nil
    {
        let mutable next = &firstmoduledata
        while next != nil {
            if base >= next.types and base < next.etypes {
                md = next
                break
            }
            next = next.next
        }
    }
    if md == nil {
        reflect_offs_lock()
        let res = reflect_offs.m[off as int32]
        reflect_offs_unlock()
        if res == nil {
            println("runtime: typeOff", off as hex, "base", base as hex, "not in ranges:")
            {
                let mutable next = &firstmoduledata
                while next != nil {
                    println("\ttypes", next.types as hex, "etypes", next.etypes as hex)
                    next = next.next
                }
            }
            throw("runtime: type offset base pointer out of range")
        }
        return res as &Type
    }
    let res = md.types + (off as uintptr)
    let res_type = res as unsafe::Pointer as &Type
    {
        let t = md.typemap[res_type]
        if t != nil {
            return t
        }
    }
    if res > md.etypes {
        println("runtime: typeOff", off as hex, "out of range", md.types as hex, "-", md.etypes as hex)
        throw("runtime: type offset out of range")
    }
    return res_type
}

function (t: Rtype).type_off(off: TypeOff) -> &Type {
    return resolve_type_off(t.type as unsafe::Pointer, off)
}

function (t: Rtype).text_off(off: TextOff) -> unsafe::Pointer {
    if off == -1 {
        return abi::func_pcabi_internal(unreachable_method) as unsafe::Pointer
    }
    let base = t.type as unsafe::Pointer as uintptr
    let mutable md: &Moduledata = nil
    {
        let mutable next = &firstmoduledata
        while next != nil {
            if base >= next.types and base < next.etypes {
                md = next
                break
            }
            next = next.next
        }
    }
    if md == nil {
        reflect_offs_lock()
        let res = reflect_offs.m[off as int32]
        reflect_offs_unlock()
        if res == nil {
            println("runtime: textOff", off as hex, "base", base as hex, "not in ranges:")
            {
                let mutable next = &firstmoduledata
                while next != nil {
                    println("\ttypes", next.types as hex, "etypes", next.etypes as hex)
                    next = next.next
                }
            }
            throw("runtime: text offset base pointer out of range")
        }
        return res
    }
    let res = md.text_addr(off as uint32)
    return res as unsafe::Pointer
}

alias Uncommontype = abi::UncommonType

alias Interfacetype = abi::InterfaceType

alias Arraytype = abi::ArrayType

alias Chantype = abi::ChanType

alias Slicetype = abi::SliceType

alias Functype = abi::FuncType

alias Ptrtype = abi::PtrType

alias Name = abi::Name

alias Structtype = abi::StructType

//x:linkname pkg_path runtime.pkgPath
function pkg_path(n: Name) -> string {
    if n.bytes == nil or *n.data(0) & (1 << 2) == 0 {
        return ""
    }
    let (i, l) = n.read_varint(1)
    let mutable off = 1 + i + l
    if *n.data(0) & (1 << 1) != 0 {
        let (i2, l2) = n.read_varint(off)
        off += i2 + l2
    }
    let mutable name_off: NameOff = 0
    ((&name_off) as unsafe::Pointer as &[byte; 4])[..].copy_from((n.data(off) as unsafe::Pointer as &[byte; 4])[..])
    let pkg_path_name = resolve_name_off(n.bytes as unsafe::Pointer, name_off)
    return pkg_path_name.name()
}

// typelinksinit scans the types from extra modules and builds the
// moduledata typemap used to de-duplicate type pointers.
function typelinksinit() {
    lock_init(&module_to_typelinks_lock, LOCK_RANK_TYPELINKS)
    if firstmoduledata.next == nil {
        return
    }
    let modules = active_modules()
    let mutable prev = modules[0]
    let mutable prev_typelinks = module_typelinks(modules[0])
    let mutable typehash = ({uint32: [&Type]})::with_capacity(prev_typelinks.length())
    for md in modules[1..] {
        label 'collect:
        for tl in prev_typelinks {
            let mutable t = tl
            if prev.typemap != nil {
                t = prev.typemap[tl]
            }
            let tlist = typehash[t.hash]
            for tcur in tlist {
                if tcur == t {
                    continue 'collect
                }
            }
            typehash[t.hash] = tlist.appending(t)
        }
        let md_typelinks = module_typelinks(md)
        if md.typemap == nil {
            let tm = ({&Type: &Type})::with_capacity(md_typelinks.length())
            pinned_typemaps = pinned_typemaps.appending(tm)
            md.typemap = tm
            for t in md_typelinks {
                let mutable set = t
                for candidate in typehash[t.hash] {
                    let seen = ({TypePair: struct {}})::new()
                    if types_equal(t, candidate, seen) {
                        set = candidate
                        break
                    }
                }
                md.typemap[t] = set
            }
        }
        prev = md
        prev_typelinks = md_typelinks
    }
}

//x:linkname module_to_typelinks runtime.moduleToTypelinks
let mutable module_to_typelinks: {&Moduledata: [&Type]}

//x:linkname module_to_typelinks_lock runtime.moduleToTypelinksLock
let mutable module_to_typelinks_lock: Mutex_inner

//x:linkname module_typelinks runtime.moduleTypelinks
// module_typelinks takes a moduledata and returns the type
// descriptors that the reflect package needs to know about.
// These are the typelinks. They are the types that the user
// can construct. This is used to ensure that we use a unique
// type descriptor for all types. The returned types are sorted
// by type string; the sorting is done by the linker.
// This slice is constructed as needed.
function module_typelinks(md: &Moduledata) -> [&Type] {
    lock_inner(&module_to_typelinks_lock)
    if RACEENABLED_inner {
        raceacquire((&module_to_typelinks_lock) as unsafe::Pointer)
    }
    {
        let (typelinks, ok) = module_to_typelinks[md]
        if ok {
            if RACEENABLED_inner {
                racerelease((&module_to_typelinks_lock) as unsafe::Pointer)
            }
            unlock_inner(&module_to_typelinks_lock)
            return typelinks
        }
    }
    let mutable ret = ([&Type])::with_capacity(md.typedesclen / (2 * unsafe::sizeof(Type {})))
    let mutable td = md.types
    td += goarch::PTR_SIZE
    let etypedesc = md.types + md.typedesclen
    while td < etypedesc {
        td = align_up_inner(td, goarch::PTR_SIZE)
        let mutable typ = td as unsafe::Pointer as &Type
        ret = ret.appending(typ)
        td += typ.descriptor_size() as uintptr
    }
    if module_to_typelinks == nil {
        module_to_typelinks = ({&Moduledata: [&Type]})::new()
    }
    module_to_typelinks[md] = ret
    if RACEENABLED_inner {
        racerelease((&module_to_typelinks_lock) as unsafe::Pointer)
    }
    unlock_inner(&module_to_typelinks_lock)
    return ret
}

struct TypePair {
    t1: &Type,
    t2: &Type,
}

//x:linkname to_r_type runtime.toRType
function to_r_type(t: &abi::Type) -> Rtype {
    return Rtype { type: t }
}

//x:linkname types_equal runtime.typesEqual
// types_equal reports whether two types are equal.
// Everywhere in the runtime and reflect packages, it is assumed that
// there is exactly one *_type per Go type, so that pointer equality
// can be used to test if types are equal. There is one place that
// breaks this assumption: buildmode=shared. In this case a type can
// appear as two different pieces of memory. This is hidden from the
// runtime and reflect package by the per-module typemap built in
// typelinksinit. It uses typesEqual to map types from later modules
// back into earlier ones.
// Only typelinksinit needs this function.
function types_equal(mutable t: &Type, mutable v: &Type, mutable seen: {TypePair: struct {}}) -> boolean {
    let tp = TypePair { t1: t, t2: v }
    {
        let (_, ok) = seen[tp]
        if ok {
            return true
        }
    }
    seen[tp] = struct {}
    if t == v {
        return true
    }
    let kind = t.kind()
    if kind != v.kind() {
        return false
    }
    let rt = to_r_type(t)
    let rv = to_r_type(v)
    if rt.string() != rv.string() {
        return false
    }
    let ut = t.uncommon()
    let uv = v.uncommon()
    if ut != nil or uv != nil {
        if ut == nil or uv == nil {
            return false
        }
        let pkgpatht = rt.name_off(ut.pkg_path).name()
        let pkgpathv = rv.name_off(uv.pkg_path).name()
        if pkgpatht != pkgpathv {
            return false
        }
    }
    if abi::BOOL <= kind and kind <= abi::COMPLEX128 {
        return true
    }
    when kind is {
        abi::STRING | abi::UNSAFE_POINTER => {
            return true
        }
        abi::ARRAY => {
            let at = t as unsafe::Pointer as &Arraytype
            let av = v as unsafe::Pointer as &Arraytype
            return types_equal(at.elem, av.elem, seen) and at.len == av.len
        }
        abi::CHAN => {
            let ct = t as unsafe::Pointer as &Chantype
            let cv = v as unsafe::Pointer as &Chantype
            return ct.dir == cv.dir and types_equal(ct.elem, cv.elem, seen)
        }
        abi::FUNC => {
            let mutable ft = t as unsafe::Pointer as &Functype
            let mutable fv = v as unsafe::Pointer as &Functype
            if ft.out_count != fv.out_count or ft.in_count != fv.in_count {
                return false
            }
            let tin = ft.in_slice()
            let vin = fv.in_slice()
            {
                let mutable i = 0
                while i < tin.length() {
                    if not types_equal(tin[i], vin[i], seen) {
                        return false
                    }
                    i += 1
                }
            }
            let tout = ft.out_slice()
            let vout = fv.out_slice()
            {
                let mutable i = 0
                while i < tout.length() {
                    if not types_equal(tout[i], vout[i], seen) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        abi::INTERFACE => {
            let mutable it = t as unsafe::Pointer as &Interfacetype
            let mutable iv = v as unsafe::Pointer as &Interfacetype
            if it.pkg_path.name() != iv.pkg_path.name() {
                return false
            }
            if it.methods.length() != iv.methods.length() {
                return false
            }
            for i in 0..<it.methods.length() {
                let tm = &it.methods[i]
                let vm = &iv.methods[i]
                let tname = resolve_name_off(tm as unsafe::Pointer, tm.name)
                let vname = resolve_name_off(vm as unsafe::Pointer, vm.name)
                if tname.name() != vname.name() {
                    return false
                }
                if pkg_path(tname) != pkg_path(vname) {
                    return false
                }
                let tityp = resolve_type_off(tm as unsafe::Pointer, tm.typ)
                let vityp = resolve_type_off(vm as unsafe::Pointer, vm.typ)
                if not types_equal(tityp, vityp, seen) {
                    return false
                }
            }
            return true
        }
        abi::MAP => {
            let mt = t as unsafe::Pointer as &abi::MapType
            let mv = v as unsafe::Pointer as &abi::MapType
            return types_equal(mt.key, mv.key, seen) and types_equal(mt.elem, mv.elem, seen)
        }
        abi::POINTER => {
            let pt = t as unsafe::Pointer as &Ptrtype
            let pv = v as unsafe::Pointer as &Ptrtype
            return types_equal(pt.elem, pv.elem, seen)
        }
        abi::SLICE => {
            let st = t as unsafe::Pointer as &Slicetype
            let sv = v as unsafe::Pointer as &Slicetype
            return types_equal(st.elem, sv.elem, seen)
        }
        abi::STRUCT => {
            let mutable st = t as unsafe::Pointer as &Structtype
            let mutable sv = v as unsafe::Pointer as &Structtype
            if st.fields.length() != sv.fields.length() {
                return false
            }
            if st.pkg_path.name() != sv.pkg_path.name() {
                return false
            }
            for i in 0..<st.fields.length() {
                let tf = &st.fields[i]
                let vf = &sv.fields[i]
                if tf.name.name() != vf.name.name() {
                    return false
                }
                if not types_equal(tf.typ, vf.typ, seen) {
                    return false
                }
                if tf.name.tag() != vf.name.tag() {
                    return false
                }
                if tf.offset != vf.offset {
                    return false
                }
                if tf.name.is_embedded() != vf.name.is_embedded() {
                    return false
                }
            }
            return true
        }
        _ => {
            println("runtime: impossible type kind", kind)
            throw("runtime: impossible type kind")
            return false
        }
    }
}
