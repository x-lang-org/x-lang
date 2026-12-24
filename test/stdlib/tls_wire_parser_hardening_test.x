import bytes
import errors
import testing
import tls

function put_u16(out: Bytes, v: integer) {
    bytes.append(out, (v >> 8) & 255)
    bytes.append(out, v & 255)
}

function put_u24(out: Bytes, v: integer) {
    bytes.append(out, (v >> 16) & 255)
    bytes.append(out, (v >> 8) & 255)
    bytes.append(out, v & 255)
}

function server_hello_with(extensions: [Bytes]) -> Bytes {
    let out = bytes.new()
    put_u16(out, 0x0303)
    let mutable i = 0
    while i < 32 {
        bytes.append(out, 0x11)
        i += 1
    }
    bytes.append(out, 0)
    put_u16(out, 0x1301)
    bytes.append(out, 0)
    let ext_bytes = bytes.new()
    i = 0
    while i < extensions.length() {
        bytes.append_bytes(ext_bytes, extensions[i])
        i += 1
    }
    put_u16(out, bytes.length(ext_bytes))
    bytes.append_bytes(out, ext_bytes)
    return out
}

function ext_supported_version(version: integer) -> Bytes {
    let e = bytes.new()
    put_u16(e, 43)
    put_u16(e, 2)
    put_u16(e, version)
    return e
}

function ext_key_share(group: integer, key_len: integer) -> Bytes {
    let e = bytes.new()
    put_u16(e, 51)
    put_u16(e, 4 + key_len)
    put_u16(e, group)
    put_u16(e, key_len)
    let mutable i = 0
    while i < key_len {
        bytes.append(e, 7)
        i += 1
    }
    return e
}

function ext_alpn(list_len: integer, name_len: integer) -> Bytes {
    let e = bytes.new()
    put_u16(e, 16)
    put_u16(e, 2 + list_len)
    put_u16(e, list_len)
    bytes.append(e, name_len)
    let mutable i = 0
    while i < name_len {
        bytes.append(e, 104)
        i += 1
    }
    return e
}


function put_u8(out: Bytes, v: integer) {
    bytes.append(out, v & 255)
}

function ext_client_supported_versions(versions: [integer]) -> Bytes {
    let e = bytes.new()
    put_u16(e, 43)
    let inner = bytes.new()
    let mutable i = 0
    while i < versions.length() {
        put_u16(inner, versions[i])
        i += 1
    }
    put_u16(e, 1 + bytes.length(inner))
    put_u8(e, bytes.length(inner))
    bytes.append_bytes(e, inner)
    return e
}

function ext_client_key_share(pairs: [integer]) -> Bytes {
    let e = bytes.new()
    put_u16(e, 51)
    let inner = bytes.new()
    let mutable i = 0
    while i + 1 < pairs.length() {
        put_u16(inner, pairs[i])
        let klen = pairs[i + 1]
        put_u16(inner, klen)
        let mutable j = 0
        while j < klen {
            put_u8(inner, 7)
            j += 1
        }
        i += 2
    }
    put_u16(e, 2 + bytes.length(inner))
    put_u16(e, bytes.length(inner))
    bytes.append_bytes(e, inner)
    return e
}

function ext_client_groups(groups: [integer]) -> Bytes {
    let e = bytes.new()
    put_u16(e, 10)
    let inner = bytes.new()
    let mutable i = 0
    while i < groups.length() {
        put_u16(inner, groups[i])
        i += 1
    }
    put_u16(e, 2 + bytes.length(inner))
    put_u16(e, bytes.length(inner))
    bytes.append_bytes(e, inner)
    return e
}

function ext_client_raw(ext_type: integer, data: Bytes) -> Bytes {
    let e = bytes.new()
    put_u16(e, ext_type)
    put_u16(e, bytes.length(data))
    bytes.append_bytes(e, data)
    return e
}

function client_hello_with(extensions: [Bytes]) -> Bytes {
    let out = bytes.new()
    put_u16(out, 0x0303)
    let mutable i = 0
    while i < 32 {
        put_u8(out, 0x33)
        i += 1
    }
    put_u8(out, 0)
    put_u16(out, 2)
    put_u16(out, 0x1301)
    put_u8(out, 1)
    put_u8(out, 0)
    let ext_bytes = bytes.new()
    i = 0
    while i < extensions.length() {
        bytes.append_bytes(ext_bytes, extensions[i])
        i += 1
    }
    put_u16(out, bytes.length(ext_bytes))
    bytes.append_bytes(out, ext_bytes)
    return out
}

function expect_client_error(label: string, result: Result<TlsClientHello, Error>) {
    when result is {
        Result.ok(value: v) => { let _ = v; testing.fail(label + ": invalid ClientHello accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, label + ": error message") }
    }
}
function expect_error(label: string, result: Result<TlsServerHello, Error>) {
    when result is {
        Result.ok(value: _) => { testing.fail(label + ": invalid ServerHello accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, label + ": error message") }
    }
}

function main() {
    let valid = server_hello_with([ext_supported_version(772), ext_key_share(29, 32), ext_alpn(3, 2)])
    when tls.parse_server_hello(valid) is {
        Result.ok(value: hello) => {
            testing.equal(hello.cipher_suite, 4865, "valid suite")
            testing.equal(bytes.length(hello.key_share), 32, "valid key share")
            testing.equal(hello.negotiated_protocol, "hh", "valid alpn")
        }
        Result.error(problem: e) => { testing.fail("valid ServerHello rejected: " + e.message) }
    }
    expect_error("duplicate supported_versions", tls.parse_server_hello(server_hello_with([ext_supported_version(772), ext_supported_version(772), ext_key_share(29, 32)])))
    expect_error("duplicate key_share", tls.parse_server_hello(server_hello_with([ext_supported_version(772), ext_key_share(29, 32), ext_key_share(29, 32)])))
    expect_error("duplicate ALPN", tls.parse_server_hello(server_hello_with([ext_supported_version(772), ext_key_share(29, 32), ext_alpn(3, 2), ext_alpn(3, 2)])))
    let bad_sv = bytes.new()
    put_u16(bad_sv, 43)
    put_u16(bad_sv, 3)
    bytes.append_bytes(bad_sv, bytes.from_string("\x03\x04\x03"))
    expect_error("wrong supported_versions length", tls.parse_server_hello(server_hello_with([bad_sv, ext_key_share(29, 32)])))
    expect_error("missing supported_versions", tls.parse_server_hello(server_hello_with([ext_key_share(29, 32)])))
    expect_error("missing key_share", tls.parse_server_hello(server_hello_with([ext_supported_version(772)])))
    expect_error("wrong key_share group", tls.parse_server_hello(server_hello_with([ext_supported_version(772), ext_key_share(23, 32)])))
    expect_error("short X25519 key", tls.parse_server_hello(server_hello_with([ext_supported_version(772), ext_key_share(29, 31)])))
    let bad_ks = bytes.new()
    put_u16(bad_ks, 51)
    put_u16(bad_ks, 37)
    put_u16(bad_ks, 29)
    put_u16(bad_ks, 32)
    bytes.append_bytes(bad_ks, bytes.from_string("0123456789abcdefghijklmnopqrstuv"))
    expect_error("key_share length mismatch", tls.parse_server_hello(server_hello_with([ext_supported_version(772), bad_ks])))
    expect_error("ALPN list length mismatch", tls.parse_server_hello(server_hello_with([ext_supported_version(772), ext_key_share(29, 32), ext_alpn(4, 2)])))
    expect_error("ALPN zero name", tls.parse_server_hello(server_hello_with([ext_supported_version(772), ext_key_share(29, 32), ext_alpn(1, 0)])))
    let long_sid = bytes.new()
    put_u16(long_sid, 0x0303)
    bytes.append_bytes(long_sid, strings_repeat_byte(0x22, 32))
    bytes.append(long_sid, 33)
    put_u16(long_sid, 0x1301)
    bytes.append(long_sid, 0)
    put_u16(long_sid, 0)
    expect_error("session id too long", tls.parse_server_hello(long_sid))
        // ClientHello extension length/duplicate hardening.
    let ch_ok = client_hello_with([ext_client_supported_versions([772]), ext_client_key_share([29, 32]), ext_client_groups([29])])
    when tls.parse_client_hello(ch_ok) is {
        Result.ok(value: ch) => {
            let _ = ch
            testing.is_true(ch.supported_tls13, "client supported tls13")
            testing.equal(ch.supported_versions.length(), 1, "client versions count")
            testing.equal(ch.supported_versions[0], 772, "client version value")
            testing.equal(bytes.length(ch.x25519_key_share), 32, "client key share parse")
            testing.equal(ch.supported_curves.length(), 1, "client groups count")
        }
        Result.error(problem: e) => { testing.fail("valid ClientHello rejected: " + e.message) }
    }
    let bad_versions = bytes.new()
    bytes.append_bytes(bad_versions, bytes.from_string("\x04\x03\x04"))
    bytes.append_bytes(bad_versions, bytes.from_string("\x00"))
    let bad_ks_client = bytes.new()
    bytes.append_bytes(bad_ks_client, bytes.from_string("\x00\x08\x00\x1d\x00\x20"))
    bytes.append_bytes(bad_ks_client, bytes.from_string("0123456789abcdefghijklmnopqrstuv"))
    expect_client_error("odd supported_versions", tls.parse_client_hello(client_hello_with([ext_client_raw(43, bytes.from_string("\x03\x04\x03"))])))
    expect_client_error("zero supported_versions", tls.parse_client_hello(client_hello_with([ext_client_raw(43, bytes.new())])))
    expect_client_error("version list mismatch", tls.parse_client_hello(client_hello_with([ext_client_raw(43, bad_versions)])))
    expect_client_error("odd supported_groups", tls.parse_client_hello(client_hello_with([ext_client_raw(10, bytes.from_string("\x00\x03\x00\x1d\x00"))])))
    expect_client_error("groups mismatch", tls.parse_client_hello(client_hello_with([ext_client_raw(10, bytes.from_string("\x00\x04\x00\x1d"))])))
    expect_client_error("key_share mismatch", tls.parse_client_hello(client_hello_with([ext_client_raw(51, bad_ks_client)])))
    expect_client_error("duplicate transport params", tls.parse_client_hello(client_hello_with([ext_client_raw(57, bytes.from_string("\x00\x01")), ext_client_raw(57, bytes.from_string("\x00\x01"))])))
    // Session ID > 32 bytes and empty compression methods are malformed.
    let long_sid_ch = bytes.new()
    put_u16(long_sid_ch, 0x0303)
    let mutable k = 0
    while k < 32 { put_u8(long_sid_ch, 0x44); k += 1 }
    put_u8(long_sid_ch, 33)
    k = 0
    while k < 33 { put_u8(long_sid_ch, 0x55); k += 1 }
    put_u16(long_sid_ch, 2)
    put_u16(long_sid_ch, 0x1301)
    put_u8(long_sid_ch, 1)
    put_u8(long_sid_ch, 0)
    put_u16(long_sid_ch, 0)
    expect_client_error("client session id too long", tls.parse_client_hello(long_sid_ch))
    let empty_comp = bytes.new()
    put_u16(empty_comp, 0x0303)
    k = 0
    while k < 32 { put_u8(empty_comp, 0x55); k += 1 }
    put_u8(empty_comp, 0)
    put_u16(empty_comp, 2)
    put_u16(empty_comp, 0x1301)
    put_u8(empty_comp, 0)
    put_u16(empty_comp, 0)
    expect_client_error("client empty compression", tls.parse_client_hello(empty_comp))
    print("tls wire parser hardening ok")
}

function strings_repeat_byte(value: integer, count: integer) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < count {
        bytes.append(out, value)
        i += 1
    }
    return out
}
