// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/transport_params.go
module quic

import encoding.binary
import net.netip
import time
import "golang.org/x/net/internal/quic/quicwire"

// TransportParameters transferred in the quic_transport_parameters TLS extension.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-18.2
struct TransportParameters {
    original_dst_conn_id: [byte],
    max_idle_timeout: time::Duration,
    stateless_reset_token: [byte],
    max_udp_payload_size: int64,
    initial_max_data: int64,
    initial_max_stream_data_bidi_local: int64,
    initial_max_stream_data_bidi_remote: int64,
    initial_max_stream_data_uni: int64,
    initial_max_streams_bidi: int64,
    initial_max_streams_uni: int64,
    ack_delay_exponent: int8,
    max_ack_delay: time::Duration,
    disable_active_migration: boolean,
    preferred_addr_v4: netip::AddrPort,
    preferred_addr_v6: netip::AddrPort,
    preferred_addr_conn_id: [byte],
    preferred_addr_reset_token: [byte],
    active_conn_id_limit: int64,
    initial_src_conn_id: [byte],
    retry_src_conn_id: [byte],
}

const DEFAULT_PARAM_MAX_UDP_PAYLOAD_SIZE = 65527

const DEFAULT_PARAM_ACK_DELAY_EXPONENT = 3

const DEFAULT_PARAM_MAX_ACK_DELAY_MILLISECONDS = 25

const DEFAULT_PARAM_ACTIVE_CONN_ID_LIMIT = 2

// default_transport_parameters is initialized to the RFC 9000 default values.
function default_transport_parameters() -> TransportParameters {
    return TransportParameters {
        max_udp_payload_size: DEFAULT_PARAM_MAX_UDP_PAYLOAD_SIZE,
        ack_delay_exponent: DEFAULT_PARAM_ACK_DELAY_EXPONENT,
        max_ack_delay: DEFAULT_PARAM_MAX_ACK_DELAY_MILLISECONDS * time::MILLISECOND,
        active_conn_id_limit: DEFAULT_PARAM_ACTIVE_CONN_ID_LIMIT,
    }
}

const PARAM_ORIGINAL_DESTINATION_CONNECTION_ID = 0x00

const PARAM_MAX_IDLE_TIMEOUT = 0x01

const PARAM_STATELESS_RESET_TOKEN = 0x02

const PARAM_MAX_UDP_PAYLOAD_SIZE = 0x03

const PARAM_INITIAL_MAX_DATA = 0x04

const PARAM_INITIAL_MAX_STREAM_DATA_BIDI_LOCAL = 0x05

const PARAM_INITIAL_MAX_STREAM_DATA_BIDI_REMOTE = 0x06

const PARAM_INITIAL_MAX_STREAM_DATA_UNI = 0x07

const PARAM_INITIAL_MAX_STREAMS_BIDI = 0x08

const PARAM_INITIAL_MAX_STREAMS_UNI = 0x09

const PARAM_ACK_DELAY_EXPONENT = 0x0a

const PARAM_MAX_ACK_DELAY = 0x0b

const PARAM_DISABLE_ACTIVE_MIGRATION = 0x0c

const PARAM_PREFERRED_ADDRESS = 0x0d

const PARAM_ACTIVE_CONNECTION_ID_LIMIT = 0x0e

const PARAM_INITIAL_SOURCE_CONNECTION_ID = 0x0f

const PARAM_RETRY_SOURCE_CONNECTION_ID = 0x10

function marshal_transport_parameters(p: TransportParameters) -> [byte] {
    let mutable b: [byte] = nil
    {
        let v = p.original_dst_conn_id
        if v != nil {
            b = quicwire::append_varint(b, PARAM_ORIGINAL_DESTINATION_CONNECTION_ID)
            b = quicwire::append_varint_bytes(b, v)
        }
    }
    {
        let v = (p.max_idle_timeout / time::MILLISECOND) as uint64
        if v != 0 {
            b = quicwire::append_varint(b, PARAM_MAX_IDLE_TIMEOUT)
            b = quicwire::append_varint(b, quicwire::size_varint(v) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.stateless_reset_token
        if v != nil {
            b = quicwire::append_varint(b, PARAM_STATELESS_RESET_TOKEN)
            b = quicwire::append_varint_bytes(b, v)
        }
    }
    {
        let v = p.max_udp_payload_size
        if v != DEFAULT_PARAM_MAX_UDP_PAYLOAD_SIZE {
            b = quicwire::append_varint(b, PARAM_MAX_UDP_PAYLOAD_SIZE)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.initial_max_data
        if v != 0 {
            b = quicwire::append_varint(b, PARAM_INITIAL_MAX_DATA)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.initial_max_stream_data_bidi_local
        if v != 0 {
            b = quicwire::append_varint(b, PARAM_INITIAL_MAX_STREAM_DATA_BIDI_LOCAL)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.initial_max_stream_data_bidi_remote
        if v != 0 {
            b = quicwire::append_varint(b, PARAM_INITIAL_MAX_STREAM_DATA_BIDI_REMOTE)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.initial_max_stream_data_uni
        if v != 0 {
            b = quicwire::append_varint(b, PARAM_INITIAL_MAX_STREAM_DATA_UNI)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.initial_max_streams_bidi
        if v != 0 {
            b = quicwire::append_varint(b, PARAM_INITIAL_MAX_STREAMS_BIDI)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.initial_max_streams_uni
        if v != 0 {
            b = quicwire::append_varint(b, PARAM_INITIAL_MAX_STREAMS_UNI)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.ack_delay_exponent
        if v != DEFAULT_PARAM_ACK_DELAY_EXPONENT {
            b = quicwire::append_varint(b, PARAM_ACK_DELAY_EXPONENT)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = (p.max_ack_delay / time::MILLISECOND) as uint64
        if v != DEFAULT_PARAM_MAX_ACK_DELAY_MILLISECONDS {
            b = quicwire::append_varint(b, PARAM_MAX_ACK_DELAY)
            b = quicwire::append_varint(b, quicwire::size_varint(v) as uint64)
            b = quicwire::append_varint(b, v)
        }
    }
    if p.disable_active_migration {
        b = quicwire::append_varint(b, PARAM_DISABLE_ACTIVE_MIGRATION)
        b = b.appending(0)
    }
    if p.preferred_addr_conn_id != nil {
        b = b.appending(PARAM_PREFERRED_ADDRESS)
        b = quicwire::append_varint(b, (4 + 2 + 16 + 2 + 1 + p.preferred_addr_conn_id.length() + 16) as uint64)
        b = b.extend(p.preferred_addr_v4.addr().as_slice())
        b = binary::big_endian.append_uint16(b, p.preferred_addr_v4.port())
        b = b.extend(p.preferred_addr_v6.addr().as_slice())
        b = binary::big_endian.append_uint16(b, p.preferred_addr_v6.port())
        b = quicwire::append_uint8_bytes(b, p.preferred_addr_conn_id)
        b = b.extend(p.preferred_addr_reset_token)
    }
    {
        let v = p.active_conn_id_limit
        if v != DEFAULT_PARAM_ACTIVE_CONN_ID_LIMIT {
            b = quicwire::append_varint(b, PARAM_ACTIVE_CONNECTION_ID_LIMIT)
            b = quicwire::append_varint(b, quicwire::size_varint(v as uint64) as uint64)
            b = quicwire::append_varint(b, v as uint64)
        }
    }
    {
        let v = p.initial_src_conn_id
        if v != nil {
            b = quicwire::append_varint(b, PARAM_INITIAL_SOURCE_CONNECTION_ID)
            b = quicwire::append_varint_bytes(b, v)
        }
    }
    {
        let v = p.retry_src_conn_id
        if v != nil {
            b = quicwire::append_varint(b, PARAM_RETRY_SOURCE_CONNECTION_ID)
            b = quicwire::append_varint_bytes(b, v)
        }
    }
    return b
}

function unmarshal_transport_params(mutable params: [byte]) -> (TransportParameters, Error) {
    let mutable p = default_transport_parameters()
    while params.length() > 0 {
        let (id, mutable n) = quicwire::consume_varint(params)
        if n < 0 {
            return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
        }
        params = params[n..]
        let mutable val: [byte] = nil
        (val, n) = quicwire::consume_varint_bytes(params)
        if n < 0 {
            return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
        }
        params = params[n..]
        n = 0
        when id is {
            PARAM_ORIGINAL_DESTINATION_CONNECTION_ID => {
                p.original_dst_conn_id = val
                n = val.length()
            }
            PARAM_MAX_IDLE_TIMEOUT => {
                let mutable v: uint64 = 0
                (v, n) = quicwire::consume_varint(val)
                if v > 1 << 32 {
                    v = 0
                }
                p.max_idle_timeout = (v as time::Duration) * time::MILLISECOND
            }
            PARAM_STATELESS_RESET_TOKEN => {
                if val.length() != 16 {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
                p.stateless_reset_token = val
                n = 16
            }
            PARAM_MAX_UDP_PAYLOAD_SIZE => {
                (p.max_udp_payload_size, n) = quicwire::consume_varint_int64(val)
                if p.max_udp_payload_size < 1200 {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
            }
            PARAM_INITIAL_MAX_DATA => {
                (p.initial_max_data, n) = quicwire::consume_varint_int64(val)
            }
            PARAM_INITIAL_MAX_STREAM_DATA_BIDI_LOCAL => {
                (p.initial_max_stream_data_bidi_local, n) = quicwire::consume_varint_int64(val)
            }
            PARAM_INITIAL_MAX_STREAM_DATA_BIDI_REMOTE => {
                (p.initial_max_stream_data_bidi_remote, n) = quicwire::consume_varint_int64(val)
            }
            PARAM_INITIAL_MAX_STREAM_DATA_UNI => {
                (p.initial_max_stream_data_uni, n) = quicwire::consume_varint_int64(val)
            }
            PARAM_INITIAL_MAX_STREAMS_BIDI => {
                (p.initial_max_streams_bidi, n) = quicwire::consume_varint_int64(val)
                if p.initial_max_streams_bidi > MAX_STREAMS_LIMIT {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
            }
            PARAM_INITIAL_MAX_STREAMS_UNI => {
                (p.initial_max_streams_uni, n) = quicwire::consume_varint_int64(val)
                if p.initial_max_streams_uni > MAX_STREAMS_LIMIT {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
            }
            PARAM_ACK_DELAY_EXPONENT => {
                let mutable v: uint64 = 0
                (v, n) = quicwire::consume_varint(val)
                if v > 20 {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
                p.ack_delay_exponent = v as int8
            }
            PARAM_MAX_ACK_DELAY => {
                let mutable v: uint64 = 0
                (v, n) = quicwire::consume_varint(val)
                if v >= 1 << 14 {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
                p.max_ack_delay = (v as time::Duration) * time::MILLISECOND
            }
            PARAM_DISABLE_ACTIVE_MIGRATION => {
                p.disable_active_migration = true
            }
            PARAM_PREFERRED_ADDRESS => {
                if val.length() < 4 + 2 + 16 + 2 + 1 {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
                p.preferred_addr_v4 = netip::addr_port_from(netip::addr_from4(*(val[..<4] as &[byte; 4])), binary::big_endian.uint16(val[4..][..<2]))
                val = val[4 + 2..]
                p.preferred_addr_v6 = netip::addr_port_from(netip::addr_from16(*(val[..<16] as &[byte; 16])), binary::big_endian.uint16(val[16..][..<2]))
                val = val[16 + 2..]
                let mutable nn: integer = 0
                (p.preferred_addr_conn_id, nn) = quicwire::consume_uint8_bytes(val)
                if nn < 0 {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
                val = val[nn..]
                if val.length() != 16 {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
                p.preferred_addr_reset_token = val
                val = nil
            }
            PARAM_ACTIVE_CONNECTION_ID_LIMIT => {
                (p.active_conn_id_limit, n) = quicwire::consume_varint_int64(val)
                if p.active_conn_id_limit < 2 {
                    return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
                }
            }
            PARAM_INITIAL_SOURCE_CONNECTION_ID => {
                p.initial_src_conn_id = val
                n = val.length()
            }
            PARAM_RETRY_SOURCE_CONNECTION_ID => {
                p.retry_src_conn_id = val
                n = val.length()
            }
            _ => {
                n = val.length()
            }
        }
        if n != val.length() {
            return (p, LocalTransportError { code: ERR_TRANSPORT_PARAMETER })
        }
    }
    return (p, nil)
}
