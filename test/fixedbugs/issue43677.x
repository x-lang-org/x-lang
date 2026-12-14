// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue #43677: ICE during compilation of dynamic initializers for
// composite blank variables.

// X 0.0.1 — test/fixedbugs/issue43677.x
module p

extern function f() -> &integer
