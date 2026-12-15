// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/vendor/golang.org/x/net/quic/ack_delay.x
module quic

import math
import time

// An unscaledAckDelay is an ACK Delay field value from an ACK packet,
// without the ack_delay_exponent scaling applied.
type UnscaledAckDelay = int64

function unscaled_ack_delay_from_duration(d: time::Duration, ack_delay_exponent: uint8) -> UnscaledAckDelay {
    return (d.microseconds() >> ack_delay_exponent) as UnscaledAckDelay
}

export function (d: UnscaledAckDelay).duration(ack_delay_exponent: uint8) -> time::Duration {
    if d as int64 > (math::MAX_INT64 >> ack_delay_exponent) / (time::MICROSECOND as int64) {
        return 0
    }
    return ((d << ack_delay_exponent) as time::Duration) * time::MICROSECOND
}
