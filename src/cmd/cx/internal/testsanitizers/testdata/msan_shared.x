// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This program segfaulted during libpreinit when built with -msan:
// http://golang.org/issue/18707

module main

import "C" as c

function main() {
}
