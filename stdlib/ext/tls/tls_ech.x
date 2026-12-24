// X standard library: TLS Encrypted Client Hello (module tls_ech)
//
// Implements RFC 9849 ECHConfigList/ECHConfig parsing and HPKE key/config
// validation plus the ECH handshake wire core used by tls.x: ClientHelloInner
// padding/decoding, outer extension encoding, HPKE payload sealing and trial
// decryption, accept_confirmation and retry_configs encoding.

module tls_ech

import bytes
import crypto
import errors
import hpke

constant TLS_ECH_CONFIG_VERSION = 0xfe0d

record TlsEncryptedClientHelloKey {
    config: Bytes,
    private_key: Bytes,
    send_as_retry: boolean,
}

record TlsECHCipherSuite {
    kdf_id: integer,
    aead_id: integer,
}

record TlsECHExtension {
    type_id: integer,
    data: Bytes,
}

record TlsECHConfig {
    raw: Bytes,
    version: integer,
    length: integer,
    config_id: integer,
    kem_id: integer,
    public_key: Bytes,
    cipher_suites: [TlsECHCipherSuite],
    max_name_length: integer,
    public_name: string,
    extensions: [TlsECHExtension],
}

record TlsECHReader {
    data: Bytes,
    pos: integer,
}

function tls_ech_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function tls_ech_read_u8(mutable r: TlsECHReader) -> Result<integer, Error> {
    if r.pos + 1 > bytes.length(r.data) then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid field"))
    }
    let v = _runtime_bytes_get(r.data, r.pos) & 255
    r.pos += 1
    return Result.ok(value: v)
}

function tls_ech_read_u16(mutable r: TlsECHReader) -> Result<integer, Error> {
    if r.pos + 2 > bytes.length(r.data) then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid field"))
    }
    let v = ((_runtime_bytes_get(r.data, r.pos) & 255) << 8) | (_runtime_bytes_get(r.data, r.pos + 1) & 255)
    r.pos += 2
    return Result.ok(value: v)
}

function tls_ech_read_bytes(mutable r: TlsECHReader, count: integer) -> Result<Bytes, Error> {
    if count < 0 or r.pos + count > bytes.length(r.data) then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid field"))
    }
    let out = bytes.slice(r.data, r.pos, r.pos + count)
    r.pos += count
    return Result.ok(value: out)
}

function tls_ech_read_vec8(mutable r: TlsECHReader) -> Result<Bytes, Error> {
    let length_result = tls_ech_read_u8(r)
    when length_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: len) => { return tls_ech_read_bytes(r, len) }
    }
    return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid field"))
}

function tls_ech_read_vec16(mutable r: TlsECHReader) -> Result<Bytes, Error> {
    let length_result = tls_ech_read_u16(r)
    when length_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: len) => { return tls_ech_read_bytes(r, len) }
    }
    return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid field"))
}

function tls_ech_parse_single(data: Bytes) -> Result<Option<TlsECHConfig>, Error> {
    if bytes.length(data) < 4 then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfig"))
    }
    let version = ((_runtime_bytes_get(data, 0) & 255) << 8) | (_runtime_bytes_get(data, 1) & 255)
    let declared_length = ((_runtime_bytes_get(data, 2) & 255) << 8) | (_runtime_bytes_get(data, 3) & 255)
    if bytes.length(data) != 4 + declared_length then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid length field"))
    }
    if version != TLS_ECH_CONFIG_VERSION then {
        return Result.ok(value: Option.none)
    }
    let content = bytes.slice(data, 4, 4 + declared_length)
    let reader = TlsECHReader(data: content, pos: 0)
    let mutable r = reader
    let config_id_result = tls_ech_read_u8(r)
    let mutable config_id = 0
    when config_id_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { config_id = v }
    }
    let kem_result = tls_ech_read_u16(r)
    let mutable kem_id = 0
    when kem_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { kem_id = v }
    }
    let public_key_result = tls_ech_read_vec16(r)
    let mutable public_key = bytes.new()
    when public_key_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { public_key = v }
    }
    let suites_bytes_result = tls_ech_read_vec16(r)
    let mutable suites_bytes = bytes.new()
    when suites_bytes_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { suites_bytes = v }
    }
    if bytes.length(suites_bytes) % 4 != 0 then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid cipher_suites field"))
    }
    let mutable suites: [TlsECHCipherSuite] = []
    let mutable spi = 0
    while spi < bytes.length(suites_bytes) {
        let kdf_id = ((_runtime_bytes_get(suites_bytes, spi) & 255) << 8) | (_runtime_bytes_get(suites_bytes, spi + 1) & 255)
        let aead_id = ((_runtime_bytes_get(suites_bytes, spi + 2) & 255) << 8) | (_runtime_bytes_get(suites_bytes, spi + 3) & 255)
        suites.push(TlsECHCipherSuite(kdf_id: kdf_id, aead_id: aead_id))
        spi += 4
    }
    let max_name_result = tls_ech_read_u8(r)
    let mutable max_name_length = 0
    when max_name_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { max_name_length = v }
    }
    let public_name_result = tls_ech_read_vec8(r)
    let mutable public_name_bytes = bytes.new()
    when public_name_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { public_name_bytes = v }
    }
    let mutable public_name = ""
    when bytes.to_string(public_name_bytes) is {
        Result.ok(value: text) => { public_name = text }
        Result.error(problem: _) => { return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid public_name field")) }
    }
    let extensions_bytes_result = tls_ech_read_vec16(r)
    let mutable extensions_bytes = bytes.new()
    when extensions_bytes_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { extensions_bytes = v }
    }
    if r.pos != bytes.length(content) then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid field"))
    }
    let er = TlsECHReader(data: extensions_bytes, pos: 0)
    let mutable ext_reader = er
    let mutable extensions: [TlsECHExtension] = []
    while ext_reader.pos < bytes.length(extensions_bytes) {
        let ext_type_result = tls_ech_read_u16(ext_reader)
        let mutable ext_type = 0
        when ext_type_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { ext_type = v }
        }
        let ext_data_result = tls_ech_read_vec16(ext_reader)
        let mutable ext_data = bytes.new()
        when ext_data_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { ext_data = v }
        }
        extensions.push(TlsECHExtension(type_id: ext_type, data: ext_data))
    }
    if ext_reader.pos != bytes.length(extensions_bytes) then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid extensions field"))
    }
    let raw = bytes.slice(data, 0, 4 + declared_length)
    return Result.ok(value: Option.some(value: TlsECHConfig(
        raw: raw,
        version: version,
        length: declared_length,
        config_id: config_id,
        kem_id: kem_id,
        public_key: public_key,
        cipher_suites: suites,
        max_name_length: max_name_length,
        public_name: public_name,
        extensions: extensions)))
}

function tls_ech_parse_config_list(data: Bytes) -> Result<[TlsECHConfig], Error> {
    if bytes.length(data) < 2 then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfigList"))
    }
    let list_length = ((_runtime_bytes_get(data, 0) & 255) << 8) | (_runtime_bytes_get(data, 1) & 255)
    if list_length != bytes.length(data) - 2 then {
        return Result.error(problem: tls_ech_error("tls: malformed ECHConfigList"))
    }
    let mutable configs: [TlsECHConfig] = []
    let mutable pos = 2
    let total = bytes.length(data)
    while pos < total {
        if pos + 4 > total then {
            return Result.error(problem: tls_ech_error("tls: malformed ECHConfig"))
        }
        let config_len = ((_runtime_bytes_get(data, pos + 2) & 255) << 8) | (_runtime_bytes_get(data, pos + 3) & 255)
        if pos + 4 + config_len > total then {
            return Result.error(problem: tls_ech_error("tls: malformed ECHConfig, invalid length field"))
        }
        let chunk = bytes.slice(data, pos, pos + 4 + config_len)
        let parsed = tls_ech_parse_single(chunk)
        when parsed is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: maybe) => {
                when maybe is {
                    Option.some(value: config) => { configs.push(config) }
                    Option.none => { }
                }
            }
        }
        pos += 4 + config_len
    }
    return Result.ok(value: configs)
}

function tls_ech_validate_dns_name(name: string) -> boolean {
    let n = name.length()
    if n == 0 or n > 253 then { return false }
    let mutable label_len = 0
    let mutable dots = 0
    let mutable label_last_hyphen = false
    let mutable last_label_start = 0
    let mutable i = 0
    while i < n {
        let ch = name[i]
        if ch == '.' then {
            if label_len == 0 or label_last_hyphen then { return false }
            dots += 1
            label_len = 0
            label_last_hyphen = false
            last_label_start = i + 1
        } else if ch == '-' or (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') then {
            if ch == '-' and label_len == 0 then { return false }
            label_len += 1
            if label_len > 63 then { return false }
            if ch == '-' then {
                label_last_hyphen = true
            } else {
                label_last_hyphen = false
            }
        } else {
            return false
        }
        i += 1
    }
    if label_len == 0 or label_last_hyphen then { return false }
    if dots == 0 then { return false }
    // RFC 9849 section 6.1.7: ignore public names whose final label looks
    // like an IPv4 literal (all digits, or 0x/0X followed by hex digits).
    let final_label = name[from last_label_start until n]
    let mutable all_digits = true
    let mutable fi = 0
    while fi < final_label.length() {
        let c = final_label[fi]
        if c < '0' or c > '9' then {
            all_digits = false
        }
        fi += 1
    }
    if all_digits then { return false }
    if final_label.length() >= 2 and final_label[0] == '0' and (final_label[1] == 'x' or final_label[1] == 'X') then {
        let mutable all_hex = true
        let mutable hi = 2
        while hi < final_label.length() {
            let c = final_label[hi]
            let is_hex = (c >= '0' and c <= '9') or (c >= 'a' and c <= 'f') or (c >= 'A' and c <= 'F')
            if not is_hex then {
                all_hex = false
            }
            hi += 1
        }
        if all_hex then { return false }
    }
    return true
}

function tls_ech_kdf_valid(kdf_id: integer) -> boolean {
    let result = hpke.new_kdf(kdf_id)
    when result is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function tls_ech_aead_valid(aead_id: integer) -> boolean {
    if aead_id == 0xffff then { return false }
    let result = hpke.new_aead(aead_id)
    when result is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function tls_ech_config_supported(config: TlsECHConfig) -> Result<unit, Error> {
    if not tls_ech_validate_dns_name(config.public_name) then {
        return Result.error(problem: tls_ech_error("tls: unsupported ECH config public name"))
    }
    let mutable i = 0
    while i < config.extensions.length() {
        let ext_type = config.extensions[i].type_id
        if (ext_type & 0x8000) != 0 then {
            return Result.error(problem: tls_ech_error("tls: unsupported mandatory ECH extension"))
        }
        i += 1
    }
    let kem_result = hpke.new_kem(config.kem_id)
    let mutable kem = hpke.mlkem768()
    when kem_result is {
        Result.error(problem: e) => { return Result.error(problem: tls_ech_error("tls: unsupported ECH KEM")) }
        Result.ok(value: k) => { kem = k }
    }
    let pub_result = hpke.kem_new_public_key(kem, config.public_key)
    when pub_result is {
        Result.error(problem: e) => { return Result.error(problem: tls_ech_error("tls: invalid ECH config public key")) }
        Result.ok(value: _) => { }
    }
    let mutable suite_ok = false
    let mutable si = 0
    while si < config.cipher_suites.length() {
        let suite = config.cipher_suites[si]
        if tls_ech_kdf_valid(suite.kdf_id) and tls_ech_aead_valid(suite.aead_id) then {
            suite_ok = true
        }
        si += 1
    }
    if not suite_ok then {
        return Result.error(problem: tls_ech_error("tls: no supported ECH cipher suite"))
    }
    return Result.ok(value: ())
}

function tls_ech_parse_config_list_valid(data: Bytes) -> Result<[TlsECHConfig], Error> {
    let parsed = tls_ech_parse_config_list(data)
    let mutable configs: [TlsECHConfig] = []
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => { configs = list }
    }
    let mutable valid_configs: [TlsECHConfig] = []
    let mutable i = 0
    while i < configs.length() {
        let check = tls_ech_config_supported(configs[i])
        when check is {
            Result.ok(value: _) => { valid_configs.push(configs[i]) }
            Result.error(problem: _) => { }
        }
        i += 1
    }
    if valid_configs.length() == 0 then {
        return Result.error(problem: tls_ech_error("tls: no supported ECH config"))
    }
    return Result.ok(value: valid_configs)
}

function tls_ech_validate_key(key: TlsEncryptedClientHelloKey) -> Result<unit, Error> {
    let parsed = tls_ech_parse_single(key.config)
    let mutable maybe_config = Option.none
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { maybe_config = m }
    }
    let mutable config = TlsECHConfig(raw: bytes.new(), version: 0, length: 0, config_id: 0, kem_id: 0, public_key: bytes.new(), cipher_suites: [], max_name_length: 0, public_name: "", extensions: [])
    let mutable found = false
    when maybe_config is {
        Option.some(value: c) => {
            config = c
            found = true
        }
        Option.none => { }
    }
    if not found or bytes.length(config.raw) != bytes.length(key.config) then {
        return Result.error(problem: tls_ech_error("tls: invalid ECH config in key"))
    }
    let supported = tls_ech_config_supported(config)
    when supported is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let kem_result = hpke.new_kem(config.kem_id)
    let mutable kem = hpke.mlkem768()
    when kem_result is {
        Result.error(problem: e) => { return Result.error(problem: tls_ech_error("tls: unsupported ECH KEM")) }
        Result.ok(value: k) => { kem = k }
    }
    let priv_result = hpke.kem_new_private_key(kem, key.private_key)
    let mutable priv = HpkePrivateKey(kem: kem, raw: bytes.new(), public: HpkePublicKey(kem: kem, raw: bytes.new()), pq_seed: bytes.new(), curve_raw: bytes.new())
    when priv_result is {
        Result.error(problem: e) => { return Result.error(problem: tls_ech_error("tls: invalid ECH private key")) }
        Result.ok(value: p) => { priv = p }
    }
    let derived_public = hpke.public_key_bytes(hpke.private_key_public_key(priv))
    if not bytes.equal(derived_public, config.public_key) then {
        return Result.error(problem: tls_ech_error("tls: ECH private key does not match config"))
    }
    return Result.ok(value: ())
}

function tls_ech_validate_keys(keys: [TlsEncryptedClientHelloKey]) -> Result<unit, Error> {
    let mutable i = 0
    while i < keys.length() {
        let result = tls_ech_validate_key(keys[i])
        when result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        i += 1
    }
    return Result.ok(value: ())
}

// -------------------------------------------------- RFC 9849 handshake core

record TlsECHParsedExtension {
    kind: integer,
    kdf_id: integer,
    aead_id: integer,
    config_id: integer,
    enc: Bytes,
    payload: Bytes,
}

record TlsECHSelection {
    config: TlsECHConfig,
    kdf_id: integer,
    aead_id: integer,
}

record TlsECHClientSender {
    config_id: integer,
    kdf_id: integer,
    aead_id: integer,
    enc: Bytes,
    sender: HpkeSender,
}

record TlsECHRawExtension {
    type_id: integer,
    data: Bytes,
}

record TlsECHHelloParts {
    prefix: Bytes,
    session_id: Bytes,
    cipher_suites: Bytes,
    compression_methods: Bytes,
    extensions: Bytes,
    end_pos: integer,
}

function tls_ech_append_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_ech_append_u24(out: Bytes, value: integer) {
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_ech_zeros(count: integer) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function tls_ech_int_in_list(items: [integer], wanted: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i += 1
    }
    return false
}

function tls_ech_select_config(configs: [TlsECHConfig]) -> Option<TlsECHSelection> {
    let mutable i = 0
    while i < configs.length() {
        let config = configs[i]
        let supported = tls_ech_config_supported(config)
        let mutable config_ok = false
        when supported is {
            Result.ok(value: _) => { config_ok = true }
            Result.error(problem: _) => { }
        }
        if config_ok then {
            let mutable si = 0
            while si < config.cipher_suites.length() {
                let suite = config.cipher_suites[si]
                if tls_ech_kdf_valid(suite.kdf_id) and tls_ech_aead_valid(suite.aead_id) then {
                    return Option.some(value: TlsECHSelection(config: config, kdf_id: suite.kdf_id, aead_id: suite.aead_id))
                }
                si += 1
            }
        }
        i += 1
    }
    return Option.none
}

function tls_ech_extension_inner() -> Bytes {
    let out = bytes.new()
    bytes.append(out, 1)
    return out
}

function tls_ech_extension_outer(config_id: integer, kdf_id: integer, aead_id: integer, enc: Bytes, payload: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append(out, 0)
    tls_ech_append_u16(out, kdf_id)
    tls_ech_append_u16(out, aead_id)
    bytes.append(out, config_id & 255)
    tls_ech_append_u16(out, bytes.length(enc))
    bytes.append_bytes(out, enc)
    tls_ech_append_u16(out, bytes.length(payload))
    bytes.append_bytes(out, payload)
    return out
}

function tls_ech_parse_extension(data: Bytes) -> Result<TlsECHParsedExtension, Error> {
    if bytes.length(data) < 1 then {
        return Result.error(problem: tls_ech_error("tls: malformed encrypted_client_hello extension"))
    }
    let kind = _runtime_bytes_get(data, 0) & 255
    if kind == 1 then {
        if bytes.length(data) != 1 then {
            return Result.error(problem: tls_ech_error("tls: malformed encrypted_client_hello extension"))
        }
        return Result.ok(value: TlsECHParsedExtension(kind: 1, kdf_id: 0, aead_id: 0, config_id: 0, enc: bytes.new(), payload: bytes.new()))
    }
    if kind != 0 then {
        return Result.error(problem: tls_ech_error("tls: client sent invalid encrypted_client_hello extension"))
    }
    let mutable r = TlsECHReader(data: data, pos: 1)
    let mutable kdf_id = 0
    let mutable aead_id = 0
    let mutable config_id = 0
    let mutable enc = bytes.new()
    let mutable payload = bytes.new()
    let kdf_result = tls_ech_read_u16(r)
    when kdf_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { kdf_id = v }
    }
    let aead_result = tls_ech_read_u16(r)
    when aead_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { aead_id = v }
    }
    let id_result = tls_ech_read_u8(r)
    when id_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { config_id = v }
    }
    let enc_result = tls_ech_read_vec16(r)
    when enc_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { enc = v }
    }
    let payload_result = tls_ech_read_vec16(r)
    when payload_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { payload = v }
    }
    if r.pos != bytes.length(data) or bytes.length(payload) == 0 then {
        return Result.error(problem: tls_ech_error("tls: malformed encrypted_client_hello extension"))
    }
    return Result.ok(value: TlsECHParsedExtension(kind: 0, kdf_id: kdf_id, aead_id: aead_id, config_id: config_id, enc: enc, payload: payload))
}

function tls_ech_pad_inner_hello(body: Bytes, max_name_length: integer, server_name_length: integer, has_server_name: boolean) -> Bytes {
    let mutable pad = 0
    if has_server_name then {
        if max_name_length > server_name_length then {
            pad = max_name_length - server_name_length
        }
    } else {
        pad = max_name_length + 9
    }
    let total = bytes.length(body) + pad
    let round_pad = 31 - ((total - 1) % 32)
    pad += round_pad
    let out = bytes.copy(body)
    let mutable i = 0
    while i < pad {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function tls_ech_new_sender(selection: TlsECHSelection) -> Result<TlsECHClientSender, Error> {
    let config = selection.config
    let kem_result = hpke.new_kem(config.kem_id)
    let mutable kem = hpke.mlkem768()
    when kem_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: k) => { kem = k }
    }
    let pk_result = hpke.kem_new_public_key(kem, config.public_key)
    let mutable pk = HpkePublicKey(kem: kem, raw: bytes.new())
    when pk_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: k) => { pk = k }
    }
    let kdf_result = hpke.new_kdf(selection.kdf_id)
    let mutable kdf = hpke.hkdfsha256()
    when kdf_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: k) => { kdf = k }
    }
    let aead_result = hpke.new_aead(selection.aead_id)
    let mutable aead = hpke.aes128gcm()
    when aead_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: k) => { aead = k }
    }
    let info = bytes.new()
    bytes.append_string(info, "tls ech")
    bytes.append(info, 0)
    bytes.append_bytes(info, config.raw)
    let sender_result = hpke.new_sender(pk, kdf, aead, info)
    let mutable enc = bytes.new()
    let mutable sender = HpkeSender(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when sender_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (enc_value, sender_value) = pair
            enc = enc_value
            sender = sender_value
        }
    }
    return Result.ok(value: TlsECHClientSender(config_id: config.config_id, kdf_id: selection.kdf_id, aead_id: selection.aead_id, enc: enc, sender: sender))
}

function tls_ech_seal(mutable ctx: TlsECHClientSender, aad: Bytes, plaintext: Bytes) -> Result<Bytes, Error> {
    let mutable sender = ctx.sender
    let sealed = hpke.sender_seal(sender, aad, plaintext)
    ctx.sender = sender
    return sealed
}

function tls_ech_try_decrypt(key: TlsEncryptedClientHelloKey, parsed: TlsECHParsedExtension, aad: Bytes) -> Result<Option<Bytes>, Error> {
    let parsed_config = tls_ech_parse_single(key.config)
    let mutable maybe = Option.none
    when parsed_config is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { maybe = m }
    }
    let mutable config = TlsECHConfig(raw: bytes.new(), version: 0, length: 0, config_id: 0, kem_id: 0, public_key: bytes.new(), cipher_suites: [], max_name_length: 0, public_name: "", extensions: [])
    let mutable found = false
    when maybe is {
        Option.some(value: c) => {
            config = c
            found = true
        }
        Option.none => { }
    }
    if not found then {
        return Result.error(problem: tls_ech_error("tls: invalid ECH config in key"))
    }
    if bytes.length(config.raw) != bytes.length(key.config) then {
        return Result.error(problem: tls_ech_error("tls: invalid ECH config in key"))
    }
    if config.config_id != parsed.config_id then {
        return Result.ok(value: Option.none)
    }
    let mutable suite_ok = false
    let mutable si = 0
    while si < config.cipher_suites.length() {
        let suite = config.cipher_suites[si]
        if suite.kdf_id == parsed.kdf_id and suite.aead_id == parsed.aead_id then {
            suite_ok = true
        }
        si += 1
    }
    if not suite_ok then {
        return Result.ok(value: Option.none)
    }
    if not tls_ech_kdf_valid(parsed.kdf_id) or not tls_ech_aead_valid(parsed.aead_id) then {
        return Result.ok(value: Option.none)
    }
    let kem_result = hpke.new_kem(config.kem_id)
    let mutable kem = hpke.mlkem768()
    when kem_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: k) => { kem = k }
    }
    let priv_result = hpke.kem_new_private_key(kem, key.private_key)
    let mutable priv = HpkePrivateKey(kem: kem, raw: bytes.new(), public: HpkePublicKey(kem: kem, raw: bytes.new()), pq_seed: bytes.new(), curve_raw: bytes.new())
    when priv_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { priv = p }
    }
    let derived_public = hpke.public_key_bytes(hpke.private_key_public_key(priv))
    if not bytes.equal(derived_public, config.public_key) then {
        return Result.error(problem: tls_ech_error("tls: ECH private key does not match config"))
    }
    let kdf_result = hpke.new_kdf(parsed.kdf_id)
    let mutable kdf = hpke.hkdfsha256()
    when kdf_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: k) => { kdf = k }
    }
    let aead_result = hpke.new_aead(parsed.aead_id)
    let mutable aead = hpke.aes128gcm()
    when aead_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: k) => { aead = k }
    }
    let info = bytes.new()
    bytes.append_string(info, "tls ech")
    bytes.append(info, 0)
    bytes.append_bytes(info, key.config)
    let recipient_result = hpke.new_recipient(parsed.enc, priv, kdf, aead, info)
    let mutable recipient = HpkeRecipient(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when recipient_result is {
        Result.error(problem: _) => { return Result.ok(value: Option.none) }
        Result.ok(value: r) => { recipient = r }
    }
    let opened = hpke.recipient_open(recipient, aad, parsed.payload)
    when opened is {
        Result.error(problem: _) => { return Result.ok(value: Option.none) }
        Result.ok(value: plaintext) => { return Result.ok(value: Option.some(value: plaintext)) }
    }
    return Result.ok(value: Option.none)
}

function tls_ech_hkdf_expand_label(secret: Bytes, label: string, context: Bytes, length: integer) -> Result<Bytes, Error> {
    let full_label = "tls13 " + label
    let info = bytes.new()
    tls_ech_append_u16(info, length)
    bytes.append(info, full_label.length() & 255)
    bytes.append_string(info, full_label)
    bytes.append(info, context.length() & 255)
    bytes.append_bytes(info, context)
    return crypto.hkdf_expand(secret, info, length)
}

function tls_ech_accept_confirmation(inner_random: Bytes, transcript_hash: Bytes, hrr: boolean) -> Result<Bytes, Error> {
    let salt = tls_ech_zeros(32)
    let prk = crypto.hkdf_extract(salt, inner_random)
    if hrr then {
        return tls_ech_hkdf_expand_label(prk, "hrr ech accept confirmation", transcript_hash, 8)
    }
    return tls_ech_hkdf_expand_label(prk, "ech accept confirmation", transcript_hash, 8)
}

function tls_ech_retry_config_list(keys: [TlsEncryptedClientHelloKey]) -> Result<Bytes, Error> {
    let body = bytes.new()
    let mutable count = 0
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        if key.send_as_retry then {
            let validated = tls_ech_validate_key(key)
            when validated is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
            bytes.append_bytes(body, key.config)
            count += 1
        }
        i += 1
    }
    if count == 0 then {
        return Result.ok(value: bytes.new())
    }
    let out = bytes.new()
    tls_ech_append_u16(out, bytes.length(body))
    bytes.append_bytes(out, body)
    return Result.ok(value: out)
}

function tls_ech_parse_hello_parts(body: Bytes) -> Result<TlsECHHelloParts, Error> {
    let total = bytes.length(body)
    if total < 38 then {
        return Result.error(problem: tls_ech_error("tls: malformed ClientHello"))
    }
    let prefix = bytes.slice(body, 0, 34)
    let mutable pos = 34
    let sid_len = _runtime_bytes_get(body, pos) & 255
    pos += 1
    if pos + sid_len > total then {
        return Result.error(problem: tls_ech_error("tls: malformed ClientHello"))
    }
    let sid = bytes.slice(body, pos, pos + sid_len)
    pos += sid_len
    if pos + 2 > total then {
        return Result.error(problem: tls_ech_error("tls: malformed ClientHello"))
    }
    let suites_len = ((_runtime_bytes_get(body, pos) & 255) << 8) | (_runtime_bytes_get(body, pos + 1) & 255)
    let suites_start = pos
    pos += 2
    if pos + suites_len > total then {
        return Result.error(problem: tls_ech_error("tls: malformed ClientHello"))
    }
    let suites = bytes.slice(body, suites_start, pos + suites_len)
    pos += suites_len
    if pos + 1 > total then {
        return Result.error(problem: tls_ech_error("tls: malformed ClientHello"))
    }
    let comp_len = _runtime_bytes_get(body, pos) & 255
    let comp_start = pos
    pos += 1
    if pos + comp_len > total then {
        return Result.error(problem: tls_ech_error("tls: malformed ClientHello"))
    }
    let comp = bytes.slice(body, comp_start, pos + comp_len)
    pos += comp_len
    if pos + 2 > total then {
        return Result.error(problem: tls_ech_error("tls: malformed ClientHello"))
    }
    let exts_len = ((_runtime_bytes_get(body, pos) & 255) << 8) | (_runtime_bytes_get(body, pos + 1) & 255)
    pos += 2
    if pos + exts_len > total then {
        return Result.error(problem: tls_ech_error("tls: malformed ClientHello"))
    }
    let exts = bytes.slice(body, pos, pos + exts_len)
    pos += exts_len
    return Result.ok(value: TlsECHHelloParts(prefix: prefix, session_id: sid, cipher_suites: suites, compression_methods: comp, extensions: exts, end_pos: pos))
}

function tls_ech_parse_raw_extensions(data: Bytes) -> Result<[TlsECHRawExtension], Error> {
    let mutable out: [TlsECHRawExtension] = []
    let mutable pos = 0
    let total = bytes.length(data)
    while pos < total {
        if pos + 4 > total then {
            return Result.error(problem: tls_ech_error("tls: malformed ClientHello extension"))
        }
        let ext_type = ((_runtime_bytes_get(data, pos) & 255) << 8) | (_runtime_bytes_get(data, pos + 1) & 255)
        let ext_len = ((_runtime_bytes_get(data, pos + 2) & 255) << 8) | (_runtime_bytes_get(data, pos + 3) & 255)
        pos += 4
        if pos + ext_len > total then {
            return Result.error(problem: tls_ech_error("tls: malformed ClientHello extension"))
        }
        out.push(TlsECHRawExtension(type_id: ext_type, data: bytes.slice(data, pos, pos + ext_len)))
        pos += ext_len
    }
    return Result.ok(value: out)
}

function tls_ech_client_hello_ext_span(body: Bytes, wanted: integer) -> Result<Option<(integer, integer)>, Error> {
    let parts_result = tls_ech_parse_hello_parts(body)
    let mutable parts = TlsECHHelloParts(prefix: bytes.new(), session_id: bytes.new(), cipher_suites: bytes.new(), compression_methods: bytes.new(), extensions: bytes.new(), end_pos: 0)
    when parts_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { parts = p }
    }
    let exts_start = parts.end_pos - bytes.length(parts.extensions)
    let total = bytes.length(parts.extensions)
    let mutable pos = 0
    while pos < total {
        if pos + 4 > total then {
            return Result.error(problem: tls_ech_error("tls: malformed ClientHello extension"))
        }
        let ext_type = ((_runtime_bytes_get(parts.extensions, pos) & 255) << 8) | (_runtime_bytes_get(parts.extensions, pos + 1) & 255)
        let ext_len = ((_runtime_bytes_get(parts.extensions, pos + 2) & 255) << 8) | (_runtime_bytes_get(parts.extensions, pos + 3) & 255)
        pos += 4
        if pos + ext_len > total then {
            return Result.error(problem: tls_ech_error("tls: malformed ClientHello extension"))
        }
        if ext_type == wanted then {
            return Result.ok(value: Option.some(value: (exts_start + pos, ext_len)))
        }
        pos += ext_len
    }
    return Result.ok(value: Option.none)
}

function tls_ech_client_hello_extension_data(body: Bytes, wanted: integer) -> Result<Option<Bytes>, Error> {
    let span_result = tls_ech_client_hello_ext_span(body, wanted)
    let mutable maybe = Option.none
    when span_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { maybe = m }
    }
    when maybe is {
        Option.none => { return Result.ok(value: Option.none) }
        Option.some(value: pair) => {
            let (start, len) = pair
            return Result.ok(value: Option.some(value: bytes.slice(body, start, start + len)))
        }
    }
    return Result.ok(value: Option.none)
}

function tls_ech_outer_payload_span(body: Bytes) -> Result<(integer, integer), Error> {
    let span_result = tls_ech_client_hello_ext_span(body, 0xfe0d)
    let mutable maybe = Option.none
    when span_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { maybe = m }
    }
    let mutable start = 0
    let mutable len = 0
    when maybe is {
        Option.none => { return Result.error(problem: tls_ech_error("tls: missing encrypted_client_hello extension")) }
        Option.some(value: pair) => {
            let (s, l) = pair
            start = s
            len = l
        }
    }
    if len < 10 then {
        return Result.error(problem: tls_ech_error("tls: malformed encrypted_client_hello extension"))
    }
    if (_runtime_bytes_get(body, start) & 255) != 0 then {
        return Result.error(problem: tls_ech_error("tls: malformed encrypted_client_hello extension"))
    }
    let enc_len = ((_runtime_bytes_get(body, start + 6) & 255) << 8) | (_runtime_bytes_get(body, start + 7) & 255)
    let payload_len_off = 8 + enc_len
    if payload_len_off + 2 > len then {
        return Result.error(problem: tls_ech_error("tls: malformed encrypted_client_hello extension"))
    }
    let payload_len = ((_runtime_bytes_get(body, start + payload_len_off) & 255) << 8) | (_runtime_bytes_get(body, start + payload_len_off + 1) & 255)
    let payload_start = start + payload_len_off + 2
    if payload_len_off + 2 + payload_len != len then {
        return Result.error(problem: tls_ech_error("tls: malformed encrypted_client_hello extension"))
    }
    return Result.ok(value: (payload_start, payload_len))
}

function tls_ech_outer_aad(body: Bytes) -> Result<Bytes, Error> {
    let span_result = tls_ech_outer_payload_span(body)
    let mutable start = 0
    let mutable len = 0
    when span_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (s, l) = pair
            start = s
            len = l
        }
    }
    let out = bytes.copy(body)
    let mutable i = 0
    while i < len {
        _runtime_bytes_set(out, start + i, 0)
        i += 1
    }
    return Result.ok(value: out)
}

function tls_ech_install_outer_payload(body: Bytes, payload: Bytes) -> Result<Bytes, Error> {
    let span_result = tls_ech_outer_payload_span(body)
    let mutable start = 0
    let mutable len = 0
    when span_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (s, l) = pair
            start = s
            len = l
        }
    }
    if bytes.length(payload) != len then {
        return Result.error(problem: tls_ech_error("tls: encrypted_client_hello payload length mismatch"))
    }
    let out = bytes.copy(body)
    let mutable i = 0
    while i < len {
        _runtime_bytes_set(out, start + i, _runtime_bytes_get(payload, i))
        i += 1
    }
    return Result.ok(value: out)
}

function tls_ech_decode_inner_client_hello(outer_body: Bytes, encoded: Bytes) -> Result<Bytes, Error> {
    let outer_result = tls_ech_parse_hello_parts(outer_body)
    let inner_result = tls_ech_parse_hello_parts(encoded)
    let mutable outer = TlsECHHelloParts(prefix: bytes.new(), session_id: bytes.new(), cipher_suites: bytes.new(), compression_methods: bytes.new(), extensions: bytes.new(), end_pos: 0)
    let mutable inner = TlsECHHelloParts(prefix: bytes.new(), session_id: bytes.new(), cipher_suites: bytes.new(), compression_methods: bytes.new(), extensions: bytes.new(), end_pos: 0)
    when outer_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { outer = p }
    }
    when inner_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { inner = p }
    }
    if bytes.length(inner.session_id) != 0 then {
        return Result.error(problem: tls_ech_error("tls: invalid inner client hello"))
    }
    let mutable pi = inner.end_pos
    while pi < bytes.length(encoded) {
        if (_runtime_bytes_get(encoded, pi) & 255) != 0 then {
            return Result.error(problem: tls_ech_error("tls: invalid inner client hello"))
        }
        pi += 1
    }
    let outer_exts_result = tls_ech_parse_raw_extensions(outer.extensions)
    let inner_exts_result = tls_ech_parse_raw_extensions(inner.extensions)
    let mutable outer_exts: [TlsECHRawExtension] = []
    let mutable inner_exts: [TlsECHRawExtension] = []
    when outer_exts_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => { outer_exts = list }
    }
    when inner_exts_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => { inner_exts = list }
    }
    let rebuilt = bytes.new()
    let mutable outer_index = 0
    let mutable outer_extensions_seen = false
    let mutable ii = 0
    while ii < inner_exts.length() {
        let ext = inner_exts[ii]
        if ext.type_id == 0xfd00 then {
            if outer_extensions_seen then {
                return Result.error(problem: tls_ech_error("tls: invalid outer extensions"))
            }
            outer_extensions_seen = true
            let data = ext.data
            if bytes.length(data) < 3 then {
                return Result.error(problem: tls_ech_error("tls: invalid outer extensions"))
            }
            let list_len = _runtime_bytes_get(data, 0) & 255
            if list_len + 1 != bytes.length(data) or list_len == 0 or list_len % 2 != 0 then {
                return Result.error(problem: tls_ech_error("tls: invalid outer extensions"))
            }
            let mutable referenced: [integer] = []
            let mutable p = 1
            while p + 2 <= bytes.length(data) {
                let referenced_type = ((_runtime_bytes_get(data, p) & 255) << 8) | (_runtime_bytes_get(data, p + 1) & 255)
                p += 2
                if referenced_type == 0xfe0d or referenced_type == 0xfd00 then {
                    return Result.error(problem: tls_ech_error("tls: invalid outer extensions"))
                }
                if tls_ech_int_in_list(referenced, referenced_type) then {
                    return Result.error(problem: tls_ech_error("tls: invalid outer extensions"))
                }
                referenced.push(referenced_type)
                let mutable found = false
                while outer_index < outer_exts.length() and not found {
                    if outer_exts[outer_index].type_id == referenced_type then {
                        found = true
                    } else {
                        outer_index += 1
                    }
                }
                if not found then {
                    return Result.error(problem: tls_ech_error("tls: invalid outer extensions"))
                }
                let chosen = outer_exts[outer_index]
                tls_ech_append_u16(rebuilt, chosen.type_id)
                tls_ech_append_u16(rebuilt, bytes.length(chosen.data))
                bytes.append_bytes(rebuilt, chosen.data)
                outer_index += 1
            }
        } else {
            tls_ech_append_u16(rebuilt, ext.type_id)
            tls_ech_append_u16(rebuilt, bytes.length(ext.data))
            bytes.append_bytes(rebuilt, ext.data)
        }
        ii += 1
    }
    let rebuilt_exts_result = tls_ech_parse_raw_extensions(rebuilt)
    let mutable rebuilt_exts: [TlsECHRawExtension] = []
    when rebuilt_exts_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => { rebuilt_exts = list }
    }
    let mutable ech_inner_ok = false
    let mutable has_tls13 = false
    let mutable bad_version = false
    let mutable ei = 0
    while ei < rebuilt_exts.length() {
        let ext = rebuilt_exts[ei]
        if ext.type_id == 0xfe0d then {
            if bytes.length(ext.data) != 1 or (_runtime_bytes_get(ext.data, 0) & 255) != 1 then {
                return Result.error(problem: tls_ech_error("tls: client sent invalid encrypted_client_hello extension"))
            }
            ech_inner_ok = true
        } else if ext.type_id == 43 then {
            let d = ext.data
            if bytes.length(d) >= 1 then {
                let versions_len = _runtime_bytes_get(d, 0) & 255
                let mutable vp = 1
                let mutable vend = 1 + versions_len
                if vend > bytes.length(d) then { vend = bytes.length(d) }
                while vp + 2 <= vend {
                    let v = ((_runtime_bytes_get(d, vp) & 255) << 8) | (_runtime_bytes_get(d, vp + 1) & 255)
                    if v == 0x0304 then {
                        has_tls13 = true
                    } else if v < 0x0304 then {
                        let hi = (v >> 8) & 255
                        let lo = v & 255
                        let is_grease = ((hi & 0x0f) == 0x0a) and ((lo & 0x0f) == 0x0a) and hi == lo
                        if not is_grease then { bad_version = true }
                    }
                    vp += 2
                }
            }
        }
        ei += 1
    }
    if not ech_inner_ok then {
        return Result.error(problem: tls_ech_error("tls: client sent invalid encrypted_client_hello extension"))
    }
    if bad_version or not has_tls13 then {
        return Result.error(problem: tls_ech_error("tls: client sent encrypted_client_hello extension with unsupported versions"))
    }
    let body = bytes.new()
    bytes.append_bytes(body, inner.prefix)
    bytes.append(body, bytes.length(outer.session_id) & 255)
    bytes.append_bytes(body, outer.session_id)
    bytes.append_bytes(body, inner.cipher_suites)
    bytes.append_bytes(body, inner.compression_methods)
    tls_ech_append_u16(body, bytes.length(rebuilt))
    bytes.append_bytes(body, rebuilt)
    let message = bytes.new()
    bytes.append(message, 1)
    tls_ech_append_u24(message, bytes.length(body))
    bytes.append_bytes(message, body)
    return Result.ok(value: message)
}
