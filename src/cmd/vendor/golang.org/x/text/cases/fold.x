// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/cases/fold.go
module cases

import "golang.org/x/text/transform"

struct CaseFolder {
    export nop_resetter: transform::NopResetter,
}

export function (self_recv: CaseFolder).reset() {
    self_recv.nop_resetter.reset()
}

// caseFolder implements the Transformer interface for doing case folding.
export function (t: &CaseFolder).transform(dst: [byte], src: [byte], at_eof: boolean) -> (integer, integer, Error) {
    let mutable c = Context { dst: dst, src: src, at_eof: at_eof }
    while c.next() {
        fold_full(&c)
        c.checkpoint()
    }
    return c.ret()
}

export function (t: &CaseFolder).span(src: [byte], at_eof: boolean) -> (integer, Error) {
    let mutable c = Context { src: src, at_eof: at_eof }
    while c.next() and is_fold_full(&c) {
        c.checkpoint()
    }
    return c.ret_span()
}

function make_fold(o: Options) -> transform::SpanningTransformer {
    return &CaseFolder {}
}
