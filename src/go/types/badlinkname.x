// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/types/badlinkname.x
module types

import unsafe as _

// infer should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/goplus/gox
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname badlinkname_checker_infer go/types.(*Checker).infer
extern function badlinkname_checker_infer(_: &Checker, _: Positioner, _: [&TypeParam], _: [Type], _: &Tuple, _: [&Operand], _: boolean, _: &Error_) -> [Type]
