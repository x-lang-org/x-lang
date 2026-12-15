// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/vendor/golang.org/x/net/quic/packet.x
module quic

import encoding.binary
import fmt
import "golang.org/x/net/internal/quic/quicwire"

// PacketType is a QUIC packet type.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-17
type PacketType = byte

const PACKET_TYPE_INVALID: PacketType = 0

const PACKET_TYPE_INITIAL: PacketType = 1

const PACKET_TYPE0_RTT: PacketType = 2

const PACKET_TYPE_HANDSHAKE: PacketType = 3

const PACKET_TYPE_RETRY: PacketType = 4

const PACKET_TYPE1_RTT: PacketType = 5

const PACKET_TYPE_VERSION_NEGOTIATION: PacketType = 6

export function (p: PacketType).string() -> string {
    when p is {
        PACKET_TYPE_INITIAL => {
            return "Initial"
        }
        PACKET_TYPE0_RTT => {
            return "0-RTT"
        }
        PACKET_TYPE_HANDSHAKE => {
            return "Handshake"
        }
        PACKET_TYPE_RETRY => {
            return "Retry"
        }
        PACKET_TYPE1_RTT => {
            return "1-RTT"
        }
    }
    return fmt::sprintf("unknown packet type %v", p as byte)
}

function (p: PacketType).qlog_string() -> string {
    when p is {
        PACKET_TYPE_INITIAL => {
            return "initial"
        }
        PACKET_TYPE0_RTT => {
            return "0RTT"
        }
        PACKET_TYPE_HANDSHAKE => {
            return "handshake"
        }
        PACKET_TYPE_RETRY => {
            return "retry"
        }
        PACKET_TYPE1_RTT => {
            return "1RTT"
        }
    }
    return "unknown"
}

const HEADER_FORM_LONG = 0x80

const HEADER_FORM_SHORT = 0x00

const FIXED_BIT = 0x40

const RESERVED_LONG_BITS = 0x0c

const RESERVED1_RTT_BITS = 0x18

const KEY_PHASE_BIT = 0x04

const LONG_PACKET_TYPE_INITIAL = 0 << 4

const LONG_PACKET_TYPE0_RTT = 1 << 4

const LONG_PACKET_TYPE_HANDSHAKE = 2 << 4

const LONG_PACKET_TYPE_RETRY = 3 << 4

const FRAME_TYPE_PADDING = 0x00

const FRAME_TYPE_PING = 0x01

const FRAME_TYPE_ACK = 0x02

const FRAME_TYPE_ACK_ECN = 0x03

const FRAME_TYPE_RESET_STREAM = 0x04

const FRAME_TYPE_STOP_SENDING = 0x05

const FRAME_TYPE_CRYPTO = 0x06

const FRAME_TYPE_NEW_TOKEN = 0x07

const FRAME_TYPE_STREAM_BASE = 0x08

const FRAME_TYPE_MAX_DATA = 0x10

const FRAME_TYPE_MAX_STREAM_DATA = 0x11

const FRAME_TYPE_MAX_STREAMS_BIDI = 0x12

const FRAME_TYPE_MAX_STREAMS_UNI = 0x13

const FRAME_TYPE_DATA_BLOCKED = 0x14

const FRAME_TYPE_STREAM_DATA_BLOCKED = 0x15

const FRAME_TYPE_STREAMS_BLOCKED_BIDI = 0x16

const FRAME_TYPE_STREAMS_BLOCKED_UNI = 0x17

const FRAME_TYPE_NEW_CONNECTION_ID = 0x18

const FRAME_TYPE_RETIRE_CONNECTION_ID = 0x19

const FRAME_TYPE_PATH_CHALLENGE = 0x1a

const FRAME_TYPE_PATH_RESPONSE = 0x1b

const FRAME_TYPE_CONNECTION_CLOSE_TRANSPORT = 0x1c

const FRAME_TYPE_CONNECTION_CLOSE_APPLICATION = 0x1d

const FRAME_TYPE_HANDSHAKE_DONE = 0x1e

const STREAM_OFF_BIT = 0x04

const STREAM_LEN_BIT = 0x02

const STREAM_FIN_BIT = 0x01

// Maximum length of a connection ID.
const MAX_CONN_ID_LEN = 20

// is_long_header returns true if b is the first byte of a long header.
function is_long_header(b: byte) -> boolean {
    return b & HEADER_FORM_LONG == HEADER_FORM_LONG
}

// get_packet_type returns the type of a packet.
function get_packet_type(b: [byte]) -> PacketType {
    if b.length() == 0 {
        return PACKET_TYPE_INVALID
    }
    if not is_long_header(b[0]) {
        if b[0] & FIXED_BIT != FIXED_BIT {
            return PACKET_TYPE_INVALID
        }
        return PACKET_TYPE1_RTT
    }
    if b.length() < 5 {
        return PACKET_TYPE_INVALID
    }
    if b[1] == 0 and b[2] == 0 and b[3] == 0 and b[4] == 0 {
        return PACKET_TYPE_VERSION_NEGOTIATION
    }
    if b[0] & FIXED_BIT != FIXED_BIT {
        return PACKET_TYPE_INVALID
    }
    when b[0] & 0x30 is {
        LONG_PACKET_TYPE_INITIAL => {
            return PACKET_TYPE_INITIAL
        }
        LONG_PACKET_TYPE0_RTT => {
            return PACKET_TYPE0_RTT
        }
        LONG_PACKET_TYPE_HANDSHAKE => {
            return PACKET_TYPE_HANDSHAKE
        }
        LONG_PACKET_TYPE_RETRY => {
            return PACKET_TYPE_RETRY
        }
    }
    return PACKET_TYPE_INVALID
}

// dst_conn_id_for_datagram returns the destination connection ID field of the
// first QUIC packet in a datagram.
function dst_conn_id_for_datagram(pkt: [byte]) -> ([byte], boolean) {
    if pkt.length() < 1 {
        return (nil, false)
    }
    let mutable n: integer = 0
    let mutable b: [byte] = nil
    if is_long_header(pkt[0]) {
        if pkt.length() < 6 {
            return (nil, false)
        }
        n = pkt[5] as integer
        b = pkt[6..]
    } else {
        n = CONN_ID_LEN
        b = pkt[1..]
    }
    if b.length() < n {
        return (nil, false)
    }
    return (b[..<n], true)
}

// parse_version_negotiation parses a Version Negotiation packet.
// The returned versions is a slice of big-endian uint32s.
// It returns (nil, nil, nil) for an invalid packet.
function parse_version_negotiation(pkt: [byte]) -> ([byte], [byte], [byte]) {
    let (p, ok) = parse_generic_long_header_packet(pkt)
    if not ok {
        return (nil, nil, nil)
    }
    if p.data.length() % 4 != 0 {
        return (nil, nil, nil)
    }
    return (p.dst_conn_id, p.src_conn_id, p.data)
}

// append_version_negotiation appends a Version Negotiation packet to pkt,
// returning the result.
function append_version_negotiation(mutable pkt: [byte], dst_conn_id: [byte], src_conn_id: [byte], versions: [uint32]...) -> [byte] {
    pkt = pkt.appending(HEADER_FORM_LONG | FIXED_BIT)
    pkt = pkt.appending_all([0, 0, 0, 0])
    pkt = quicwire::append_uint8_bytes(pkt, dst_conn_id)
    pkt = quicwire::append_uint8_bytes(pkt, src_conn_id)
    for v in versions {
        pkt = binary::big_endian.append_uint32(pkt, v)
    }
    return pkt
}

// A longPacket is a long header packet.
struct LongPacket {
    ptype: PacketType,
    version: uint32,
    num: PacketNumber,
    dst_conn_id: [byte],
    src_conn_id: [byte],
    payload: [byte],
    extra: [byte],
}

// A shortPacket is a short header (1-RTT) packet.
struct ShortPacket {
    num: PacketNumber,
    payload: [byte],
}

// A genericLongPacket is a long header packet of an arbitrary QUIC version.
// https://www.rfc-editor.org/rfc/rfc8999#section-5.1
struct GenericLongPacket {
    version: uint32,
    dst_conn_id: [byte],
    src_conn_id: [byte],
    data: [byte],
}

function parse_generic_long_header_packet(mutable b: [byte]) -> (GenericLongPacket, boolean) {
    let mutable p = GenericLongPacket {}
    if b.length() < 5 or not is_long_header(b[0]) {
        return (GenericLongPacket {}, false)
    }
    b = b[1..]
    let mutable n: integer = 0
    (p.version, n) = quicwire::consume_uint32(b)
    if n < 0 {
        return (GenericLongPacket {}, false)
    }
    b = b[n..]
    (p.dst_conn_id, n) = quicwire::consume_uint8_bytes(b)
    if n < 0 {
        return (GenericLongPacket {}, false)
    }
    b = b[n..]
    (p.src_conn_id, n) = quicwire::consume_uint8_bytes(b)
    if n < 0 {
        return (GenericLongPacket {}, false)
    }
    b = b[n..]
    p.data = b
    return (p, true)
}
