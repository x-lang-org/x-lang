// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31053.dir/f1.x
module f1

export struct Foo {
    done_chan: Channel<boolean>,
    export name: string,
    f_oo: integer,
    hook: () -> unit,
}

export function (f: &Foo).exported() {
}

function (f: &Foo).unexported() {
}
