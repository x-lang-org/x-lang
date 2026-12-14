// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/linkname_shim.go
module runtime

import internal.abi
import internal.runtime.maps
import internal.runtime.sys
import unsafe

// LinknameIter is the it argument to mapiterinit and mapiternext.
// Callers of mapiterinit allocate their own iter structure, which has the
// layout of the pre-Go 1.24 hiter structure, shown here for posterity:
// type hiter struct {
// key         unsafe.Pointer
// elem        unsafe.Pointer
// t           *maptype // old map abi.Type
// h           *hmap
// buckets     unsafe.Pointer
// bptr        *bmap
// overflow    *[]*bmap
// oldoverflow *[]*bmap
// startBucket uintptr
// offset      uint8
// wrapped     bool
// B           uint8
// i           uint8
// bucket      uintptr
// checkBucket uintptr
// }
// Our structure must maintain compatibility with the old structure. This
// means:
// - Our structure must be the same size or smaller than hiter. Otherwise we
// may write outside the caller's hiter allocation.
// - Our structure must have the same pointer layout as hiter, so that the GC
// tracks pointers properly.
// Based on analysis of the "hall of shame" users of these linknames:
// - The key and elem fields must be kept up to date with the current key/elem.
// Some users directly access the key and elem fields rather than calling
// reflect.mapiterkey/reflect.mapiterelem.
// - The t field must be non-nil after mapiterinit. gonum.org/v1/gonum uses
// this to verify the iterator is initialized.
// - github.com/segmentio/encoding and github.com/RomiChan/protobuf check if h
// is non-nil, but the code has no effect. Thus the value of h does not
// matter. See internal/runtime_reflect/map.go.
struct LinknameIter {
    key: unsafe::Pointer,
    elem: unsafe::Pointer,
    typ: &abi::MapType,
    it: &maps::Iter,
}

// mapiterinit is a compatibility wrapper for map iterator for users of
// //go:linkname from before Go 1.24. It is not used by Go itself. New users
// should use reflect or the maps package.
// mapiterinit should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/goccy/go-json
// - github.com/RomiChan/protobuf
// - github.com/segmentio/encoding
// - github.com/ugorji/go/codec
// - github.com/wI2L/jettison
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname mapiterinit runtime.mapiterinit
function mapiterinit(t: &abi::MapType, m: &maps::Map, mutable it: &LinknameIter) {
    if RACEENABLED and m != nil {
        let callerpc = sys::get_caller_pc()
        racereadpc(m as unsafe::Pointer, callerpc, abi::func_pcabi_internal(mapiterinit))
    }
    it.typ = t
    it.it = &maps::Iter {}
    it.it.init(t, m)
    it.it.next()
    it.key = it.it.key()
    it.elem = it.it.elem()
}

// reflect_mapiterinit is a compatibility wrapper for map iterator for users of
// //go:linkname from before Go 1.24. It is not used by Go itself. New users
// should use reflect or the maps package.
// reflect_mapiterinit should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/modern-go/reflect2
// - gitee.com/quant1x/gox
// - github.com/v2pro/plz
// - github.com/wI2L/jettison
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname reflect_mapiterinit reflect.mapiterinit
function reflect_mapiterinit(t: &abi::MapType, m: &maps::Map, it: &LinknameIter) {
    mapiterinit(t, m, it)
}

// mapiternext is a compatibility wrapper for map iterator for users of
// //go:linkname from before Go 1.24. It is not used by Go itself. New users
// should use reflect or the maps package.
// mapiternext should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/RomiChan/protobuf
// - github.com/segmentio/encoding
// - github.com/ugorji/go/codec
// - gonum.org/v1/gonum
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname mapiternext runtime.mapiternext
function mapiternext(mutable it: &LinknameIter) {
    if RACEENABLED {
        let callerpc = sys::get_caller_pc()
        racereadpc(it.it.map() as unsafe::Pointer, callerpc, abi::func_pcabi_internal(mapiternext))
    }
    it.it.next()
    it.key = it.it.key()
    it.elem = it.it.elem()
}

// reflect_mapiternext is a compatibility wrapper for map iterator for users of
// //go:linkname from before Go 1.24. It is not used by Go itself. New users
// should use reflect or the maps package.
// reflect_mapiternext is for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/modern-go/reflect2
// - github.com/goccy/go-json
// - github.com/v2pro/plz
// - github.com/wI2L/jettison
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname reflect_mapiternext reflect.mapiternext
function reflect_mapiternext(it: &LinknameIter) {
    mapiternext(it)
}

// reflect_mapiterkey is a compatibility wrapper for map iterator for users of
// //go:linkname from before Go 1.24. It is not used by Go itself. New users
// should use reflect or the maps package.
// reflect_mapiterkey should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/goccy/go-json
// - gonum.org/v1/gonum
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname reflect_mapiterkey reflect.mapiterkey
function reflect_mapiterkey(mutable it: &LinknameIter) -> unsafe::Pointer {
    return it.it.key()
}

// reflect_mapiterelem is a compatibility wrapper for map iterator for users of
// //go:linkname from before Go 1.24. It is not used by Go itself. New users
// should use reflect or the maps package.
// reflect_mapiterelem should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/goccy/go-json
// - gonum.org/v1/gonum
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname reflect_mapiterelem reflect.mapiterelem
function reflect_mapiterelem(mutable it: &LinknameIter) -> unsafe::Pointer {
    return it.it.elem()
}
