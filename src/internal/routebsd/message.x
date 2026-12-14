// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/internal/routebsd/message.go
module routebsd

// A Message represents a routing message.
export interface Message {
    private function message()
}

// parse_rib parses b as a routing information base and returns a list
// of routing messages.
function parse_rib(mutable b: [byte]) -> ([Message], Error) {
    let mutable msgs: [Message] = nil
    let mutable nmsgs = 0
    let mutable nskips = 0
    while b.length() > 4 {
        nmsgs += 1
        let l = native_endian.uint16(b[..<2]) as integer
        if l == 0 {
            return (nil, err_invalid_message)
        }
        if b.length() < l {
            return (nil, err_message_too_short)
        }
        if b[2] != rtm_version {
            b = b[l..]
            continue
        }
        {
            let (w, ok) = wire_formats[b[3] as integer]
            if not ok {
                nskips += 1
            } else {
                let (m, err) = w.parse(b[..<l])
                if err != nil {
                    return (nil, err)
                }
                if m == nil {
                    nskips += 1
                } else {
                    msgs = msgs.appending(m)
                }
            }
        }
        b = b[l..]
    }
    if nmsgs != msgs.length() + nskips {
        return (nil, err_message_mismatch)
    }
    return (msgs, nil)
}
