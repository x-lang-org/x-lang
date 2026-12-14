// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50841.dir/a.x
module a

export function marshal<Foobar>() {
    _ = new_encoder<Foobar>()
}

export function new_encoder<Foobar>() -> &Encoder<Foobar> {
    return nil
}

export struct Encoder<Foobar> {}

export function (e: &Encoder<Foobar>).encode_token(t: Token<Foobar>) {
}

export type Token<Foobar> = any
