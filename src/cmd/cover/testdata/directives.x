// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file is processed by the cover command, then a test verifies that
// all compiler directives are preserved and positioned appropriately.

//x:a

//x:b

module main

//x:c2
//doc
function c() {
}

//doc
//x:d2
type D = integer

//doc
//x:e2
type E = integer
type F = integer

//x:_empty1
//doc
//x:_empty2
