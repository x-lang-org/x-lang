// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44266.x
module p

import io

export interface T1 extends io::Reader {}

export struct T2 {
    export section_reader: io::SectionReader,
}

export function (self_recv: &T2).outer() -> (io::ReaderAt, int64, int64) {
    return self_recv.section_reader.outer()
}

export function (self_recv: &T2).read(p: [byte]) -> (integer, Error) {
    return self_recv.section_reader.read(p)
}

export function (self_recv: &T2).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.section_reader.read_at(p, off)
}

export function (self_recv: &T2).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.section_reader.seek(offset, whence)
}

export function (self_recv: &T2).size() -> int64 {
    return self_recv.section_reader.size()
}

export struct T3 {
    export t1: T1,
    export t2: T2,
    parent: T3,
}
