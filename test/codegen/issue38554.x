// asmcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that we are zeroing directly instead of
// copying a large zero value. Issue 38554.

// X 0.0.1 — test/codegen/issue38554.x
module codegen

function retlarge() -> [byte; 256] {
    return ([byte; 256])::zero()
}
