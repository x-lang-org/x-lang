// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.

// Translated from go1.27.5 src/runtime/export_arm_test.go
module runtime

import unsafe as _

//go:linkname usplit runtime.Usplit
export let usplit = usplit_inner
