// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cxsotest

import "C" as c

export function test() {
    C::init()
    C::sofunc()
}

//export goCallback
function go_callback() {
}
