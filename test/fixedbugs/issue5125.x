// compiledir
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5125: cyclic dependencies between types confuse
// the hashability test during import.

// X 0.0.1 — test/fixedbugs/issue5125.x
module ignored
