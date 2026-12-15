// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build go1.1

// X 0.0.1 — src/cmd/go/go11.x
module main

// Test that go1.1 tag above is included in builds. main.go refers to this definition.
const GO11TAG = true
