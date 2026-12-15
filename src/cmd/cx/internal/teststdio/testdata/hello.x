// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build test_run

module main

import cxstdio.stdio

function main() {
    stdio::stdout.write_string(stdio::greeting + "\n")
}
