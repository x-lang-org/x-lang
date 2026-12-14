// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/map_fast64.go
module runtime

import internal.abi
import internal.runtime.maps
import unsafe

//go:linkname mapaccess1_fast64 runtime.mapaccess1_fast64
extern function mapaccess1_fast64(t: &abi::MapType, m: &maps::Map, key: uint64) -> unsafe::Pointer

// mapaccess2_fast64 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname mapaccess2_fast64 runtime.mapaccess2_fast64
extern function mapaccess2_fast64(t: &abi::MapType, m: &maps::Map, key: uint64) -> (unsafe::Pointer, boolean)

// mapassign_fast64 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname mapassign_fast64 runtime.mapassign_fast64
extern function mapassign_fast64(t: &abi::MapType, m: &maps::Map, key: uint64) -> unsafe::Pointer

// mapassign_fast64ptr should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname mapassign_fast64ptr runtime.mapassign_fast64ptr
extern function mapassign_fast64ptr(t: &abi::MapType, m: &maps::Map, key: unsafe::Pointer) -> unsafe::Pointer

//go:linkname mapdelete_fast64 runtime.mapdelete_fast64
extern function mapdelete_fast64(t: &abi::MapType, m: &maps::Map, key: uint64)
