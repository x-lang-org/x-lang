// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to die dividing by zero; issue 879.

// X 0.0.1 — test/fixedbugs/bug287.x
module main

let mult: [any; 3] = ([[byte; 5]; 3])::zero()
