// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/raw/event.go
module raw

import encoding.binary
import strconv
import strings
import internal.trace.tracev2
import internal.trace.version

// Event is a simple representation of a trace event.
// Note that this typically includes much more than just
// timestamped events, and it also represents parts of the
// trace format's framing. (But not interpreted.)
export struct Event {
    export version: version::Version,
    export ev: tracev2::EventType,
    export args: [uint64],
    export data: [byte],
}

// Event.string returns the canonical string representation of the event.
// This format is the same format that is parsed by the TextReader
// and emitted by the TextWriter.
export function (e: &Event).string() -> string {
    let spec = e.version.specs()[e.ev]
    let mutable s = strings::Builder {}
    s.write_string(spec.name)
    for i in 0..<spec.args.length() {
        s.write_string(" ")
        s.write_string(spec.args[i])
        s.write_string("=")
        s.write_string(strconv::format_uint(e.args[i], 10))
    }
    if spec.is_stack {
        let frames = e.args[spec.args.length()..]
        {
            let mutable i = 0
            while i < frames.length() {
                if i % 4 == 0 {
                    s.write_string("\n\t")
                } else {
                    s.write_string(" ")
                }
                s.write_string(frame_fields[i % 4])
                s.write_string("=")
                s.write_string(strconv::format_uint(frames[i], 10))
                i += 1
            }
        }
    }
    if e.data != nil {
        s.write_string("\n\tdata=")
        s.write_string(strconv::quote(e.data as string))
    }
    return s.string()
}

// Event.encoded_size returns the canonical encoded size of an event.
export function (e: &Event).encoded_size() -> integer {
    let mutable size = 1
    let buf: [byte; binary::MAX_VARINT_LEN64] = ([byte; 10])::zero()
    for arg in e.args {
        size += binary::put_uvarint(buf[..], arg)
    }
    let spec = e.version.specs()[e.ev]
    if spec.has_data {
        size += binary::put_uvarint(buf[..], e.data.length() as uint64)
        size += e.data.length()
    }
    return size
}
