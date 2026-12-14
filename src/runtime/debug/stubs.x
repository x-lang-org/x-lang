// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/debug/stubs.go
module debug

import time

// Implemented in package runtime.
extern function read_gc_stats_inner(_: &[time::Duration])

extern function free_os_memory_inner()

extern function set_max_stack_inner(_: integer) -> integer

extern function set_gc_percent_inner(_: int32) -> int32

extern function set_panic_on_fault_inner(_: boolean) -> boolean

extern function set_max_threads_inner(_: integer) -> integer

extern function set_memory_limit_inner(_: int64) -> int64
