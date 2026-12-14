// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51909.x
module main

export struct None {}

export interface Response {
    private function send(ctx: &struct {})
}

export type HandlerFunc<Input> = (Input) -> Response

export function operation<Input>(method: string, path: string, h: HandlerFunc<Input>) {
    let input: Input = Input::zero()
    h(input)
}

export function get<Body>(path: string, h: HandlerFunc<struct { export body: Body }>) {
    operation("GET", path, h)
}

function main() {
    get("/", function(req: struct { export body: None }) -> Response {
        return nil
    })
}
