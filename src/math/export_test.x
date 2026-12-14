// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/export_test.go
module math

// Export internal functions for testing.
export let exp_go = exp_inner

export let exp2_go = exp2_inner

export let hypot_go = hypot_inner

export let sqrt_go = sqrt_inner

export let trig_reduce = trig_reduce_inner

export const REDUCE_THRESHOLD = REDUCE_THRESHOLD_inner
