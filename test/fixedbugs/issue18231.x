// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that error message for composite literals with
// missing type is at the right place.

// X 0.0.1 — test/fixedbugs/issue18231.x
module p

export struct T {
    f: {string: string},
}
