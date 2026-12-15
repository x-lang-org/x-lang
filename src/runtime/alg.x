// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/alg.x
module runtime

import internal.abi
import internal.byteorder
import internal.goarch
import internal.runtime.maps
import internal.runtime.sys
import unsafe

// We use 32-bit hash on Wasm, see hash32.go.
const HASH_SIZE = (1 - goarch::IS_WASM) * goarch::PTR_SIZE + goarch::IS_WASM * 4

const C0 = ((8 - HASH_SIZE) / 4 * 2860486313 + (HASH_SIZE - 4) / 4 * 33054211828000289) as uintptr

const C1 = ((8 - HASH_SIZE) / 4 * 3267000013 + (HASH_SIZE - 4) / 4 * 23344194077549503) as uintptr

//x:linkname trim_hash runtime.trimHash
function trim_hash(h: uintptr) -> uintptr {
    if goarch::IS_WASM != 0 {
        return h as uint32 as uintptr
    }
    return h
}

function memhash0(p: unsafe::Pointer, h: uintptr) -> uintptr {
    return h
}

function memhash8(p: unsafe::Pointer, h: uintptr) -> uintptr {
    return memhash(p, h, 1)
}

function memhash16(p: unsafe::Pointer, h: uintptr) -> uintptr {
    return memhash(p, h, 2)
}

function memhash128(p: unsafe::Pointer, h: uintptr) -> uintptr {
    return memhash(p, h, 16)
}

//x:nosplit
function memhash_varlen(p: unsafe::Pointer, h: uintptr) -> uintptr {
    let ptr = sys::get_closure_ptr()
    let size = *((ptr + unsafe::sizeof(h)) as unsafe::Pointer as &uintptr)
    return memhash(p, h, size)
}

// memhash should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/aacfactory/fns
// - github.com/dgraph-io/ristretto
// - github.com/minio/simdjson-go
// - github.com/nbd-wtf/go-nostr
// - github.com/outcaste-io/ristretto
// - github.com/puzpuzpuz/xsync/v2
// - github.com/puzpuzpuz/xsync/v3
// - github.com/authzed/spicedb
// - github.com/pingcap/badger
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:nosplit
//x:linkname memhash runtime.memhash
function memhash(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr {
    return maps::mem_hash(p, h, s)
}

//x:nosplit
function memhash64(p: unsafe::Pointer, seed: uintptr) -> uintptr {
    return maps::mem_hash64(read_unaligned64_inner(p), seed)
}

//x:nosplit
function memhash32(p: unsafe::Pointer, seed: uintptr) -> uintptr {
    return maps::mem_hash32(read_unaligned32(p), seed)
}

// strhash should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/aristanetworks/goarista
// - github.com/bytedance/sonic
// - github.com/bytedance/go-tagexpr/v2
// - github.com/cloudwego/dynamicgo
// - github.com/v2fly/v2ray-core/v5
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:nosplit
//x:linkname strhash runtime.strhash
function strhash(p: unsafe::Pointer, h: uintptr) -> uintptr {
    return maps::str_hash(*(p as &string), h)
}

function f32hash(p: unsafe::Pointer, h: uintptr) -> uintptr {
    let f = *(p as &float32)
    when {
        f == 0 => {
            return trim_hash(C1 * (C0 ^ h))
        }
        f != f => {
            return trim_hash(C1 * (C0 ^ h ^ (rand() as uintptr)))
        }
        _ => {
            return memhash(p, h, 4)
        }
    }
}

function f64hash(p: unsafe::Pointer, h: uintptr) -> uintptr {
    let f = *(p as &float)
    when {
        f == 0 => {
            return trim_hash(C1 * (C0 ^ h))
        }
        f != f => {
            return trim_hash(C1 * (C0 ^ h ^ (rand() as uintptr)))
        }
        _ => {
            return memhash(p, h, 8)
        }
    }
}

function c64hash(p: unsafe::Pointer, h: uintptr) -> uintptr {
    let mutable x = p as &[float32; 2]
    return f32hash((&x[1]) as unsafe::Pointer, f32hash((&x[0]) as unsafe::Pointer, h))
}

function c128hash(p: unsafe::Pointer, h: uintptr) -> uintptr {
    let mutable x = p as &[float; 2]
    return f64hash((&x[1]) as unsafe::Pointer, f64hash((&x[0]) as unsafe::Pointer, h))
}

function interhash(p: unsafe::Pointer, h: uintptr) -> uintptr {
    let mutable a = p as &Iface
    let tab = a.tab
    if tab == nil {
        return h
    }
    let mutable t = tab.type
    if t.equal == nil {
        panic(("hash of unhashable type " + to_r_type(t).string()) as ErrorString)
    }
    if t.is_direct_iface() {
        return trim_hash(C1 * typehash(t, (&a.data) as unsafe::Pointer, h ^ C0))
    } else {
        return trim_hash(C1 * typehash(t, a.data, h ^ C0))
    }
}

// nilinterhash should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/anacrolix/stm
// - github.com/aristanetworks/goarista
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname nilinterhash runtime.nilinterhash
function nilinterhash(p: unsafe::Pointer, h: uintptr) -> uintptr {
    let mutable a = p as &Eface
    let mutable t = a.type
    if t == nil {
        return h
    }
    if t.equal == nil {
        panic(("hash of unhashable type " + to_r_type(t).string()) as ErrorString)
    }
    if t.is_direct_iface() {
        return trim_hash(C1 * typehash(t, (&a.data) as unsafe::Pointer, h ^ C0))
    } else {
        return trim_hash(C1 * typehash(t, a.data, h ^ C0))
    }
}

// typehash computes the hash of the object of type t at address p.
// h is the seed.
// This function is seldom used. Most maps use for hashing either
// fixed functions (e.g. f32hash) or compiler-generated functions
// (e.g. for a type like struct { x, y string }). This implementation
// is slower but more general and is used for hashing interface types
// (called from interhash or nilinterhash, above) or for hashing in
// maps generated by reflect.MapOf (reflect_typehash, below).
// typehash should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/puzpuzpuz/xsync/v2
// - github.com/puzpuzpuz/xsync/v3
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname typehash runtime.typehash
function typehash(mutable t: &Type, p: unsafe::Pointer, mutable h: uintptr) -> uintptr {
    if t.t_flag & abi::T_FLAG_REGULAR_MEMORY != 0 {
        when t.size_ is {
            4 => {
                return memhash32(p, h)
            }
            8 => {
                return memhash64(p, h)
            }
            _ => {
                return memhash(p, h, t.size_)
            }
        }
    }
    when t.kind() is {
        abi::FLOAT32 => {
            return f32hash(p, h)
        }
        abi::FLOAT64 => {
            return f64hash(p, h)
        }
        abi::COMPLEX64 => {
            return c64hash(p, h)
        }
        abi::COMPLEX128 => {
            return c128hash(p, h)
        }
        abi::STRING => {
            return strhash(p, h)
        }
        abi::INTERFACE => {
            let i = t as unsafe::Pointer as &Interfacetype
            if i.methods.length() == 0 {
                return nilinterhash(p, h)
            }
            return interhash(p, h)
        }
        abi::ARRAY => {
            let a = t as unsafe::Pointer as &Arraytype
            {
                let mutable i = 0 as uintptr
                while i < a.len {
                    h = typehash(a.elem, add(p, i * a.elem.size_), h)
                    i += 1
                }
            }
            return h
        }
        abi::STRUCT => {
            let s = t as unsafe::Pointer as &Structtype
            for f in s.fields {
                if f.name.is_blank() {
                    continue
                }
                h = typehash(f.typ, add(p, f.offset), h)
            }
            return h
        }
        _ => {
            panic(("hash of unhashable type " + to_r_type(t).string()) as ErrorString)
        }
    }
}

//x:linkname reflect_typehash reflect.typehash
function reflect_typehash(t: &Type, p: unsafe::Pointer, h: uintptr) -> uintptr {
    return typehash(t, p, h)
}

function memequal0(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return true
}

function memequal8(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &int8) == *(q as &int8)
}

function memequal16(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &int16) == *(q as &int16)
}

function memequal32(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &int32) == *(q as &int32)
}

function memequal64(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &int64) == *(q as &int64)
}

function memequal128(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &[int64; 2]) == *(q as &[int64; 2])
}

function f32equal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &float32) == *(q as &float32)
}

function f64equal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &float) == *(q as &float)
}

function c64equal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &complex32) == *(q as &complex32)
}

function c128equal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &complex64) == *(q as &complex64)
}

function strequal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    return *(p as &string) == *(q as &string)
}

function interequal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    let x = *(p as &Iface)
    let y = *(q as &Iface)
    return x.tab == y.tab and ifaceeq(x.tab, x.data, y.data)
}

function nilinterequal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
    let x = *(p as &Eface)
    let y = *(q as &Eface)
    return x.type == y.type and efaceeq(x.type, x.data, y.data)
}

function efaceeq(mutable t: &Type, x: unsafe::Pointer, y: unsafe::Pointer) -> boolean {
    if t == nil {
        return true
    }
    let eq = t.equal
    if eq == nil {
        panic(("comparing uncomparable type " + to_r_type(t).string()) as ErrorString)
    }
    if t.is_direct_iface() {
        return x == y
    }
    return eq(x, y)
}

function ifaceeq(tab: &Itab, x: unsafe::Pointer, y: unsafe::Pointer) -> boolean {
    if tab == nil {
        return true
    }
    let mutable t = tab.type
    let eq = t.equal
    if eq == nil {
        panic(("comparing uncomparable type " + to_r_type(t).string()) as ErrorString)
    }
    if t.is_direct_iface() {
        return x == y
    }
    return eq(x, y)
}

// Testing adapters for hash quality tests (see hash_test.go)
// stringHash should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/k14s/starlark-go
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname string_hash_inner runtime.stringHash
function string_hash_inner(mutable s: string, seed: uintptr) -> uintptr {
    return strhash(noescape((&s) as unsafe::Pointer), seed)
}

//x:linkname bytes_hash_inner runtime.bytesHash
function bytes_hash_inner(mutable b: [byte], seed: uintptr) -> uintptr {
    let s = (&b) as unsafe::Pointer as &Slice
    return memhash(s.array, seed, s.len as uintptr)
}

//x:linkname int32_hash_inner runtime.int32Hash
function int32_hash_inner(mutable i: uint32, seed: uintptr) -> uintptr {
    return memhash32(noescape((&i) as unsafe::Pointer), seed)
}

//x:linkname int64_hash_inner runtime.int64Hash
function int64_hash_inner(mutable i: uint64, seed: uintptr) -> uintptr {
    return memhash64(noescape((&i) as unsafe::Pointer), seed)
}

//x:linkname eface_hash_inner runtime.efaceHash
function eface_hash_inner(mutable i: any, seed: uintptr) -> uintptr {
    return nilinterhash(noescape((&i) as unsafe::Pointer), seed)
}

//x:linkname iface_hash_inner runtime.ifaceHash
function iface_hash_inner(mutable i: interface { function f() }, seed: uintptr) -> uintptr {
    return interhash(noescape((&i) as unsafe::Pointer), seed)
}

//x:linkname read_unaligned32 runtime.readUnaligned32
function read_unaligned32(p: unsafe::Pointer) -> uint32 {
    let q = p as &[byte; 4]
    if goarch::BIG_ENDIAN {
        return byteorder::be_uint32(q[..])
    }
    return byteorder::le_uint32(q[..])
}

//x:linkname read_unaligned64_inner runtime.readUnaligned64
function read_unaligned64_inner(p: unsafe::Pointer) -> uint64 {
    let q = p as &[byte; 8]
    if goarch::BIG_ENDIAN {
        return byteorder::be_uint64(q[..])
    }
    return byteorder::le_uint64(q[..])
}
