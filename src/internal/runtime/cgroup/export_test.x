// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/cgroup/export_test.go
module cgroup

import unsafe as _

export alias LineReader = LineReader_inner

export function (mutable l: &LineReader).next() -> Error {
    return l.next_inner()
}

export function (mutable l: &LineReader).line() -> [byte] {
    return l.line_inner()
}

//go:linkname new_line_reader internal/runtime/cgroup.NewLineReader
export function new_line_reader(fd: integer, scratch: [byte], read: (integer, [byte]) -> (integer, uintptr)) -> &LineReader {
    return new_line_reader_inner(fd, scratch, read)
}

//go:linkname err_eof internal/runtime/cgroup.ErrEOF
export let err_eof = err_eof_inner

//go:linkname err_incomplete_line internal/runtime/cgroup.ErrIncompleteLine
export let err_incomplete_line = err_incomplete_line_inner

//go:linkname err_malformed_file internal/runtime/cgroup.ErrMalformedFile
export let err_malformed_file = err_malformed_file_inner

//go:linkname contains_cpu internal/runtime/cgroup.ContainsCPU
export let contains_cpu = contains_cpu_inner

//go:linkname parse_v1_number internal/runtime/cgroup.ParseV1Number
export let parse_v1_number = parse_v1_number_inner

//go:linkname parse_v2_limit internal/runtime/cgroup.ParseV2Limit
export let parse_v2_limit = parse_v2_limit_inner

//go:linkname parse_cpu_cgroup internal/runtime/cgroup.ParseCPUCgroup
export let parse_cpu_cgroup = parse_cpu_cgroup_inner

//go:linkname parse_cpu_mount internal/runtime/cgroup.ParseCPUMount
export let parse_cpu_mount = parse_cpu_mount_inner

//go:linkname unescape_path internal/runtime/cgroup.UnescapePath
export let unescape_path = unescape_path_inner
