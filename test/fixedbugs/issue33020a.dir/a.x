// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33020a.dir/a.x
module a

export type FArg = ([string]) -> Error

export struct Command {
    export name: string,
    export arg1: FArg,
    export arg2: ([string]) -> Error,
}
