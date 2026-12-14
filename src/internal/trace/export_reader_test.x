// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/trace/export_reader_test.x
module trace

import internal.trace.version

// Reader.go_version is the version set in the trace header.
export function (r: &Reader).go_version() -> version::Version {
    return r.version
}
