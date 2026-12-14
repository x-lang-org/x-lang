// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/packet_number.go
module quic

// A packetNumber is a QUIC packet number.
// Packet numbers are integers in the range [0, 2^62-1].
// https://www.rfc-editor.org/rfc/rfc9000.html#section-12.3
type PacketNumber = int64

const MAX_PACKET_NUMBER = (1 << 62) - 1

// decode_packet_number decodes a truncated packet number, given
// the largest acknowledged packet number in this number space,
// the truncated number received in a packet, and the size of the
// number received in bytes.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-17.1
// https://www.rfc-editor.org/rfc/rfc9000.html#section-a.3
function decode_packet_number(largest: PacketNumber, truncated: PacketNumber, num_len_in_bytes: integer) -> PacketNumber {
    let expected = largest + 1
    let win = (1 as PacketNumber) << ((num_len_in_bytes as uint) * 8)
    let hwin = win / 2
    let mask = win - 1
    let candidate = (expected & ~mask) | truncated
    if candidate <= expected - hwin and candidate < (1 << 62) - win {
        return candidate + win
    }
    if candidate > expected + hwin and candidate >= win {
        return candidate - win
    }
    return candidate
}

// append_packet_number appends an encoded packet number to b.
// The packet number must be larger than the largest acknowledged packet number.
// When no packets have been acknowledged yet, largestAck is -1.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-17.1-5
function append_packet_number(b: [byte], pnum: PacketNumber, largest_ack: PacketNumber) -> [byte] {
    when packet_number_length(pnum, largest_ack) is {
        1 => {
            return b.appending(pnum as byte)
        }
        2 => {
            return b.appending_all([(pnum >> 8) as byte, pnum as byte])
        }
        3 => {
            return b.appending_all([(pnum >> 16) as byte, (pnum >> 8) as byte, pnum as byte])
        }
        _ => {
            return b.appending_all([(pnum >> 24) as byte, (pnum >> 16) as byte, (pnum >> 8) as byte, pnum as byte])
        }
    }
}

// packet_number_length returns the minimum length, in bytes, needed to encode
// a packet number given the largest acknowledged packet number.
// The packet number must be larger than the largest acknowledged packet number.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-17.1-5
function packet_number_length(pnum: PacketNumber, largest_ack: PacketNumber) -> integer {
    let d = pnum - largest_ack
    when {
        d < 0x80 => {
            return 1
        }
        d < 0x8000 => {
            return 2
        }
        d < 0x800000 => {
            return 3
        }
        _ => {
            return 4
        }
    }
}
