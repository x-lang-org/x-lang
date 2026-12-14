// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Imported by private.go, which should not be able to see the private method.

// X 0.0.1 — test/interface/private.dir/private1.x
module p

export interface Exported {
    private function private()
}

export struct Implementation {}

function (p: &Implementation).private() {
}

export let x = &Implementation {}
