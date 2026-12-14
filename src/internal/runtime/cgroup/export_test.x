// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/cgroup/export_test.go
module cgroup

export alias LineReader = LineReader_inner

export function (mutable l: &LineReader).next() -> Error {
    return l.next_inner()
}

export function (mutable l: &LineReader).line() -> [byte] {
    return l.line_inner()
}

export function new_line_reader(fd: integer, scratch: [byte], read: (integer, [byte]) -> (integer, uintptr)) -> &LineReader {
    return new_line_reader_inner(fd, scratch, read)
}

export let err_eof = err_eof_inner

export let err_incomplete_line = err_incomplete_line_inner

export let err_malformed_file = err_malformed_file_inner

export let contains_cpu = contains_cpu_inner

export let parse_v1_number = parse_v1_number_inner

export let parse_v2_limit = parse_v2_limit_inner

export let parse_cpu_cgroup = parse_cpu_cgroup_inner

export let parse_cpu_mount = parse_cpu_mount_inner

export let unescape_path = unescape_path_inner
