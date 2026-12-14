// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/export.go
module jsontext

import io
import encoding.json.internal as internal_pkg

// internal is for internal use only.
// This is exempt from the Go compatibility agreement.
export let mutable internal: Exporter

struct Exporter {}

// Exporter.export exposes internal functionality from "jsontext" to "json".
// This cannot be dynamically called by other packages since
// they cannot obtain a reference to the internal.AllowInternalUse value.
export function (Exporter).export(p: &internal_pkg::NotForPublicUse) -> Export {
    if p != &internal_pkg::allow_internal_use {
        panic("unauthorized call to Export")
    }
    return Export {}
}

// The export type exposes functionality to packages with visibility to
// the internal.AllowInternalUse variable. The "json" package uses this
// to modify low-level state in the Encoder and Decoder types.
// It mutates the state directly instead of calling ReadToken or WriteToken
// since this is more performant. The public APIs need to track state to ensure
// that users are constructing a valid JSON value, but the "json" implementation
// guarantees that it emits valid JSON by the structure of the code itself.
struct Export {}

// Export.encoder returns a pointer to the underlying encoderState.
export function (Export).encoder(mutable e: &Encoder) -> &EncoderState {
    return &e.s
}

// Export.decoder returns a pointer to the underlying decoderState.
export function (Export).decoder(mutable d: &Decoder) -> &DecoderState {
    return &d.s
}

export function (Export).get_buffered_encoder(o: [Options]...) -> &Encoder {
    return get_buffered_encoder(o...)
}

export function (Export).put_buffered_encoder(e: &Encoder) {
    put_buffered_encoder(e)
}

export function (Export).get_streaming_encoder(w: io::Writer, o: [Options]...) -> &Encoder {
    return get_streaming_encoder(w, o...)
}

export function (Export).put_streaming_encoder(e: &Encoder) {
    put_streaming_encoder(e)
}

export function (Export).get_buffered_decoder(b: [byte], o: [Options]...) -> &Decoder {
    return get_buffered_decoder(b, o...)
}

export function (Export).put_buffered_decoder(d: &Decoder) {
    put_buffered_decoder(d)
}

export function (Export).get_streaming_decoder(r: io::Reader, o: [Options]...) -> &Decoder {
    return get_streaming_decoder(r, o...)
}

export function (Export).put_streaming_decoder(d: &Decoder) {
    put_streaming_decoder(d)
}

export function (Export).is_io_error(err: Error) -> boolean {
    let (_, ok) = try_as<&IoError>(err)
    return ok
}
