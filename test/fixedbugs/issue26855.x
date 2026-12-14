// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that we get the correct (T vs &T) literal specification
// in the error message.

// X 0.0.1 — test/fixedbugs/issue26855.x
module p

export struct S {
    f: T,
}

export struct P {
    f: &T,
}

export struct T {}
