// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/vendor/golang.org/x/net/quic/stream.x
module quic

import context
import errors
import fmt
import io
import math
import sync
import "golang.org/x/net/internal/quic/quicwire"

// A Stream is an ordered byte stream.
// Streams may be bidirectional, read-only, or write-only.
// Methods inappropriate for a stream's direction
// (for example, [Write] to a read-only stream)
// return errors.
// It is not safe to perform concurrent reads from or writes to a stream.
// It is safe, however, to read and write at the same time.
// Reads and writes are buffered.
// It is generally not necessary to wrap a stream in a [bufio.ReadWriter]
// or otherwise apply additional buffering.
// To cancel reads or writes, use the [SetReadContext] and [SetWriteContext] methods.
export struct Stream {
    id_field: StreamID,
    conn: &Conn,
    inctx: context::Context,
    outctx: context::Context,
    ingate: Gate,
    in: Pipe,
    inwin: int64,
    insendmax: SentVal,
    inmaxbuf: int64,
    insize: int64,
    inset: Rangeset<int64>,
    inclosed: SentVal,
    inresetcode: int64,
    outgate: Gate,
    out: Pipe,
    outflushed: int64,
    outwin: int64,
    outmaxsent: int64,
    outmaxbuf: int64,
    outunsent: Rangeset<int64>,
    outacked: Rangeset<int64>,
    outopened: SentVal,
    outclosed: SentVal,
    outblocked: SentVal,
    outreset: SentVal,
    outresetcode: uint64,
    outdone: Channel<struct {}>,
    inbufmu: sync::Mutex,
    inbuf: [byte],
    inbufoff: integer,
    outbufmu: sync::Mutex,
    outbuf: [byte],
    outbufoff: integer,
    state: AtomicBits<StreamState>,
    prev: &Stream,
    next: &Stream,
}

type StreamState = uint32

// STREAM_IN_SEND_META is set when there are frames to send for the
// inbound side of the stream. For example, MAX_STREAM_DATA.
// Inbound frames are never flow-controlled.
const STREAM_IN_SEND_META: StreamState = 1

// STREAM_OUT_SEND_META is set when there are non-flow-controlled frames
// to send for the outbound side of the stream. For example, STREAM_DATA_BLOCKED.
// streamOutSendData is set when there are no non-flow-controlled outbound frames
// and the stream has data to send.
// At most one of streamOutSendMeta and streamOutSendData is set at any time.
const STREAM_OUT_SEND_META: StreamState = 2

const STREAM_OUT_SEND_DATA: StreamState = 4

// STREAM_IN_DONE and streamOutDone are set when the inbound or outbound
// sides of the stream are finished. When both are set, the stream
// can be removed from the Conn and forgotten.
const STREAM_IN_DONE: StreamState = 8

const STREAM_OUT_DONE: StreamState = 16

// STREAM_CONN_REMOVED is set when the stream has been removed from the conn.
const STREAM_CONN_REMOVED: StreamState = 32

// STREAM_QUEUE_META and streamQueueData indicate which of the streamsState
// send queues the conn is currently on.
const STREAM_QUEUE_META: StreamState = 64

const STREAM_QUEUE_DATA: StreamState = 128

type StreamQueue = integer

const NO_QUEUE: StreamQueue = 0

const META_QUEUE: StreamQueue = 1

const DATA_QUEUE: StreamQueue = 2

// STREAM_RESET_BY_CONN_CLOSE is assigned to Stream.inresetcode to indicate that a stream
// was implicitly reset when the connection closed. It's out of the range of
// possible reset codes the peer can send.
const STREAM_RESET_BY_CONN_CLOSE = math::MAX_INT64

// StreamState.want_queue returns the send queue the stream should be on.
function (s: StreamState).want_queue() -> StreamQueue {
    when {
        s & (STREAM_IN_SEND_META | STREAM_OUT_SEND_META) != 0 => {
            return META_QUEUE
        }
        s & ((STREAM_IN_DONE | STREAM_OUT_DONE) | STREAM_CONN_REMOVED) == (STREAM_IN_DONE | STREAM_OUT_DONE) => {
            return META_QUEUE
        }
        s & STREAM_OUT_SEND_DATA != 0 => {
            return DATA_QUEUE
        }
    }
    return NO_QUEUE
}

// StreamState.in_queue returns the send queue the stream is currently on.
function (s: StreamState).in_queue() -> StreamQueue {
    when {
        s & STREAM_QUEUE_META != 0 => {
            return META_QUEUE
        }
        s & STREAM_QUEUE_DATA != 0 => {
            return DATA_QUEUE
        }
    }
    return NO_QUEUE
}

// new_stream returns a new stream.
// The stream's ingate and outgate are locked.
// (We create the stream with locked gates so after the caller
// initializes the flow control window,
// unlocking outgate will set the stream writability state.)
function new_stream(c: &Conn, id: StreamID) -> &Stream {
    let mutable s = &Stream {
        conn: c,
        id_field: id,
        insize: -1,
        inresetcode: -1,
        ingate: new_locked_gate(),
        outgate: new_locked_gate(),
        inctx: context::background(),
        outctx: context::background(),
    }
    if not s.is_read_only() {
        s.outdone = Channel<struct {}>::new()
    }
    return s
}

// Stream.id returns the QUIC stream ID of s.
// As specified in RFC 9000, the two least significant bits of a stream ID
// indicate the initiator and directionality of the stream. The upper bits are
// the stream number.
export function (s: &Stream).id() -> int64 {
    return s.id_field as int64
}

// Stream.set_read_context sets the context used for reads from the stream.
// It is not safe to call SetReadContext concurrently.
export function (mutable s: &Stream).set_read_context(ctx: context::Context) {
    s.inctx = ctx
}

// Stream.set_write_context sets the context used for writes to the stream.
// The write context is also used by Close when waiting for writes to be
// received by the peer.
// It is not safe to call SetWriteContext concurrently.
export function (mutable s: &Stream).set_write_context(ctx: context::Context) {
    s.outctx = ctx
}

// Stream.is_read_only reports whether the stream is read-only
// (a unidirectional stream created by the peer).
export function (s: &Stream).is_read_only() -> boolean {
    return s.id_field.stream_type() == UNI_STREAM and s.id_field.initiator() != s.conn.side
}

// Stream.is_write_only reports whether the stream is write-only
// (a unidirectional stream created locally).
export function (s: &Stream).is_write_only() -> boolean {
    return s.id_field.stream_type() == UNI_STREAM and s.id_field.initiator() == s.conn.side
}

// Stream.read reads data from the stream.
// Read returns as soon as at least one byte of data is available.
// If the peer closes the stream cleanly, Read returns io.EOF after
// returning all data sent by the peer.
// If the peer aborts reads on the stream, Read returns
// an error wrapping StreamResetCode.
// It is not safe to call Read concurrently.
export function (mutable s: &Stream).read(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if s.is_write_only() {
        return (0, errors::new("read from write-only stream"))
    }
    let mutable fast_path = false
    s.inbufmu.lock()
    if s.inbuf.length() > s.inbufoff {
        n = b.copy_from(s.inbuf[s.inbufoff..])
        s.inbufoff += n
        fast_path = true
    }
    s.inbufmu.unlock()
    if fast_path {
        return (n, nil)
    }
    {
        let err = s.ingate.wait_and_lock(s.inctx)
        if err != nil {
            return (0, err)
        }
    }
    if s.inbufoff > 0 {
        s.in.discard_before(s.in.start + (s.inbufoff as int64))
        s.inbufmu.lock()
        s.inbufoff = 0
        s.inbuf = nil
        s.inbufmu.unlock()
    }
    let mutable bytes_read: int64 = 0
    defer function() {
        s.in_unlock()
        s.conn.handle_stream_bytes_read_off_loop(bytes_read)
    }()
    if s.inresetcode != -1 {
        if s.inresetcode == STREAM_RESET_BY_CONN_CLOSE {
            {
                let err = s.conn.final_error()
                if err != nil {
                    return (0, err)
                }
            }
        }
        return (0, fmt::errorf("stream reset by peer: %w", s.inresetcode as StreamErrorCode))
    }
    if s.inclosed.is_set() {
        return (0, errors::new("read from closed stream"))
    }
    if s.insize == s.in.start {
        return (0, io::eof)
    }
    if s.inset.length() < 1 or s.inset[0].start != 0 or s.inset[0].end <= s.in.start {
        panic("BUG: inconsistent input stream state")
    }
    {
        let size = (s.inset[0].end - s.in.start) as integer
        if size < b.length() {
            b = b[..<size]
        }
    }
    bytes_read = b.length() as int64
    let start = s.in.start
    let end = start + (b.length() as int64)
    race_acquire()
    s.in.copy(start, b)
    s.in.discard_before(end)
    if end == s.insize {
        return (b.length(), io::eof)
    }
    if s.inset.length() > 0 and s.inset[0].start <= s.in.start and s.inset[0].end > s.in.start {
        s.inbufmu.lock()
        s.inbuf = s.in.peek(s.inset[0].end - s.in.start)
        s.inbufmu.unlock()
        bytes_read += s.inbuf.length() as int64
    }
    if s.insize == -1 or s.insize > s.inwin {
        let new_window = s.in.start + (s.inbuf.length() as int64) + s.inmaxbuf
        let added_window = new_window - s.inwin
        if should_update_flow_control(s.inmaxbuf, added_window) {
            s.insendmax.set_unsent()
        }
    }
    return (b.length(), nil)
}

// Stream.read_byte reads and returns a single byte from the stream.
// It is not safe to call ReadByte concurrently.
export function (mutable s: &Stream).read_byte() -> (byte, Error) {
    let mutable fast_path = false
    s.inbufmu.lock()
    let mutable read_byte: byte = 0
    if s.inbuf.length() > s.inbufoff {
        read_byte = s.inbuf[s.inbufoff]
        s.inbufoff += 1
        fast_path = true
    }
    s.inbufmu.unlock()
    if fast_path {
        return (read_byte, nil)
    }
    let b: [byte; 1] = ([byte; 1])::zero()
    let (n, err) = s.read(b[..])
    if n > 0 {
        return (b[0], nil)
    }
    return (0, err)
}

// should_update_flow_control determines whether to send a flow control window update.
// We want to balance keeping the peer well-supplied with flow control with not sending
// many small updates.
function should_update_flow_control(max_window: int64, added_window: int64) -> boolean {
    return added_window >= max_window / 8
}

// Stream.write writes data to the stream.
// Write writes data to the stream write buffer.
// Buffered data is only sent when the buffer is sufficiently full.
// Call the Flush method to ensure buffered data is sent.
export function (mutable s: &Stream).write(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if s.is_read_only() {
        return (0, errors::new("write to read-only stream"))
    }
    let mutable fast_path = false
    s.outbufmu.lock()
    if b.length() > 0 and s.outbuf.length() - s.outbufoff >= b.length() {
        s.outbuf[s.outbufoff..].copy_from(b)
        s.outbufoff += b.length()
        fast_path = true
    }
    s.outbufmu.unlock()
    if fast_path {
        return (b.length(), nil)
    }
    let mutable can_write = s.outgate.lock()
    s.flush_fast_output_buffer()
    loop {
        if b.length() > 0 and not can_write {
            s.out_unlock()
            {
                let err = s.outgate.wait_and_lock(s.outctx)
                if err != nil {
                    return (n, err)
                }
            }
        }
        {
            let err = s.write_error_locked()
            if err != nil {
                s.out_unlock()
                return (n, err)
            }
        }
        if b.length() == 0 {
            break
        }
        let lim = s.out.start + s.outmaxbuf
        let nn = min(b.length() as int64, lim - s.out.end)
        s.out.write_at(b[..<nn], s.out.end)
        b = b[nn..]
        n += nn as integer
        // Possibly flush the output buffer.
        // We automatically flush if:
        // - We have enough data to consume the send window.
        // Sending this data may cause the peer to extend the window.
        // - We have buffered as much data as we're willing do.
        // We need to send data to clear out buffer space.
        // - We have enough data to fill a 1-RTT packet using the smallest
        // possible maximum datagram size (1200 bytes, less header byte,
        // connection ID, packet number, and AEAD overhead).
        const AUTO_FLUSH_SIZE = SMALLEST_MAX_DATAGRAM_SIZE - 1 - CONN_ID_LEN - 1 - AEAD_OVERHEAD
        let should_flush = s.out.end >= s.outwin or s.out.end >= lim or s.out.end - s.outflushed >= AUTO_FLUSH_SIZE
        if should_flush {
            s.flush_locked()
        }
        if s.out.end > s.outwin {
            s.outblocked.set()
        }
        can_write = false
    }
    {
        let lim = s.out.start + s.outmaxbuf - s.out.end - 1
        if lim > 0 {
            s.outbufmu.lock()
            s.outbuf = s.out.available_buffer()
            if s.outbuf.length() as int64 > lim {
                s.outbuf = s.outbuf[..<lim]
            }
            s.outbufmu.unlock()
        }
    }
    race_release_merge()
    s.out_unlock()
    return (n, nil)
}

// Stream.write_byte writes a single byte to the stream.
export function (mutable s: &Stream).write_byte(c: byte) -> Error {
    let mutable fast_path = false
    s.outbufmu.lock()
    if s.outbufoff < s.outbuf.length() {
        s.outbuf[s.outbufoff] = c
        s.outbufoff += 1
        fast_path = true
    }
    s.outbufmu.unlock()
    if fast_path {
        return nil
    }
    let b = ([byte; 1]) { c }
    let (_, err) = s.write(b[..])
    return err
}

function (mutable s: &Stream).flush_fast_output_buffer() {
    s.outbufmu.lock()
    defer s.outbufmu.unlock()
    if s.outbuf == nil {
        return
    }
    s.out.end += s.outbufoff as int64
    s.outbuf = nil
    s.outbufoff = 0
}

// Stream.flush flushes data written to the stream.
// It does not wait for the peer to acknowledge receipt of the data.
// Use Close to wait for the peer's acknowledgement.
export function (mutable s: &Stream).flush() -> Error {
    if s.is_read_only() {
        return errors::new("flush of read-only stream")
    }
    s.outgate.lock()
    defer s.out_unlock()
    {
        let err = s.write_error_locked()
        if err != nil {
            return err
        }
    }
    s.flush_locked()
    return nil
}

// Stream.write_error_locked returns the error (if any) which should be returned by write operations
// due to the stream being reset or closed.
function (mutable s: &Stream).write_error_locked() -> Error {
    if s.outreset.is_set() {
        if s.outresetcode == STREAM_RESET_BY_CONN_CLOSE {
            {
                let err = s.conn.final_error()
                if err != nil {
                    return err
                }
            }
        }
        return errors::new("write to reset stream")
    }
    if s.outclosed.is_set() {
        return errors::new("write to closed stream")
    }
    return nil
}

function (mutable s: &Stream).flush_locked() {
    s.flush_fast_output_buffer()
    s.outopened.set()
    if s.outflushed < s.outwin {
        s.outunsent.add(s.outflushed, min(s.outwin, s.out.end))
    }
    s.outflushed = s.out.end
}

// Stream.close closes the stream.
// Any blocked stream operations will be unblocked and return errors.
// Close flushes any data in the stream write buffer and waits for the peer to
// acknowledge receipt of the data.
// If the stream has been reset, it waits for the peer to acknowledge the reset.
// If the context expires before the peer receives the stream's data,
// Close discards the buffer and returns the context error.
export function (mutable s: &Stream).close() -> Error {
    s.close_read()
    if s.is_read_only() {
        return nil
    }
    s.close_write()
    {
        let err = s.conn.wait_on_done(s.outctx, s.outdone)
        if err != nil {
            return err
        }
    }
    s.outgate.lock()
    defer s.out_unlock()
    if s.outclosed.is_received() and s.outacked.isrange(0, s.out.end) {
        return nil
    }
    return errors::new("stream reset")
}

// Stream.close_read aborts reads on the stream.
// Any blocked reads will be unblocked and return errors.
// CloseRead notifies the peer that the stream has been closed for reading.
// It does not wait for the peer to acknowledge the closure.
// Use Close to wait for the peer's acknowledgement.
export function (mutable s: &Stream).close_read() {
    if s.is_write_only() {
        return
    }
    s.ingate.lock()
    if s.inset.isrange(0, s.insize) or s.inresetcode != -1 {
        s.inclosed.set_received()
    } else {
        s.inclosed.set()
    }
    let discarded = s.in.end - s.in.start
    s.in.discard_before(s.in.end)
    s.in_unlock()
    s.conn.handle_stream_bytes_read_off_loop(discarded)
}

// Stream.close_write aborts writes on the stream.
// Any blocked writes will be unblocked and return errors.
// CloseWrite sends any data in the stream write buffer to the peer.
// It does not wait for the peer to acknowledge receipt of the data.
// Use Close to wait for the peer's acknowledgement.
export function (mutable s: &Stream).close_write() {
    if s.is_read_only() {
        return
    }
    s.outgate.lock()
    defer s.out_unlock()
    s.outclosed.set()
    s.flush_locked()
}

// Stream.reset aborts writes on the stream and notifies the peer
// that the stream was terminated abruptly.
// Any blocked writes will be unblocked and return errors.
// Reset sends the application protocol error code, which must be
// less than 2^62, to the peer.
// It does not wait for the peer to acknowledge receipt of the error.
// Use Close to wait for the peer's acknowledgement.
// Reset does not affect reads.
// Use CloseRead to abort reads on the stream.
export function (mutable s: &Stream).reset(code: uint64) {
    const USER_CLOSED = true
    s.reset_internal(code, USER_CLOSED)
}

// Stream.reset_internal resets the send side of the stream.
// If userClosed is true, this is s.Reset.
// If userClosed is false, this is a reaction to a STOP_SENDING frame.
function (mutable s: &Stream).reset_internal(mutable code: uint64, user_closed: boolean) {
    s.outgate.lock()
    defer s.out_unlock()
    if s.is_read_only() {
        return
    }
    if user_closed {
        s.outclosed.set()
    }
    if s.outreset.is_set() {
        return
    }
    if code > quicwire::MAX_VARINT {
        code = quicwire::MAX_VARINT
    }
    s.outreset.set()
    s.outresetcode = code
    s.outbufmu.lock()
    s.outbuf = nil
    s.outbufoff = 0
    s.outbufmu.unlock()
    s.out.discard_before(s.out.end)
    s.outunsent = Rangeset<int64>::with_length(0)
    s.outblocked.clear()
}

// Stream.conn_has_closed indicates the stream's conn has closed.
function (mutable s: &Stream).conn_has_closed() {
    let local_close = s.conn.lifetime.state == CONN_STATE_CLOSING
    s.ingate.lock()
    if not s.inset.isrange(0, s.insize) and s.inresetcode == -1 {
        if local_close {
            s.inclosed.set()
        } else {
            s.inresetcode = STREAM_RESET_BY_CONN_CLOSE
        }
    }
    s.in_unlock()
    s.outgate.lock()
    if local_close {
        s.outclosed.set()
        s.outreset.set()
    } else {
        s.outresetcode = STREAM_RESET_BY_CONN_CLOSE
        s.outreset.set_received()
    }
    s.out_unlock()
}

// Stream.in_unlock unlocks s.ingate.
// It sets the gate condition if reads from s will not block.
// If s has receive-related frames to write or if both directions
// are done and the stream should be removed, it notifies the Conn.
function (mutable s: &Stream).in_unlock() {
    let state = s.in_unlock_no_queue()
    s.conn.maybe_queue_stream_for_send(s, state)
}

// Stream.in_unlock_no_queue is inUnlock,
// but reports whether s has frames to write rather than notifying the Conn.
function (mutable s: &Stream).in_unlock_no_queue() -> StreamState {
    let next_byte = s.in.start + (s.inbuf.length() as int64)
    let can_read = s.inset.contains(next_byte) or s.insize == s.in.start + (s.inbuf.length() as int64) or s.inresetcode != -1 or s.inclosed.is_set()
    defer s.ingate.unlock(can_read)
    let mutable state: StreamState = 0
    when {
        s.is_write_only() => {
            state = STREAM_IN_DONE
        }
        s.inresetcode != -1 => {
            if s.inclosed.is_set() {
                state = STREAM_IN_DONE
            }
        }
        s.in.start == s.insize => {
            if s.inclosed.is_set() {
                state = STREAM_IN_DONE
            }
        }
        s.insendmax.should_send() => {
            state = STREAM_IN_SEND_META
        }
        s.inclosed.should_send() => {
            state = STREAM_IN_SEND_META
        }
    }
    const MASK = STREAM_IN_DONE | STREAM_IN_SEND_META
    return s.state.set(state, MASK)
}

// Stream.out_unlock unlocks s.outgate.
// It sets the gate condition if writes to s will not block.
// If s has send-related frames to write or if both directions
// are done and the stream should be removed, it notifies the Conn.
function (mutable s: &Stream).out_unlock() {
    let state = s.out_unlock_no_queue()
    s.conn.maybe_queue_stream_for_send(s, state)
}

// Stream.out_unlock_no_queue is outUnlock,
// but reports whether s has frames to write rather than notifying the Conn.
function (mutable s: &Stream).out_unlock_no_queue() -> StreamState {
    let is_done = (s.outclosed.is_received() and s.outacked.isrange(0, s.out.end)) or s.outreset.is_set()
    if is_done {
        wait race {
            s.outdone.receive() => {
            }
            _ => {
                if not s.is_read_only() {
                    s.outdone.close()
                }
            }
        }
    }
    let lim = s.out.start + s.outmaxbuf
    let can_write = lim > s.out.end or s.outclosed.is_set() or s.outreset.is_set()
    defer s.outgate.unlock(can_write)
    let mutable state: StreamState = 0
    when {
        s.is_read_only() => {
            state = STREAM_OUT_DONE
        }
        s.outclosed.is_received() and s.outacked.isrange(0, s.out.end) => {
            if s.outclosed.is_set() {
                state = STREAM_OUT_DONE
            }
        }
        s.outreset.is_received() => {
            if s.outclosed.is_set() {
                state = STREAM_OUT_DONE
            }
        }
        s.outreset.should_send() => {
            state = STREAM_OUT_SEND_META
        }
        s.outreset.is_set() => {
        }
        s.outblocked.should_send() => {
            state = STREAM_OUT_SEND_META
        }
        s.outunsent.length() > 0 => {
            if s.outunsent.min() < s.outmaxsent {
                state = STREAM_OUT_SEND_META
            } else {
                state = STREAM_OUT_SEND_DATA
            }
        }
        s.outclosed.should_send() and s.out.end == s.outmaxsent => {
            state = STREAM_OUT_SEND_META
        }
        s.outopened.should_send() => {
            state = STREAM_OUT_SEND_META
        }
    }
    const MASK = STREAM_OUT_DONE | STREAM_OUT_SEND_META | STREAM_OUT_SEND_DATA
    return s.state.set(state, MASK)
}

// Stream.handle_data handles data received in a STREAM frame.
function (mutable s: &Stream).handle_data(mutable off: int64, mutable b: [byte], fin: boolean) -> Error {
    s.ingate.lock()
    defer s.in_unlock()
    let end = off + (b.length() as int64)
    {
        let err = s.check_stream_bounds(end, fin)
        if err != nil {
            return err
        }
    }
    if s.inclosed.is_set() or s.inresetcode != -1 {
        return nil
    }
    if s.insize == -1 and end > s.in.end {
        let added = end - s.in.end
        {
            let err = s.conn.handle_stream_bytes_received(added)
            if err != nil {
                return err
            }
        }
    }
    if s.inset.length() > 0 and s.inset[0].contains(off) {
        let new_off = min(end, s.inset[0].end)
        b = b[new_off - off..]
        off = new_off
    }
    s.in.write_at(b, off)
    s.inset.add(off, end)
    if fin {
        s.insize = end
        s.insendmax.clear()
    }
    return nil
}

// Stream.handle_reset handles a RESET_STREAM frame.
function (mutable s: &Stream).handle_reset(code: uint64, final_size: int64) -> Error {
    s.ingate.lock()
    defer s.in_unlock()
    const FIN = true
    {
        let err = s.check_stream_bounds(final_size, FIN)
        if err != nil {
            return err
        }
    }
    if s.inresetcode != -1 {
        return nil
    }
    if s.insize == -1 {
        let added = final_size - s.in.end
        {
            let err = s.conn.handle_stream_bytes_received(added)
            if err != nil {
                return err
            }
        }
    }
    s.conn.handle_stream_bytes_read_on_loop(final_size - s.in.start)
    s.in.discard_before(s.in.end)
    s.inresetcode = code as int64
    s.insize = final_size
    return nil
}

// Stream.check_stream_bounds validates the stream offset in a STREAM or RESET_STREAM frame.
function (s: &Stream).check_stream_bounds(end: int64, fin: boolean) -> Error {
    if end > s.inwin {
        return LocalTransportError { code: ERR_FLOW_CONTROL, reason: "stream flow control window exceeded" }
    }
    if s.insize != -1 and end > s.insize {
        return LocalTransportError { code: ERR_FINAL_SIZE, reason: "data received past end of stream" }
    }
    if fin and s.insize != -1 and end != s.insize {
        return LocalTransportError { code: ERR_FINAL_SIZE, reason: "final size of stream changed" }
    }
    if fin and end < s.in.end {
        return LocalTransportError { code: ERR_FINAL_SIZE, reason: "end of stream occurs before prior data" }
    }
    return nil
}

// Stream.handle_stop_sending handles a STOP_SENDING frame.
function (mutable s: &Stream).handle_stop_sending(code: uint64) -> Error {
    // Peer requests that we reset this stream.
    // https://www.rfc-editor.org/rfc/rfc9000#section-3.5-4
    const USER_RESET = false
    s.reset_internal(code, USER_RESET)
    return nil
}

// Stream.handle_max_stream_data handles an update received in a MAX_STREAM_DATA frame.
function (mutable s: &Stream).handle_max_stream_data(max_stream_data: int64) -> Error {
    s.outgate.lock()
    defer s.out_unlock()
    if max_stream_data <= s.outwin {
        return nil
    }
    if s.outflushed > s.outwin {
        s.outunsent.add(s.outwin, min(max_stream_data, s.outflushed))
    }
    s.outwin = max_stream_data
    if s.out.end > s.outwin {
        s.outblocked.set_unsent()
    } else {
        s.outblocked.clear()
    }
    return nil
}

// Stream.ack_or_loss handles the fate of stream frames other than STREAM.
function (mutable s: &Stream).ack_or_loss(pnum: PacketNumber, ftype: byte, fate: PacketFate) {
    when ftype is {
        FRAME_TYPE_RESET_STREAM => {
            s.outgate.lock()
            s.outreset.ack_or_loss(pnum, fate)
            s.out_unlock()
        }
        FRAME_TYPE_STOP_SENDING => {
            s.ingate.lock()
            s.inclosed.ack_or_loss(pnum, fate)
            s.in_unlock()
        }
        FRAME_TYPE_MAX_STREAM_DATA => {
            s.ingate.lock()
            s.insendmax.ack_latest_or_loss(pnum, fate)
            s.in_unlock()
        }
        FRAME_TYPE_STREAM_DATA_BLOCKED => {
            s.outgate.lock()
            s.outblocked.ack_latest_or_loss(pnum, fate)
            s.out_unlock()
        }
        _ => {
            panic("unhandled frame type")
        }
    }
}

// Stream.ack_or_loss_data handles the fate of a STREAM frame.
function (mutable s: &Stream).ack_or_loss_data(pnum: PacketNumber, start: int64, end: int64, fin: boolean, fate: PacketFate) {
    s.outgate.lock()
    defer s.out_unlock()
    s.outopened.ack_or_loss(pnum, fate)
    if fin {
        s.outclosed.ack_or_loss(pnum, fate)
    }
    if s.outreset.is_set() {
        return
    }
    when fate is {
        PACKET_ACKED => {
            s.outacked.add(start, end)
            s.outunsent.sub(start, end)
            if s.outacked.contains(s.out.start) {
                s.out.discard_before(s.outacked[0].end)
            }
        }
        PACKET_LOST => {
            s.outunsent.add(start, end)
            for a in s.outacked {
                s.outunsent.sub(a.start, a.end)
            }
        }
    }
}

// Stream.append_in_frames_locked appends STOP_SENDING and MAX_STREAM_DATA frames
// to the current packet.
// It returns true if no more frames need appending,
// false if not everything fit in the current packet.
function (mutable s: &Stream).append_in_frames_locked(mutable w: &PacketWriter, pnum: PacketNumber, pto: boolean) -> boolean {
    if s.inclosed.should_send_pto(pto) {
        let code = 0 as uint64
        if not w.append_stop_sending_frame(s.id_field, code) {
            return false
        }
        s.inclosed.set_sent(pnum)
    }
    if s.insendmax.should_send_pto(pto) {
        let max_stream_data = s.in.start + s.inmaxbuf
        if not w.append_max_stream_data_frame(s.id_field, max_stream_data) {
            return false
        }
        s.inwin = max_stream_data
        s.insendmax.set_sent(pnum)
    }
    return true
}

// Stream.append_out_frames_locked appends RESET_STREAM, STREAM_DATA_BLOCKED, and STREAM frames
// to the current packet.
// It returns true if no more frames need appending,
// false if not everything fit in the current packet.
function (mutable s: &Stream).append_out_frames_locked(mutable w: &PacketWriter, pnum: PacketNumber, pto: boolean) -> boolean {
    if s.outreset.is_set() {
        if s.outreset.should_send_pto(pto) {
            if not w.append_reset_stream_frame(s.id_field, s.outresetcode, s.outmaxsent) {
                return false
            }
            s.outreset.set_sent(pnum)
            s.frame_opens_stream(pnum)
        }
        return true
    }
    if s.outblocked.should_send_pto(pto) {
        if not w.append_stream_data_blocked_frame(s.id_field, s.outwin) {
            return false
        }
        s.outblocked.set_sent(pnum)
        s.frame_opens_stream(pnum)
    }
    loop {
        let (off, mutable size) = data_to_send(min(s.out.start, s.outwin), min(s.outflushed, s.outwin), s.outunsent, s.outacked, pto)
        {
            let mutable end = off + size
            if end > s.outmaxsent {
                end = min(end, s.outmaxsent + s.conn.streams.outflow.avail())
                end = max(end, off)
                size = end - off
            }
        }
        let fin = s.outclosed.is_set() and off + size == s.out.end
        let should_send = size > 0 or s.outopened.should_send_pto(pto) or (fin and s.outclosed.should_send_pto(pto))
        if not should_send {
            return true
        }
        let (b, added) = w.append_stream_frame(s.id_field, off, size as integer, fin)
        if not added {
            return false
        }
        s.out.copy(off, b)
        let end = off + (b.length() as int64)
        if end > s.outmaxsent {
            s.conn.streams.outflow.consume(end - s.outmaxsent)
            s.outmaxsent = end
        }
        s.outunsent.sub(off, end)
        s.frame_opens_stream(pnum)
        if fin {
            s.outclosed.set_sent(pnum)
        }
        if pto {
            return true
        }
        if b.length() as int64 < size {
            return false
        }
    }
}

// Stream.frame_opens_stream records that we're sending a frame that will open the stream.
// If we don't have an acknowledgement from the peer for a previous frame opening the stream,
// record this packet as being the latest one to open it.
function (mutable s: &Stream).frame_opens_stream(pnum: PacketNumber) {
    if not s.outopened.is_received() {
        s.outopened.set_sent(pnum)
    }
}

// data_to_send returns the next range of data to send in a STREAM or CRYPTO_STREAM.
function data_to_send(start: int64, end: int64, outunsent: Rangeset<int64>, outacked: Rangeset<int64>, pto: boolean) -> (int64, int64) {
    when {
        pto => {
            for r in outacked {
                if r.start > start {
                    return (start, r.start - start)
                }
            }
            return (start, end - start)
        }
        outunsent.num_ranges() > 0 => {
            return (outunsent.min(), outunsent[0].size())
        }
        _ => {
            return (end, 0)
        }
    }
}
