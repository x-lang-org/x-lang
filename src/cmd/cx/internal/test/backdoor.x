// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/cx/internal/test/backdoor.x
module cxtest

import unsafe as _

//x:linkname locked_os_thread runtime.lockedOSThread
// extern runtime_lockedOSThread
extern function locked_os_thread() -> boolean
