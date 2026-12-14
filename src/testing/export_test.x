// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/export_test.go
module testing

export let pretty_print = pretty_print_inner

export alias HighPrecisionTime = HighPrecisionTime_inner

export let high_precision_time_now = high_precision_time_now_inner

export const PARALLEL_CONFLICT = PARALLEL_CONFLICT_inner
