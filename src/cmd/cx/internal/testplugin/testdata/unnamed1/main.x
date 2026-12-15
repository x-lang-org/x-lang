// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

module main

import "C" as c

export function func_int() -> integer {
    return 1
}

// Add a recursive type to check that type equality across plugins doesn't
// crash. See https://golang.org/issues/19258
export function func_recursive() -> X {
    return X {}
}

export struct Y {
    export x: &X,
}

export struct X {
    export y: Y,
}

function main() {
}
