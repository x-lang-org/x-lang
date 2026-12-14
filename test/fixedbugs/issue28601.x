// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Failed to compile with gccgo.

// X 0.0.1 — test/fixedbugs/issue28601.x
module p

import unsafe

const W: integer = unsafe::sizeof(0) as integer

let mutable a: [byte; W]
