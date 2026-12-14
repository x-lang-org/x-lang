// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/map_fast32.x
module runtime

import internal.abi
import internal.runtime.maps
import unsafe

//x:linkname mapaccess1_fast32 runtime.mapaccess1_fast32
extern function mapaccess1_fast32(t: &abi::MapType, m: &maps::Map, key: uint32) -> unsafe::Pointer

// mapaccess2_fast32 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapaccess2_fast32 runtime.mapaccess2_fast32
extern function mapaccess2_fast32(t: &abi::MapType, m: &maps::Map, key: uint32) -> (unsafe::Pointer, boolean)

// mapassign_fast32 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapassign_fast32 runtime.mapassign_fast32
extern function mapassign_fast32(t: &abi::MapType, m: &maps::Map, key: uint32) -> unsafe::Pointer

// mapassign_fast32ptr should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapassign_fast32ptr runtime.mapassign_fast32ptr
extern function mapassign_fast32ptr(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer) -> unsafe::Pointer

//x:linkname mapdelete_fast32 runtime.mapdelete_fast32
extern function mapdelete_fast32(t: &abi::MapType, m: &maps::Map, key: uint32)
