// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/testing/export_test.x
module testing

export let pretty_print = pretty_print_inner

export alias HighPrecisionTime = HighPrecisionTime_inner

export let high_precision_time_now = high_precision_time_now_inner

export const PARALLEL_CONFLICT = PARALLEL_CONFLICT_inner
