// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/map.x
module runtime

import internal.abi
import internal.runtime.maps
import internal.runtime.sys
import unsafe

// TODO: remove? These are used by tests but not the actual map
const LOAD_FACTOR_NUM = 7

const LOAD_FACTOR_DEN = 8

//x:linkname maps_err_nil_assign internal/runtime/maps.errNilAssign
let maps_err_nil_assign: Error = "assignment to entry in nil map" as PlainError

function makemap64(t: &abi::MapType, mutable hint: int64, m: &maps::Map) -> &maps::Map {
    if hint as integer as int64 != hint {
        hint = 0
    }
    return makemap(t, hint as integer, m)
}

// makemap_small implements Go map creation for make(map[k]v) and
// make(map[k]v, hint) when hint is known to be at most abi.MapGroupSlots
// at compile time and the map needs to be allocated on the heap.
// makemap_small should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname makemap_small runtime.makemap_small
function makemap_small() -> &maps::Map {
    return maps::new_empty_map()
}

// makemap implements Go map creation for make(map[k]v, hint).
// If the compiler has determined that the map or the first group
// can be created on the stack, m and optionally m.dirPtr may be non-nil.
// If m != nil, the map can be created directly in m.
// If m.dirPtr != nil, it points to a group usable for a small map.
// makemap should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname makemap runtime.makemap
function makemap(t: &abi::MapType, mutable hint: integer, m: &maps::Map) -> &maps::Map {
    if hint < 0 {
        hint = 0
    }
    return maps::new_map(t, hint as uintptr, m, MAX_ALLOC)
}

// mapaccess1 returns a pointer to h[key].  Never returns nil, instead
// it will return a reference to the zero object for the elem type if
// the key is not in the map.
// NOTE: The returned pointer may keep the whole map live, so don't
// hold onto it for very long.
// mapaccess1 is pushed from internal/runtime/maps. We could just call it, but
// we want to avoid one layer of call.
//x:linkname mapaccess1 runtime.mapaccess1
extern function mapaccess1(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer) -> unsafe::Pointer

// mapaccess2 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapaccess2 runtime.mapaccess2
extern function mapaccess2(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer) -> (unsafe::Pointer, boolean)

function mapaccess1_fat(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer, zero: unsafe::Pointer) -> unsafe::Pointer {
    let (e, ok) = mapaccess2(t, m, key)
    if not ok {
        return zero
    }
    return e
}

function mapaccess2_fat(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer, zero: unsafe::Pointer) -> (unsafe::Pointer, boolean) {
    let (e, ok) = mapaccess2(t, m, key)
    if not ok {
        return (zero, false)
    }
    return (e, true)
}

// mapassign is pushed from internal/runtime/maps. We could just call it, but
// we want to avoid one layer of call.
// mapassign should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/RomiChan/protobuf
// - github.com/segmentio/encoding
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapassign runtime.mapassign
extern function mapassign(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer) -> unsafe::Pointer

// mapdelete should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapdelete runtime.mapdelete
function mapdelete(t: &abi::MapType, mutable m: &maps::Map, key: unsafe::Pointer) {
    if RACEENABLED_inner and m != nil {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(mapdelete)
        racewritepc(m as unsafe::Pointer, callerpc, pc)
        race_read_object_pc(t.key, key, callerpc, pc)
    }
    if MSANENABLED and m != nil {
        msanread(key, t.key.size_)
    }
    if ASANENABLED and m != nil {
        asanread(key, t.key.size_)
    }
    m.delete(t, key)
}

//x:linkname map_iter_start runtime.mapIterStart
// map_iter_start initializes the Iter struct used for ranging over maps and
// performs the first step of iteration. The Iter struct pointed to by 'it' is
// allocated on the stack by the compilers order pass or on the heap by
// reflect. Both need to have zeroed it since the struct contains pointers.
function map_iter_start(t: &abi::MapType, m: &maps::Map, mutable it: &maps::Iter) {
    if RACEENABLED_inner and m != nil {
        let callerpc = sys::get_caller_pc()
        racereadpc(m as unsafe::Pointer, callerpc, abi::func_pcabi_internal(map_iter_start))
    }
    it.init(t, m)
    it.next()
}

//x:linkname map_iter_next runtime.mapIterNext
// map_iter_next performs the next step of iteration. Afterwards, the next
// key/elem are in it.Key()/it.Elem().
function map_iter_next(mutable it: &maps::Iter) {
    if RACEENABLED_inner {
        let callerpc = sys::get_caller_pc()
        racereadpc(it.map() as unsafe::Pointer, callerpc, abi::func_pcabi_internal(map_iter_next))
    }
    it.next()
}

// mapclear deletes all keys from a map.
function mapclear(t: &abi::MapType, mutable m: &maps::Map) {
    if RACEENABLED_inner and m != nil {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(mapclear)
        racewritepc(m as unsafe::Pointer, callerpc, pc)
    }
    m.clear(t)
}

// reflect_makemap is for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/modern-go/reflect2
// - github.com/goccy/go-json
// - github.com/RomiChan/protobuf
// - github.com/segmentio/encoding
// - github.com/v2pro/plz
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_makemap reflect.makemap
function reflect_makemap(t: &abi::MapType, cap: integer) -> &maps::Map {
    if t.key.equal == nil {
        throw("runtime.reflect_makemap: unsupported map key type")
    }
    return makemap(t, cap, nil)
}

// reflect_mapaccess is for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/modern-go/reflect2
// - github.com/v2pro/plz
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_mapaccess reflect.mapaccess
function reflect_mapaccess(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer) -> unsafe::Pointer {
    let (mutable elem, ok) = mapaccess2(t, m, key)
    if not ok {
        elem = nil
    }
    return elem
}

//x:linkname reflect_mapaccess_faststr reflect.mapaccess_faststr
function reflect_mapaccess_faststr(t: &abi::MapType, m: &maps::Map, key: string) -> unsafe::Pointer {
    let (mutable elem, ok) = mapaccess2_faststr(t, m, key)
    if not ok {
        elem = nil
    }
    return elem
}

// reflect_mapassign is for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/v2pro/plz
// Do not remove or change the type signature.
//x:linkname reflect_mapassign reflect.mapassign0
function reflect_mapassign(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer, elem: unsafe::Pointer) {
    let p = mapassign(t, m, key)
    typedmemmove(t.elem, p, elem)
}

//x:linkname reflect_mapassign_faststr reflect.mapassign_faststr0
function reflect_mapassign_faststr(t: &abi::MapType, m: &maps::Map, key: string, elem: unsafe::Pointer) {
    let p = mapassign_faststr(t, m, key)
    typedmemmove(t.elem, p, elem)
}

//x:linkname reflect_mapdelete reflect.mapdelete
function reflect_mapdelete(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer) {
    mapdelete(t, m, key)
}

//x:linkname reflect_mapdelete_faststr reflect.mapdelete_faststr
function reflect_mapdelete_faststr(t: &abi::MapType, m: &maps::Map, key: string) {
    mapdelete_faststr(t, m, key)
}

// reflect_maplen is for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/goccy/go-json
// - github.com/wI2L/jettison
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_maplen reflect.maplen
function reflect_maplen(mutable m: &maps::Map) -> integer {
    if m == nil {
        return 0
    }
    if RACEENABLED_inner {
        let callerpc = sys::get_caller_pc()
        racereadpc(m as unsafe::Pointer, callerpc, abi::func_pcabi_internal(reflect_maplen))
    }
    return m.used() as integer
}

//x:linkname reflect_mapclear reflect.mapclear
function reflect_mapclear(t: &abi::MapType, m: &maps::Map) {
    mapclear(t, m)
}

//x:linkname reflectlite_maplen internal/reflectlite.maplen
function reflectlite_maplen(mutable m: &maps::Map) -> integer {
    if m == nil {
        return 0
    }
    if RACEENABLED_inner {
        let callerpc = sys::get_caller_pc()
        racereadpc(m as unsafe::Pointer, callerpc, abi::func_pcabi_internal(reflect_maplen))
    }
    return m.used() as integer
}

// mapinitnoop is a no-op function known the Go linker; if a given global
// map (of the right size) is determined to be dead, the linker will
// rewrite the relocation (from the package init func) from the outlined
// map init function to this symbol. Defined in assembly so as to avoid
// complications with instrumentation (coverage, etc).
extern function mapinitnoop()

// mapclone for implementing maps.Clone
//x:linkname mapclone maps.clone
function mapclone(mutable m: any) -> any {
    let mutable e = eface_of(&m)
    let typ = e.type as unsafe::Pointer as &abi::MapType
    let mutable map_ = e.data as &maps::Map
    map_ = map_.clone(typ)
    e.data = map_ as unsafe::Pointer
    return m
}
