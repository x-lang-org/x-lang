// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TLS low level connection and record layer

// Translated from go1.27.5 src/crypto/tls/conn.go
module tls

import bytes
import context
import crypto.cipher
import crypto.subtle
import crypto.x509
import errors
import fmt
import hash
import io
import net
import sync
import sync.atomic
import time

// A Conn represents a secured connection.
// It implements the net.Conn interface.
export struct Conn {
    conn: net::Conn,
    is_client: boolean,
    handshake_fn: (context::Context) -> Error,
    quic: &QuicState,
    is_handshake_complete: atomic::Bool,
    handshake_mutex: sync::Mutex,
    handshake_err: Error,
    vers: uint16,
    have_vers: boolean,
    config: &Config,
    handshakes: integer,
    ext_master_secret: boolean,
    did_resume: boolean,
    did_hrr: boolean,
    cipher_suite: uint16,
    curve_id: CurveID,
    peer_sig_alg: SignatureScheme,
    ocsp_response_field: [byte],
    scts: [[byte]],
    peer_certificates: [&x509::Certificate],
    local_certificate: [[byte]],
    verified_chains: [[&x509::Certificate]],
    server_name: string,
    secure_renegotiation: boolean,
    ekm: (string, [byte], integer) -> ([byte], Error),
    resumption_secret: [byte],
    ech_accepted: boolean,
    ticket_keys: [TicketKey],
    client_finished_is_first: boolean,
    close_notify_err: Error,
    close_notify_sent: boolean,
    client_finished: [byte; 12],
    server_finished: [byte; 12],
    client_protocol: string,
    in: HalfConn,
    out: HalfConn,
    raw_input: bytes::Buffer,
    input: bytes::Reader,
    hand: bytes::Buffer,
    buffering: boolean,
    send_buf: [byte],
    bytes_sent: int64,
    packets_sent: int64,
    retry_count: integer,
    active_call: atomic::Int32,
    tmp: [byte; 16],
}

// Conn.local_addr returns the local network address.
export function (c: &Conn).local_addr() -> net::Addr {
    return c.conn.local_addr()
}

// Conn.remote_addr returns the remote network address.
export function (c: &Conn).remote_addr() -> net::Addr {
    return c.conn.remote_addr()
}

// Conn.set_deadline sets the read and write deadlines associated with the connection.
// A zero value for t means `Conn.read` and `Conn.write` will not time out.
// After a Write has timed out, the TLS state is corrupt and all future writes will return the same error.
export function (c: &Conn).set_deadline(t: time::Time) -> Error {
    return c.conn.set_deadline(t)
}

// Conn.set_read_deadline sets the read deadline on the underlying connection.
// A zero value for t means `Conn.read` will not time out.
export function (c: &Conn).set_read_deadline(t: time::Time) -> Error {
    return c.conn.set_read_deadline(t)
}

// Conn.set_write_deadline sets the write deadline on the underlying connection.
// A zero value for t means `Conn.write` will not time out.
// After a `Conn.write` has timed out, the TLS state is corrupt and all future writes will return the same error.
export function (c: &Conn).set_write_deadline(t: time::Time) -> Error {
    return c.conn.set_write_deadline(t)
}

// Conn.net_conn returns the underlying connection that is wrapped by c.
// Note that writing to or reading from this connection directly will corrupt the
// TLS session.
export function (c: &Conn).net_conn() -> net::Conn {
    return c.conn
}

// A halfConn represents one direction of the record layer
// connection, either sending or receiving.
struct HalfConn {
    export mutex: sync::Mutex,
    err: Error,
    version: uint16,
    cipher: any,
    mac: hash::Hash,
    seq: [byte; 8],
    scratch_buf: [byte; 13],
    next_cipher: any,
    next_mac: hash::Hash,
    level: QUICEncryptionLevel,
    traffic_secret: [byte],
}

export function (self_recv: &HalfConn).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &HalfConn).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &HalfConn).unlock() {
    self_recv.mutex.unlock()
}

struct PermanentError {
    err: net::ErrorValue,
}

export function (e: &PermanentError).error() -> string {
    return e.err.error()
}

export function (e: &PermanentError).unwrap() -> Error {
    return e.err
}

export function (e: &PermanentError).timeout() -> boolean {
    return e.err.timeout()
}

export function (e: &PermanentError).temporary() -> boolean {
    return false
}

function (mutable hc: &HalfConn).set_error_locked(err: Error) -> Error {
    {
        let (e, ok) = try_as<net::ErrorValue>(err)
        if ok {
            hc.err = &PermanentError { err: e }
        } else {
            hc.err = err
        }
    }
    return hc.err
}

// HalfConn.prepare_cipher_spec sets the encryption and MAC states
// that a subsequent changeCipherSpec will use.
function (mutable hc: &HalfConn).prepare_cipher_spec(version: uint16, cipher: any, mac: hash::Hash) {
    hc.version = version
    hc.next_cipher = cipher
    hc.next_mac = mac
}

// HalfConn.change_cipher_spec changes the encryption and MAC states
// to the ones previously passed to prepareCipherSpec.
function (mutable hc: &HalfConn).change_cipher_spec() -> Error {
    if hc.next_cipher == nil or hc.version == VERSION_TLS13 {
        return ALERT_INTERNAL_ERROR
    }
    hc.cipher = hc.next_cipher
    hc.mac = hc.next_mac
    hc.next_cipher = nil
    hc.next_mac = nil
    hc.seq[..].clear()
    return nil
}

// HalfConn.set_traffic_secret sets the traffic secret for the given encryption level. setTrafficSecret
// should not be called directly, but rather through the Conn setWriteTrafficSecret and
// setReadTrafficSecret wrapper methods.
function (mutable hc: &HalfConn).set_traffic_secret(mutable suite: &CipherSuiteTLS13, level: QUICEncryptionLevel, secret: [byte]) {
    hc.traffic_secret = secret
    hc.level = level
    let (key, iv) = suite.traffic_key(secret)
    hc.cipher = suite.aead(key, iv)
    hc.seq[..].clear()
}

// HalfConn.inc_seq increments the sequence number.
function (mutable hc: &HalfConn).inc_seq() {
    {
        let mutable i = 7
        while i >= 0 {
            hc.seq[i] += 1
            if hc.seq[i] != 0 {
                return
            }
            i -= 1
        }
    }
    panic("TLS: sequence number wraparound")
}

// HalfConn.explicit_nonce_len returns the number of bytes of explicit nonce or IV included
// in each record. Explicit nonces are present only in CBC modes after TLS 1.0
// and in certain AEAD modes in TLS 1.2.
function (hc: &HalfConn).explicit_nonce_len() -> integer {
    if hc.cipher == nil {
        return 0
    }
    when hc.cipher is {
        cipher::Stream => {
            return 0
        }
        Aead as c => {
            return c.explicit_nonce_len()
        }
        CbcMode as c => {
            if hc.version >= VERSION_TLS11 {
                return c.block_size()
            }
            return 0
        }
        _ => {
            panic("unknown cipher type")
        }
    }
}

// extract_padding returns, in constant time, the length of the padding to remove
// from the end of payload. It also returns a byte which is equal to 255 if the
// padding was valid and 0 otherwise. See RFC 2246, Section 6.2.3.2.
function extract_padding(payload: [byte]) -> (integer, byte) {
    let mutable to_remove: integer = 0
    let mutable good: byte = 0
    if payload.length() < 1 {
        return (0, 0)
    }
    let mutable padding_len = payload[payload.length() - 1]
    let t = ((payload.length() - 1) as uint) - (padding_len as uint)
    good = (((~t) as int32) >> 31) as byte
    let mutable to_check = 256
    if to_check > payload.length() {
        to_check = payload.length()
    }
    {
        let mutable i = 0
        while i < to_check {
            let t = (padding_len as uint) - (i as uint)
            let mask = (((~t) as int32) >> 31) as byte
            let b = payload[payload.length() - 1 - i]
            good &= ~((mask & padding_len) ^ (mask & b))
            i += 1
        }
    }
    good &= good << 4
    good &= good << 2
    good &= good << 1
    good = ((good as int8) >> 7) as uint8
    padding_len &= good
    to_remove = (padding_len as integer) + 1
    return (to_remove, good)
}

function round_up(a: integer, b: integer) -> integer {
    return a + (b - a % b) % b
}

// CbcMode is an interface for block ciphers using cipher block chaining.
interface CbcMode extends cipher::BlockMode {
    function set_iv(_: [byte])
}

// HalfConn.decrypt authenticates and decrypts the record if protection is active at
// this stage. The returned plaintext might overlap with the input.
function (mutable hc: &HalfConn).decrypt(mutable record: [byte]) -> ([byte], RecordType, Error) {
    let mutable plaintext: [byte] = nil
    let mutable typ = record[0] as RecordType
    let mutable payload = record[RECORD_HEADER_LEN..]
    if hc.version == VERSION_TLS13 and typ == RECORD_TYPE_CHANGE_CIPHER_SPEC {
        return (payload, typ, nil)
    }
    let mutable padding_good = 255 as byte
    let mutable padding_len = 0
    let explicit_nonce_len = hc.explicit_nonce_len()
    if hc.cipher != nil {
        when hc.cipher is {
            cipher::Stream as c => {
                c.xor_key_stream(payload, payload)
            }
            Aead as c => {
                if payload.length() < explicit_nonce_len {
                    return (nil, 0, ALERT_BAD_RECORD_MAC)
                }
                let mutable nonce = payload[..<explicit_nonce_len]
                if nonce.length() == 0 {
                    nonce = hc.seq[..]
                }
                payload = payload[explicit_nonce_len..]
                let mutable additional_data: [byte] = nil
                if hc.version == VERSION_TLS13 {
                    additional_data = record[..<RECORD_HEADER_LEN]
                } else {
                    additional_data = hc.scratch_buf[..<0].extend(hc.seq[..])
                    additional_data = additional_data.extend(record[..<3])
                    let n = payload.length() - c.overhead()
                    additional_data = additional_data.appending_all([(n >> 8) as byte, n as byte])
                }
                let mutable err: Error = nil
                (plaintext, err) = c.open(payload[..<0], nonce, payload, additional_data)
                if err != nil {
                    return (nil, 0, ALERT_BAD_RECORD_MAC)
                }
            }
            CbcMode as c => {
                let block_size = c.block_size()
                let min_payload = explicit_nonce_len + round_up(hc.mac.size() + 1, block_size)
                if payload.length() % block_size != 0 or payload.length() < min_payload {
                    return (nil, 0, ALERT_BAD_RECORD_MAC)
                }
                if explicit_nonce_len > 0 {
                    c.set_iv(payload[..<explicit_nonce_len])
                    payload = payload[explicit_nonce_len..]
                }
                c.crypt_blocks(payload, payload)
                (padding_len, padding_good) = extract_padding(payload)
            }
            _ => {
                panic("unknown cipher type")
            }
        }
        if hc.version == VERSION_TLS13 {
            if typ != RECORD_TYPE_APPLICATION_DATA {
                return (nil, 0, ALERT_UNEXPECTED_MESSAGE)
            }
            if plaintext.length() > MAX_PLAINTEXT + 1 {
                return (nil, 0, ALERT_RECORD_OVERFLOW)
            }
            {
                let mutable i = plaintext.length() - 1
                while i >= 0 {
                    if plaintext[i] != 0 {
                        typ = plaintext[i] as RecordType
                        plaintext = plaintext[..<i]
                        break
                    }
                    if i == 0 {
                        return (nil, 0, ALERT_UNEXPECTED_MESSAGE)
                    }
                    i -= 1
                }
            }
        }
    } else {
        plaintext = payload
    }
    if hc.mac != nil {
        let mac_size = hc.mac.size()
        if payload.length() < mac_size {
            return (nil, 0, ALERT_BAD_RECORD_MAC)
        }
        let mutable n = payload.length() - mac_size - padding_len
        n = subtle::constant_time_select(((n as uint32) >> 31) as integer, 0, n)
        record[3] = (n >> 8) as byte
        record[4] = n as byte
        let remote_mac = payload[n..<n + mac_size]
        let local_mac = tls10_mac(hc.mac, hc.scratch_buf[..<0], hc.seq[..], record[..<RECORD_HEADER_LEN], payload[..<n], payload[n + mac_size..])
        let mac_and_padding_good = subtle::constant_time_compare(local_mac, remote_mac) & (padding_good as integer)
        if mac_and_padding_good != 1 {
            return (nil, 0, ALERT_BAD_RECORD_MAC)
        }
        plaintext = payload[..<n]
    }
    hc.inc_seq()
    return (plaintext, typ, nil)
}

// slice_for_append extends the input slice by n bytes. head is the full extended
// slice, while tail is the appended part. If the original slice has sufficient
// capacity no allocation is performed.
function slice_for_append(in: [byte], n: integer) -> ([byte], [byte]) {
    let mutable head: [byte] = nil
    let mutable tail: [byte] = nil
    {
        let total = in.length() + n
        if in.capacity() >= total {
            head = in[..<total]
        } else {
            head = ([byte])::with_length(total)
            head.copy_from(in)
        }
    }
    tail = head[in.length()..]
    return (head, tail)
}

// HalfConn.encrypt encrypts payload, adding the appropriate nonce and/or MAC, and
// appends it to record, which must already contain the record header.
function (mutable hc: &HalfConn).encrypt(mutable record: [byte], payload: [byte], rand: io::Reader) -> ([byte], Error) {
    if hc.cipher == nil {
        return (record.extend(payload), nil)
    }
    let mutable explicit_nonce: [byte] = nil
    {
        let explicit_nonce_len = hc.explicit_nonce_len()
        if explicit_nonce_len > 0 {
            (record, explicit_nonce) = slice_for_append(record, explicit_nonce_len)
            {
                let (_, is_cbc) = try_as<CbcMode>(hc.cipher)
                if not is_cbc and explicit_nonce_len < 16 {
                    explicit_nonce.copy_from(hc.seq[..])
                } else {
                    {
                        let (_, err) = io::read_full(rand, explicit_nonce)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                }
            }
        }
    }
    let mutable dst: [byte] = nil
    when hc.cipher is {
        cipher::Stream as c => {
            let mac = tls10_mac(hc.mac, hc.scratch_buf[..<0], hc.seq[..], record[..<RECORD_HEADER_LEN], payload, nil)
            (record, dst) = slice_for_append(record, payload.length() + mac.length())
            c.xor_key_stream(dst[..<payload.length()], payload)
            c.xor_key_stream(dst[payload.length()..], mac)
        }
        Aead as c => {
            let mutable nonce = explicit_nonce
            if nonce.length() == 0 {
                nonce = hc.seq[..]
            }
            if hc.version == VERSION_TLS13 {
                record = record.extend(payload)
                record = record.appending(record[0])
                record[0] = RECORD_TYPE_APPLICATION_DATA as byte
                let n = payload.length() + 1 + c.overhead()
                record[3] = (n >> 8) as byte
                record[4] = n as byte
                record = c.seal(record[..<RECORD_HEADER_LEN], nonce, record[RECORD_HEADER_LEN..], record[..<RECORD_HEADER_LEN])
            } else {
                let mutable additional_data = hc.scratch_buf[..<0].extend(hc.seq[..])
                additional_data = additional_data.extend(record[..<RECORD_HEADER_LEN])
                record = c.seal(record, nonce, payload, additional_data)
            }
        }
        CbcMode as c => {
            let mac = tls10_mac(hc.mac, hc.scratch_buf[..<0], hc.seq[..], record[..<RECORD_HEADER_LEN], payload, nil)
            let block_size = c.block_size()
            let plaintext_len = payload.length() + mac.length()
            let padding_len = block_size - plaintext_len % block_size
            (record, dst) = slice_for_append(record, plaintext_len + padding_len)
            dst.copy_from(payload)
            dst[payload.length()..].copy_from(mac)
            {
                let mutable i = plaintext_len
                while i < dst.length() {
                    dst[i] = (padding_len - 1) as byte
                    i += 1
                }
            }
            if explicit_nonce.length() > 0 {
                c.set_iv(explicit_nonce)
            }
            c.crypt_blocks(dst, dst)
        }
        _ => {
            panic("unknown cipher type")
        }
    }
    let n = record.length() - RECORD_HEADER_LEN
    record[3] = (n >> 8) as byte
    record[4] = n as byte
    hc.inc_seq()
    return (record, nil)
}

// RecordHeaderError is returned when a TLS record header is invalid.
export struct RecordHeaderError {
    export msg: string,
    export record_header: [byte; 5],
    export conn: net::Conn,
}

export function (e: RecordHeaderError).error() -> string {
    return "tls: " + e.msg
}

function (mutable c: &Conn).new_record_header_error(conn: net::Conn, msg: string) -> RecordHeaderError {
    let mutable err = RecordHeaderError {}
    err.msg = msg
    err.conn = conn
    err.record_header[..].copy_from(c.raw_input.bytes())
    return err
}

function (mutable c: &Conn).read_record() -> Error {
    return c.read_record_or_ccs(false)
}

function (mutable c: &Conn).read_change_cipher_spec() -> Error {
    return c.read_record_or_ccs(true)
}

// Conn.read_record_or_ccs reads one or more TLS records from the connection and
// updates the record layer state. Some invariants:
// - c.in must be locked
// - c.input must be empty
// During the handshake one and only one of the following will happen:
// - c.hand grows
// - c.in.changeCipherSpec is called
// - an error is returned
// After the handshake one and only one of the following will happen:
// - c.hand grows
// - c.input is set
// - an error is returned
function (mutable c: &Conn).read_record_or_ccs(expect_change_cipher_spec: boolean) -> Error {
    if c.in.err != nil {
        return c.in.err
    }
    let handshake_complete = c.is_handshake_complete.load()
    if c.input.len() != 0 {
        return c.in.set_error_locked(errors::new("tls: internal error: attempted to read record with pending application data"))
    }
    c.input.reset(nil)
    if c.quic != nil {
        return c.in.set_error_locked(errors::new("tls: internal error: attempted to read record with QUIC transport"))
    }
    {
        let mutable err = c.read_from_until(c.conn, RECORD_HEADER_LEN)
        if err != nil {
            if err == io::err_unexpected_eof and c.raw_input.len() == 0 {
                err = io::eof
            }
            {
                let (e, ok) = try_as<net::ErrorValue>(err)
                if not ok or not e.temporary() {
                    c.in.set_error_locked(err)
                }
            }
            return err
        }
    }
    let hdr = c.raw_input.bytes()[..<RECORD_HEADER_LEN]
    let mutable typ = hdr[0] as RecordType
    if not handshake_complete and typ == 0x80 {
        c.send_alert(ALERT_PROTOCOL_VERSION)
        return c.in.set_error_locked(c.new_record_header_error(nil, "unsupported SSLv2 handshake received"))
    }
    let vers = ((hdr[1] as uint16) << 8) | (hdr[2] as uint16)
    let mutable expected_vers = c.vers
    if expected_vers == VERSION_TLS13 {
        expected_vers = VERSION_TLS12
    }
    let n = ((hdr[3] as integer) << 8) | (hdr[4] as integer)
    if c.have_vers and vers != expected_vers {
        c.send_alert(ALERT_PROTOCOL_VERSION)
        let msg = fmt::sprintf("received record with version %x when expecting version %x", vers, expected_vers)
        return c.in.set_error_locked(c.new_record_header_error(nil, msg))
    }
    if not c.have_vers {
        if (typ != RECORD_TYPE_ALERT and typ != RECORD_TYPE_HANDSHAKE) or vers >= 0x1000 {
            return c.in.set_error_locked(c.new_record_header_error(c.conn, "first record does not look like a TLS handshake"))
        }
    }
    if (c.vers == VERSION_TLS13 and n > MAX_CIPHERTEXT_TLS13) or n > MAX_CIPHERTEXT {
        c.send_alert(ALERT_RECORD_OVERFLOW)
        let msg = fmt::sprintf("oversized record received with length %d", n)
        return c.in.set_error_locked(c.new_record_header_error(nil, msg))
    }
    {
        let err = c.read_from_until(c.conn, RECORD_HEADER_LEN + n)
        if err != nil {
            {
                let (e, ok) = try_as<net::ErrorValue>(err)
                if not ok or not e.temporary() {
                    c.in.set_error_locked(err)
                }
            }
            return err
        }
    }
    let record = c.raw_input.next(RECORD_HEADER_LEN + n)
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    (data, typ, err) = c.in.decrypt(record)
    if err != nil {
        return c.in.set_error_locked(c.send_alert(assert_as<Alert>(err)))
    }
    if data.length() > MAX_PLAINTEXT {
        return c.in.set_error_locked(c.send_alert(ALERT_RECORD_OVERFLOW))
    }
    if c.in.cipher == nil and typ == RECORD_TYPE_APPLICATION_DATA {
        return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
    }
    if (typ == RECORD_TYPE_APPLICATION_DATA or (typ == RECORD_TYPE_HANDSHAKE and not handshake_complete)) and data.length() > 0 {
        c.retry_count = 0
    }
    if c.vers == VERSION_TLS13 and typ != RECORD_TYPE_HANDSHAKE and c.hand.len() > 0 {
        return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
    }
    when typ is {
        RECORD_TYPE_ALERT => {
            if c.quic != nil {
                return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
            }
            if data.length() != 2 {
                return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
            }
            if data[1] as Alert == ALERT_CLOSE_NOTIFY {
                return c.in.set_error_locked(io::eof)
            }
            if c.vers == VERSION_TLS13 {
                if data[1] as Alert == ALERT_USER_CANCELED {
                    return c.retry_read_record(expect_change_cipher_spec)
                }
                return c.in.set_error_locked(&net::OpError { op: "remote error", err: data[1] as Alert })
            }
            when data[0] is {
                ALERT_LEVEL_WARNING => {
                    return c.retry_read_record(expect_change_cipher_spec)
                }
                ALERT_LEVEL_ERROR => {
                    return c.in.set_error_locked(&net::OpError { op: "remote error", err: data[1] as Alert })
                }
                _ => {
                    return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
                }
            }
        }
        RECORD_TYPE_CHANGE_CIPHER_SPEC => {
            if data.length() != 1 or data[0] != 1 {
                return c.in.set_error_locked(c.send_alert(ALERT_DECODE_ERROR))
            }
            if c.hand.len() > 0 {
                return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
            }
            if c.vers == VERSION_TLS13 {
                return c.retry_read_record(expect_change_cipher_spec)
            }
            if not expect_change_cipher_spec {
                return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
            }
            {
                let err = c.in.change_cipher_spec()
                if err != nil {
                    return c.in.set_error_locked(c.send_alert(assert_as<Alert>(err)))
                }
            }
        }
        RECORD_TYPE_APPLICATION_DATA => {
            if not handshake_complete or expect_change_cipher_spec {
                return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
            }
            if data.length() == 0 {
                return c.retry_read_record(expect_change_cipher_spec)
            }
            c.input.reset(data)
        }
        RECORD_TYPE_HANDSHAKE => {
            if data.length() == 0 or expect_change_cipher_spec {
                return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
            }
            c.hand.write(data)
        }
        _ => {
            return c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE))
        }
    }
    return nil
}

// Conn.retry_read_record recurs into readRecordOrCCS to drop a non-advancing record, like
// a warning alert, empty application_data, or a change_cipher_spec in TLS 1.3.
function (mutable c: &Conn).retry_read_record(expect_change_cipher_spec: boolean) -> Error {
    c.retry_count += 1
    if c.retry_count > MAX_USELESS_RECORDS {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return c.in.set_error_locked(errors::new("tls: too many ignored records"))
    }
    return c.read_record_or_ccs(expect_change_cipher_spec)
}

// Conn.read_from_until reads from r into c.rawInput until c.rawInput contains
// at least n bytes or else returns an error.
function (mutable c: &Conn).read_from_until(r: io::Reader, n: integer) -> Error {
    if c.raw_input.len() >= n {
        return nil
    }
    let mutable needs = n - c.raw_input.len()
    c.raw_input.grow(needs + bytes::MIN_READ)
    loop {
        let buf = c.raw_input.available_buffer()[..<c.raw_input.available()]
        let (n, mutable err) = r.read(buf)
        c.raw_input.write(buf[..<n])
        needs -= n
        if needs <= 0 {
            if err == io::eof {
                err = nil
            }
            return err
        }
        if err == io::eof {
            return io::err_unexpected_eof
        }
        if err != nil {
            return err
        }
    }
}

// Conn.send_alert_locked sends a TLS alert message.
function (mutable c: &Conn).send_alert_locked(err: Alert) -> Error {
    if c.quic != nil {
        return c.out.set_error_locked(&net::OpError { op: "local error", err: err })
    }
    when err is {
        ALERT_NO_RENEGOTIATION | ALERT_CLOSE_NOTIFY => {
            c.tmp[0] = ALERT_LEVEL_WARNING
        }
        _ => {
            c.tmp[0] = ALERT_LEVEL_ERROR
        }
    }
    c.tmp[1] = err as byte
    let (_, write_err) = c.write_record_locked(RECORD_TYPE_ALERT, c.tmp[0..<2])
    if err == ALERT_CLOSE_NOTIFY {
        return write_err
    }
    return c.out.set_error_locked(&net::OpError { op: "local error", err: err })
}

// Conn.send_alert sends a TLS alert message.
function (mutable c: &Conn).send_alert(err: Alert) -> Error {
    c.out.mutex.lock()
    defer c.out.mutex.unlock()
    return c.send_alert_locked(err)
}

// TCP_MSS_ESTIMATE is a conservative estimate of the TCP maximum segment
// size (MSS). A constant is used, rather than querying the kernel for
// the actual MSS, to avoid complexity. The value here is the IPv6
// minimum MTU (1280 bytes) minus the overhead of an IPv6 header (40
// bytes) and a TCP header with timestamps (32 bytes).
const TCP_MSS_ESTIMATE = 1208

// RECORD_SIZE_BOOST_THRESHOLD is the number of bytes of application data
// sent after which the TLS record size will be increased to the
// maximum.
const RECORD_SIZE_BOOST_THRESHOLD = 128 * 1024

// Conn.max_payload_size_for_write returns the maximum TLS payload size to use for the
// next application data record. There is the following trade-off:
// - For latency-sensitive applications, such as web browsing, each TLS
// record should fit in one TCP segment.
// - For throughput-sensitive applications, such as large file transfers,
// larger TLS records better amortize framing and encryption overheads.
// A simple heuristic that works well in practice is to use small records for
// the first 1MB of data, then use larger records for subsequent data, and
// reset back to smaller records after the connection becomes idle. See "High
// Performance Web Networking", Chapter 4, or:
// https://www.igvita.com/2013/10/24/optimizing-tls-record-size-and-buffering-latency/
// In the interests of simplicity and determinism, this code does not attempt
// to reset the record size once the connection is idle, however.
function (mutable c: &Conn).max_payload_size_for_write(typ: RecordType) -> integer {
    if c.config.dynamic_record_sizing_disabled or typ != RECORD_TYPE_APPLICATION_DATA {
        return MAX_PLAINTEXT
    }
    if c.bytes_sent >= RECORD_SIZE_BOOST_THRESHOLD {
        return MAX_PLAINTEXT
    }
    let mutable payload_bytes = TCP_MSS_ESTIMATE - RECORD_HEADER_LEN - c.out.explicit_nonce_len()
    if c.out.cipher != nil {
        when c.out.cipher is {
            cipher::Stream => {
                payload_bytes -= c.out.mac.size()
            }
            cipher::AEAD as ciph => {
                payload_bytes -= ciph.overhead()
            }
            CbcMode as ciph => {
                let block_size = ciph.block_size()
                payload_bytes = (payload_bytes & ~(block_size - 1)) - 1
                payload_bytes -= c.out.mac.size()
            }
            _ => {
                panic("unknown cipher type")
            }
        }
    }
    if c.vers == VERSION_TLS13 {
        payload_bytes -= 1
    }
    let pkt = c.packets_sent
    c.packets_sent += 1
    if pkt > 1000 {
        return MAX_PLAINTEXT
    }
    let mutable n = payload_bytes * ((pkt + 1) as integer)
    if n > MAX_PLAINTEXT {
        n = MAX_PLAINTEXT
    }
    return n
}

function (mutable c: &Conn).write_inner(data: [byte]) -> (integer, Error) {
    if c.buffering {
        c.send_buf = c.send_buf.extend(data)
        return (data.length(), nil)
    }
    let (n, err) = c.conn.write(data)
    c.bytes_sent += n as int64
    return (n, err)
}

function (mutable c: &Conn).flush() -> (integer, Error) {
    if c.send_buf.length() == 0 {
        return (0, nil)
    }
    let (n, err) = c.conn.write(c.send_buf)
    c.bytes_sent += n as int64
    c.send_buf = nil
    c.buffering = false
    return (n, err)
}

// out_buf_pool pools the record-sized scratch buffers used by writeRecordLocked.
let mutable out_buf_pool = sync::Pool { new: function() -> any {
    return &([byte])::zero()
} }

// Conn.write_record_locked writes a TLS record with the given type and payload to the
// connection and updates the record layer state.
function (mutable c: &Conn).write_record_locked(typ: RecordType, mutable data: [byte]) -> (integer, Error) {
    if c.quic != nil {
        if typ != RECORD_TYPE_HANDSHAKE {
            return (0, errors::new("tls: internal error: sending non-handshake message to QUIC transport"))
        }
        c.quic_write_crypto_data(c.out.level, data)
        if not c.buffering {
            {
                let (_, err) = c.flush()
                if err != nil {
                    return (0, err)
                }
            }
        }
        return (data.length(), nil)
    }
    let mutable out_buf_ptr = assert_as<&[byte]>(out_buf_pool.get())
    let mutable out_buf = *out_buf_ptr
    defer function() {
        *out_buf_ptr = out_buf
        out_buf_pool.put(out_buf_ptr)
    }()
    let mutable n: integer = 0
    while data.length() > 0 {
        let mutable m = data.length()
        {
            let max_payload = c.max_payload_size_for_write(typ)
            if m > max_payload {
                m = max_payload
            }
        }
        (_, out_buf) = slice_for_append(out_buf[..<0], RECORD_HEADER_LEN)
        out_buf[0] = typ as byte
        let mutable vers = c.vers
        if vers == 0 {
            vers = VERSION_TLS10
        } else if vers == VERSION_TLS13 {
            vers = VERSION_TLS12
        }
        out_buf[1] = (vers >> 8) as byte
        out_buf[2] = vers as byte
        out_buf[3] = (m >> 8) as byte
        out_buf[4] = m as byte
        let mutable err: Error = nil
        (out_buf, err) = c.out.encrypt(out_buf, data[..<m], c.config.rand_inner())
        if err != nil {
            return (n, err)
        }
        {
            let (_, err) = c.write_inner(out_buf)
            if err != nil {
                return (n, err)
            }
        }
        n += m
        data = data[m..]
    }
    if typ == RECORD_TYPE_CHANGE_CIPHER_SPEC and c.vers != VERSION_TLS13 {
        {
            let err = c.out.change_cipher_spec()
            if err != nil {
                return (n, c.send_alert_locked(assert_as<Alert>(err)))
            }
        }
    }
    return (n, nil)
}

// Conn.write_handshake_record writes a handshake message to the connection and updates
// the record layer state. If transcript is non-nil the marshaled message is
// written to it.
function (mutable c: &Conn).write_handshake_record(msg: HandshakeMessage, transcript: TranscriptHash) -> (integer, Error) {
    c.out.mutex.lock()
    defer c.out.mutex.unlock()
    let (data, err) = msg.marshal()
    if err != nil {
        return (0, err)
    }
    if transcript != nil {
        transcript.write(data)
    }
    return c.write_record_locked(RECORD_TYPE_HANDSHAKE, data)
}

// Conn.write_change_cipher_record writes a ChangeCipherSpec message to the connection and
// updates the record layer state.
function (mutable c: &Conn).write_change_cipher_record() -> Error {
    c.out.mutex.lock()
    defer c.out.mutex.unlock()
    let (_, err) = c.write_record_locked(RECORD_TYPE_CHANGE_CIPHER_SPEC, [1])
    return err
}

// Conn.read_handshake_bytes reads handshake data until c.hand contains at least n bytes.
function (mutable c: &Conn).read_handshake_bytes(n: integer) -> Error {
    if c.quic != nil {
        return c.quic_read_handshake_bytes(n)
    }
    while c.hand.len() < n {
        {
            let err = c.read_record()
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// Conn.read_handshake reads the next handshake message from
// the record layer. If transcript is non-nil, the message
// is written to the passed transcriptHash.
function (mutable c: &Conn).read_handshake(transcript: TranscriptHash) -> (any, Error) {
    {
        let err = c.read_handshake_bytes(4)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable data = c.hand.bytes()
    let mutable max_handshake_size = MAX_HANDSHAKE
    if c.have_vers and data[0] == TYPE_CERTIFICATE {
        max_handshake_size = MAX_HANDSHAKE_CERTIFICATE_MSG
    }
    let n = ((data[1] as integer) << 16) | ((data[2] as integer) << 8) | (data[3] as integer)
    if n > max_handshake_size {
        c.send_alert_locked(ALERT_INTERNAL_ERROR)
        return (nil, c.in.set_error_locked(fmt::errorf("tls: handshake message of length %d bytes exceeds maximum of %d bytes", n, max_handshake_size)))
    }
    {
        let err = c.read_handshake_bytes(4 + n)
        if err != nil {
            return (nil, err)
        }
    }
    data = c.hand.next(4 + n)
    return c.unmarshal_handshake_message(data, transcript)
}

function (mutable c: &Conn).unmarshal_handshake_message(mutable data: [byte], transcript: TranscriptHash) -> (HandshakeMessage, Error) {
    let mutable m: HandshakeMessage = nil
    when data[0] is {
        TYPE_HELLO_REQUEST => {
            m = &HelloRequestMsg {}
        }
        TYPE_CLIENT_HELLO => {
            m = &ClientHelloMsg {}
        }
        TYPE_SERVER_HELLO => {
            m = &ServerHelloMsg {}
        }
        TYPE_NEW_SESSION_TICKET => {
            if c.vers == VERSION_TLS13 {
                m = &NewSessionTicketMsgTLS13 {}
            } else {
                m = &NewSessionTicketMsg {}
            }
        }
        TYPE_CERTIFICATE => {
            if c.vers == VERSION_TLS13 {
                m = &CertificateMsgTLS13 {}
            } else {
                m = &CertificateMsg {}
            }
        }
        TYPE_CERTIFICATE_REQUEST => {
            if c.vers == VERSION_TLS13 {
                m = &CertificateRequestMsgTLS13 {}
            } else {
                m = &CertificateRequestMsg { has_signature_algorithm: c.vers >= VERSION_TLS12 }
            }
        }
        TYPE_CERTIFICATE_STATUS => {
            m = &CertificateStatusMsg {}
        }
        TYPE_SERVER_KEY_EXCHANGE => {
            m = &ServerKeyExchangeMsg {}
        }
        TYPE_SERVER_HELLO_DONE => {
            m = &ServerHelloDoneMsg {}
        }
        TYPE_CLIENT_KEY_EXCHANGE => {
            m = &ClientKeyExchangeMsg {}
        }
        TYPE_CERTIFICATE_VERIFY => {
            m = &CertificateVerifyMsg { has_signature_algorithm: c.vers >= VERSION_TLS12 }
        }
        TYPE_FINISHED => {
            m = &FinishedMsg {}
        }
        TYPE_ENCRYPTED_EXTENSIONS => {
            m = &EncryptedExtensionsMsg {}
        }
        TYPE_END_OF_EARLY_DATA => {
            m = &EndOfEarlyDataMsg {}
        }
        TYPE_KEY_UPDATE => {
            m = &KeyUpdateMsg {}
        }
        _ => {
            return (nil, c.in.set_error_locked(c.send_alert(ALERT_UNEXPECTED_MESSAGE)))
        }
    }
    data = (nil as [byte]).extend(data)
    if not m.unmarshal(data) {
        return (nil, c.in.set_error_locked(c.send_alert(ALERT_DECODE_ERROR)))
    }
    if transcript != nil {
        transcript.write(data)
    }
    return (m, nil)
}

let err_shutdown = errors::new("tls: protocol is shutdown")

// Conn.write writes data to the connection.
// As Write calls `Conn.handshake`, in order to prevent indefinite blocking a deadline
// must be set for both `Conn.read` and Write before Write is called when the handshake
// has not yet completed. See `Conn.set_deadline`, `Conn.set_read_deadline`, and
// `Conn.set_write_deadline`.
export function (mutable c: &Conn).write(mutable b: [byte]) -> (integer, Error) {
    loop {
        let x = c.active_call.load()
        if x & 1 != 0 {
            return (0, net::err_closed)
        }
        if c.active_call.compare_and_swap(x, x + 2) {
            break
        }
    }
    defer c.active_call.add(-2)
    {
        let err = c.handshake()
        if err != nil {
            return (0, err)
        }
    }
    c.out.mutex.lock()
    defer c.out.mutex.unlock()
    {
        let err = c.out.err
        if err != nil {
            return (0, err)
        }
    }
    if not c.is_handshake_complete.load() {
        return (0, ALERT_INTERNAL_ERROR)
    }
    if c.close_notify_sent {
        return (0, err_shutdown)
    }
    let mutable m: integer = 0
    if b.length() > 1 and c.vers == VERSION_TLS10 {
        {
            let (_, ok) = try_as<cipher::BlockMode>(c.out.cipher)
            if ok {
                let (n, err) = c.write_record_locked(RECORD_TYPE_APPLICATION_DATA, b[..<1])
                if err != nil {
                    return (n, c.out.set_error_locked(err))
                }
                (m, b) = (1, b[1..])
            }
        }
    }
    let (n, err) = c.write_record_locked(RECORD_TYPE_APPLICATION_DATA, b)
    return (n + m, c.out.set_error_locked(err))
}

// Conn.handle_renegotiation processes a HelloRequest handshake message.
function (mutable c: &Conn).handle_renegotiation() -> Error {
    if c.vers == VERSION_TLS13 {
        return errors::new("tls: internal error: unexpected renegotiation")
    }
    let (msg, err) = c.read_handshake(nil)
    if err != nil {
        return err
    }
    let (hello_req, ok) = try_as<&HelloRequestMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(hello_req, msg)
    }
    if not c.is_client {
        return c.send_alert(ALERT_NO_RENEGOTIATION)
    }
    when c.config.renegotiation is {
        RENEGOTIATE_NEVER => {
            return c.send_alert(ALERT_NO_RENEGOTIATION)
        }
        RENEGOTIATE_ONCE_AS_CLIENT => {
            if c.handshakes > 1 {
                return c.send_alert(ALERT_NO_RENEGOTIATION)
            }
        }
        RENEGOTIATE_FREELY_AS_CLIENT => {
        }
        _ => {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return errors::new("tls: unknown Renegotiation value")
        }
    }
    c.handshake_mutex.lock()
    defer c.handshake_mutex.unlock()
    c.is_handshake_complete.store(false)
    {
        c.handshake_err = c.client_handshake(context::background())
        if c.handshake_err == nil {
            c.handshakes += 1
        }
    }
    return c.handshake_err
}

// Conn.handle_post_handshake_message processes a handshake message arrived after the
// handshake is complete. Up to TLS 1.2, it indicates the start of a renegotiation.
function (mutable c: &Conn).handle_post_handshake_message() -> Error {
    if c.vers != VERSION_TLS13 {
        return c.handle_renegotiation()
    }
    let (msg, err) = c.read_handshake(nil)
    if err != nil {
        return err
    }
    c.retry_count += 1
    if c.retry_count > MAX_USELESS_RECORDS {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return c.in.set_error_locked(errors::new("tls: too many non-advancing records"))
    }
    when msg is {
        &NewSessionTicketMsgTLS13 as msg => {
            return c.handle_new_session_ticket(msg)
        }
        &KeyUpdateMsg as msg => {
            return c.handle_key_update(msg)
        }
    }
    c.send_alert(ALERT_UNEXPECTED_MESSAGE)
    return fmt::errorf("tls: received unexpected handshake message of type %T", msg)
}

function (mutable c: &Conn).handle_key_update(key_update: &KeyUpdateMsg) -> Error {
    if c.quic != nil {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return c.in.set_error_locked(errors::new("tls: received unexpected key update message"))
    }
    let mutable cipher_suite = cipher_suite_tls13_by_id(c.cipher_suite)
    if cipher_suite == nil {
        return c.in.set_error_locked(c.send_alert(ALERT_INTERNAL_ERROR))
    }
    if key_update.update_requested {
        c.out.mutex.lock()
        defer c.out.mutex.unlock()
        let mutable msg = &KeyUpdateMsg {}
        let (msg_bytes, mutable err) = msg.marshal()
        if err != nil {
            return err
        }
        (_, err) = c.write_record_locked(RECORD_TYPE_HANDSHAKE, msg_bytes)
        if err != nil {
            c.out.set_error_locked(err)
            return nil
        }
        let new_secret = cipher_suite.next_traffic_secret(c.out.traffic_secret)
        c.set_write_traffic_secret(cipher_suite, QUIC_ENCRYPTION_LEVEL_INITIAL, new_secret)
    }
    let new_secret = cipher_suite.next_traffic_secret(c.in.traffic_secret)
    {
        let err = c.set_read_traffic_secret(cipher_suite, QUIC_ENCRYPTION_LEVEL_INITIAL, new_secret, key_update.update_requested)
        if err != nil {
            return err
        }
    }
    return nil
}

// Conn.read reads data from the connection.
// As Read calls `Conn.handshake`, in order to prevent indefinite blocking a deadline
// must be set for both Read and `Conn.write` before Read is called when the handshake
// has not yet completed. See `Conn.set_deadline`, `Conn.set_read_deadline`, and
// `Conn.set_write_deadline`.
export function (mutable c: &Conn).read(b: [byte]) -> (integer, Error) {
    {
        let err = c.handshake()
        if err != nil {
            return (0, err)
        }
    }
    if b.length() == 0 {
        return (0, nil)
    }
    c.in.mutex.lock()
    defer c.in.mutex.unlock()
    while c.input.len() == 0 {
        {
            let err = c.read_record()
            if err != nil {
                return (0, err)
            }
        }
        while c.hand.len() > 0 {
            {
                let err = c.handle_post_handshake_message()
                if err != nil {
                    return (0, err)
                }
            }
        }
    }
    let (n, _) = c.input.read(b)
    if n != 0 and c.input.len() == 0 and c.raw_input.len() > 0 and c.raw_input.bytes()[0] as RecordType == RECORD_TYPE_ALERT {
        {
            let err = c.read_record()
            if err != nil {
                return (n, err)
            }
        }
    }
    return (n, nil)
}

// Conn.close closes the connection.
export function (mutable c: &Conn).close() -> Error {
    let mutable x: int32 = 0
    loop {
        x = c.active_call.load()
        if x & 1 != 0 {
            return net::err_closed
        }
        if c.active_call.compare_and_swap(x, x | 1) {
            break
        }
    }
    if x != 0 {
        return c.conn.close()
    }
    let mutable alert_err: Error = nil
    if c.is_handshake_complete.load() {
        {
            let err = c.close_notify()
            if err != nil {
                alert_err = fmt::errorf("tls: failed to send closeNotify alert (but connection was closed anyway): %w", err)
            }
        }
    }
    {
        let err = c.conn.close()
        if err != nil {
            return err
        }
    }
    return alert_err
}

let err_early_close_write = errors::new("tls: CloseWrite called before handshake complete")

// Conn.close_write shuts down the writing side of the connection. It should only be
// called once the handshake has completed and does not call CloseWrite on the
// underlying connection. Most callers should just use `Conn.close`.
export function (mutable c: &Conn).close_write() -> Error {
    if not c.is_handshake_complete.load() {
        return err_early_close_write
    }
    return c.close_notify()
}

function (mutable c: &Conn).close_notify() -> Error {
    c.out.mutex.lock()
    defer c.out.mutex.unlock()
    if not c.close_notify_sent {
        c.set_write_deadline(time::now().add(time::SECOND * 5))
        c.close_notify_err = c.send_alert_locked(ALERT_CLOSE_NOTIFY)
        c.close_notify_sent = true
        c.set_write_deadline(time::now())
    }
    return c.close_notify_err
}

// Conn.handshake runs the client or server handshake
// protocol if it has not yet been run.
// Most uses of this package need not call Handshake explicitly: the
// first `Conn.read` or `Conn.write` will call it automatically.
// For control over canceling or setting a timeout on a handshake, use
// `Conn.handshake_context` or the `Dialer`'s DialContext method instead.
// In order to avoid denial of service attacks, the maximum RSA key size allowed
// in certificates sent by either the TLS server or client is limited to 8192
// bits. This limit can be overridden by setting tlsmaxrsasize in the GODEBUG
// environment variable (e.g. GODEBUG=tlsmaxrsasize=4096).
export function (mutable c: &Conn).handshake() -> Error {
    return c.handshake_context(context::background())
}

// Conn.handshake_context runs the client or server handshake
// protocol if it has not yet been run.
// The provided Context must be non-nil. If the context is canceled before
// the handshake is complete, the handshake is interrupted and an error is returned.
// Once the handshake has completed, cancellation of the context will not affect the
// connection.
// Most uses of this package need not call HandshakeContext explicitly: the
// first `Conn.read` or `Conn.write` will call it automatically.
export function (mutable c: &Conn).handshake_context(ctx: context::Context) -> Error {
    return c.handshake_context_inner(ctx)
}

function (mutable c: &Conn).handshake_context_inner(ctx: context::Context) -> Error {
    let mutable ret: Error = nil
    _ = ret
    if c.is_handshake_complete.load() {
        return nil
    }
    let (handshake_ctx, cancel) = context::with_cancel(ctx)
    defer cancel()
    if c.quic != nil {
        c.quic.ctx = handshake_ctx
        c.quic.cancel = cancel
    } else if ctx.done() != nil {
        let stop = context::after_func(ctx, function() {
            _ = c.conn.close()
        })
        defer function() {
            if not stop() {
                ret = ctx.err()
            }
        }()
    }
    c.handshake_mutex.lock()
    defer c.handshake_mutex.unlock()
    {
        let err = c.handshake_err
        if err != nil {
            return err
        }
    }
    if c.is_handshake_complete.load() {
        return nil
    }
    c.in.mutex.lock()
    defer c.in.mutex.unlock()
    c.handshake_err = c.handshake_fn(handshake_ctx)
    if c.handshake_err == nil {
        c.handshakes += 1
    } else {
        c.flush()
    }
    if c.handshake_err == nil and not c.is_handshake_complete.load() {
        c.handshake_err = errors::new("tls: internal error: handshake should have had a result")
    }
    if c.handshake_err != nil and c.is_handshake_complete.load() {
        panic("tls: internal error: handshake returned an error but is marked successful")
    }
    if c.quic != nil {
        if c.handshake_err == nil {
            c.quic_handshake_complete()
            {
                let err = c.quic_set_read_secret(QUIC_ENCRYPTION_LEVEL_APPLICATION, c.cipher_suite, c.in.traffic_secret)
                if err != nil {
                    return err
                }
            }
        } else {
            c.out.mutex.lock()
            let (mutable a, ok) = errors::as_type<Alert>(c.out.err)
            if not ok {
                a = ALERT_INTERNAL_ERROR
            }
            c.out.mutex.unlock()
            c.handshake_err = fmt::errorf("%w%.0w", c.handshake_err, a as AlertError)
        }
        c.quic.blockedc.close()
        c.quic.signalc.close()
    }
    return c.handshake_err
}

// Conn.connection_state returns basic TLS details about the connection.
// The returned `ConnectionState` is only meaningful after the handshake has
// completed, as reported by `ConnectionState.handshake_complete`; before then
// its fields are not populated. The handshake is run automatically by the
// first `Conn.read` or `Conn.write`, or it can be triggered explicitly with
// `Conn.handshake`.
export function (mutable c: &Conn).connection_state() -> ConnectionState {
    c.handshake_mutex.lock()
    defer c.handshake_mutex.unlock()
    return c.connection_state_locked()
}

function (mutable c: &Conn).connection_state_locked() -> ConnectionState {
    let mutable state = ConnectionState {}
    state.handshake_complete = c.is_handshake_complete.load()
    state.version = c.vers
    state.negotiated_protocol = c.client_protocol
    state.did_resume = c.did_resume
    state.hello_retry_request = c.did_hrr
    state.testing_only_peer_signature_algorithm = c.peer_sig_alg
    state.curve_id = c.curve_id
    state.negotiated_protocol_is_mutual = true
    state.server_name = c.server_name
    state.cipher_suite = c.cipher_suite
    state.peer_certificates = c.peer_certificates
    state.local_certificate = c.local_certificate
    state.verified_chains = c.verified_chains
    state.signed_certificate_timestamps = c.scts
    state.ocsp_response = c.ocsp_response_field
    if (not c.did_resume or c.ext_master_secret) and c.vers != VERSION_TLS13 {
        if c.client_finished_is_first {
            state.tls_unique = c.client_finished[..]
        } else {
            state.tls_unique = c.server_finished[..]
        }
    }
    if c.config.renegotiation != RENEGOTIATE_NEVER {
        state.ekm = no_ekm_because_renegotiation
    } else if c.vers != VERSION_TLS13 and not c.ext_master_secret {
        state.ekm = no_ekm_because_no_ems
    } else {
        state.ekm = c.ekm
    }
    state.ech_accepted = c.ech_accepted
    return state
}

// Conn.ocsp_response returns the stapled OCSP response from the TLS server, if
// any. (Only valid for client connections.)
export function (mutable c: &Conn).ocsp_response() -> [byte] {
    c.handshake_mutex.lock()
    defer c.handshake_mutex.unlock()
    return c.ocsp_response_field
}

// Conn.verify_hostname checks that the peer certificate chain is valid for
// connecting to host. If so, it returns nil; if not, it returns an error
// describing the problem.
export function (mutable c: &Conn).verify_hostname(host: string) -> Error {
    c.handshake_mutex.lock()
    defer c.handshake_mutex.unlock()
    if not c.is_client {
        return errors::new("tls: VerifyHostname called on TLS server connection")
    }
    if not c.is_handshake_complete.load() {
        return errors::new("tls: handshake has not yet been performed")
    }
    if c.verified_chains.length() == 0 {
        return errors::new("tls: handshake did not verify certificate chain")
    }
    return c.peer_certificates[0].verify_hostname(host)
}

// Conn.set_read_traffic_secret sets the read traffic secret for the given encryption level. If
// being called at the same time as setWriteTrafficSecret, the caller must ensure the call
// to setWriteTrafficSecret happens first so any alerts are sent at the write level.
function (mutable c: &Conn).set_read_traffic_secret(suite: &CipherSuiteTLS13, level: QUICEncryptionLevel, secret: [byte], locked: boolean) -> Error {
    if c.hand.len() != 0 {
        if locked {
            c.send_alert_locked(ALERT_UNEXPECTED_MESSAGE)
        } else {
            c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        }
        return errors::new("tls: handshake buffer not empty before setting read traffic secret")
    }
    c.in.set_traffic_secret(suite, level, secret)
    return nil
}

// Conn.set_write_traffic_secret sets the write traffic secret for the given encryption level. If
// being called at the same time as setReadTrafficSecret, the caller must ensure the call
// to setWriteTrafficSecret happens first so any alerts are sent at the write level.
function (mutable c: &Conn).set_write_traffic_secret(suite: &CipherSuiteTLS13, level: QUICEncryptionLevel, secret: [byte]) {
    c.out.set_traffic_secret(suite, level, secret)
}
