// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30907.dir/a.x
module a

export type UUID = string

export function new() -> UUID {
    return must(new_random())
}

export function new_random() -> (UUID, Error) {
    return ("", nil)
}

export function must(uuid: UUID, err: Error) -> UUID {
    return uuid
}
