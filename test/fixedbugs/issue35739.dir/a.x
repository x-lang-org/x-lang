// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue35739.dir/a.x
module a

type MyError = string

export function (e: MyError).error() -> string {
    return e as string
}

const MY_ERROR_VAL: MyError = "error"

export function is_my_error(err: Error) -> boolean {
    return err == MY_ERROR_VAL as Error
}
