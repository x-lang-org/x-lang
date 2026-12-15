// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/iface.x
module runtime

import internal.abi
import internal.goarch
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

const ITAB_INIT_SIZE = 512

//x:linkname itab_lock runtime.itabLock
let mutable itab_lock: Mutex_inner

//x:linkname itab_table runtime.itabTable
let mutable itab_table = &itab_table_init

//x:linkname itab_table_init runtime.itabTableInit
let mutable itab_table_init = ItabTableType { size: ITAB_INIT_SIZE }

// Note: change the formula in the mallocgc call in itabAdd if you change these fields.
struct ItabTableType {
    size: uintptr,
    count: uintptr,
    entries: [&Itab; ITAB_INIT_SIZE],
}

//x:linkname itab_hash_func runtime.itabHashFunc
function itab_hash_func(inter: &Interfacetype, typ: &Type) -> uintptr {
    return (inter.type.hash ^ typ.hash) as uintptr
}

// getitab should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname getitab runtime.getitab
function getitab(mutable inter: &Interfacetype, typ: &Type, canfail: boolean) -> &Itab {
    if inter.methods.length() == 0 {
        throw("internal error - misuse of itab")
    }
    if typ.t_flag & abi::T_FLAG_UNCOMMON == 0 {
        if canfail {
            return nil
        }
        let name = to_r_type(&inter.type).name_off(inter.methods[0].name)
        panic(&TypeAssertionError { interface: nil, concrete: typ, asserted: &inter.type, missing_method: name.name() })
    }
    let mutable m: &Itab = nil
    let mutable t = atomic::loadp((&itab_table) as unsafe::Pointer) as &ItabTableType
    {
        m = t.find(inter, typ)
        if m != nil {
            jump 'finish
        }
    }
    lock_inner(&itab_lock)
    {
        m = itab_table.find(inter, typ)
        if m != nil {
            unlock_inner(&itab_lock)
            jump 'finish
        }
    }
    m = persistentalloc(unsafe::sizeof(Itab {}) + ((inter.methods.length() - 1) as uintptr) * goarch::PTR_SIZE, 0, &memstats.other_sys) as &Itab
    m.inter = inter
    m.type = typ
    m.hash = 0
    itab_init(m, true)
    itab_add(m)
    unlock_inner(&itab_lock)
    label 'finish:
    if m.fun[0] != 0 {
        return m
    }
    if canfail {
        return nil
    }
    panic(&TypeAssertionError { concrete: typ, asserted: &inter.type, missing_method: itab_init(m, false) })
}

// ItabTableType.find finds the given interface/type pair in t.
// Returns nil if the given interface/type pair isn't present.
function (mutable t: &ItabTableType).find(inter: &Interfacetype, typ: &Type) -> &Itab {
    let mask = t.size - 1
    let mutable h = itab_hash_func(inter, typ) & mask
    {
        let mutable i = 1 as uintptr
        loop {
            let p = add((&t.entries) as unsafe::Pointer, h * goarch::PTR_SIZE) as &&Itab
            let m = atomic::loadp(p as unsafe::Pointer) as &Itab
            if m == nil {
                return nil
            }
            if m.inter == inter and m.type == typ {
                return m
            }
            h += i
            h &= mask
            i += 1
        }
    }
}

//x:linkname itab_add runtime.itabAdd
// itab_add adds the given itab to the itab hash table.
// itabLock must be held.
function itab_add(m: &Itab) {
    if getg_inner().m.mallocing != 0 {
        throw("malloc deadlock")
    }
    let mutable t = itab_table
    if t.count >= 3 * (t.size / 4) {
        let mutable t2 = mallocgc((2 + 2 * t.size) * goarch::PTR_SIZE, nil, true) as &ItabTableType
        t2.size = t.size * 2
        iterate_itabs(t2.add)
        if t2.count != t.count {
            throw("mismatched count during itab table copy")
        }
        atomicstorep((&itab_table) as unsafe::Pointer, t2 as unsafe::Pointer)
        t = itab_table
    }
    t.add(m)
}

// ItabTableType.add adds the given itab to itab table t.
// itabLock must be held.
function (mutable t: &ItabTableType).add(m: &Itab) {
    let mask = t.size - 1
    let mutable h = itab_hash_func(m.inter, m.type) & mask
    {
        let mutable i = 1 as uintptr
        loop {
            let p = add((&t.entries) as unsafe::Pointer, h * goarch::PTR_SIZE) as &&Itab
            let m2 = *p
            if m2 != nil and m2.inter == m.inter and m2.type == m.type {
                return
            }
            if m2 == nil {
                atomic::storep_no_wb(p as unsafe::Pointer, m as unsafe::Pointer)
                t.count += 1
                return
            }
            h += i
            h &= mask
            i += 1
        }
    }
}

//x:linkname itab_init runtime.itabInit
// itab_init fills in the m.Fun array with all the code pointers for
// the m.Inter/m.Type pair. If the type does not implement the interface,
// it sets m.Fun[0] to 0 and returns the name of an interface function that is missing.
// If !firstTime, itabInit will not write anything to m.Fun (see issue 65962).
// It is ok to call this multiple times on the same m, even concurrently
// (although it will only be called once with firstTime==true).
// itabInit stores only code pointers, so it must not emit a write barrier;
// //go:nowritebarrier enforces that (see the methods store below).
//x:nowritebarrier
function itab_init(mutable m: &Itab, first_time: boolean) -> string {
    let mutable inter = m.inter
    let mutable typ = m.type
    let x = typ.uncommon()
    let ni = inter.methods.length()
    let nt = x.mcount as integer
    let mutable xmhdr = unsafe::slice(add(x as unsafe::Pointer, x.moff as uintptr) as &abi::Method, nt)
    let mutable j = 0
    let mutable methods = unsafe::slice(&m.fun[0], ni)
    let mutable fun0: unsafe::Pointer = nil
    label 'imethods:
    let mutable k = 0
    while k < ni {
        let i = &inter.methods[k]
        let itype = to_r_type(&inter.type).type_off(i.typ)
        let name = to_r_type(&inter.type).name_off(i.name)
        let iname = name.name()
        let mutable ipkg = pkg_path(name)
        if ipkg == "" {
            ipkg = inter.pkg_path.name()
        }
        while j < nt {
            let t = &xmhdr[j]
            let rtyp = to_r_type(typ)
            let tname = rtyp.name_off(t.name)
            if rtyp.type_off(t.mtyp) == itype and tname.name() == iname {
                let mutable pkg_path_1 = pkg_path(tname)
                if pkg_path_1 == "" {
                    pkg_path_1 = rtyp.name_off(x.pkg_path).name()
                }
                if tname.is_exported() or pkg_path_1 == ipkg {
                    let ifn = rtyp.text_off(t.ifn)
                    if k == 0 {
                        fun0 = ifn
                    } else if first_time {
                        methods[k] = ifn as uintptr
                    }
                    k += 1
                    continue 'imethods
                }
            }
            j += 1
        }
        return iname
        k += 1
    }
    if first_time {
        m.fun[0] = fun0 as uintptr
    }
    return ""
}

function itabsinit() {
    lock_init(&itab_lock, LOCK_RANK_ITAB)
    lock_inner(&itab_lock)
    for md in active_modules() {
        add_module_itabs(md)
    }
    unlock_inner(&itab_lock)
}

//x:linkname add_module_itabs runtime.addModuleItabs
// add_module_itabs adds the pre-compiled itabs from md to the itab hash table.
// This is an optimization to let us skip creating itabs we already have.
function add_module_itabs(md: &Moduledata) {
    let mutable p = md.types + md.itaboffset
    let end = p + md.itabsize
    while p < end {
        let mutable itab = p as unsafe::Pointer as &Itab
        itab_add(itab)
        p += itab.size() as uintptr
    }
}

//x:linkname panicdottype_e runtime.panicdottypeE
// panicdottype_e is called when doing an e.(T) conversion and the conversion fails.
// have = the dynamic type we have.
// want = the static type we're trying to convert to.
// iface = the static type we're converting from.
function panicdottype_e(have: &Type, want: &Type, iface: &Type) {
    panic(&TypeAssertionError { interface: iface, concrete: have, asserted: want, missing_method: "" })
}

//x:linkname panicdottype_i runtime.panicdottypeI
// panicdottype_i is called when doing an i.(T) conversion and the conversion fails.
// Same args as panicdottypeE, but "have" is the dynamic itab we have.
function panicdottype_i(have: &Itab, want: &Type, iface: &Type) {
    let mutable t: &Type = nil
    if have != nil {
        t = have.type
    }
    panicdottype_e(t, want, iface)
}

// panicnildottype is called when doing an i.(T) conversion and the interface i is nil.
// want = the static type we're trying to convert to.
function panicnildottype(want: &Type) {
    panic(&TypeAssertionError { interface: nil, concrete: nil, asserted: want, missing_method: "" })
}

type Uint16InterfacePtr = uint16

type Uint32InterfacePtr = uint32

type Uint64InterfacePtr = uint64

type StringInterfacePtr = string

type SliceInterfacePtr = [byte]

//x:linkname uint16_eface runtime.uint16Eface
let mutable uint16_eface: any = 0 as Uint16InterfacePtr

//x:linkname uint32_eface runtime.uint32Eface
let mutable uint32_eface: any = 0 as Uint32InterfacePtr

//x:linkname uint64_eface runtime.uint64Eface
let mutable uint64_eface: any = 0 as Uint64InterfacePtr

//x:linkname string_eface runtime.stringEface
let mutable string_eface: any = "" as StringInterfacePtr

//x:linkname slice_eface runtime.sliceEface
let mutable slice_eface: any = nil as SliceInterfacePtr

//x:linkname uint16_type runtime.uint16Type
let uint16_type: &Type = eface_of(&uint16_eface).type

//x:linkname uint32_type runtime.uint32Type
let uint32_type: &Type = eface_of(&uint32_eface).type

//x:linkname uint64_type runtime.uint64Type
let uint64_type: &Type = eface_of(&uint64_eface).type

//x:linkname string_type runtime.stringType
let string_type: &Type = eface_of(&string_eface).type

//x:linkname slice_type runtime.sliceType
let slice_type: &Type = eface_of(&slice_eface).type

//x:linkname conv_t runtime.convT
// conv_t converts a value of type t, which is pointed to by v, to a pointer that can
// be used as the second word of an interface value.
function conv_t(t: &Type, v: unsafe::Pointer) -> unsafe::Pointer {
    if RACEENABLED_inner {
        race_read_object_pc(t, v, sys::get_caller_pc(), abi::func_pcabi_internal(conv_t))
    }
    if MSANENABLED {
        msanread(v, t.size_)
    }
    if ASANENABLED {
        asanread(v, t.size_)
    }
    let x = mallocgc(t.size_, t, true)
    typedmemmove(t, x, v)
    return x
}

//x:linkname conv_tnoptr runtime.convTnoptr
function conv_tnoptr(t: &Type, v: unsafe::Pointer) -> unsafe::Pointer {
    if RACEENABLED_inner {
        race_read_object_pc(t, v, sys::get_caller_pc(), abi::func_pcabi_internal(conv_tnoptr))
    }
    if MSANENABLED {
        msanread(v, t.size_)
    }
    if ASANENABLED {
        asanread(v, t.size_)
    }
    let x = mallocgc(t.size_, t, false)
    memmove_inner(x, v, t.size_)
    return x
}

//x:linkname conv_t16 runtime.convT16
function conv_t16(val: uint16) -> unsafe::Pointer {
    let mutable x: unsafe::Pointer = nil
    if val < staticuint64s.length() as uint16 {
        x = (&staticuint64s[val]) as unsafe::Pointer
        if goarch::BIG_ENDIAN {
            x = add(x, 6)
        }
    } else {
        x = mallocgc(2, uint16_type, false)
        *(x as &uint16) = val
    }
    return x
}

//x:linkname conv_t32 runtime.convT32
function conv_t32(val: uint32) -> unsafe::Pointer {
    let mutable x: unsafe::Pointer = nil
    if val < staticuint64s.length() as uint32 {
        x = (&staticuint64s[val]) as unsafe::Pointer
        if goarch::BIG_ENDIAN {
            x = add(x, 4)
        }
    } else {
        x = mallocgc(4, uint32_type, false)
        *(x as &uint32) = val
    }
    return x
}

// conv_t64 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname conv_t64 runtime.convT64
function conv_t64(val: uint64) -> unsafe::Pointer {
    let mutable x: unsafe::Pointer = nil
    if val < staticuint64s.length() as uint64 {
        x = (&staticuint64s[val]) as unsafe::Pointer
    } else {
        x = mallocgc(8, uint64_type, false)
        *(x as &uint64) = val
    }
    return x
}

// conv_tstring should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname conv_tstring runtime.convTstring
function conv_tstring(val: string) -> unsafe::Pointer {
    let mutable x: unsafe::Pointer = nil
    if val == "" {
        x = (&zero_val[0]) as unsafe::Pointer
    } else {
        x = mallocgc(unsafe::sizeof(val), string_type, true)
        *(x as &string) = val
    }
    return x
}

// conv_tslice should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname conv_tslice runtime.convTslice
function conv_tslice(mutable val: [byte]) -> unsafe::Pointer {
    let mutable x: unsafe::Pointer = nil
    if ((&val) as unsafe::Pointer as &Slice).array == nil {
        x = (&zero_val[0]) as unsafe::Pointer
    } else {
        x = mallocgc(unsafe::sizeof(val), slice_type, true)
        *(x as &[byte]) = val
    }
    return x
}

//x:linkname assert_e2_i runtime.assertE2I
function assert_e2_i(mutable inter: &Interfacetype, t: &Type) -> &Itab {
    if t == nil {
        panic(&TypeAssertionError { interface: nil, concrete: nil, asserted: &inter.type, missing_method: "" })
    }
    return getitab(inter, t, false)
}

//x:linkname assert_e2_i2 runtime.assertE2I2
function assert_e2_i2(inter: &Interfacetype, t: &Type) -> &Itab {
    if t == nil {
        return nil
    }
    return getitab(inter, t, true)
}

//x:linkname type_assert runtime.typeAssert
// type_assert builds an itab for the concrete type t and the
// interface type s.Inter. If the conversion is not possible it
// panics if s.CanFail is false and returns nil if s.CanFail is true.
function type_assert(mutable s: &abi::TypeAssert, t: &Type) -> &Itab {
    let mutable tab: &Itab = nil
    if t == nil {
        if not s.can_fail {
            panic(&TypeAssertionError { interface: nil, concrete: nil, asserted: &s.inter.type, missing_method: "" })
        }
    } else {
        tab = getitab(s.inter, t, s.can_fail)
    }
    if not abi::use_interface_switch_cache(goarch::ARCH_FAMILY) {
        return tab
    }
    if cheaprand_inner() & 1023 != 0 {
        return tab
    }
    let old_c = atomic::loadp((&s.cache) as unsafe::Pointer) as &abi::TypeAssertCache
    if cheaprand_inner() & (old_c.mask as uint32) != 0 {
        return tab
    }
    let new_c = build_type_assert_cache(old_c, t, tab)
    atomic_cas_pointer((&s.cache) as unsafe::Pointer as &unsafe::Pointer, old_c as unsafe::Pointer, new_c as unsafe::Pointer)
    return tab
}

//x:linkname build_type_assert_cache runtime.buildTypeAssertCache
function build_type_assert_cache(mutable old_c: &abi::TypeAssertCache, typ: &Type, tab: &Itab) -> &abi::TypeAssertCache {
    let old_entries = unsafe::slice(&old_c.entries[0], old_c.mask + 1)
    let mutable n = 1
    for e in old_entries {
        if e.typ != 0 {
            n += 1
        }
    }
    let mutable new_n = n * 2
    new_n = 1 << sys::len64((new_n - 1) as uint64)
    let new_size = unsafe::sizeof(abi::TypeAssertCache {}) + ((new_n - 1) as uintptr) * unsafe::sizeof(abi::TypeAssertCacheEntry {})
    let mutable new_c = mallocgc(new_size, nil, true) as &abi::TypeAssertCache
    new_c.mask = (new_n - 1) as uintptr
    let mutable new_entries = unsafe::slice(&new_c.entries[0], new_n)
    let add_entry = function(typ: &Type, tab: &Itab) {
        let mutable h = (typ.hash as integer) & (new_n - 1)
        loop {
            if new_entries[h].typ == 0 {
                new_entries[h].typ = typ as unsafe::Pointer as uintptr
                new_entries[h].itab = tab as unsafe::Pointer as uintptr
                return
            }
            h = (h + 1) & (new_n - 1)
        }
    }
    for e in old_entries {
        if e.typ != 0 {
            add_entry(e.typ as unsafe::Pointer as &Type, e.itab as unsafe::Pointer as &Itab)
        }
    }
    add_entry(typ, tab)
    return new_c
}

//x:linkname empty_type_assert_cache runtime.emptyTypeAssertCache
// Empty type assert cache. Contains one entry with a nil Typ (which
// causes a cache lookup to fail immediately.)
let empty_type_assert_cache = abi::TypeAssertCache { mask: 0 }

//x:linkname interface_switch runtime.interfaceSwitch
// interface_switch compares t against the list of cases in s.
// If t matches case i, interfaceSwitch returns the case index i and
// an itab for the pair <t, s.Cases[i]>.
// If there is no match, return N,nil, where N is the number
// of cases.
function interface_switch(mutable s: &abi::InterfaceSwitch, t: &Type) -> (integer, &Itab) {
    let cases = unsafe::slice(&s.cases[0], s.n_cases)
    let mutable case_ = cases.length()
    let mutable tab: &Itab = nil
    for (i, c) in cases {
        tab = getitab(c, t, true)
        if tab != nil {
            case_ = i
            break
        }
    }
    if not abi::use_interface_switch_cache(goarch::ARCH_FAMILY) {
        return (case_, tab)
    }
    if cheaprand_inner() & 1023 != 0 {
        return (case_, tab)
    }
    let old_c = atomic::loadp((&s.cache) as unsafe::Pointer) as &abi::InterfaceSwitchCache
    if cheaprand_inner() & (old_c.mask as uint32) != 0 {
        return (case_, tab)
    }
    let new_c = build_interface_switch_cache(old_c, t, case_, tab)
    atomic_cas_pointer((&s.cache) as unsafe::Pointer as &unsafe::Pointer, old_c as unsafe::Pointer, new_c as unsafe::Pointer)
    return (case_, tab)
}

//x:linkname build_interface_switch_cache runtime.buildInterfaceSwitchCache
// build_interface_switch_cache constructs an interface switch cache
// containing all the entries from oldC plus the new entry
// (typ,case_,tab).
function build_interface_switch_cache(mutable old_c: &abi::InterfaceSwitchCache, typ: &Type, case_: integer, tab: &Itab) -> &abi::InterfaceSwitchCache {
    let old_entries = unsafe::slice(&old_c.entries[0], old_c.mask + 1)
    let mutable n = 1
    for e in old_entries {
        if e.typ != 0 {
            n += 1
        }
    }
    let mutable new_n = n * 2
    new_n = 1 << sys::len64((new_n - 1) as uint64)
    let new_size = unsafe::sizeof(abi::InterfaceSwitchCache {}) + ((new_n - 1) as uintptr) * unsafe::sizeof(abi::InterfaceSwitchCacheEntry {})
    let mutable new_c = mallocgc(new_size, nil, true) as &abi::InterfaceSwitchCache
    new_c.mask = (new_n - 1) as uintptr
    let mutable new_entries = unsafe::slice(&new_c.entries[0], new_n)
    let add_entry = function(typ: &Type, case_: integer, tab: &Itab) {
        let mutable h = (typ.hash as integer) & (new_n - 1)
        loop {
            if new_entries[h].typ == 0 {
                new_entries[h].typ = typ as unsafe::Pointer as uintptr
                new_entries[h].case = case_
                new_entries[h].itab = tab as unsafe::Pointer as uintptr
                return
            }
            h = (h + 1) & (new_n - 1)
        }
    }
    for e in old_entries {
        if e.typ != 0 {
            add_entry(e.typ as unsafe::Pointer as &Type, e.case, e.itab as unsafe::Pointer as &Itab)
        }
    }
    add_entry(typ, case_, tab)
    return new_c
}

//x:linkname empty_interface_switch_cache runtime.emptyInterfaceSwitchCache
// Empty interface switch cache. Contains one entry with a nil Typ (which
// causes a cache lookup to fail immediately.)
let empty_interface_switch_cache = abi::InterfaceSwitchCache { mask: 0 }

// reflect_iface_e2_i is for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/modern-go/reflect2
// - github.com/v2pro/plz
// Do not remove or change the type signature.
//x:linkname reflect_iface_e2_i reflect.ifaceE2I
function reflect_iface_e2_i(inter: &Interfacetype, e: Eface, mutable dst: &Iface) {
    *dst = Iface { tab: assert_e2_i(inter, e.type), data: e.data }
}

//x:linkname reflectlite_iface_e2_i internal/reflectlite.ifaceE2I
function reflectlite_iface_e2_i(inter: &Interfacetype, e: Eface, mutable dst: &Iface) {
    *dst = Iface { tab: assert_e2_i(inter, e.type), data: e.data }
}

function iterate_itabs(fn: (&Itab) -> unit) {
    let mutable t = itab_table
    {
        let mutable i = 0 as uintptr
        while i < t.size {
            let m = *(add((&t.entries) as unsafe::Pointer, i * goarch::PTR_SIZE) as &&Itab)
            if m != nil {
                fn(m)
            }
            i += 1
        }
    }
}

// staticuint64s is used to avoid allocating in convTx for small integer values.
// staticuint64s[0] == 0, staticuint64s[1] == 1, and so forth.
// It is defined in assembler code so that it is read-only.
let mutable staticuint64s: [uint64; 256]

// get_staticuint64s is called by the reflect package to get a pointer
// to the read-only array.
//x:linkname get_staticuint64s runtime.getStaticuint64s
function get_staticuint64s() -> &[uint64; 256] {
    return &staticuint64s
}

//x:linkname unreachable_method runtime.unreachableMethod
// The linker redirects a reference of a method that it determined
// unreachable to a reference to this function, so it will throw if
// ever called.
function unreachable_method() {
    throw("unreachable method called. linker bug?")
}
