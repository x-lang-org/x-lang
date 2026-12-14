// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/packet_writer.go
module quic

import encoding.binary
import "golang.org/x/net/internal/quic/quicwire"

// A packetWriter constructs QUIC datagrams.
// A datagram consists of one or more packets.
// A packet consists of a header followed by one or more frames.
// Packets are written in three steps:
// - startProtectedLongHeaderPacket or start1RTT packet prepare the packet;
// - append*Frame appends frames to the payload; and
// - finishProtectedLongHeaderPacket or finish1RTT finalize the packet.
// The start functions are efficient, so we can start speculatively
// writing a packet before we know whether we have any frames to
// put in it. The finish functions will abandon the packet if the
// payload contains no data.
struct PacketWriter {
    dgram_lim: integer,
    pkt_lim: integer,
    pkt_off: integer,
    pay_off: integer,
    b: [byte],
    sent: &SentPacket,
}

// PacketWriter.reset prepares to write a datagram of at most lim bytes.
function (mutable w: &PacketWriter).reset(lim: integer) {
    if w.b.capacity() < lim {
        w.b = ([byte])::with_capacity(lim)
    }
    w.dgram_lim = lim
    w.b = w.b[..<0]
}

// PacketWriter.datagram returns the current datagram.
function (w: &PacketWriter).datagram() -> [byte] {
    return w.b
}

// PacketWriter.packet_len returns the size of the current packet.
function (w: &PacketWriter).packet_len() -> integer {
    return w.b[w.pkt_off..].length() + AEAD_OVERHEAD
}

// PacketWriter.payload returns the payload of the current packet.
function (w: &PacketWriter).payload() -> [byte] {
    return w.b[w.pay_off..]
}

function (mutable w: &PacketWriter).abandon_packet() {
    w.b = w.b[..<w.pay_off]
    w.sent.reset()
}

// PacketWriter.start_protected_long_header_packet starts writing an Initial, 0-RTT, or Handshake packet.
function (mutable w: &PacketWriter).start_protected_long_header_packet(pnum_max_acked: PacketNumber, p: LongPacket) {
    if w.sent == nil {
        w.sent = new_sent_packet()
    }
    w.pkt_off = w.b.length()
    let mutable hdr_size = 1
    hdr_size += 4
    hdr_size += 1 + p.dst_conn_id.length()
    hdr_size += 1 + p.src_conn_id.length()
    when p.ptype is {
        PACKET_TYPE_INITIAL => {
            hdr_size += quicwire::size_varint(p.extra.length() as uint64) + p.extra.length()
        }
    }
    hdr_size += 2
    let pnum_off = w.b.length() + hdr_size
    hdr_size += packet_number_length(p.num, pnum_max_acked)
    let pay_off = w.b.length() + hdr_size
    if pnum_off + 4 + HEADER_PROTECTION_SAMPLE_SIZE + AEAD_OVERHEAD >= w.dgram_lim {
        w.pay_off = w.b.length()
        w.pkt_lim = w.b.length()
        return
    }
    w.pay_off = pay_off
    w.pkt_lim = w.dgram_lim - AEAD_OVERHEAD
    {
        let lim = pnum_off + 16383 - AEAD_OVERHEAD
        if lim < w.pkt_lim {
            w.pkt_lim = lim
        }
    }
    w.b = w.b[..<pay_off]
}

// PacketWriter.finish_protected_long_header_packet finishes writing an Initial, 0-RTT, or Handshake packet,
// canceling the packet if it contains no payload.
// It returns a sentPacket describing the packet, or nil if no packet was written.
function (mutable w: &PacketWriter).finish_protected_long_header_packet(pnum_max_acked: PacketNumber, k: FixedKeys, p: LongPacket) -> &SentPacket {
    if w.b.length() == w.pay_off {
        w.b = w.b[..<w.pkt_off]
        return nil
    }
    let pnum_len = packet_number_length(p.num, pnum_max_acked)
    let plen = w.pad_packet_length(pnum_len)
    let mutable hdr = w.b[..<w.pkt_off]
    let mutable type_bits: byte = 0
    when p.ptype is {
        PACKET_TYPE_INITIAL => {
            type_bits = LONG_PACKET_TYPE_INITIAL
        }
        PACKET_TYPE0_RTT => {
            type_bits = LONG_PACKET_TYPE0_RTT
        }
        PACKET_TYPE_HANDSHAKE => {
            type_bits = LONG_PACKET_TYPE_HANDSHAKE
        }
        PACKET_TYPE_RETRY => {
            type_bits = LONG_PACKET_TYPE_RETRY
        }
    }
    hdr = hdr.appending(HEADER_FORM_LONG | FIXED_BIT | type_bits | ((pnum_len - 1) as byte))
    hdr = binary::big_endian.append_uint32(hdr, p.version)
    hdr = quicwire::append_uint8_bytes(hdr, p.dst_conn_id)
    hdr = quicwire::append_uint8_bytes(hdr, p.src_conn_id)
    when p.ptype is {
        PACKET_TYPE_INITIAL => {
            hdr = quicwire::append_varint_bytes(hdr, p.extra)
        }
    }
    hdr = hdr.appending_all([0x40 | ((plen >> 8) as byte), plen as byte])
    let pnum_off = hdr.length()
    hdr = append_packet_number(hdr, p.num, pnum_max_acked)
    k.protect(hdr[w.pkt_off..], w.b[hdr.length()..], pnum_off - w.pkt_off, p.num)
    return w.finish(p.ptype, p.num)
}

// PacketWriter.start1_rtt_packet starts writing a 1-RTT (short header) packet.
function (mutable w: &PacketWriter).start1_rtt_packet(pnum: PacketNumber, pnum_max_acked: PacketNumber, dst_conn_id: [byte]) {
    if w.sent == nil {
        w.sent = new_sent_packet()
    }
    w.pkt_off = w.b.length()
    let mutable hdr_size = 1
    hdr_size += dst_conn_id.length()
    if w.b.length() + hdr_size + 4 + HEADER_PROTECTION_SAMPLE_SIZE + AEAD_OVERHEAD >= w.dgram_lim {
        w.pay_off = w.b.length()
        w.pkt_lim = w.b.length()
        return
    }
    hdr_size += packet_number_length(pnum, pnum_max_acked)
    w.pay_off = w.b.length() + hdr_size
    w.pkt_lim = w.dgram_lim - AEAD_OVERHEAD
    w.b = w.b[..<w.pay_off]
}

// PacketWriter.finish1_rtt_packet finishes writing a 1-RTT packet,
// canceling the packet if it contains no payload.
// It returns a sentPacket describing the packet, or nil if no packet was written.
function (mutable w: &PacketWriter).finish1_rtt_packet(pnum: PacketNumber, pnum_max_acked: PacketNumber, dst_conn_id: [byte], mutable k: &UpdatingKeyPair) -> &SentPacket {
    if w.b.length() == w.pay_off {
        w.b = w.b[..<w.pkt_off]
        return nil
    }
    let pnum_len = packet_number_length(pnum, pnum_max_acked)
    let mutable hdr = w.b[..<w.pkt_off]
    hdr = hdr.appending(0x40 | ((pnum_len - 1) as byte))
    hdr = hdr.extend(dst_conn_id)
    let pnum_off = hdr.length()
    hdr = append_packet_number(hdr, pnum, pnum_max_acked)
    w.pad_packet_length(pnum_len)
    k.protect(hdr[w.pkt_off..], w.b[hdr.length()..], pnum_off - w.pkt_off, pnum)
    return w.finish(PACKET_TYPE1_RTT, pnum)
}

// PacketWriter.pad_packet_length pads out the payload of the current packet to the minimum size,
// and returns the combined length of the packet number and payload (used for the Length
// field of long header packets).
function (mutable w: &PacketWriter).pad_packet_length(pnum_len: integer) -> integer {
    let mutable plen = w.b.length() - w.pay_off + pnum_len + AEAD_OVERHEAD
    while plen < 4 + HEADER_PROTECTION_SAMPLE_SIZE {
        w.b = w.b.appending(0)
        plen += 1
    }
    return plen
}

// PacketWriter.finish finishes the current packet after protection is applied.
function (mutable w: &PacketWriter).finish(ptype: PacketType, pnum: PacketNumber) -> &SentPacket {
    w.b = w.b[..<w.b.length() + AEAD_OVERHEAD]
    w.sent.size = w.b.length() - w.pkt_off
    w.sent.ptype = ptype
    w.sent.num = pnum
    let sent = w.sent
    w.sent = nil
    return sent
}

// PacketWriter.avail reports how many more bytes may be written to the current packet.
function (w: &PacketWriter).avail() -> integer {
    return w.pkt_lim - w.b.length()
}

// PacketWriter.append_padding_to appends PADDING frames until the total datagram size
// (including AEAD overhead of the current packet) is n.
function (mutable w: &PacketWriter).append_padding_to(mutable n: integer) {
    n -= AEAD_OVERHEAD
    let mutable lim = w.pkt_lim
    if n < lim {
        lim = n
    }
    if w.b.length() >= lim {
        return
    }
    while w.b.length() < lim {
        w.b = w.b.appending(FRAME_TYPE_PADDING)
    }
    w.sent.in_flight = true
}

function (mutable w: &PacketWriter).append_ping_frame() -> boolean {
    if w.b.length() >= w.pkt_lim {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_PING)
    w.sent.mark_ack_eliciting()
    return true
}

// PacketWriter.append_ack_frame appends an ACK frame to the payload.
// It includes at least the most recent range in the rangeset
// (the range with the largest packet numbers),
// followed by as many additional ranges as fit within the packet.
// We always place ACK frames at the start of packets,
// we limit the number of ack ranges retained, and
// we set a minimum packet payload size.
// As a result, appendAckFrame will rarely if ever drop ranges
// in practice.
// In the event that ranges are dropped, the impact is limited
// to the peer potentially failing to receive an acknowledgement
// for an older packet during a period of high packet loss or
// reordering. This may result in unnecessary retransmissions.
function (mutable w: &PacketWriter).append_ack_frame(seen: Rangeset<PacketNumber>, delay: UnscaledAckDelay, ecn: EcnCounts) -> boolean {
    if seen.length() == 0 {
        return false
    }
    let largest = seen.max() as uint64
    let first_range = (seen[seen.length() - 1].size() - 1) as uint64
    let mutable ecn_len: integer = 0
    let mutable ack_type = FRAME_TYPE_ACK as byte
    if ecn != EcnCounts {} {
        ecn_len = quicwire::size_varint(ecn.ce as uint64) + quicwire::size_varint(ecn.t0 as uint64) + quicwire::size_varint(ecn.t1 as uint64)
        ack_type = FRAME_TYPE_ACK_ECN
    }
    if w.avail() < 1 + quicwire::size_varint(largest) + quicwire::size_varint(delay as uint64) + 1 + quicwire::size_varint(first_range) + ecn_len {
        return false
    }
    w.b = w.b.appending(ack_type)
    w.b = quicwire::append_varint(w.b, largest)
    w.b = quicwire::append_varint(w.b, delay as uint64)
    let range_count_off = w.b.length()
    w.b = w.b.appending(0)
    w.b = quicwire::append_varint(w.b, first_range)
    let mutable range_count = 0 as byte
    {
        let mutable i = seen.length() - 2
        while i >= 0 {
            let gap = (seen[i + 1].start - seen[i].end - 1) as uint64
            let size = (seen[i].size() - 1) as uint64
            if w.avail() < quicwire::size_varint(gap) + quicwire::size_varint(size) + ecn_len or range_count > 62 {
                break
            }
            w.b = quicwire::append_varint(w.b, gap)
            w.b = quicwire::append_varint(w.b, size)
            range_count += 1
            i -= 1
        }
    }
    w.b[range_count_off] = range_count
    if ack_type == FRAME_TYPE_ACK_ECN {
        w.b = quicwire::append_varint(w.b, ecn.t0 as uint64)
        w.b = quicwire::append_varint(w.b, ecn.t1 as uint64)
        w.b = quicwire::append_varint(w.b, ecn.ce as uint64)
    }
    w.sent.append_non_ack_eliciting_frame(ack_type)
    w.sent.append_int(seen.max() as uint64)
    return true
}

function (mutable w: &PacketWriter).append_new_token_frame(token: [byte]) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(token.length() as uint64) + token.length() {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_NEW_TOKEN)
    w.b = quicwire::append_varint_bytes(w.b, token)
    return true
}

function (mutable w: &PacketWriter).append_reset_stream_frame(id: StreamID, code: uint64, final_size: int64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(id as uint64) + quicwire::size_varint(code) + quicwire::size_varint(final_size as uint64) {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_RESET_STREAM)
    w.b = quicwire::append_varint(w.b, id as uint64)
    w.b = quicwire::append_varint(w.b, code)
    w.b = quicwire::append_varint(w.b, final_size as uint64)
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_RESET_STREAM)
    w.sent.append_int(id as uint64)
    return true
}

function (mutable w: &PacketWriter).append_stop_sending_frame(id: StreamID, code: uint64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(id as uint64) + quicwire::size_varint(code) {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_STOP_SENDING)
    w.b = quicwire::append_varint(w.b, id as uint64)
    w.b = quicwire::append_varint(w.b, code)
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_STOP_SENDING)
    w.sent.append_int(id as uint64)
    return true
}

// PacketWriter.append_crypto_frame appends a CRYPTO frame.
// It returns a [byte] into which the data should be written and whether a frame was added.
// The returned [byte] may be smaller than size if the packet cannot hold all the data.
function (mutable w: &PacketWriter).append_crypto_frame(off: int64, mutable size: integer) -> ([byte], boolean) {
    let mutable max = w.avail()
    max -= 1
    max -= quicwire::size_varint(off as uint64)
    max -= quicwire::size_varint(size as uint64)
    if max <= 0 {
        return (nil, false)
    }
    if max < size {
        size = max
    }
    w.b = w.b.appending(FRAME_TYPE_CRYPTO)
    w.b = quicwire::append_varint(w.b, off as uint64)
    w.b = quicwire::append_varint(w.b, size as uint64)
    let start = w.b.length()
    w.b = w.b[..<start + size]
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_CRYPTO)
    w.sent.append_off_and_size(off, size)
    return (w.b[start..][..<size], true)
}

// PacketWriter.append_stream_frame appends a STREAM frame.
// It returns a [byte] into which the data should be written and whether a frame was added.
// The returned [byte] may be smaller than size if the packet cannot hold all the data.
function (mutable w: &PacketWriter).append_stream_frame(id: StreamID, off: int64, mutable size: integer, fin: boolean) -> ([byte], boolean) {
    let mutable typ = (FRAME_TYPE_STREAM_BASE | STREAM_LEN_BIT) as uint8
    let mutable max = w.avail()
    max -= 1
    max -= quicwire::size_varint(id as uint64)
    if off != 0 {
        max -= quicwire::size_varint(off as uint64)
        typ |= STREAM_OFF_BIT
    }
    max -= quicwire::size_varint(size as uint64)
    if max < 0 or (max == 0 and size > 0) {
        return (nil, false)
    }
    if max < size {
        size = max
    } else if fin {
        typ |= STREAM_FIN_BIT
    }
    w.b = w.b.appending(typ)
    w.b = quicwire::append_varint(w.b, id as uint64)
    if off != 0 {
        w.b = quicwire::append_varint(w.b, off as uint64)
    }
    w.b = quicwire::append_varint(w.b, size as uint64)
    let start = w.b.length()
    w.b = w.b[..<start + size]
    w.sent.append_ack_eliciting_frame(typ & (FRAME_TYPE_STREAM_BASE | STREAM_FIN_BIT))
    w.sent.append_int(id as uint64)
    w.sent.append_off_and_size(off, size)
    return (w.b[start..][..<size], true)
}

function (mutable w: &PacketWriter).append_max_data_frame(max: int64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(max as uint64) {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_MAX_DATA)
    w.b = quicwire::append_varint(w.b, max as uint64)
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_MAX_DATA)
    return true
}

function (mutable w: &PacketWriter).append_max_stream_data_frame(id: StreamID, max: int64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(id as uint64) + quicwire::size_varint(max as uint64) {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_MAX_STREAM_DATA)
    w.b = quicwire::append_varint(w.b, id as uint64)
    w.b = quicwire::append_varint(w.b, max as uint64)
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_MAX_STREAM_DATA)
    w.sent.append_int(id as uint64)
    return true
}

function (mutable w: &PacketWriter).append_max_streams_frame(stream_type: StreamType, max: int64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(max as uint64) {
        return false
    }
    let mutable typ: byte = 0
    if stream_type == BIDI_STREAM {
        typ = FRAME_TYPE_MAX_STREAMS_BIDI
    } else {
        typ = FRAME_TYPE_MAX_STREAMS_UNI
    }
    w.b = w.b.appending(typ)
    w.b = quicwire::append_varint(w.b, max as uint64)
    w.sent.append_ack_eliciting_frame(typ)
    return true
}

function (mutable w: &PacketWriter).append_data_blocked_frame(max: int64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(max as uint64) {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_DATA_BLOCKED)
    w.b = quicwire::append_varint(w.b, max as uint64)
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_DATA_BLOCKED)
    return true
}

function (mutable w: &PacketWriter).append_stream_data_blocked_frame(id: StreamID, max: int64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(id as uint64) + quicwire::size_varint(max as uint64) {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_STREAM_DATA_BLOCKED)
    w.b = quicwire::append_varint(w.b, id as uint64)
    w.b = quicwire::append_varint(w.b, max as uint64)
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_STREAM_DATA_BLOCKED)
    w.sent.append_int(id as uint64)
    return true
}

function (mutable w: &PacketWriter).append_streams_blocked_frame(typ: StreamType, max: int64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(max as uint64) {
        return false
    }
    let mutable ftype: byte = 0
    if typ == BIDI_STREAM {
        ftype = FRAME_TYPE_STREAMS_BLOCKED_BIDI
    } else {
        ftype = FRAME_TYPE_STREAMS_BLOCKED_UNI
    }
    w.b = w.b.appending(ftype)
    w.b = quicwire::append_varint(w.b, max as uint64)
    w.sent.append_ack_eliciting_frame(ftype)
    return true
}

function (mutable w: &PacketWriter).append_new_connection_id_frame(seq: int64, retire_prior_to: int64, conn_id: [byte], token: [byte; 16]) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(seq as uint64) + quicwire::size_varint(retire_prior_to as uint64) + 1 + conn_id.length() + token.length() {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_NEW_CONNECTION_ID)
    w.b = quicwire::append_varint(w.b, seq as uint64)
    w.b = quicwire::append_varint(w.b, retire_prior_to as uint64)
    w.b = quicwire::append_uint8_bytes(w.b, conn_id)
    w.b = w.b.extend(token[..])
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_NEW_CONNECTION_ID)
    w.sent.append_int(seq as uint64)
    return true
}

function (mutable w: &PacketWriter).append_retire_connection_id_frame(seq: int64) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(seq as uint64) {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_RETIRE_CONNECTION_ID)
    w.b = quicwire::append_varint(w.b, seq as uint64)
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_RETIRE_CONNECTION_ID)
    w.sent.append_int(seq as uint64)
    return true
}

function (mutable w: &PacketWriter).append_path_challenge_frame(data: PathChallengeData) -> boolean {
    if w.avail() < 1 + 8 {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_PATH_CHALLENGE)
    w.b = w.b.extend(data[..])
    w.sent.mark_ack_eliciting()
    return true
}

function (mutable w: &PacketWriter).append_path_response_frame(data: PathChallengeData) -> boolean {
    if w.avail() < 1 + 8 {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_PATH_RESPONSE)
    w.b = w.b.extend(data[..])
    w.sent.mark_ack_eliciting()
    return true
}

// PacketWriter.append_connection_close_transport_frame appends a CONNECTION_CLOSE frame
// carrying a transport error code.
function (mutable w: &PacketWriter).append_connection_close_transport_frame(code: TransportError, frame_type: uint64, reason: string) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(code as uint64) + quicwire::size_varint(frame_type) + quicwire::size_varint(reason.length() as uint64) + reason.length() {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_CONNECTION_CLOSE_TRANSPORT)
    w.b = quicwire::append_varint(w.b, code as uint64)
    w.b = quicwire::append_varint(w.b, frame_type)
    w.b = quicwire::append_varint_bytes(w.b, reason as [byte])
    return true
}

// PacketWriter.append_connection_close_application_frame appends a CONNECTION_CLOSE frame
// carrying an application protocol error code.
function (mutable w: &PacketWriter).append_connection_close_application_frame(code: uint64, reason: string) -> boolean {
    if w.avail() < 1 + quicwire::size_varint(code) + quicwire::size_varint(reason.length() as uint64) + reason.length() {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_CONNECTION_CLOSE_APPLICATION)
    w.b = quicwire::append_varint(w.b, code)
    w.b = quicwire::append_varint_bytes(w.b, reason as [byte])
    return true
}

function (mutable w: &PacketWriter).append_handshake_done_frame() -> boolean {
    if w.avail() < 1 {
        return false
    }
    w.b = w.b.appending(FRAME_TYPE_HANDSHAKE_DONE)
    w.sent.append_ack_eliciting_frame(FRAME_TYPE_HANDSHAKE_DONE)
    return true
}
