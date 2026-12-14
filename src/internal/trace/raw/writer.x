// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/raw/writer.go
module raw

import encoding.binary
import fmt
import io
import internal.trace.tracev2
import internal.trace.version

// Writer emits the wire format of a trace.
// It may not produce a byte-for-byte compatible trace from what is
// produced by the runtime, because it may be missing extra padding
// in the LEB128 encoding that the runtime adds but isn't necessary
// when you know the data up-front.
export struct Writer {
    w: io::Writer,
    buf: [byte],
    v: version::Version,
    specs: [tracev2::EventSpec],
}

// new_writer creates a new byte format writer.
export function new_writer(w: io::Writer, v: version::Version) -> (&Writer, Error) {
    let (_, err) = version::write_header(w, v)
    return (&Writer { w: w, v: v, specs: v.specs() }, err)
}

// Writer.write_event writes a single event to the trace wire format stream.
export function (mutable w: &Writer).write_event(e: Event) -> Error {
    if e.version != w.v {
        return fmt::errorf("mismatched version between writer (go 1.%d) and event (go 1.%d)", w.v, e.version)
    }
    w.buf = w.buf.appending(e.ev as uint8)
    let spec = w.specs[e.ev]
    for arg in e.args[..<spec.args.length()] {
        w.buf = binary::append_uvarint(w.buf, arg)
    }
    if spec.is_stack {
        let frame_args = e.args[spec.args.length()..]
        {
            let mutable i = 0
            while i < frame_args.length() {
                w.buf = binary::append_uvarint(w.buf, frame_args[i])
                i += 1
            }
        }
    }
    if spec.has_data {
        w.buf = binary::append_uvarint(w.buf, e.data.length() as uint64)
    }
    let (_, err) = w.w.write(w.buf)
    w.buf = w.buf[..<0]
    if err != nil {
        return err
    }
    if spec.has_data {
        let (_, err) = w.w.write(e.data)
        return err
    }
    return nil
}
