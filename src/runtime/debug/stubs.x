// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/debug/stubs.x
module debug

import time
import unsafe as _

//x:linkname read_gc_stats_inner runtime/debug.readGCStats
// Implemented in package runtime.
extern function read_gc_stats_inner(_: &[time::Duration])

//x:linkname free_os_memory_inner runtime/debug.freeOSMemory
extern function free_os_memory_inner()

//x:linkname set_max_stack_inner runtime/debug.setMaxStack
extern function set_max_stack_inner(_: integer) -> integer

//x:linkname set_gc_percent_inner runtime/debug.setGCPercent
extern function set_gc_percent_inner(_: int32) -> int32

//x:linkname set_panic_on_fault_inner runtime/debug.setPanicOnFault
extern function set_panic_on_fault_inner(_: boolean) -> boolean

//x:linkname set_max_threads_inner runtime/debug.setMaxThreads
extern function set_max_threads_inner(_: integer) -> integer

//x:linkname set_memory_limit_inner runtime/debug.setMemoryLimit
extern function set_memory_limit_inner(_: int64) -> int64
