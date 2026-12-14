// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file checks invariants of token.Token ordering that we rely on
// since package go/token doesn't provide any guarantees at the moment.

// Translated from go1.27.5 src/go/types/token_test.go
module types

import go.token
import testing

let assign_ops = {
    token::ADD_ASSIGN: token::ADD,
    token::SUB_ASSIGN: token::SUB,
    token::MUL_ASSIGN: token::MUL,
    token::QUO_ASSIGN: token::QUO,
    token::REM_ASSIGN: token::REM,
    token::AND_ASSIGN: token::AND,
    token::OR_ASSIGN: token::OR,
    token::XOR_ASSIGN: token::XOR,
    token::SHL_ASSIGN: token::SHL,
    token::SHR_ASSIGN: token::SHR,
    token::AND_NOT_ASSIGN: token::AND_NOT,
}

export function test_zero_tok(mutable t: &testing::T) {
    let zero: token::Token = 0
    if token::ILLEGAL != zero {
        t.common.errorf("%s == %d; want 0", token::ILLEGAL, zero)
    }
}

export function test_assign_op(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let tok = i as token::Token
            let got = assign_op(tok)
            let want = assign_ops[tok]
            if got != want {
                t.common.errorf("for assignOp(%s): got %s; want %s", tok, got, want)
            }
            i += 1
        }
    }
}
