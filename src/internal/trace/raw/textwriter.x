// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/raw/textwriter.go
module raw

import fmt
import io
import internal.trace.version

// TextWriter emits the text format of a trace.
export struct TextWriter {
    w: io::Writer,
    v: version::Version,
}

// new_text_writer creates a new write for the trace text format.
export function new_text_writer(w: io::Writer, v: version::Version) -> (&TextWriter, Error) {
    let (_, err) = fmt::fprintf(w, "Trace Go1.%d\n", v)
    if err != nil {
        return (nil, err)
    }
    return (&TextWriter { w: w, v: v }, nil)
}

// TextWriter.write_event writes a single event to the stream.
export function (w: &TextWriter).write_event(mutable e: Event) -> Error {
    if e.version != w.v {
        return fmt::errorf("mismatched version between writer (go 1.%d) and event (go 1.%d)", w.v, e.version)
    }
    let (_, err) = fmt::fprintln(w.w, e.string())
    return err
}
