// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.

// X 0.0.1 — src/runtime/export_arm_test.x
module runtime

import unsafe as _

//x:linkname usplit runtime.Usplit
export let usplit = usplit_inner
