// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/conn_loss.go
module quic

import fmt

// Conn.handle_ack_or_loss deals with the final fate of a packet we sent:
// Either the peer acknowledges it, or we declare it lost.
// In order to handle packet loss, we must retain any information sent to the peer
// until the peer has acknowledged it.
// When information is acknowledged, we can discard it.
// When information is lost, we mark it for retransmission.
// See RFC 9000, Section 13.3 for a complete list of information which is retransmitted on loss.
// https://www.rfc-editor.org/rfc/rfc9000#section-13.3
function (mutable c: &Conn).handle_ack_or_loss(space: NumberSpace, mutable sent: &SentPacket, fate: PacketFate) {
    if fate == PACKET_LOST and c.log_enabled(Q_LOG_LEVEL_PACKET) {
        c.log_packet_lost(space, sent)
    }
    while not sent.done() {
        {
            let f = sent.next()
            when f is {
                FRAME_TYPE_ACK | FRAME_TYPE_ACK_ECN => {
                    let largest = sent.next_int() as PacketNumber
                    if fate == PACKET_ACKED {
                        c.acks[space].handle_ack(largest)
                    }
                }
                FRAME_TYPE_CRYPTO => {
                    let (start, end) = sent.next_range()
                    c.crypto[space].ack_or_loss(start, end, fate)
                }
                FRAME_TYPE_MAX_DATA => {
                    c.ack_or_loss_max_data(sent.num, fate)
                }
                FRAME_TYPE_RESET_STREAM | FRAME_TYPE_STOP_SENDING | FRAME_TYPE_MAX_STREAM_DATA | FRAME_TYPE_STREAM_DATA_BLOCKED => {
                    let id = sent.next_int() as StreamID
                    let mutable s = c.stream_for_id(id)
                    if s == nil {
                        continue
                    }
                    s.ack_or_loss(sent.num, f, fate)
                }
                FRAME_TYPE_STREAM_BASE | (FRAME_TYPE_STREAM_BASE | STREAM_FIN_BIT) => {
                    let id = sent.next_int() as StreamID
                    let (start, end) = sent.next_range()
                    let mutable s = c.stream_for_id(id)
                    if s == nil {
                        continue
                    }
                    let fin = f & STREAM_FIN_BIT != 0
                    s.ack_or_loss_data(sent.num, start, end, fin, fate)
                }
                FRAME_TYPE_MAX_STREAMS_BIDI => {
                    c.streams.remote_limit[BIDI_STREAM].send_max.ack_latest_or_loss(sent.num, fate)
                }
                FRAME_TYPE_MAX_STREAMS_UNI => {
                    c.streams.remote_limit[UNI_STREAM].send_max.ack_latest_or_loss(sent.num, fate)
                }
                FRAME_TYPE_NEW_CONNECTION_ID => {
                    let seq = sent.next_int() as int64
                    c.conn_id_state.ack_or_loss_new_connection_id(sent.num, seq, fate)
                }
                FRAME_TYPE_RETIRE_CONNECTION_ID => {
                    let seq = sent.next_int() as int64
                    c.conn_id_state.ack_or_loss_retire_connection_id(sent.num, seq, fate)
                }
                FRAME_TYPE_HANDSHAKE_DONE => {
                    c.handshake_confirmed.ack_or_loss(sent.num, fate)
                }
                _ => {
                    panic(fmt::sprintf("BUG: unhandled acked/lost frame type %x", f))
                }
            }
        }
    }
}
