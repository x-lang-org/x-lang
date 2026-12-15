// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/export_test.x
module math

import unsafe as _

//x:linkname exp_go math.ExpGo
// Export internal functions for testing.
export let exp_go = exp_inner

//x:linkname exp2_go math.Exp2Go
export let exp2_go = exp2_inner

//x:linkname hypot_go math.HypotGo
export let hypot_go = hypot_inner

//x:linkname sqrt_go math.SqrtGo
export let sqrt_go = sqrt_inner

//x:linkname trig_reduce math.TrigReduce
export let trig_reduce = trig_reduce_inner

export const REDUCE_THRESHOLD = REDUCE_THRESHOLD_inner
