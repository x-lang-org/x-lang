// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file

// X 0.0.1 — test/fixedbugs/bug248.dir/bug1.x
module q

export struct T {
    export x: integer,
    export y: integer,
}

export interface I {
    function m(_: T)
}
