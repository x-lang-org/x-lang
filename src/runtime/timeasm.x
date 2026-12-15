// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Declarations for operating systems implementing time.now directly in assembly.
//x:build !faketime && (windows || (linux && amd64))

// X 0.0.2 — src/runtime/timeasm.x
module runtime

import unsafe as _

//x:linkname time_now time.now
extern function time_now() -> (int64, int32, int64)
