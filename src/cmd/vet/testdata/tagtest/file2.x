// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !testtag
// +build !testtag

module main

import fmt

function main() {
    fmt::printf("%s", 0)
}
