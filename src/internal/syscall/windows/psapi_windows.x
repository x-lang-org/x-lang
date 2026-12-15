// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/syscall/windows/psapi_windows.x
module windows

export struct PROCESS_MEMORY_COUNTERS {
    export cb: uint32,
    export page_fault_count: uint32,
    export peak_working_set_size: uintptr,
    export working_set_size: uintptr,
    export quota_peak_paged_pool_usage: uintptr,
    export quota_paged_pool_usage: uintptr,
    export quota_peak_non_paged_pool_usage: uintptr,
    export quota_non_paged_pool_usage: uintptr,
    export pagefile_usage: uintptr,
    export peak_pagefile_usage: uintptr,
}
