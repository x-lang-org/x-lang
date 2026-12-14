// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/packet_parser.go
module quic

import "golang.org/x/net/internal/quic/quicwire"

// parse_long_header_packet parses a QUIC long header packet.
// It does not parse Version Negotiation packets.
// On input, pkt contains a long header packet (possibly followed by more packets),
// k the decryption keys for the packet, and pnumMax the largest packet number seen
// in the number space of this packet.
// parseLongHeaderPacket returns the parsed packet with protection removed
// and its length in bytes.
// It returns an empty packet and -1 if the packet could not be parsed.
function parse_long_header_packet(mutable pkt: [byte], k: FixedKeys, pnum_max: PacketNumber) -> (LongPacket, integer) {
    let mutable p = LongPacket {}
    let mutable n: integer = 0
    if pkt.length() < 5 or not is_long_header(pkt[0]) {
        return (LongPacket {}, -1)
    }
    let mutable b = pkt
    p.ptype = get_packet_type(b)
    if p.ptype == PACKET_TYPE_INVALID {
        return (LongPacket {}, -1)
    }
    b = b[1..]
    (p.version, n) = quicwire::consume_uint32(b)
    if n < 0 {
        return (LongPacket {}, -1)
    }
    b = b[n..]
    if p.version == 0 {
        return (LongPacket {}, -1)
    }
    (p.dst_conn_id, n) = quicwire::consume_uint8_bytes(b)
    if n < 0 or p.dst_conn_id.length() > MAX_CONN_ID_LEN {
        return (LongPacket {}, -1)
    }
    b = b[n..]
    (p.src_conn_id, n) = quicwire::consume_uint8_bytes(b)
    if n < 0 or p.src_conn_id.length() > MAX_CONN_ID_LEN {
        return (LongPacket {}, -1)
    }
    b = b[n..]
    when p.ptype is {
        PACKET_TYPE_INITIAL => {
            (p.extra, n) = quicwire::consume_varint_bytes(b)
            if n < 0 {
                return (LongPacket {}, -1)
            }
            b = b[n..]
        }
        PACKET_TYPE_RETRY => {
            p.extra = b
            return (p, pkt.length())
        }
    }
    let mutable pay_len: uint64 = 0
    (pay_len, n) = quicwire::consume_varint(b)
    if n < 0 {
        return (LongPacket {}, -1)
    }
    b = b[n..]
    if b.length() as uint64 < pay_len {
        return (LongPacket {}, -1)
    }
    let pnum_off = pkt.length() - b.length()
    pkt = pkt[..<pnum_off + (pay_len as integer)]
    if k.is_set() {
        let mutable err: Error = nil
        (p.payload, p.num, err) = k.unprotect(pkt, pnum_off, pnum_max)
        if err != nil {
            return (LongPacket {}, -1)
        }
    }
    return (p, pkt.length())
}

// skip_long_header_packet returns the length of the long header packet at the start of pkt,
// or -1 if the buffer does not contain a valid packet.
function skip_long_header_packet(pkt: [byte]) -> integer {
    let mutable n = 5
    if pkt.length() <= n {
        return -1
    }
    n += 1 + (pkt[n] as integer)
    if pkt.length() <= n {
        return -1
    }
    n += 1 + (pkt[n] as integer)
    if pkt.length() <= n {
        return -1
    }
    if get_packet_type(pkt) == PACKET_TYPE_INITIAL {
        let (_, nn) = quicwire::consume_varint_bytes(pkt[n..])
        if nn < 0 {
            return -1
        }
        n += nn
    }
    let (_, nn) = quicwire::consume_varint_bytes(pkt[n..])
    if nn < 0 {
        return -1
    }
    n += nn
    if pkt.length() < n {
        return -1
    }
    return n
}

// parse1_rtt_packet parses a QUIC 1-RTT (short header) packet.
// On input, pkt contains a short header packet, k the decryption keys for the packet,
// and pnumMax the largest packet number seen in the number space of this packet.
function parse1_rtt_packet(pkt: [byte], mutable k: &UpdatingKeyPair, dst_conn_id_len: integer, pnum_max: PacketNumber) -> (ShortPacket, Error) {
    let mutable p = ShortPacket {}
    let mutable err: Error = nil
    let mutable pay: [byte] = nil
    let mutable pnum: PacketNumber = 0
    (pay, pnum, err) = k.unprotect(pkt, 1 + dst_conn_id_len, pnum_max)
    if err != nil {
        return (ShortPacket {}, err)
    }
    p.num = pnum
    p.payload = pay
    return (p, nil)
}

function consume_ack_frame(frame: [byte], f: (integer, PacketNumber, PacketNumber) -> unit) -> (PacketNumber, UnscaledAckDelay, EcnCounts, integer) {
    let mutable ack_delay: UnscaledAckDelay = 0
    let mutable ecn = EcnCounts {}
    let mutable n: integer = 0
    let mutable b = frame[1..]
    let mutable largest_ack: uint64 = 0
    (largest_ack, n) = quicwire::consume_varint(b)
    if n < 0 {
        return (0, 0, EcnCounts {}, -1)
    }
    b = b[n..]
    let mutable v: int64 = 0
    (v, n) = quicwire::consume_varint_int64(b)
    if n < 0 {
        return (0, 0, EcnCounts {}, -1)
    }
    b = b[n..]
    ack_delay = v as UnscaledAckDelay
    let mutable ack_range_count: uint64 = 0
    (ack_range_count, n) = quicwire::consume_varint(b)
    if n < 0 {
        return (0, 0, EcnCounts {}, -1)
    }
    b = b[n..]
    let mutable range_max = largest_ack as PacketNumber
    {
        let mutable i = 0 as uint64
        loop {
            let (range_len, mutable n) = quicwire::consume_varint(b)
            if n < 0 {
                return (0, 0, EcnCounts {}, -1)
            }
            b = b[n..]
            let range_min = range_max - (range_len as PacketNumber)
            if range_min < 0 or range_min > range_max {
                return (0, 0, EcnCounts {}, -1)
            }
            f(i as integer, range_min, range_max + 1)
            if i == ack_range_count {
                break
            }
            let mutable gap: uint64 = 0
            (gap, n) = quicwire::consume_varint(b)
            if n < 0 {
                return (0, 0, EcnCounts {}, -1)
            }
            b = b[n..]
            range_max = range_min - (gap as PacketNumber) - 2
            i += 1
        }
    }
    if frame[0] != FRAME_TYPE_ACK_ECN {
        return (largest_ack as PacketNumber, ack_delay, EcnCounts {}, frame.length() - b.length())
    }
    let mutable ect0_count: uint64 = 0
    (ect0_count, n) = quicwire::consume_varint(b)
    if n < 0 {
        return (0, 0, EcnCounts {}, -1)
    }
    b = b[n..]
    let mutable ect1_count: uint64 = 0
    (ect1_count, n) = quicwire::consume_varint(b)
    if n < 0 {
        return (0, 0, EcnCounts {}, -1)
    }
    b = b[n..]
    let mutable ecn_ce_count: uint64 = 0
    (ecn_ce_count, n) = quicwire::consume_varint(b)
    if n < 0 {
        return (0, 0, EcnCounts {}, -1)
    }
    b = b[n..]
    ecn.t0 = ect0_count as integer
    ecn.t1 = ect1_count as integer
    ecn.ce = ecn_ce_count as integer
    return (largest_ack as PacketNumber, ack_delay, ecn, frame.length() - b.length())
}

function consume_reset_stream_frame(b: [byte]) -> (StreamID, uint64, int64, integer) {
    let mutable code: uint64 = 0
    let mutable final_size: int64 = 0
    let mutable n: integer = 0
    n = 1
    let (id_int, mutable nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, 0, -1)
    }
    n += nn
    (code, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, 0, -1)
    }
    n += nn
    let mutable v: uint64 = 0
    (v, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, 0, -1)
    }
    n += nn
    final_size = v as int64
    return (id_int as StreamID, code, final_size, n)
}

function consume_stop_sending_frame(b: [byte]) -> (StreamID, uint64, integer) {
    let mutable code: uint64 = 0
    let mutable n: integer = 0
    n = 1
    let (id_int, mutable nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, -1)
    }
    n += nn
    (code, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, -1)
    }
    n += nn
    return (id_int as StreamID, code, n)
}

function consume_crypto_frame(b: [byte]) -> (int64, [byte], integer) {
    let mutable off: int64 = 0
    let mutable data: [byte] = nil
    let mutable n: integer = 0
    n = 1
    let (v, mutable nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, nil, -1)
    }
    off = v as int64
    n += nn
    (data, nn) = quicwire::consume_varint_bytes(b[n..])
    if nn < 0 {
        return (0, nil, -1)
    }
    n += nn
    return (off, data, n)
}

function consume_new_token_frame(b: [byte]) -> ([byte], integer) {
    let mutable n: integer = 0
    n = 1
    let (data, nn) = quicwire::consume_varint_bytes(b[n..])
    if nn < 0 {
        return (nil, -1)
    }
    if data.length() == 0 {
        return (nil, -1)
    }
    n += nn
    return (data, n)
}

function consume_stream_frame(b: [byte]) -> (StreamID, int64, boolean, [byte], integer) {
    let mutable off: int64 = 0
    let mutable fin: boolean = false
    let mutable data: [byte] = nil
    let mutable n: integer = 0
    fin = b[0] & 0x01 != 0
    n = 1
    let (id_int, mutable nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, false, nil, -1)
    }
    n += nn
    if b[0] & 0x04 != 0 {
        let (v, nn) = quicwire::consume_varint(b[n..])
        if nn < 0 {
            return (0, 0, false, nil, -1)
        }
        n += nn
        off = v as int64
    }
    if b[0] & 0x02 != 0 {
        (data, nn) = quicwire::consume_varint_bytes(b[n..])
        if nn < 0 {
            return (0, 0, false, nil, -1)
        }
        n += nn
    } else {
        data = b[n..]
        n += data.length()
    }
    if off + (data.length() as int64) >= 1 << 62 {
        return (0, 0, false, nil, -1)
    }
    return (id_int as StreamID, off, fin, data, n)
}

function consume_max_data_frame(b: [byte]) -> (int64, integer) {
    let mutable n: integer = 0
    n = 1
    let (v, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, -1)
    }
    n += nn
    return (v as int64, n)
}

function consume_max_stream_data_frame(b: [byte]) -> (StreamID, int64, integer) {
    let mutable id: StreamID = 0
    let mutable max: int64 = 0
    let mutable n: integer = 0
    n = 1
    let (mutable v, mutable nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, -1)
    }
    n += nn
    id = v as StreamID
    (v, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, -1)
    }
    n += nn
    max = v as int64
    return (id, max, n)
}

function consume_max_streams_frame(b: [byte]) -> (StreamType, int64, integer) {
    let mutable typ: StreamType = 0
    let mutable n: integer = 0
    when b[0] is {
        FRAME_TYPE_MAX_STREAMS_BIDI => {
            typ = BIDI_STREAM
        }
        FRAME_TYPE_MAX_STREAMS_UNI => {
            typ = UNI_STREAM
        }
        _ => {
            return (0, 0, -1)
        }
    }
    n = 1
    let (v, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, -1)
    }
    n += nn
    if v > MAX_STREAMS_LIMIT {
        return (0, 0, -1)
    }
    return (typ, v as int64, n)
}

function consume_stream_data_blocked_frame(b: [byte]) -> (StreamID, int64, integer) {
    let mutable id: StreamID = 0
    let mutable max: int64 = 0
    let mutable n: integer = 0
    n = 1
    let (v, mutable nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, -1)
    }
    n += nn
    id = v as StreamID
    (max, nn) = quicwire::consume_varint_int64(b[n..])
    if nn < 0 {
        return (0, 0, -1)
    }
    n += nn
    return (id, max, n)
}

function consume_data_blocked_frame(b: [byte]) -> (int64, integer) {
    let mutable max: int64 = 0
    let mutable n: integer = 0
    n = 1
    let mutable nn: integer = 0
    (max, nn) = quicwire::consume_varint_int64(b[n..])
    if nn < 0 {
        return (0, -1)
    }
    n += nn
    return (max, n)
}

function consume_streams_blocked_frame(b: [byte]) -> (StreamType, int64, integer) {
    let mutable typ: StreamType = 0
    let mutable max: int64 = 0
    let mutable n: integer = 0
    if b[0] == FRAME_TYPE_STREAMS_BLOCKED_BIDI {
        typ = BIDI_STREAM
    } else {
        typ = UNI_STREAM
    }
    n = 1
    let mutable nn: integer = 0
    (max, nn) = quicwire::consume_varint_int64(b[n..])
    if nn < 0 {
        return (0, 0, -1)
    }
    n += nn
    return (typ, max, n)
}

function consume_new_connection_id_frame(b: [byte]) -> (int64, int64, [byte], StatelessResetToken, integer) {
    let mutable seq: int64 = 0
    let mutable retire: int64 = 0
    let mutable conn_id: [byte] = nil
    let reset_token: StatelessResetToken = StatelessResetToken::zero()
    let mutable n: integer = 0
    n = 1
    let mutable nn: integer = 0
    (seq, nn) = quicwire::consume_varint_int64(b[n..])
    if nn < 0 {
        return (0, 0, nil, StatelessResetToken::zero(), -1)
    }
    n += nn
    (retire, nn) = quicwire::consume_varint_int64(b[n..])
    if nn < 0 {
        return (0, 0, nil, StatelessResetToken::zero(), -1)
    }
    n += nn
    if seq < retire {
        return (0, 0, nil, StatelessResetToken::zero(), -1)
    }
    (conn_id, nn) = quicwire::consume_varint_bytes(b[n..])
    if nn < 0 {
        return (0, 0, nil, StatelessResetToken::zero(), -1)
    }
    if conn_id.length() < 1 or conn_id.length() > 20 {
        return (0, 0, nil, StatelessResetToken::zero(), -1)
    }
    n += nn
    if b[n..].length() < reset_token.length() {
        return (0, 0, nil, StatelessResetToken::zero(), -1)
    }
    reset_token[..].copy_from(b[n..])
    n += reset_token.length()
    return (seq, retire, conn_id, reset_token, n)
}

function consume_retire_connection_id_frame(b: [byte]) -> (int64, integer) {
    let mutable seq: int64 = 0
    let mutable n: integer = 0
    n = 1
    let mutable nn: integer = 0
    (seq, nn) = quicwire::consume_varint_int64(b[n..])
    if nn < 0 {
        return (0, -1)
    }
    n += nn
    return (seq, n)
}

function consume_path_challenge_frame(b: [byte]) -> (PathChallengeData, integer) {
    let data: PathChallengeData = PathChallengeData::zero()
    let mutable n: integer = 0
    n = 1
    let nn = data[..].copy_from(b[n..])
    if nn != data.length() {
        return (data, -1)
    }
    n += nn
    return (data, n)
}

function consume_path_response_frame(b: [byte]) -> (PathChallengeData, integer) {
    return consume_path_challenge_frame(b)
}

function consume_connection_close_transport_frame(b: [byte]) -> (TransportError, uint64, string, integer) {
    let mutable code: TransportError = 0
    let mutable frame_type: uint64 = 0
    let mutable reason: string = ""
    let mutable n: integer = 0
    n = 1
    let mutable nn: integer = 0
    let mutable code_int: uint64 = 0
    (code_int, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, "", -1)
    }
    code = code_int as TransportError
    n += nn
    (frame_type, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, 0, "", -1)
    }
    n += nn
    let mutable reasonb: [byte] = nil
    (reasonb, nn) = quicwire::consume_varint_bytes(b[n..])
    if nn < 0 {
        return (0, 0, "", -1)
    }
    n += nn
    reason = reasonb as string
    return (code, frame_type, reason, n)
}

function consume_connection_close_application_frame(b: [byte]) -> (uint64, string, integer) {
    let mutable code: uint64 = 0
    let mutable reason: string = ""
    let mutable n: integer = 0
    n = 1
    let mutable nn: integer = 0
    (code, nn) = quicwire::consume_varint(b[n..])
    if nn < 0 {
        return (0, "", -1)
    }
    n += nn
    let mutable reasonb: [byte] = nil
    (reasonb, nn) = quicwire::consume_varint_bytes(b[n..])
    if nn < 0 {
        return (0, "", -1)
    }
    n += nn
    reason = reasonb as string
    return (code, reason, n)
}
