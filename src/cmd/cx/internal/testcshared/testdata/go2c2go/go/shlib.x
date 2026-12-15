// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

//export GoFunc
export function go_func() -> integer {
    return 1
}

function main() {
}
