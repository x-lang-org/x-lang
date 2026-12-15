// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/vendor/golang.org/x/net/quic/path.x
module quic

import time

struct PathState {
    send_path_response: PathResponseType,
    data: PathChallengeData,
}

// PathChallengeData is data carried in a PATH_CHALLENGE or PATH_RESPONSE frame.
type PathChallengeData = [byte; 64 / 8]

type PathResponseType = uint8

const PATH_RESPONSE_NOT_NEEDED: PathResponseType = 0

const PATH_RESPONSE_SMALL: PathResponseType = 1

const PATH_RESPONSE_EXPANDED: PathResponseType = 2

function (mutable c: &Conn).handle_path_challenge(_: time::Time, dgram: &Datagram, data: PathChallengeData) {
    if dgram.b.length() >= SMALLEST_MAX_DATAGRAM_SIZE {
        c.path.send_path_response = PATH_RESPONSE_EXPANDED
    } else {
        c.path.send_path_response = PATH_RESPONSE_SMALL
    }
    c.path.data = data
}

function (mutable c: &Conn).handle_path_response(now: time::Time, _: PathChallengeData) {
    c.abort_inner(now, LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "PATH_RESPONSE received when no PATH_CHALLENGE sent" })
}

// Conn.append_path_frames appends path validation related frames to the current packet.
// If the return value pad is true, then the packet should be padded to 1200 bytes.
function (mutable c: &Conn).append_path_frames() -> (boolean, boolean) {
    let mutable pad: boolean = false
    if c.path.send_path_response == PATH_RESPONSE_NOT_NEEDED {
        return (pad, true)
    }
    if not c.w.append_path_response_frame(c.path.data) {
        return (pad, false)
    }
    if c.path.send_path_response == PATH_RESPONSE_EXPANDED {
        pad = true
    }
    c.path.send_path_response = PATH_RESPONSE_NOT_NEEDED
    return (pad, true)
}
