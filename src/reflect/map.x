// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/map.go
module reflect

import internal.abi
import internal.goexperiment
import internal.race
import internal.runtime.maps
import internal.runtime.sys
import unsafe

export function (mutable t: &Rtype).key() -> Type {
    if t.kind() != MAP {
        panic("reflect: Key of non-map type " + t.string())
    }
    let tt = t as unsafe::Pointer as &abi::MapType
    return to_type(tt.key)
}

//go:linkname map_of reflect.MapOf
// map_of returns the map type with the given key and element types.
// For example, if k represents int and e represents string,
// MapOf(k, e) represents map[int]string.
// If the key type is not a valid map key type (that is, if it does
// not implement Go's == operator), MapOf panics.
export function map_of(mutable key: Type, mutable elem: Type) -> Type {
    let ktyp = key.common()
    let etyp = elem.common()
    key = to_type(ktyp)
    elem = to_type(etyp)
    if ktyp.equal == nil {
        panic("reflect.MapOf: invalid key type " + string_for(ktyp))
    }
    let ckey = CacheKey { kind: MAP, t1: ktyp, t2: etyp, extra: 0 }
    {
        let (mt, ok) = lookup_cache.load(ckey)
        if ok {
            return assert_as<Type>(mt)
        }
    }
    let s = "map[" + string_for(ktyp) + "]" + string_for(etyp)
    for tt in types_by_string(s) {
        let mt = tt as unsafe::Pointer as &abi::MapType
        if mt.key == ktyp and mt.elem == etyp {
            let (ti, _) = lookup_cache.load_or_store(ckey, to_r_type(tt))
            return assert_as<Type>(ti)
        }
    }
    let group = group_of(key, elem)
    let mutable imap: any = nil as {unsafe::Pointer: unsafe::Pointer}
    let mutable mt = **((&imap) as unsafe::Pointer as &&abi::MapType)
    mt.type.str = resolve_reflect_name(new_name(s, "", false, false))
    mt.type.t_flag = abi::T_FLAG_DIRECT_IFACE
    mt.type.hash = fnv1(etyp.hash, 'm', (ktyp.hash >> 24) as byte, (ktyp.hash >> 16) as byte, (ktyp.hash >> 8) as byte, ktyp.hash as byte)
    mt.key = ktyp
    mt.elem = etyp
    mt.group = group.common()
    mt.hasher = function(p: unsafe::Pointer, seed: uintptr) -> uintptr {
        return typehash(ktyp, p, seed)
    }
    mt.group_size = mt.group.size()
    if goexperiment::MAP_SPLIT_GROUP {
        mt.keys_off = group.field(1).offset
        mt.key_stride = group.field(1).type.elem().size()
        mt.elems_off = group.field(2).offset
        mt.elem_stride = group.field(2).type.elem().size()
        mt.elem_off = 0
    } else {
        let slot = group.field(1).type.elem()
        let slot_size = slot.size()
        mt.keys_off = group.field(1).offset
        mt.key_stride = slot_size
        mt.elems_off = group.field(1).offset + slot.field(1).offset
        mt.elem_stride = slot_size
        mt.elem_off = slot.field(1).offset
    }
    mt.flags = 0
    if need_key_update(ktyp) {
        mt.flags |= abi::MAP_NEED_KEY_UPDATE
    }
    if hash_might_panic(ktyp) {
        mt.flags |= abi::MAP_HASH_MIGHT_PANIC
    }
    if ktyp.size_ > abi::MAP_MAX_KEY_BYTES {
        mt.flags |= abi::MAP_INDIRECT_KEY
    }
    if etyp.size_ > abi::MAP_MAX_ELEM_BYTES {
        mt.flags |= abi::MAP_INDIRECT_ELEM
    }
    mt.type.ptr_to_this = 0
    let (ti, _) = lookup_cache.load_or_store(ckey, to_r_type(&mt.type))
    return assert_as<Type>(ti)
}

//go:linkname group_of reflect.groupOf
function group_of(mutable ktyp: Type, mutable etyp: Type) -> Type {
    if ktyp.size() > abi::MAP_MAX_KEY_BYTES {
        ktyp = pointer_to(ktyp)
    }
    if etyp.size() > abi::MAP_MAX_ELEM_BYTES {
        etyp = pointer_to(etyp)
    }
    if goexperiment::MAP_SPLIT_GROUP {
        let fields: [StructField] = [StructField { name: "Ctrl", type: type_for<uint64>() }, StructField { name: "Keys", type: array_of(abi::MAP_GROUP_SLOTS, ktyp) }, StructField { name: "Elems", type: array_of(abi::MAP_GROUP_SLOTS, etyp) }]
        return struct_of(fields)
    }
    let slot_fields: [StructField] = [StructField { name: "Key", type: ktyp }, StructField { name: "Elem", type: etyp }]
    let slot = struct_of(slot_fields)
    let fields: [StructField] = [StructField { name: "Ctrl", type: type_for<uint64>() }, StructField { name: "Slots", type: array_of(abi::MAP_GROUP_SLOTS, slot) }]
    return struct_of(fields)
}

//go:linkname string_type reflect.stringType
let string_type = rtype_of("")

// Value.map_index returns the value associated with key in the map v.
// It panics if v's Kind is not `MAP`.
// It returns the zero Value if key is not found in the map or if v represents a nil map.
// As in Go, the key's value must be assignable to the map's key type.
export function (v: Value).map_index(mutable key: Value) -> Value {
    v.flag.must_be(MAP)
    let mutable tt = v.typ() as unsafe::Pointer as &abi::MapType
    let mutable e: unsafe::Pointer = nil
    if (tt.key == string_type or key.flag.kind() == STRING) and tt.key == key.typ() and tt.elem.size() <= abi::MAP_MAX_ELEM_BYTES {
        let k = *(key.ptr as &string)
        e = mapaccess_faststr(v.typ(), v.pointer_inner(), k)
    } else {
        key = key.assign_to("reflect.Value.MapIndex", tt.key, nil)
        let mutable k: unsafe::Pointer = nil
        if key.flag & FLAG_INDIR != 0 {
            k = key.ptr
        } else {
            k = (&key.ptr) as unsafe::Pointer
        }
        e = mapaccess(v.typ(), v.pointer_inner(), k)
    }
    if e == nil {
        return Value {}
    }
    let mutable typ = tt.elem
    let mutable fl = (v.flag | key.flag).ro()
    fl |= typ.kind() as Flag
    return copy_val(typ, fl, e)
}

//go:linkname map_iter_start reflect.mapIterStart
// Equivalent to runtime.mapIterStart.
//go:noinline
function map_iter_start(t: &abi::MapType, m: &maps::Map, mutable it: &maps::Iter) {
    if race::ENABLED and m != nil {
        let callerpc = sys::get_caller_pc()
        race::read_pc(m as unsafe::Pointer, callerpc, abi::func_pcabi_internal(map_iter_start))
    }
    it.init(t, m)
    it.next()
}

//go:linkname map_iter_next reflect.mapIterNext
// Equivalent to runtime.mapIterNext.
//go:noinline
function map_iter_next(mutable it: &maps::Iter) {
    if race::ENABLED {
        let callerpc = sys::get_caller_pc()
        race::read_pc(it.map() as unsafe::Pointer, callerpc, abi::func_pcabi_internal(map_iter_next))
    }
    it.next()
}

// Value.map_keys returns a slice containing all the keys present in the map,
// in unspecified order.
// It panics if v's Kind is not `MAP`.
// It returns an empty slice if v represents a nil map.
export function (v: Value).map_keys() -> [Value] {
    v.flag.must_be(MAP)
    let tt = v.typ() as unsafe::Pointer as &abi::MapType
    let mutable key_type = tt.key
    let fl = v.flag.ro() | (key_type.kind() as Flag)
    let mptr = abi::no_escape(v.pointer_inner())
    let m = mptr as &maps::Map
    let mutable mlen = 0 as integer
    if m != nil {
        mlen = maplen(mptr)
    }
    let mutable it = maps::Iter {}
    map_iter_start(tt, m, &it)
    let mutable a = ([Value])::with_length(mlen)
    let mutable i: integer = 0
    {
        i = 0
        while i < a.length() {
            let key = it.key()
            if key == nil {
                break
            }
            a[i] = copy_val(key_type, fl, key)
            map_iter_next(&it)
            i += 1
        }
    }
    return a[..<i]
}

// A MapIter is an iterator for ranging over a map.
// See `Value.map_range`.
export struct MapIter {
    m: Value,
    hiter: maps::Iter,
}

// MapIter.key returns the key of iter's current map entry.
export function (mutable iter: &MapIter).key() -> Value {
    if not iter.hiter.initialized() {
        panic("MapIter.Key called before Next")
    }
    let iterkey = iter.hiter.key()
    if iterkey == nil {
        panic("MapIter.Key called on exhausted iterator")
    }
    let t = iter.m.typ() as unsafe::Pointer as &abi::MapType
    let mutable ktype = t.key
    return copy_val(ktype, iter.m.flag.ro() | (ktype.kind() as Flag), iterkey)
}

// Value.set_iter_key assigns to v the key of iter's current map entry.
// It is equivalent to v.Set(iter.Key()), but it avoids allocating a new Value.
// As in Go, the key must be assignable to v's type and
// must not be derived from an unexported field.
// It panics if `Value.can_set` returns false.
export function (v: Value).set_iter_key(mutable iter: &MapIter) {
    if not iter.hiter.initialized() {
        panic("reflect: Value.SetIterKey called before Next")
    }
    let iterkey = iter.hiter.key()
    if iterkey == nil {
        panic("reflect: Value.SetIterKey called on exhausted iterator")
    }
    v.flag.must_be_assignable()
    let mutable target: unsafe::Pointer = nil
    if v.flag.kind() == INTERFACE {
        target = v.ptr
    }
    let t = iter.m.typ() as unsafe::Pointer as &abi::MapType
    let mutable ktype = t.key
    iter.m.flag.must_be_exported()
    let mutable key = Value { typ_: ktype, ptr: iterkey, flag: iter.m.flag | (ktype.kind() as Flag) | FLAG_INDIR }
    key = key.assign_to("reflect.MapIter.SetKey", v.typ(), target)
    typedmemmove(v.typ(), v.ptr, key.ptr)
}

// MapIter.value returns the value of iter's current map entry.
export function (mutable iter: &MapIter).value() -> Value {
    if not iter.hiter.initialized() {
        panic("MapIter.Value called before Next")
    }
    let iterelem = iter.hiter.elem()
    if iterelem == nil {
        panic("MapIter.Value called on exhausted iterator")
    }
    let t = iter.m.typ() as unsafe::Pointer as &abi::MapType
    let mutable vtype = t.elem
    return copy_val(vtype, iter.m.flag.ro() | (vtype.kind() as Flag), iterelem)
}

// Value.set_iter_value assigns to v the value of iter's current map entry.
// It is equivalent to v.Set(iter.Value()), but it avoids allocating a new Value.
// As in Go, the value must be assignable to v's type and
// must not be derived from an unexported field.
// It panics if `Value.can_set` returns false.
export function (v: Value).set_iter_value(mutable iter: &MapIter) {
    if not iter.hiter.initialized() {
        panic("reflect: Value.SetIterValue called before Next")
    }
    let iterelem = iter.hiter.elem()
    if iterelem == nil {
        panic("reflect: Value.SetIterValue called on exhausted iterator")
    }
    v.flag.must_be_assignable()
    let mutable target: unsafe::Pointer = nil
    if v.flag.kind() == INTERFACE {
        target = v.ptr
    }
    let t = iter.m.typ() as unsafe::Pointer as &abi::MapType
    let mutable vtype = t.elem
    iter.m.flag.must_be_exported()
    let mutable elem = Value { typ_: vtype, ptr: iterelem, flag: iter.m.flag | (vtype.kind() as Flag) | FLAG_INDIR }
    elem = elem.assign_to("reflect.MapIter.SetValue", v.typ(), target)
    typedmemmove(v.typ(), v.ptr, elem.ptr)
}

// MapIter.next advances the map iterator and reports whether there is another
// entry. It returns false when iter is exhausted; subsequent
// calls to `MapIter.key`, `MapIter.value`, or `MapIter.next` will panic.
export function (mutable iter: &MapIter).next() -> boolean {
    if not iter.m.is_valid() {
        panic("MapIter.Next called on an iterator that does not have an associated map Value")
    }
    if not iter.hiter.initialized() {
        let t = iter.m.typ() as unsafe::Pointer as &abi::MapType
        let m = iter.m.pointer_inner() as &maps::Map
        map_iter_start(t, m, &iter.hiter)
    } else {
        if iter.hiter.key() == nil {
            panic("MapIter.Next called on exhausted iterator")
        }
        map_iter_next(&iter.hiter)
    }
    return iter.hiter.key() != nil
}

// MapIter.reset modifies iter to iterate over v.
// It panics if v's Kind is not `MAP` and v is not the zero Value.
// Reset(Value{}) causes iter to not to refer to any map,
// which may allow the previously iterated-over map to be garbage collected.
export function (mutable iter: &MapIter).reset(v: Value) {
    if v.is_valid() {
        v.flag.must_be(MAP)
    }
    iter.m = v
    iter.hiter = maps::Iter {}
}

// Value.map_range returns a range iterator for a map.
// It panics if v's Kind is not `MAP`.
// Call `MapIter.next` to advance the iterator, and `MapIter.key`/`MapIter.value` to access each entry.
// `MapIter.next` returns false when the iterator is exhausted.
// MapRange follows the same iteration semantics as a range statement.
// Example:
// iter := reflect.ValueOf(m).MapRange()
// for iter.Next() {
// k := iter.Key()
// v := iter.Value()
// ...
// }
export function (v: Value).map_range() -> &MapIter {
    if v.flag.kind() != MAP {
        v.flag.panic_not_map()
    }
    return &MapIter { m: v }
}

// Value.set_map_index sets the element associated with key in the map v to elem.
// It panics if v's Kind is not `MAP`.
// If elem is the zero Value, SetMapIndex deletes the key from the map.
// Otherwise if v holds a nil map, SetMapIndex will panic.
// As in Go, key's elem must be assignable to the map's key type,
// and elem's value must be assignable to the map's elem type.
export function (v: Value).set_map_index(mutable key: Value, mutable elem: Value) {
    v.flag.must_be(MAP)
    v.flag.must_be_exported()
    key.flag.must_be_exported()
    let mutable tt = v.typ() as unsafe::Pointer as &abi::MapType
    if (tt.key == string_type or key.flag.kind() == STRING) and tt.key == key.typ() and tt.elem.size() <= abi::MAP_MAX_ELEM_BYTES {
        let k = *(key.ptr as &string)
        if elem.typ() == nil {
            mapdelete_faststr(v.typ(), v.pointer_inner(), k)
            return
        }
        elem.flag.must_be_exported()
        elem = elem.assign_to("reflect.Value.SetMapIndex", tt.elem, nil)
        let mutable e: unsafe::Pointer = nil
        if elem.flag & FLAG_INDIR != 0 {
            e = elem.ptr
        } else {
            e = (&elem.ptr) as unsafe::Pointer
        }
        mapassign_faststr(v.typ(), v.pointer_inner(), k, e)
        return
    }
    key = key.assign_to("reflect.Value.SetMapIndex", tt.key, nil)
    let mutable k: unsafe::Pointer = nil
    if key.flag & FLAG_INDIR != 0 {
        k = key.ptr
    } else {
        k = (&key.ptr) as unsafe::Pointer
    }
    if elem.typ() == nil {
        mapdelete(v.typ(), v.pointer_inner(), k)
        return
    }
    elem.flag.must_be_exported()
    elem = elem.assign_to("reflect.Value.SetMapIndex", tt.elem, nil)
    let mutable e: unsafe::Pointer = nil
    if elem.flag & FLAG_INDIR != 0 {
        e = elem.ptr
    } else {
        e = (&elem.ptr) as unsafe::Pointer
    }
    mapassign(v.typ(), v.pointer_inner(), k, e)
}

// Force slow panicking path not inlined, so it won't add to the
// inlining budget of the caller.
// TODO: undo when the inliner is no longer bottom-up only.
//go:noinline
function (f: Flag).panic_not_map() {
    f.must_be(MAP)
}
