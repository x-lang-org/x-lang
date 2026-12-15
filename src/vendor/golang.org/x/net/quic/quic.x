// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/vendor/golang.org/x/net/quic/quic.x
module quic

import time

const QUIC_VERSION1 = 1

const QUIC_VERSION2 = 0x6b3343cf

// CONN_ID_LEN is the length in bytes of connection IDs chosen by this package.
// Since 1-RTT packets don't include a connection ID length field,
// we use a consistent length for all our IDs.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-5.1-6
const CONN_ID_LEN = 8

const DEFAULT_MAX_IDLE_TIMEOUT = 30 * time::SECOND

// The max_udp_payload_size transport parameter is the size of our
// network receive buffer.
// Set this to the largest UDP packet that can be sent over
// Ethernet without using jumbo frames: 1500 byte Ethernet frame,
// minus 20 byte IPv4 header and 8 byte UDP header.
// The maximum possible UDP payload is 65527 bytes. Supporting this
// without wasting memory in unused receive buffers will require some
// care. For now, just limit ourselves to the most common case.
const MAX_UDP_PAYLOAD_SIZE = 1472

const ACK_DELAY_EXPONENT = 3

const MAX_ACK_DELAY = 25 * time::MILLISECOND

// The active_conn_id_limit transport parameter is the maximum
// number of connection IDs from the peer we're willing to store.
// maxPeerActiveConnIDLimit is the maximum number of connection IDs
// we're willing to send to the peer.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-18.2-6.2.1
const ACTIVE_CONN_ID_LIMIT = 2

const MAX_PEER_ACTIVE_CONN_ID_LIMIT = 4

// Time limit for completing the handshake.
const DEFAULT_HANDSHAKE_TIMEOUT = 10 * time::SECOND

// Keep-alive ping frequency.
const DEFAULT_KEEP_ALIVE_PERIOD = 0

// Local timer granularity.
// https://www.rfc-editor.org/rfc/rfc9002.html#section-6.1.2-6
const TIMER_GRANULARITY = 1 * time::MILLISECOND

// The smallest allowed maximum datagram size.
// https://www.rfc-editor.org/rfc/rfc9000#section-14
const SMALLEST_MAX_DATAGRAM_SIZE = 1200

// Minimum size of a UDP datagram sent by a client carrying an Initial packet,
// or a server containing an ack-eliciting Initial packet.
// https://www.rfc-editor.org/rfc/rfc9000#section-14.1
const PADDED_INITIAL_DATAGRAM_SIZE = SMALLEST_MAX_DATAGRAM_SIZE

// Maximum number of streams of a given type which may be created.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-4.6-2
const MAX_STREAMS_LIMIT = 1 << 60

// Maximum number of streams we will allow the peer to create implicitly.
// A stream ID that is used out of order results in all streams of that type
// with lower-numbered IDs also being opened. To limit the amount of work we
// will do in response to a single frame, we cap the peer's stream limit to
// this value.
const IMPLICIT_STREAM_LIMIT = 100

// A connSide distinguishes between the client and server sides of a connection.
type ConnSide = int8

const CLIENT_SIDE: ConnSide = 0

const SERVER_SIDE: ConnSide = 1

export function (s: ConnSide).string() -> string {
    when s is {
        CLIENT_SIDE => {
            return "client"
        }
        SERVER_SIDE => {
            return "server"
        }
        _ => {
            return "BUG"
        }
    }
}

function (s: ConnSide).peer() -> ConnSide {
    if s == CLIENT_SIDE {
        return SERVER_SIDE
    } else {
        return CLIENT_SIDE
    }
}

// A numberSpace is the context in which a packet number applies.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-12.3-7
type NumberSpace = byte

const INITIAL_SPACE: NumberSpace = 0

const HANDSHAKE_SPACE: NumberSpace = 1

const APP_DATA_SPACE: NumberSpace = 2

const NUMBER_SPACE_COUNT: NumberSpace = 3

export function (n: NumberSpace).string() -> string {
    when n is {
        INITIAL_SPACE => {
            return "Initial"
        }
        HANDSHAKE_SPACE => {
            return "Handshake"
        }
        APP_DATA_SPACE => {
            return "AppData"
        }
        _ => {
            return "BUG"
        }
    }
}

// A streamType is the type of a stream: bidirectional or unidirectional.
type StreamType = uint8

const BIDI_STREAM: StreamType = 0

const UNI_STREAM: StreamType = 1

const STREAM_TYPE_COUNT: StreamType = 2

function (s: StreamType).qlog_string() -> string {
    when s is {
        BIDI_STREAM => {
            return "bidirectional"
        }
        UNI_STREAM => {
            return "unidirectional"
        }
        _ => {
            return "BUG"
        }
    }
}

export function (s: StreamType).string() -> string {
    when s is {
        BIDI_STREAM => {
            return "bidi"
        }
        UNI_STREAM => {
            return "uni"
        }
        _ => {
            return "BUG"
        }
    }
}

// A streamID is a QUIC stream ID.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-2.1
type StreamID = uint64

const CLIENT_INITIATED_STREAM_BIT = 0x0

const SERVER_INITIATED_STREAM_BIT = 0x1

const INITIATOR_STREAM_BIT_MASK = 0x1

const BIDI_STREAM_BIT = 0x0

const UNI_STREAM_BIT = 0x2

const DIR_STREAM_BIT_MASK = 0x2

function new_stream_id(initiator: ConnSide, typ: StreamType, num: int64) -> StreamID {
    let mutable id = (num << 2) as StreamID
    if typ == UNI_STREAM {
        id |= UNI_STREAM_BIT
    }
    if initiator == SERVER_SIDE {
        id |= SERVER_INITIATED_STREAM_BIT
    }
    return id
}

function (s: StreamID).initiator() -> ConnSide {
    if s & INITIATOR_STREAM_BIT_MASK == SERVER_INITIATED_STREAM_BIT {
        return SERVER_SIDE
    }
    return CLIENT_SIDE
}

function (s: StreamID).num() -> int64 {
    return (s as int64) >> 2
}

function (s: StreamID).stream_type() -> StreamType {
    if s & DIR_STREAM_BIT_MASK == UNI_STREAM_BIT {
        return UNI_STREAM
    }
    return BIDI_STREAM
}

// PacketFate is the fate of a sent packet: Either acknowledged by the peer,
// or declared lost.
type PacketFate = byte

const PACKET_LOST: PacketFate = 0

const PACKET_ACKED: PacketFate = 1
