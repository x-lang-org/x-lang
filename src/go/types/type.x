// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/types/type.x
module types

// A Type represents a type of Go.
// All types implement the Type interface.
export interface Type {
    function underlying() -> Type
    function string() -> string
}
