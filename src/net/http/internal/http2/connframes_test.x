// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/connframes_test.go
module http2_test

import bytes
import io
import net.http
import os
import reflect
import slices
import testing
import testing.synctest
import net.http.internal.http2 as .
import "golang.org/x/net/http2/hpack"

struct TestConnFramer {
    t: &testing::T,
    fr: &Framer,
    dec: &hpack::Decoder,
}

// TestConnFramer.read_frame reads the next frame.
// It returns nil if the conn is closed or no frames are available.
function (mutable tf: &TestConnFramer).read_frame() -> Frame {
    tf.t.common.helper()
    synctest::wait()
    let (fr, err) = tf.fr.read_frame()
    if err == io::eof or err == os::err_deadline_exceeded {
        return nil
    }
    if err != nil {
        tf.t.common.fatalf("ReadFrame: %v", err)
    }
    return fr
}

interface ReadFramer {
    function read_frame() -> Frame
}

// read_frame reads a frame of a specific type.
function read_frame<T>(mutable t: &testing::T, framer: ReadFramer) -> T {
    t.common.helper()
    let mutable v: T = T::zero()
    let fr = framer.read_frame()
    if fr == nil {
        t.common.fatalf("got no frame, want frame %T", v)
    }
    let mutable ok: boolean = false
    (v, ok) = try_as<T>(fr)
    if not ok {
        t.common.fatalf("got frame %T, want %T", fr, v)
    }
    return v
}

// TestConnFramer.want_frame_type reads the next frame.
// It produces an error if the frame type is not the expected value.
function (mutable tf: &TestConnFramer).want_frame_type(want: FrameType) {
    tf.t.common.helper()
    let fr = tf.read_frame()
    if fr == nil {
        tf.t.common.fatalf("got no frame, want frame %v", want)
    }
    {
        let got = fr.header().type
        if got != want {
            tf.t.common.fatalf("got frame %v, want %v", got, want)
        }
    }
}

// TestConnFramer.want_unordered_frames reads frames until every condition in want has been satisfied.
// want is a list of func(*SomeFrame) bool.
// wantUnorderedFrames will call each func with frames of the appropriate type
// until the func returns true.
// It calls t.Fatal if an unexpected frame is received (no func has that frame type,
// or all funcs with that type have returned true), or if the framer runs out of frames
// with unsatisfied funcs.
// Example:
// // Read a SETTINGS frame, and any number of DATA frames for a stream.
// // The SETTINGS frame may appear anywhere in the sequence.
// // The last DATA frame must indicate the end of the stream.
// tf.wantUnorderedFrames(
// func(f *SettingsFrame) bool {
// return true
// },
// func(f *DataFrame) bool {
// return f.StreamEnded()
// },
// )
function (mutable tf: &TestConnFramer).want_unordered_frames(mutable want: [any]...) {
    tf.t.common.helper()
    want = slices::clone(want)
    let mutable seen = 0
    label 'frame:
    while seen < want.length() and not tf.t.common.failed() {
        let fr = tf.read_frame()
        if fr == nil {
            break
        }
        for (i, f) in want {
            if f == nil {
                continue
            }
            let typ = reflect::type_of(f)
            if typ.kind() != reflect::FUNC or typ.num_in() != 1 or typ.num_out() != 1 or typ.out(0) != reflect::type_for<boolean>() {
                tf.t.common.fatalf("expected func(*SomeFrame) bool, got %T", f)
            }
            if typ.in(0) == reflect::type_of(fr) {
                let out = reflect::value_of(f).call([reflect::value_of(fr)])
                if out[0].bool() {
                    want[i] = nil
                    seen += 1
                }
                continue 'frame
            }
        }
        tf.t.common.errorf("got unexpected frame type %T", fr)
    }
    if seen < want.length() {
        for f in want {
            if f == nil {
                continue
            }
            tf.t.common.errorf("did not see expected frame: %v", reflect::type_of(f).in(0))
        }
        tf.t.common.fatalf("did not see %v expected frame types", want.length() - seen)
    }
}

struct WantHeader {
    stream_id: uint32,
    end_stream: boolean,
    header: http::Header,
}

// TestConnFramer.want_headers reads a HEADERS frame and potential CONTINUATION frames,
// and asserts that they contain the expected headers.
function (mutable tf: &TestConnFramer).want_headers(want: WantHeader) {
    tf.t.common.helper()
    let mutable hf = read_frame<&HeadersFrame>(tf.t, tf)
    {
        let got = hf.frame_header.stream_id
        let want = want.stream_id
        if got != want {
            tf.t.common.fatalf("got stream ID %v, want %v", got, want)
        }
    }
    {
        let got = hf.stream_ended()
        let want = want.end_stream
        if got != want {
            tf.t.common.fatalf("got stream ended %v, want %v", got, want)
        }
    }
    let mutable got_header = http::Header::new()
    tf.dec.set_emit_func(function(hf: hpack::HeaderField) {
        got_header[hf.name] = got_header[hf.name].appending(hf.value)
    })
    defer tf.dec.set_emit_func(nil)
    {
        let (_, err) = tf.dec.write(hf.header_block_fragment())
        if err != nil {
            tf.t.common.fatalf("decoding HEADERS frame: %v", err)
        }
    }
    let mutable headers_ended = hf.headers_ended()
    while not headers_ended {
        let mutable cf = read_frame<&ContinuationFrame>(tf.t, tf)
        if cf == nil {
            tf.t.common.fatalf("got end of frames, want CONTINUATION")
        }
        {
            let (_, err) = tf.dec.write(cf.header_block_fragment())
            if err != nil {
                tf.t.common.fatalf("decoding CONTINUATION frame: %v", err)
            }
        }
        headers_ended = cf.headers_ended()
    }
    {
        let err = tf.dec.close()
        if err != nil {
            tf.t.common.fatalf("hpack decoding error: %v", err)
        }
    }
    for (k, v) in want.header {
        if not reflect::deep_equal(v, got_header[k]) {
            tf.t.common.fatalf("got header %q = %q; want %q", k, v, got_header[k])
        }
    }
}

// TestConnFramer.decode_header supports some older server tests.
// TODO: rewrite those tests to use newer, more convenient test APIs.
function (mutable tf: &TestConnFramer).decode_header(header_block: [byte]) -> [[string; 2]] {
    let mutable pairs: [[string; 2]] = nil
    tf.dec.set_emit_func(function(hf: hpack::HeaderField) {
        if hf.name == "date" {
            return
        }
        pairs = pairs.appending([hf.name, hf.value])
    })
    defer tf.dec.set_emit_func(nil)
    {
        let (_, err) = tf.dec.write(header_block)
        if err != nil {
            tf.t.common.fatalf("hpack decoding error: %v", err)
        }
    }
    {
        let err = tf.dec.close()
        if err != nil {
            tf.t.common.fatalf("hpack decoding error: %v", err)
        }
    }
    return pairs
}

struct WantData {
    stream_id: uint32,
    end_stream: boolean,
    size: integer,
    data: [byte],
    multiple: boolean,
}

// TestConnFramer.want_data reads zero or more DATA frames, and asserts that they match the expectation.
function (mutable tf: &TestConnFramer).want_data(mutable want: WantData) {
    tf.t.common.helper()
    let mutable got_size = 0
    let mutable got_end_stream = false
    if want.data != nil {
        want.size = want.data.length()
    }
    let mutable got_data: [byte] = nil
    loop {
        let fr = tf.read_frame()
        if fr == nil {
            break
        }
        let (mutable data, ok) = try_as<&DataFrame>(fr)
        if not ok {
            tf.t.common.fatalf("got frame %T, want DataFrame", fr)
        }
        if want.data != nil {
            got_data = got_data.extend(data.data())
        }
        got_size += data.data().length()
        if data.stream_ended() {
            got_end_stream = true
            break
        }
        if not want.end_stream and got_size >= want.size {
            break
        }
        if not want.multiple {
            break
        }
    }
    if got_size != want.size {
        tf.t.common.fatalf("got %v bytes of DATA frames, want %v", got_size, want.size)
    }
    if got_end_stream != want.end_stream {
        tf.t.common.fatalf("after %v bytes of DATA frames, got END_STREAM=%v; want %v", got_size, got_end_stream, want.end_stream)
    }
    if want.data != nil and not bytes::equal(got_data, want.data) {
        tf.t.common.fatalf("got data %q, want %q", got_data, want.data)
    }
}

function (mutable tf: &TestConnFramer).want_rst_stream(stream_id: uint32, code: ErrCode) {
    tf.t.common.helper()
    let fr = read_frame<&RSTStreamFrame>(tf.t, tf)
    if fr.frame_header.stream_id != stream_id or fr.err_code != code {
        tf.t.common.fatalf("got %v, want RST_STREAM StreamID=%v, code=%v", summarize_frame(fr), stream_id, code)
    }
}

function (mutable tf: &TestConnFramer).want_settings(want: {SettingID: uint32}) {
    let mutable fr = read_frame<&SettingsFrame>(tf.t, tf)
    if fr.frame_header.header().flags.has(FLAG_SETTINGS_ACK) {
        tf.t.common.errorf("got SETTINGS frame with ACK set, want no ACK")
    }
    for (want_id, want_val) in want {
        let (got_val, ok) = fr.value(want_id)
        if not ok {
            tf.t.common.errorf("SETTINGS: %v is not set, want %v", want_id, want_val)
        } else if got_val != want_val {
            tf.t.common.errorf("SETTINGS: %v is %v, want %v", want_id, got_val, want_val)
        }
    }
    if tf.t.common.failed() {
        tf.t.common.fatalf("%v", fr)
    }
}

function (mutable tf: &TestConnFramer).want_settings_ack() {
    tf.t.common.helper()
    let fr = read_frame<&SettingsFrame>(tf.t, tf)
    if not fr.frame_header.header().flags.has(FLAG_SETTINGS_ACK) {
        tf.t.common.fatal("Settings Frame didn't have ACK set")
    }
}

function (mutable tf: &TestConnFramer).want_go_away(max_stream_id: uint32, code: ErrCode) {
    tf.t.common.helper()
    let fr = read_frame<&GoAwayFrame>(tf.t, tf)
    if fr.last_stream_id != max_stream_id or fr.err_code != code {
        tf.t.common.fatalf("got %v, want GOAWAY LastStreamID=%v, code=%v", summarize_frame(fr), max_stream_id, code)
    }
}

function (mutable tf: &TestConnFramer).want_window_update(stream_id: uint32, incr: uint32) {
    tf.t.common.helper()
    let wu = read_frame<&WindowUpdateFrame>(tf.t, tf)
    if wu.frame_header.stream_id != stream_id {
        tf.t.common.fatalf("WindowUpdate StreamID = %d; want %d", wu.frame_header.stream_id, stream_id)
    }
    if wu.increment != incr {
        tf.t.common.fatalf("WindowUpdate increment = %d; want %d", wu.increment, incr)
    }
}

function (mutable tf: &TestConnFramer).want_closed() {
    tf.t.common.helper()
    synctest::wait()
    let (fr, err) = tf.fr.read_frame()
    if err == nil {
        tf.t.common.fatalf("got unexpected frame (want closed connection): %v", fr)
    }
    if err == os::err_deadline_exceeded {
        tf.t.common.fatalf("connection is not closed; want it to be")
    }
}

function (mutable tf: &TestConnFramer).want_idle() {
    tf.t.common.helper()
    synctest::wait()
    let (fr, err) = tf.fr.read_frame()
    if err == nil {
        tf.t.common.fatalf("got unexpected frame (want idle connection): %v", fr)
    }
    if err != os::err_deadline_exceeded {
        tf.t.common.fatalf("got unexpected frame error (want idle connection): %v", err)
    }
}

function (mutable tf: &TestConnFramer).write_settings(settings: [Setting]...) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_settings(settings...)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_settings_ack() {
    tf.t.common.helper()
    {
        let err = tf.fr.write_settings_ack()
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_data(stream_id: uint32, end_stream: boolean, data: [byte]) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_data(stream_id, end_stream, data)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_data_padded(stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte]) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_data_padded(stream_id, end_stream, data, pad)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_headers(p: HeadersFrameParam) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_headers(p)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

// TestConnFramer.write_headers_mode writes header frames, as modified by mode:
// - noHeader: Don't write the header.
// - oneHeader: Write a single HEADERS frame.
// - splitHeader: Write a HEADERS frame and CONTINUATION frame.
function (mutable tf: &TestConnFramer).write_headers_mode(mode: HeaderType, mutable p: HeadersFrameParam) {
    tf.t.common.helper()
    when mode is {
        NO_HEADER => {
        }
        ONE_HEADER => {
            tf.write_headers(p)
        }
        SPLIT_HEADER => {
            if p.block_fragment.length() < 2 {
                panic("too small")
            }
            let cont_data = p.block_fragment[1..]
            let cont_end = p.end_headers
            p.block_fragment = p.block_fragment[..<1]
            p.end_headers = false
            tf.write_headers(p)
            tf.write_continuation(p.stream_id, cont_end, cont_data)
        }
        _ => {
            panic("bogus mode")
        }
    }
}

function (mutable tf: &TestConnFramer).write_continuation(stream_id: uint32, end_headers: boolean, header_block_fragment: [byte]) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_continuation(stream_id, end_headers, header_block_fragment)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_priority(id: uint32, p: PriorityParam) {
    {
        let err = tf.fr.write_priority(id, p)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_priority_update(id: uint32, p: string) {
    {
        let err = tf.fr.write_priority_update(id, p)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_rst_stream(stream_id: uint32, code: ErrCode) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_rst_stream(stream_id, code)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_ping(ack: boolean, data: [byte; 8]) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_ping(ack, data)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_go_away(max_stream_id: uint32, code: ErrCode, debug_data: [byte]) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_go_away(max_stream_id, code, debug_data)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}

function (mutable tf: &TestConnFramer).write_window_update(stream_id: uint32, incr: uint32) {
    tf.t.common.helper()
    {
        let err = tf.fr.write_window_update(stream_id, incr)
        if err != nil {
            tf.t.common.fatal(err)
        }
    }
}
