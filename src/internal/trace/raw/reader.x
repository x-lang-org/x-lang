// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/raw/reader.go
module raw

import bufio
import encoding.binary
import fmt
import io
import internal.trace.tracev2
import internal.trace.version

// Reader parses trace bytes with only very basic validation
// into an event stream.
export struct Reader {
    r: &bufio::Reader,
    v: version::Version,
    specs: [tracev2::EventSpec],
}

// new_reader creates a new reader for the trace wire format.
export function new_reader(r: io::Reader) -> (&Reader, Error) {
    let br = bufio::new_reader(r)
    let (v, err) = version::read_header(br)
    if err != nil {
        return (nil, err)
    }
    return (&Reader { r: br, v: v, specs: v.specs() }, nil)
}

// Reader.version returns the version of the trace that we're reading.
export function (r: &Reader).version() -> version::Version {
    return r.v
}

// Reader.read_event reads and returns the next trace event in the byte stream.
export function (mutable r: &Reader).read_event() -> (Event, Error) {
    let (evb, mutable err) = r.r.read_byte()
    if err == io::eof {
        return (Event {}, io::eof)
    }
    if err != nil {
        return (Event {}, err)
    }
    if evb as integer >= r.specs.length() or evb == 0 {
        return (Event {}, fmt::errorf("invalid event type: %d", evb))
    }
    let ev = evb as tracev2::EventType
    let spec = r.specs[ev]
    let mutable args: [uint64] = nil
    (args, err) = r.read_args(spec.args.length())
    if err != nil {
        return (Event {}, err)
    }
    if spec.is_stack {
        let len = args[1] as integer
        {
            let mutable i = 0
            while i < len {
                let (frame, err) = r.read_args(4)
                if err != nil {
                    return (Event {}, err)
                }
                args = args.extend(frame)
                i += 1
            }
        }
    }
    let mutable data: [byte] = nil
    if spec.has_data {
        (data, err) = r.read_data()
        if err != nil {
            return (Event {}, err)
        }
    }
    return (Event { version: r.v, ev: ev, args: args, data: data }, nil)
}

function (r: &Reader).read_args(n: integer) -> ([uint64], Error) {
    let mutable args: [uint64] = nil
    {
        let mutable i = 0
        while i < n {
            let (val, err) = binary::read_uvarint(r.r)
            if err != nil {
                return (nil, err)
            }
            args = args.appending(val)
            i += 1
        }
    }
    return (args, nil)
}

function (mutable r: &Reader).read_data() -> ([byte], Error) {
    let (len, err) = binary::read_uvarint(r.r)
    if err != nil {
        return (nil, err)
    }
    let mutable data: [byte] = nil
    {
        let mutable i = 0
        while i < len as integer {
            let (b, err) = r.r.read_byte()
            if err != nil {
                return (nil, err)
            }
            data = data.appending(b)
            i += 1
        }
    }
    return (data, nil)
}
