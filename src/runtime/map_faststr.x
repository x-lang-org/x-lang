// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/map_faststr.x
module runtime

import internal.abi
import internal.runtime.maps
import unsafe

//x:linkname mapaccess1_faststr runtime.mapaccess1_faststr
extern function mapaccess1_faststr(t: &abi::MapType, m: &maps::Map, ky: string) -> unsafe::Pointer

// mapaccess2_faststr should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapaccess2_faststr runtime.mapaccess2_faststr
extern function mapaccess2_faststr(t: &abi::MapType, m: &maps::Map, ky: string) -> (unsafe::Pointer, boolean)

// mapassign_faststr should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mapassign_faststr runtime.mapassign_faststr
extern function mapassign_faststr(t: &abi::MapType, m: &maps::Map, s: string) -> unsafe::Pointer

//x:linkname mapdelete_faststr runtime.mapdelete_faststr
extern function mapdelete_faststr(t: &abi::MapType, m: &maps::Map, ky: string)
