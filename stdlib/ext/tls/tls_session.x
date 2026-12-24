// X standard library: TLS session state, resumption state and client cache
// (module tls_session)
//
// Implements Go crypto/tls SessionState serialization/parsing (RFC 8446
// ServerHello-compatible state encoding), ClientSessionState resumption state,
// and the LRU ClientSessionCache.  The encoding matches Go's SessionState.Bytes
// and ParseSessionState byte-for-byte, including the embedded TLS Certificate
// message with OCSP staple and SCT extensions.

module tls_session

import bytes
import crypto
import errors
import x509

record TlsSessionState {
    version: integer,
    is_client: boolean,
    cipher_suite: integer,
    created_at: integer,
    secret: Bytes,
    extra: [[Bytes]],
    ext_master_secret: boolean,
    early_data: boolean,
    peer_certificates_der: [Bytes],
    ocsp_response: Bytes,
    signed_certificate_timestamps: [[Bytes]],
    verified_chains_der: [[Bytes]],
    alpn_protocol: string,
    use_by: integer,
    age_add: integer,
    ticket: Bytes,
    curve_id: integer,
}

record TlsClientSessionState {
    state: TlsSessionState,
}

record TlsClientSessionCache {
    capacity: integer,
    entries: {string: TlsClientSessionState},
    order: [string],
}

record TlsSessionReader {
    data: Bytes,
    pos: integer,
}

function tls_session_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function tls_session_append_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_session_append_u24(out: Bytes, value: integer) {
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_session_append_u32(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_session_append_u64(out: Bytes, value: integer) {
    bytes.append(out, (value >> 56) & 255)
    bytes.append(out, (value >> 48) & 255)
    bytes.append(out, (value >> 40) & 255)
    bytes.append(out, (value >> 32) & 255)
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_session_append_u24_block(out: Bytes, block: Bytes) {
    tls_session_append_u24(out, bytes.length(block))
    bytes.append_bytes(out, block)
}

function tls_session_reader_remaining(r: TlsSessionReader) -> integer {
    let remaining = bytes.length(r.data) - r.pos
    if remaining < 0 then { return 0 }
    return remaining
}

function tls_session_read_u8(mutable r: TlsSessionReader) -> Result<integer, Error> {
    if r.pos + 1 > bytes.length(r.data) then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let value = _runtime_bytes_get(r.data, r.pos) & 255
    r.pos += 1
    return Result.ok(value: value)
}

function tls_session_read_u16(mutable r: TlsSessionReader) -> Result<integer, Error> {
    if r.pos + 2 > bytes.length(r.data) then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let value = ((_runtime_bytes_get(r.data, r.pos) & 255) << 8) | (_runtime_bytes_get(r.data, r.pos + 1) & 255)
    r.pos += 2
    return Result.ok(value: value)
}

function tls_session_read_u24(mutable r: TlsSessionReader) -> Result<integer, Error> {
    if r.pos + 3 > bytes.length(r.data) then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let value = ((_runtime_bytes_get(r.data, r.pos) & 255) << 16) | ((_runtime_bytes_get(r.data, r.pos + 1) & 255) << 8) | (_runtime_bytes_get(r.data, r.pos + 2) & 255)
    r.pos += 3
    return Result.ok(value: value)
}

function tls_session_read_u32(mutable r: TlsSessionReader) -> Result<integer, Error> {
    if r.pos + 4 > bytes.length(r.data) then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let value = ((_runtime_bytes_get(r.data, r.pos) & 255) << 24) | ((_runtime_bytes_get(r.data, r.pos + 1) & 255) << 16) | ((_runtime_bytes_get(r.data, r.pos + 2) & 255) << 8) | (_runtime_bytes_get(r.data, r.pos + 3) & 255)
    r.pos += 4
    return Result.ok(value: value)
}

function tls_session_read_u64(mutable r: TlsSessionReader) -> Result<integer, Error> {
    if r.pos + 8 > bytes.length(r.data) then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let hi = ((_runtime_bytes_get(r.data, r.pos) & 255) << 24) | ((_runtime_bytes_get(r.data, r.pos + 1) & 255) << 16) | ((_runtime_bytes_get(r.data, r.pos + 2) & 255) << 8) | (_runtime_bytes_get(r.data, r.pos + 3) & 255)
    let lo = ((_runtime_bytes_get(r.data, r.pos + 4) & 255) << 24) | ((_runtime_bytes_get(r.data, r.pos + 5) & 255) << 16) | ((_runtime_bytes_get(r.data, r.pos + 6) & 255) << 8) | (_runtime_bytes_get(r.data, r.pos + 7) & 255)
    r.pos += 8
    return Result.ok(value: (hi << 32) | lo)
}

function tls_session_read_bytes(mutable r: TlsSessionReader, count: integer) -> Result<Bytes, Error> {
    if count < 0 or r.pos + count > bytes.length(r.data) then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let out = bytes.slice(r.data, r.pos, r.pos + count)
    r.pos += count
    return Result.ok(value: out)
}

function tls_session_read_vec8(mutable r: TlsSessionReader) -> Result<Bytes, Error> {
    let length_result = tls_session_read_u8(r)
    when length_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: length) => { return tls_session_read_bytes(r, length) }
    }
    return Result.error(problem: tls_session_error("tls: invalid session encoding"))
}

function tls_session_read_vec16(mutable r: TlsSessionReader) -> Result<Bytes, Error> {
    let length_result = tls_session_read_u16(r)
    when length_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: length) => { return tls_session_read_bytes(r, length) }
    }
    return Result.error(problem: tls_session_error("tls: invalid session encoding"))
}

function tls_session_read_vec24(mutable r: TlsSessionReader) -> Result<Bytes, Error> {
    let length_result = tls_session_read_u24(r)
    when length_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: length) => { return tls_session_read_bytes(r, length) }
    }
    return Result.error(problem: tls_session_error("tls: invalid session encoding"))
}

// ------------------------------------------------------- SessionState bytes

function tls_session_certificate_bytes(state: TlsSessionState) -> Bytes {
    let cert_list = bytes.new()
    let mutable i = 0
    while i < state.peer_certificates_der.length() {
        let der = state.peer_certificates_der[i]
        tls_session_append_u24(cert_list, bytes.length(der))
        bytes.append_bytes(cert_list, der)
        let extensions = bytes.new()
        if i == 0 then {
            if bytes.length(state.ocsp_response) > 0 then {
                let ext = bytes.new()
                bytes.append(ext, 1)
                tls_session_append_u24(ext, bytes.length(state.ocsp_response))
                bytes.append_bytes(ext, state.ocsp_response)
                tls_session_append_u16(extensions, 5)
                tls_session_append_u16(extensions, bytes.length(ext))
                bytes.append_bytes(extensions, ext)
            }
            if state.signed_certificate_timestamps.length() > 0 then {
                let list = bytes.new()
                let mutable si = 0
                while si < state.signed_certificate_timestamps.length() {
                    let sct = state.signed_certificate_timestamps[si]
                    tls_session_append_u16(list, bytes.length(sct))
                    bytes.append_bytes(list, sct)
                    si += 1
                }
                let ext = bytes.new()
                tls_session_append_u16(ext, bytes.length(list))
                bytes.append_bytes(ext, list)
                tls_session_append_u16(extensions, 18)
                tls_session_append_u16(extensions, bytes.length(ext))
                bytes.append_bytes(extensions, ext)
            }
        }
        tls_session_append_u16(cert_list, bytes.length(extensions))
        bytes.append_bytes(cert_list, extensions)
        i += 1
    }
    let out = bytes.new()
    tls_session_append_u24(out, bytes.length(cert_list))
    bytes.append_bytes(out, cert_list)
    return out
}

function tls_session_append_state_buffer(out: Bytes, state: TlsSessionState) -> Result<unit, Error> {
    tls_session_append_u16(out, state.version)
    if state.is_client then {
        bytes.append(out, 2)
    } else {
        bytes.append(out, 1)
    }
    tls_session_append_u16(out, state.cipher_suite)
    tls_session_append_u64(out, state.created_at)
    if bytes.length(state.secret) == 0 or bytes.length(state.secret) > 255 then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    bytes.append(out, bytes.length(state.secret))
    bytes.append_bytes(out, state.secret)
    let extra_block = bytes.new()
    let mutable i = 0
    while i < state.extra.length() {
        tls_session_append_u24(extra_block, bytes.length(state.extra[i]))
        bytes.append_bytes(extra_block, state.extra[i])
        i += 1
    }
    tls_session_append_u24_block(out, extra_block)
    if state.ext_master_secret then { bytes.append(out, 1) } else { bytes.append(out, 0) }
    if state.early_data then { bytes.append(out, 1) } else { bytes.append(out, 0) }
    bytes.append_bytes(out, tls_session_certificate_bytes(state))
    let chains_block = bytes.new()
    let mutable ci = 0
    while ci < state.verified_chains_der.length() {
        let chain = state.verified_chains_der[ci]
        if chain.length() == 0 then {
            return Result.error(problem: tls_session_error("tls: internal error: empty verified chain"))
        }
        let chain_block = bytes.new()
        let mutable cj = 1
        while cj < chain.length() {
            tls_session_append_u24(chain_block, bytes.length(chain[cj]))
            bytes.append_bytes(chain_block, chain[cj])
            cj += 1
        }
        tls_session_append_u24_block(chains_block, chain_block)
        ci += 1
    }
    tls_session_append_u24_block(out, chains_block)
    if state.early_data then {
        let alpn_bytes = bytes.from_string(state.alpn_protocol)
        if bytes.length(alpn_bytes) > 255 then {
            return Result.error(problem: tls_session_error("tls: invalid session encoding"))
        }
        bytes.append(out, bytes.length(alpn_bytes))
        bytes.append_bytes(out, alpn_bytes)
    }
    if state.version >= 772 then {
        if state.is_client then {
            tls_session_append_u64(out, state.use_by)
            tls_session_append_u32(out, state.age_add)
        }
        tls_session_append_u16(out, state.curve_id)
    } else {
        tls_session_append_u16(out, state.curve_id)
    }
    return Result.ok(value: ())
}

function tls_session_session_state_bytes(state: TlsSessionState) -> Result<Bytes, Error> {
    let out = bytes.new()
    let appended = tls_session_append_state_buffer(out, state)
    when appended is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { return Result.ok(value: out) }
    }
    return Result.error(problem: tls_session_error("tls: invalid session encoding"))
}

// ------------------------------------------------------- ParseSessionState

function tls_session_parse_certificate_block(mutable r: TlsSessionReader) -> Result<(Bytes, [Bytes], [[Bytes]]), Error> {
    let certs_result = tls_session_read_vec24(r)
    let mutable cert_list = bytes.new()
    when certs_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { cert_list = value }
    }
    let cr = TlsSessionReader(data: cert_list, pos: 0)
    let mutable cert_reader = cr
    let mutable ders: [Bytes] = []
    let mutable scts: [[Bytes]] = []
    let mutable ocsp = bytes.new()
    while tls_session_reader_remaining(cert_reader) > 0 {
        let der_result = tls_session_read_vec24(cert_reader)
        let mutable der = bytes.new()
        when der_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { der = value }
        }
        let ext_block_result = tls_session_read_vec16(cert_reader)
        let mutable ext_block = bytes.new()
        when ext_block_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { ext_block = value }
        }
        ders.push(der)
        let er = TlsSessionReader(data: ext_block, pos: 0)
        let mutable ext_reader = er
        while tls_session_reader_remaining(ext_reader) > 0 {
            let ext_type_result = tls_session_read_u16(ext_reader)
            let mutable ext_type = 0
            when ext_type_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: value) => { ext_type = value }
            }
            let ext_data_result = tls_session_read_vec16(ext_reader)
            let mutable ext_data = bytes.new()
            when ext_data_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: value) => { ext_data = value }
            }
            if ders.length() == 1 then {
                if ext_type == 5 then {
                    let dr = TlsSessionReader(data: ext_data, pos: 0)
                    let mutable data_reader = dr
                    let status_result = tls_session_read_u8(data_reader)
                    let mutable status_type = 0
                    when status_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: value) => { status_type = value }
                    }
                    if status_type != 1 then {
                        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
                    }
                    let resp_result = tls_session_read_vec24(data_reader)
                    when resp_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: value) => { ocsp = value }
                    }
                    if bytes.length(ocsp) == 0 or tls_session_reader_remaining(data_reader) != 0 then {
                        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
                    }
                } else if ext_type == 18 then {
                    let dr = TlsSessionReader(data: ext_data, pos: 0)
                    let mutable data_reader = dr
                    let sct_list_result = tls_session_read_vec16(data_reader)
                    let mutable sct_list = bytes.new()
                    when sct_list_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: value) => { sct_list = value }
                    }
                    if bytes.length(sct_list) == 0 or tls_session_reader_remaining(data_reader) != 0 then {
                        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
                    }
                    let sr = TlsSessionReader(data: sct_list, pos: 0)
                    let mutable sct_reader = sr
                    let mutable local_scts: [[Bytes]] = []
                    while tls_session_reader_remaining(sct_reader) > 0 {
                        let sct_result = tls_session_read_vec16(sct_reader)
                        let mutable sct = bytes.new()
                        when sct_result is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: value) => { sct = value }
                        }
                        if bytes.length(sct) == 0 then {
                            return Result.error(problem: tls_session_error("tls: invalid session encoding"))
                        }
                        local_scts.push(sct)
                    }
                    let mutable li = 0
                    while li < local_scts.length() {
                        scts.push(local_scts[li])
                        li += 1
                    }
                } else {
                    // ignore unknown extensions
                }
            }
        }
    }
    return Result.ok(value: (ocsp, ders, scts))
}

function tls_session_parse_state(data: Bytes) -> Result<TlsSessionState, Error> {
    let rr = TlsSessionReader(data: data, pos: 0)
    let mutable r = rr
    let mutable version = 0
    let mutable typ = 0
    let mutable cipher_suite = 0
    let mutable created_at = 0
    let mutable secret = bytes.new()
    let mutable extra_block = bytes.new()
    let mutable ext_master = 0
    let mutable early = 0

    let version_result = tls_session_read_u16(r)
    when version_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { version = value }
    }
    let type_result = tls_session_read_u8(r)
    when type_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { typ = value }
    }
    let suite_result = tls_session_read_u16(r)
    when suite_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { cipher_suite = value }
    }
    let created_result = tls_session_read_u64(r)
    when created_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { created_at = value }
    }
    let secret_result = tls_session_read_vec8(r)
    when secret_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { secret = value }
    }
    let extra_result = tls_session_read_vec24(r)
    when extra_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { extra_block = value }
    }
    let ext_master_result = tls_session_read_u8(r)
    when ext_master_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { ext_master = value }
    }
    let early_result = tls_session_read_u8(r)
    when early_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { early = value }
    }
    if bytes.length(secret) == 0 then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    if typ != 1 and typ != 2 then {
        return Result.error(problem: tls_session_error("tls: unknown session encoding"))
    }
    if ext_master != 0 and ext_master != 1 then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    if early != 0 and early != 1 then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let mutable extra: [[Bytes]] = []
    let er = TlsSessionReader(data: extra_block, pos: 0)
    let mutable extra_reader = er
    while tls_session_reader_remaining(extra_reader) > 0 {
        let entry_result = tls_session_read_vec24(extra_reader)
        when entry_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { extra.push(value) }
        }
    }
    // Parse the embedded Certificate message block (u24 length-prefixed
    // certificate_list directly following early_data).
    if tls_session_reader_remaining(r) == 0 then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let cert_parsed = tls_session_parse_certificate_block(r)
    let mutable ocsp = bytes.new()
    let mutable peer_ders: [Bytes] = []
    let mutable scts: [[Bytes]] = []
    when cert_parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: triple) => {
            let (ocsp_value, ders_value, scts_value) = triple
            ocsp = ocsp_value
            peer_ders = ders_value
            scts = scts_value
        }
    }
    // Validate peer certificates as x509 certificates.
    let mutable cert_i = 0
    while cert_i < peer_ders.length() {
        let parsed_cert = x509.parse_certificate(peer_ders[cert_i])
        when parsed_cert is {
            Result.error(problem: e) => { return Result.error(problem: tls_session_error("tls: invalid session encoding: " + e.message)) }
            Result.ok(value: _) => { }
        }
        cert_i += 1
    }
    if typ == 2 and peer_ders.length() == 0 then {
        return Result.error(problem: tls_session_error("tls: no server certificates in client session"))
    }
    let chains_total_result = tls_session_read_u24(r)
    let mutable chains_total = 0
    when chains_total_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { chains_total = value }
    }
    let chains_start = r.pos
    if chains_start + chains_total > bytes.length(r.data) then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    let chains_bytes = bytes.slice(r.data, chains_start, chains_start + chains_total)
    r.pos += chains_total
    let mutable verified_chains: [[Bytes]] = []
    let chr = TlsSessionReader(data: chains_bytes, pos: 0)
    let mutable chain_reader = chr
    while tls_session_reader_remaining(chain_reader) > 0 {
        let chain_block_result = tls_session_read_vec24(chain_reader)
        let mutable chain_block = bytes.new()
        when chain_block_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { chain_block = value }
        }
        if peer_ders.length() == 0 then {
            return Result.error(problem: tls_session_error("tls: invalid session encoding"))
        }
        let mutable chain_ders: [Bytes] = []
        chain_ders.push(peer_ders[0])
        let cr2 = TlsSessionReader(data: chain_block, pos: 0)
        let mutable cert_reader2 = cr2
        while tls_session_reader_remaining(cert_reader2) > 0 {
            let der_result = tls_session_read_vec24(cert_reader2)
            let mutable der = bytes.new()
            when der_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: value) => { der = value }
            }
            let parsed_cert = x509.parse_certificate(der)
            when parsed_cert is {
                Result.error(problem: e) => { return Result.error(problem: tls_session_error("tls: invalid session encoding: " + e.message)) }
                Result.ok(value: _) => { }
            }
            chain_ders.push(der)
        }
        verified_chains.push(chain_ders)
    }
    let mutable alpn_protocol = ""
    if early == 1 then {
        let alpn_result = tls_session_read_vec8(r)
        let mutable alpn_bytes = bytes.new()
        when alpn_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { alpn_bytes = value }
        }
        when bytes.to_string(alpn_bytes) is {
            Result.error(problem: e) => { return Result.error(problem: tls_session_error("tls: invalid session encoding")) }
            Result.ok(value: text) => { alpn_protocol = text }
        }
    }
    let mutable use_by = 0
    let mutable age_add = 0
    let mutable curve_id = 0
    if version >= 772 then {
        if typ == 2 then {
            let use_result = tls_session_read_u64(r)
            when use_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: value) => { use_by = value }
            }
            let age_result = tls_session_read_u32(r)
            when age_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: value) => { age_add = value }
            }
        }
        let curve_result = tls_session_read_u16(r)
        when curve_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { curve_id = value }
        }
    } else {
        let curve_result = tls_session_read_u16(r)
        when curve_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { curve_id = value }
        }
    }
    if tls_session_reader_remaining(r) != 0 then {
        return Result.error(problem: tls_session_error("tls: invalid session encoding"))
    }
    return Result.ok(value: TlsSessionState(
        version: version,
        is_client: typ == 2,
        cipher_suite: cipher_suite,
        created_at: created_at,
        secret: secret,
        extra: extra,
        ext_master_secret: ext_master == 1,
        early_data: early == 1,
        peer_certificates_der: peer_ders,
        ocsp_response: ocsp,
        signed_certificate_timestamps: scts,
        verified_chains_der: verified_chains,
        alpn_protocol: alpn_protocol,
        use_by: use_by,
        age_add: age_add,
        ticket: bytes.new(),
        curve_id: curve_id))
}

function tls_session_parse_session_state(data: Bytes) -> Result<TlsSessionState, Error> {
    return tls_session_parse_state(data)
}

// ---------------------------------------------------- ClientSessionState/Cache

function tls_session_new_resumption_state(ticket: Bytes, state: TlsSessionState) -> Result<TlsClientSessionState, Error> {
    let updated = TlsSessionState(
        version: state.version,
        is_client: state.is_client,
        cipher_suite: state.cipher_suite,
        created_at: state.created_at,
        secret: state.secret,
        extra: state.extra,
        ext_master_secret: state.ext_master_secret,
        early_data: state.early_data,
        peer_certificates_der: state.peer_certificates_der,
        ocsp_response: state.ocsp_response,
        signed_certificate_timestamps: state.signed_certificate_timestamps,
        verified_chains_der: state.verified_chains_der,
        alpn_protocol: state.alpn_protocol,
        use_by: state.use_by,
        age_add: state.age_add,
        ticket: bytes.copy(ticket),
        curve_id: state.curve_id)
    return Result.ok(value: TlsClientSessionState(state: updated))
}

function tls_session_client_session_state_resumption_state(cs: TlsClientSessionState) -> Result<(Bytes, TlsSessionState), Error> {
    return Result.ok(value: (bytes.copy(cs.state.ticket), cs.state))
}

function tls_session_new_lru_client_session_cache(capacity: integer) -> TlsClientSessionCache {
    let mutable actual = capacity
    if actual < 1 then { actual = 64 }
    let mutable entries: {string: TlsClientSessionState} = {}
    let mutable order: [string] = []
    return TlsClientSessionCache(capacity: actual, entries: entries, order: order)
}

function tls_session_cache_order_remove(mutable order: [string], key: string) {
    let mutable out: [string] = []
    let mutable i = 0
    while i < order.length() {
        if order[i] != key then {
            out.push(order[i])
        }
        i += 1
    }
    order.clear()
    i = 0
    while i < out.length() {
        order.push(out[i])
        i += 1
    }
}

function tls_session_client_session_cache_get(mutable cache: TlsClientSessionCache, session_key: string) -> Option<TlsClientSessionState> {
    if session_key in cache.entries then {
        let found = cache.entries[session_key]
        tls_session_cache_order_remove(cache.order, session_key)
        cache.order.push(session_key)
        return Option.some(value: found)
    }
    return Option.none
}

function tls_session_client_session_cache_put(mutable cache: TlsClientSessionCache, session_key: string, session: Option<TlsClientSessionState>) {
    when session is {
        Option.none => {
            if session_key in cache.entries then {
                let mutable updated: {string: TlsClientSessionState} = {}
                let keys = cache.entries.keys()
                let mutable i = 0
                while i < keys.length() {
                    if keys[i] != session_key then {
                        updated[keys[i]] = cache.entries[keys[i]]
                    }
                    i += 1
                }
                cache.entries = updated
                tls_session_cache_order_remove(cache.order, session_key)
            }
        }
        Option.some(value: state) => {
            if session_key in cache.entries then {
                cache.entries[session_key] = state
                tls_session_cache_order_remove(cache.order, session_key)
                cache.order.push(session_key)
            } else {
                if cache.order.length() >= cache.capacity then {
                    let oldest = cache.order[0]
                    let mutable updated: {string: TlsClientSessionState} = {}
                    let keys = cache.entries.keys()
                    let mutable i = 0
                    while i < keys.length() {
                        if keys[i] != oldest then {
                            updated[keys[i]] = cache.entries[keys[i]]
                        }
                        i += 1
                    }
                    cache.entries = updated
                    tls_session_cache_order_remove(cache.order, oldest)
                }
                cache.entries[session_key] = state
                cache.order.push(session_key)
            }
        }
    }
}
