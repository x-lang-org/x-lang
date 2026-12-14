// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/frame_debug.go
module quic

import fmt
import log.slog
import strconv
import time

// A debugFrame is a representation of the contents of a QUIC frame,
// used for debug logs and testing but not the primary serving path.
interface DebugFrame {
    function string() -> string
    private function write(w: &PacketWriter) -> boolean
    function log_value() -> slog::Value
}

function parse_debug_frame(b: [byte]) -> (DebugFrame, integer) {
    let mutable f: DebugFrame = nil
    let mutable n: integer = 0
    if b.length() == 0 {
        return (nil, -1)
    }
    when b[0] is {
        FRAME_TYPE_PADDING => {
            (f, n) = parse_debug_frame_padding(b)
        }
        FRAME_TYPE_PING => {
            (f, n) = parse_debug_frame_ping(b)
        }
        FRAME_TYPE_ACK | FRAME_TYPE_ACK_ECN => {
            (f, n) = parse_debug_frame_ack(b)
        }
        FRAME_TYPE_RESET_STREAM => {
            (f, n) = parse_debug_frame_reset_stream(b)
        }
        FRAME_TYPE_STOP_SENDING => {
            (f, n) = parse_debug_frame_stop_sending(b)
        }
        FRAME_TYPE_CRYPTO => {
            (f, n) = parse_debug_frame_crypto(b)
        }
        FRAME_TYPE_NEW_TOKEN => {
            (f, n) = parse_debug_frame_new_token(b)
        }
        FRAME_TYPE_STREAM_BASE | 0x09 | 0x0a | 0x0b | 0x0c | 0x0d | 0x0e | 0x0f => {
            (f, n) = parse_debug_frame_stream(b)
        }
        FRAME_TYPE_MAX_DATA => {
            (f, n) = parse_debug_frame_max_data(b)
        }
        FRAME_TYPE_MAX_STREAM_DATA => {
            (f, n) = parse_debug_frame_max_stream_data(b)
        }
        FRAME_TYPE_MAX_STREAMS_BIDI | FRAME_TYPE_MAX_STREAMS_UNI => {
            (f, n) = parse_debug_frame_max_streams(b)
        }
        FRAME_TYPE_DATA_BLOCKED => {
            (f, n) = parse_debug_frame_data_blocked(b)
        }
        FRAME_TYPE_STREAM_DATA_BLOCKED => {
            (f, n) = parse_debug_frame_stream_data_blocked(b)
        }
        FRAME_TYPE_STREAMS_BLOCKED_BIDI | FRAME_TYPE_STREAMS_BLOCKED_UNI => {
            (f, n) = parse_debug_frame_streams_blocked(b)
        }
        FRAME_TYPE_NEW_CONNECTION_ID => {
            (f, n) = parse_debug_frame_new_connection_id(b)
        }
        FRAME_TYPE_RETIRE_CONNECTION_ID => {
            (f, n) = parse_debug_frame_retire_connection_id(b)
        }
        FRAME_TYPE_PATH_CHALLENGE => {
            (f, n) = parse_debug_frame_path_challenge(b)
        }
        FRAME_TYPE_PATH_RESPONSE => {
            (f, n) = parse_debug_frame_path_response(b)
        }
        FRAME_TYPE_CONNECTION_CLOSE_TRANSPORT => {
            (f, n) = parse_debug_frame_connection_close_transport(b)
        }
        FRAME_TYPE_CONNECTION_CLOSE_APPLICATION => {
            (f, n) = parse_debug_frame_connection_close_application(b)
        }
        FRAME_TYPE_HANDSHAKE_DONE => {
            (f, n) = parse_debug_frame_handshake_done(b)
        }
        _ => {
            return (nil, -1)
        }
    }
    return (f, n)
}

// DebugFramePadding is a sequence of PADDING frames.
struct DebugFramePadding {
    size: integer,
    to: integer,
}

function parse_debug_frame_padding(b: [byte]) -> (DebugFramePadding, integer) {
    let mutable f = DebugFramePadding {}
    let mutable n: integer = 0
    while n < b.length() and b[n] == FRAME_TYPE_PADDING {
        n += 1
    }
    f.size = n
    return (f, n)
}

export function (f: DebugFramePadding).string() -> string {
    return fmt::sprintf("PADDING*%v", f.size)
}

function (f: DebugFramePadding).write(mutable w: &PacketWriter) -> boolean {
    if w.avail() == 0 {
        return false
    }
    if f.to > 0 {
        w.append_padding_to(f.to)
        return true
    }
    {
        let mutable i = 0
        while i < f.size and w.avail() > 0 {
            w.b = w.b.appending(FRAME_TYPE_PADDING)
            i += 1
        }
    }
    return true
}

export function (f: DebugFramePadding).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "padding"), slog::int_val("length", f.size))
}

// DebugFramePing is a PING frame.
struct DebugFramePing {}

function parse_debug_frame_ping(b: [byte]) -> (DebugFramePing, integer) {
    let f = DebugFramePing {}
    return (f, 1)
}

export function (f: DebugFramePing).string() -> string {
    return "PING"
}

function (f: DebugFramePing).write(mutable w: &PacketWriter) -> boolean {
    return w.append_ping_frame()
}

export function (f: DebugFramePing).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "ping"))
}

// DebugFrameAck is an ACK frame.
struct DebugFrameAck {
    ack_delay: UnscaledAckDelay,
    ranges: [I64range<PacketNumber>],
    ecn: EcnCounts,
}

function parse_debug_frame_ack(b: [byte]) -> (DebugFrameAck, integer) {
    let mutable f = DebugFrameAck {}
    let mutable n: integer = 0
    f.ranges = nil
    (_, f.ack_delay, f.ecn, n) = consume_ack_frame(b, function(_: integer, start: PacketNumber, end: PacketNumber) {
        f.ranges = f.ranges.appending(I64range<PacketNumber> { start: start, end: end })
    })
    {
        let mutable i = 0
        while i < f.ranges.length() / 2 {
            let j = f.ranges.length() - 1
            (f.ranges[i], f.ranges[j]) = (f.ranges[j], f.ranges[i])
            i += 1
        }
    }
    return (f, n)
}

export function (f: DebugFrameAck).string() -> string {
    let mutable s = fmt::sprintf("ACK Delay=%v", f.ack_delay)
    for r in f.ranges {
        s += fmt::sprintf(" [%v,%v)", r.start, r.end)
    }
    if f.ecn != EcnCounts {} {
        s += fmt::sprintf(" ECN=[%d,%d,%d]", f.ecn.t0, f.ecn.t1, f.ecn.ce)
    }
    return s
}

function (f: DebugFrameAck).write(mutable w: &PacketWriter) -> boolean {
    return w.append_ack_frame(f.ranges as Rangeset<PacketNumber>, f.ack_delay, f.ecn)
}

export function (f: DebugFrameAck).log_value() -> slog::Value {
    return slog::string_value("error: debugFrameAck should not appear as a slog Value")
}

// DebugFrameScaledAck is an ACK frame with scaled ACK Delay.
// This type is used in qlog events, which need access to the delay as a duration.
struct DebugFrameScaledAck {
    ack_delay: time::Duration,
    ranges: [I64range<PacketNumber>],
}

export function (f: DebugFrameScaledAck).log_value() -> slog::Value {
    let mutable ack_delay = slog::Attr {}
    if f.ack_delay >= 0 {
        ack_delay = slog::duration("ack_delay", f.ack_delay)
    }
    return slog::group_value(slog::string_val("frame_type", "ack"), slog::any_val("acked_ranges", f.ranges as DebugAckRanges), ack_delay)
}

type DebugAckRanges = [I64range<PacketNumber>]

// DebugAckRanges.append_json appends a JSON encoding of the ack ranges to b, and returns it.
// This is different than the standard json.Marshaler, but more efficient.
// Since we only use this in cooperation with the qlog package,
// encoding/json compatibility is irrelevant.
export function (r: DebugAckRanges).append_json(mutable b: [byte]) -> [byte] {
    b = b.appending('[')
    for (i, ar) in r {
        let start = ar.start
        let end = ar.end - 1
        if i != 0 {
            b = b.appending(',')
        }
        b = b.appending('[')
        b = strconv::append_int(b, start as int64, 10)
        if start != end {
            b = b.appending(',')
            b = strconv::append_int(b, end as int64, 10)
        }
        b = b.appending(']')
    }
    b = b.appending(']')
    return b
}

export function (r: DebugAckRanges).string() -> string {
    return r.append_json(nil) as string
}

// DebugFrameResetStream is a RESET_STREAM frame.
struct DebugFrameResetStream {
    id: StreamID,
    code: uint64,
    final_size: int64,
}

function parse_debug_frame_reset_stream(b: [byte]) -> (DebugFrameResetStream, integer) {
    let mutable f = DebugFrameResetStream {}
    let mutable n: integer = 0
    (f.id, f.code, f.final_size, n) = consume_reset_stream_frame(b)
    return (f, n)
}

export function (f: DebugFrameResetStream).string() -> string {
    return fmt::sprintf("RESET_STREAM ID=%v Code=%v FinalSize=%v", f.id, f.code, f.final_size)
}

function (f: DebugFrameResetStream).write(mutable w: &PacketWriter) -> boolean {
    return w.append_reset_stream_frame(f.id, f.code, f.final_size)
}

export function (f: DebugFrameResetStream).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "reset_stream"), slog::uint64_val("stream_id", f.id as uint64), slog::uint64_val("final_size", f.final_size as uint64))
}

// DebugFrameStopSending is a STOP_SENDING frame.
struct DebugFrameStopSending {
    id: StreamID,
    code: uint64,
}

function parse_debug_frame_stop_sending(b: [byte]) -> (DebugFrameStopSending, integer) {
    let mutable f = DebugFrameStopSending {}
    let mutable n: integer = 0
    (f.id, f.code, n) = consume_stop_sending_frame(b)
    return (f, n)
}

export function (f: DebugFrameStopSending).string() -> string {
    return fmt::sprintf("STOP_SENDING ID=%v Code=%v", f.id, f.code)
}

function (f: DebugFrameStopSending).write(mutable w: &PacketWriter) -> boolean {
    return w.append_stop_sending_frame(f.id, f.code)
}

export function (f: DebugFrameStopSending).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "stop_sending"), slog::uint64_val("stream_id", f.id as uint64), slog::uint64_val("error_code", f.code as uint64))
}

// DebugFrameCrypto is a CRYPTO frame.
struct DebugFrameCrypto {
    off: int64,
    data: [byte],
}

function parse_debug_frame_crypto(b: [byte]) -> (DebugFrameCrypto, integer) {
    let mutable f = DebugFrameCrypto {}
    let mutable n: integer = 0
    (f.off, f.data, n) = consume_crypto_frame(b)
    return (f, n)
}

export function (f: DebugFrameCrypto).string() -> string {
    return fmt::sprintf("CRYPTO Offset=%v Length=%v", f.off, f.data.length())
}

function (f: DebugFrameCrypto).write(mutable w: &PacketWriter) -> boolean {
    let (b, added) = w.append_crypto_frame(f.off, f.data.length())
    b.copy_from(f.data)
    return added
}

export function (f: DebugFrameCrypto).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "crypto"), slog::int64_val("offset", f.off), slog::int_val("length", f.data.length()))
}

// DebugFrameNewToken is a NEW_TOKEN frame.
struct DebugFrameNewToken {
    token: [byte],
}

function parse_debug_frame_new_token(b: [byte]) -> (DebugFrameNewToken, integer) {
    let mutable f = DebugFrameNewToken {}
    let mutable n: integer = 0
    (f.token, n) = consume_new_token_frame(b)
    return (f, n)
}

export function (f: DebugFrameNewToken).string() -> string {
    return fmt::sprintf("NEW_TOKEN Token=%x", f.token)
}

function (f: DebugFrameNewToken).write(mutable w: &PacketWriter) -> boolean {
    return w.append_new_token_frame(f.token)
}

export function (f: DebugFrameNewToken).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "new_token"), slog_hexstring("token", f.token))
}

// DebugFrameStream is a STREAM frame.
struct DebugFrameStream {
    id: StreamID,
    fin: boolean,
    off: int64,
    data: [byte],
}

function parse_debug_frame_stream(b: [byte]) -> (DebugFrameStream, integer) {
    let mutable f = DebugFrameStream {}
    let mutable n: integer = 0
    (f.id, f.off, f.fin, f.data, n) = consume_stream_frame(b)
    return (f, n)
}

export function (f: DebugFrameStream).string() -> string {
    let mutable fin = ""
    if f.fin {
        fin = " FIN"
    }
    return fmt::sprintf("STREAM ID=%v%v Offset=%v Length=%v", f.id, fin, f.off, f.data.length())
}

function (f: DebugFrameStream).write(mutable w: &PacketWriter) -> boolean {
    let (b, added) = w.append_stream_frame(f.id, f.off, f.data.length(), f.fin)
    b.copy_from(f.data)
    return added
}

export function (f: DebugFrameStream).log_value() -> slog::Value {
    let mutable fin = slog::Attr {}
    if f.fin {
        fin = slog::bool_val("fin", true)
    }
    return slog::group_value(slog::string_val("frame_type", "stream"), slog::uint64_val("stream_id", f.id as uint64), slog::int64_val("offset", f.off), slog::int_val("length", f.data.length()), fin)
}

// DebugFrameMaxData is a MAX_DATA frame.
struct DebugFrameMaxData {
    max: int64,
}

function parse_debug_frame_max_data(b: [byte]) -> (DebugFrameMaxData, integer) {
    let mutable f = DebugFrameMaxData {}
    let mutable n: integer = 0
    (f.max, n) = consume_max_data_frame(b)
    return (f, n)
}

export function (f: DebugFrameMaxData).string() -> string {
    return fmt::sprintf("MAX_DATA Max=%v", f.max)
}

function (f: DebugFrameMaxData).write(mutable w: &PacketWriter) -> boolean {
    return w.append_max_data_frame(f.max)
}

export function (f: DebugFrameMaxData).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "max_data"), slog::int64_val("maximum", f.max))
}

// DebugFrameMaxStreamData is a MAX_STREAM_DATA frame.
struct DebugFrameMaxStreamData {
    id: StreamID,
    max: int64,
}

function parse_debug_frame_max_stream_data(b: [byte]) -> (DebugFrameMaxStreamData, integer) {
    let mutable f = DebugFrameMaxStreamData {}
    let mutable n: integer = 0
    (f.id, f.max, n) = consume_max_stream_data_frame(b)
    return (f, n)
}

export function (f: DebugFrameMaxStreamData).string() -> string {
    return fmt::sprintf("MAX_STREAM_DATA ID=%v Max=%v", f.id, f.max)
}

function (f: DebugFrameMaxStreamData).write(mutable w: &PacketWriter) -> boolean {
    return w.append_max_stream_data_frame(f.id, f.max)
}

export function (f: DebugFrameMaxStreamData).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "max_stream_data"), slog::uint64_val("stream_id", f.id as uint64), slog::int64_val("maximum", f.max))
}

// DebugFrameMaxStreams is a MAX_STREAMS frame.
struct DebugFrameMaxStreams {
    stream_type: StreamType,
    max: int64,
}

function parse_debug_frame_max_streams(b: [byte]) -> (DebugFrameMaxStreams, integer) {
    let mutable f = DebugFrameMaxStreams {}
    let mutable n: integer = 0
    (f.stream_type, f.max, n) = consume_max_streams_frame(b)
    return (f, n)
}

export function (f: DebugFrameMaxStreams).string() -> string {
    return fmt::sprintf("MAX_STREAMS Type=%v Max=%v", f.stream_type, f.max)
}

function (f: DebugFrameMaxStreams).write(mutable w: &PacketWriter) -> boolean {
    return w.append_max_streams_frame(f.stream_type, f.max)
}

export function (f: DebugFrameMaxStreams).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "max_streams"), slog::string_val("stream_type", f.stream_type.qlog_string()), slog::int64_val("maximum", f.max))
}

// DebugFrameDataBlocked is a DATA_BLOCKED frame.
struct DebugFrameDataBlocked {
    max: int64,
}

function parse_debug_frame_data_blocked(b: [byte]) -> (DebugFrameDataBlocked, integer) {
    let mutable f = DebugFrameDataBlocked {}
    let mutable n: integer = 0
    (f.max, n) = consume_data_blocked_frame(b)
    return (f, n)
}

export function (f: DebugFrameDataBlocked).string() -> string {
    return fmt::sprintf("DATA_BLOCKED Max=%v", f.max)
}

function (f: DebugFrameDataBlocked).write(mutable w: &PacketWriter) -> boolean {
    return w.append_data_blocked_frame(f.max)
}

export function (f: DebugFrameDataBlocked).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "data_blocked"), slog::int64_val("limit", f.max))
}

// DebugFrameStreamDataBlocked is a STREAM_DATA_BLOCKED frame.
struct DebugFrameStreamDataBlocked {
    id: StreamID,
    max: int64,
}

function parse_debug_frame_stream_data_blocked(b: [byte]) -> (DebugFrameStreamDataBlocked, integer) {
    let mutable f = DebugFrameStreamDataBlocked {}
    let mutable n: integer = 0
    (f.id, f.max, n) = consume_stream_data_blocked_frame(b)
    return (f, n)
}

export function (f: DebugFrameStreamDataBlocked).string() -> string {
    return fmt::sprintf("STREAM_DATA_BLOCKED ID=%v Max=%v", f.id, f.max)
}

function (f: DebugFrameStreamDataBlocked).write(mutable w: &PacketWriter) -> boolean {
    return w.append_stream_data_blocked_frame(f.id, f.max)
}

export function (f: DebugFrameStreamDataBlocked).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "stream_data_blocked"), slog::uint64_val("stream_id", f.id as uint64), slog::int64_val("limit", f.max))
}

// DebugFrameStreamsBlocked is a STREAMS_BLOCKED frame.
struct DebugFrameStreamsBlocked {
    stream_type: StreamType,
    max: int64,
}

function parse_debug_frame_streams_blocked(b: [byte]) -> (DebugFrameStreamsBlocked, integer) {
    let mutable f = DebugFrameStreamsBlocked {}
    let mutable n: integer = 0
    (f.stream_type, f.max, n) = consume_streams_blocked_frame(b)
    return (f, n)
}

export function (f: DebugFrameStreamsBlocked).string() -> string {
    return fmt::sprintf("STREAMS_BLOCKED Type=%v Max=%v", f.stream_type, f.max)
}

function (f: DebugFrameStreamsBlocked).write(mutable w: &PacketWriter) -> boolean {
    return w.append_streams_blocked_frame(f.stream_type, f.max)
}

export function (f: DebugFrameStreamsBlocked).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "streams_blocked"), slog::string_val("stream_type", f.stream_type.qlog_string()), slog::int64_val("limit", f.max))
}

// DebugFrameNewConnectionID is a NEW_CONNECTION_ID frame.
struct DebugFrameNewConnectionID {
    seq: int64,
    retire_prior_to: int64,
    conn_id: [byte],
    token: StatelessResetToken,
}

function parse_debug_frame_new_connection_id(b: [byte]) -> (DebugFrameNewConnectionID, integer) {
    let mutable f = DebugFrameNewConnectionID {}
    let mutable n: integer = 0
    (f.seq, f.retire_prior_to, f.conn_id, f.token, n) = consume_new_connection_id_frame(b)
    return (f, n)
}

export function (f: DebugFrameNewConnectionID).string() -> string {
    return fmt::sprintf("NEW_CONNECTION_ID Seq=%v Retire=%v ID=%x Token=%x", f.seq, f.retire_prior_to, f.conn_id, f.token[..])
}

function (f: DebugFrameNewConnectionID).write(mutable w: &PacketWriter) -> boolean {
    return w.append_new_connection_id_frame(f.seq, f.retire_prior_to, f.conn_id, f.token)
}

export function (f: DebugFrameNewConnectionID).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "new_connection_id"), slog::int64_val("sequence_number", f.seq), slog::int64_val("retire_prior_to", f.retire_prior_to), slog_hexstring("connection_id", f.conn_id), slog_hexstring("stateless_reset_token", f.token[..]))
}

// DebugFrameRetireConnectionID is a NEW_CONNECTION_ID frame.
struct DebugFrameRetireConnectionID {
    seq: int64,
}

function parse_debug_frame_retire_connection_id(b: [byte]) -> (DebugFrameRetireConnectionID, integer) {
    let mutable f = DebugFrameRetireConnectionID {}
    let mutable n: integer = 0
    (f.seq, n) = consume_retire_connection_id_frame(b)
    return (f, n)
}

export function (f: DebugFrameRetireConnectionID).string() -> string {
    return fmt::sprintf("RETIRE_CONNECTION_ID Seq=%v", f.seq)
}

function (f: DebugFrameRetireConnectionID).write(mutable w: &PacketWriter) -> boolean {
    return w.append_retire_connection_id_frame(f.seq)
}

export function (f: DebugFrameRetireConnectionID).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "retire_connection_id"), slog::int64_val("sequence_number", f.seq))
}

// DebugFramePathChallenge is a PATH_CHALLENGE frame.
struct DebugFramePathChallenge {
    data: PathChallengeData,
}

function parse_debug_frame_path_challenge(b: [byte]) -> (DebugFramePathChallenge, integer) {
    let mutable f = DebugFramePathChallenge {}
    let mutable n: integer = 0
    (f.data, n) = consume_path_challenge_frame(b)
    return (f, n)
}

export function (f: DebugFramePathChallenge).string() -> string {
    return fmt::sprintf("PATH_CHALLENGE Data=%x", f.data)
}

function (f: DebugFramePathChallenge).write(mutable w: &PacketWriter) -> boolean {
    return w.append_path_challenge_frame(f.data)
}

export function (f: DebugFramePathChallenge).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "path_challenge"), slog::string_val("data", fmt::sprintf("%x", f.data)))
}

// DebugFramePathResponse is a PATH_RESPONSE frame.
struct DebugFramePathResponse {
    data: PathChallengeData,
}

function parse_debug_frame_path_response(b: [byte]) -> (DebugFramePathResponse, integer) {
    let mutable f = DebugFramePathResponse {}
    let mutable n: integer = 0
    (f.data, n) = consume_path_response_frame(b)
    return (f, n)
}

export function (f: DebugFramePathResponse).string() -> string {
    return fmt::sprintf("PATH_RESPONSE Data=%x", f.data)
}

function (f: DebugFramePathResponse).write(mutable w: &PacketWriter) -> boolean {
    return w.append_path_response_frame(f.data)
}

export function (f: DebugFramePathResponse).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "path_response"), slog::string_val("data", fmt::sprintf("%x", f.data)))
}

// DebugFrameConnectionCloseTransport is a CONNECTION_CLOSE frame carrying a transport error.
struct DebugFrameConnectionCloseTransport {
    code: TransportError,
    frame_type: uint64,
    reason: string,
}

function parse_debug_frame_connection_close_transport(b: [byte]) -> (DebugFrameConnectionCloseTransport, integer) {
    let mutable f = DebugFrameConnectionCloseTransport {}
    let mutable n: integer = 0
    (f.code, f.frame_type, f.reason, n) = consume_connection_close_transport_frame(b)
    return (f, n)
}

export function (f: DebugFrameConnectionCloseTransport).string() -> string {
    let mutable s = fmt::sprintf("CONNECTION_CLOSE Code=%v", f.code)
    if f.frame_type != 0 {
        s += fmt::sprintf(" FrameType=%v", f.frame_type)
    }
    if f.reason != "" {
        s += fmt::sprintf(" Reason=%q", f.reason)
    }
    return s
}

function (f: DebugFrameConnectionCloseTransport).write(mutable w: &PacketWriter) -> boolean {
    return w.append_connection_close_transport_frame(f.code, f.frame_type, f.reason)
}

export function (f: DebugFrameConnectionCloseTransport).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "connection_close"), slog::string_val("error_space", "transport"), slog::uint64_val("error_code_value", f.code as uint64), slog::string_val("reason", f.reason))
}

// DebugFrameConnectionCloseApplication is a CONNECTION_CLOSE frame carrying an application error.
struct DebugFrameConnectionCloseApplication {
    code: uint64,
    reason: string,
}

function parse_debug_frame_connection_close_application(b: [byte]) -> (DebugFrameConnectionCloseApplication, integer) {
    let mutable f = DebugFrameConnectionCloseApplication {}
    let mutable n: integer = 0
    (f.code, f.reason, n) = consume_connection_close_application_frame(b)
    return (f, n)
}

export function (f: DebugFrameConnectionCloseApplication).string() -> string {
    let mutable s = fmt::sprintf("CONNECTION_CLOSE AppCode=%v", f.code)
    if f.reason != "" {
        s += fmt::sprintf(" Reason=%q", f.reason)
    }
    return s
}

function (f: DebugFrameConnectionCloseApplication).write(mutable w: &PacketWriter) -> boolean {
    return w.append_connection_close_application_frame(f.code, f.reason)
}

export function (f: DebugFrameConnectionCloseApplication).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "connection_close"), slog::string_val("error_space", "application"), slog::uint64_val("error_code_value", f.code as uint64), slog::string_val("reason", f.reason))
}

// DebugFrameHandshakeDone is a HANDSHAKE_DONE frame.
struct DebugFrameHandshakeDone {}

function parse_debug_frame_handshake_done(b: [byte]) -> (DebugFrameHandshakeDone, integer) {
    let f = DebugFrameHandshakeDone {}
    return (f, 1)
}

export function (f: DebugFrameHandshakeDone).string() -> string {
    return "HANDSHAKE_DONE"
}

function (f: DebugFrameHandshakeDone).write(mutable w: &PacketWriter) -> boolean {
    return w.append_handshake_done_frame()
}

export function (f: DebugFrameHandshakeDone).log_value() -> slog::Value {
    return slog::group_value(slog::string_val("frame_type", "handshake_done"))
}
