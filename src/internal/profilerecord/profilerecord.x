// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package profilerecord holds internal types used to represent profiling
// records with deep stack traces.
//
// TODO: Consider moving this to internal/runtime, see golang.org/issue/65355.

// Translated from go1.27.5 src/internal/profilerecord/profilerecord.go
module profilerecord

export struct StackRecord {
    export stack: [uintptr],
}

export struct MemProfileRecord {
    export object_size: int64,
    export alloc_objects: int64,
    export free_objects: int64,
    export stack: [uintptr],
}

export function (mutable r: &MemProfileRecord).in_use_bytes() -> int64 {
    return r.in_use_objects() * r.object_size
}

export function (r: &MemProfileRecord).in_use_objects() -> int64 {
    return r.alloc_objects - r.free_objects
}

export struct BlockProfileRecord {
    export count: int64,
    export cycles: int64,
    export stack: [uintptr],
}
