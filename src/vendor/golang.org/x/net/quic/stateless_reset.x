// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/stateless_reset.go
module quic

import crypto.hmac
import crypto.rand
import crypto.sha256
import hash
import sync

const STATELESS_RESET_TOKEN_LEN = 128 / 8

// A statelessResetToken is a stateless reset token.
// https://www.rfc-editor.org/rfc/rfc9000#section-10.3
type StatelessResetToken = [byte; STATELESS_RESET_TOKEN_LEN]

struct StatelessResetTokenGenerator {
    can_reset: boolean,
    mu: sync::Mutex,
    mac: hash::Hash,
}

function (mutable g: &StatelessResetTokenGenerator).init(secret: [byte; 32]) {
    let mutable zero = true
    for b in secret {
        if b != 0 {
            zero = false
            break
        }
    }
    if zero {
        rand::read(secret[..])
        g.can_reset = false
    } else {
        g.can_reset = true
    }
    g.mac = hmac::new(sha256::new, secret[..])
}

function (mutable g: &StatelessResetTokenGenerator).token_for_conn_id(cid: [byte]) -> StatelessResetToken {
    let token: StatelessResetToken = StatelessResetToken::zero()
    g.mu.lock()
    defer g.mu.unlock()
    defer g.mac.reset()
    g.mac.write(cid)
    token[..].copy_from(g.mac.sum(nil))
    return token
}
