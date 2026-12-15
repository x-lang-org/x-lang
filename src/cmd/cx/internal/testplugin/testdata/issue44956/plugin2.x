// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import testplugin.issue44956.base

export function f() -> &{integer: integer} {
    return base::X
}

function main() {
}
