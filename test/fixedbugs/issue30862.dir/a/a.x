// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30862.dir/a/a.x
module a

let mutable pl: integer

export struct NoitfStruct {
    export f: integer,
    export g: integer,
}

//x:nointerface
export function (t: &NoitfStruct).no_interface_method() {
}
