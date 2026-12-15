// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

//export exportFuncWithNoParams
function export_func_with_no_params() {
}

//export exportFuncWithParams
function export_func_with_params(mutable a: integer, mutable b: integer) {
}

function main() {
}
