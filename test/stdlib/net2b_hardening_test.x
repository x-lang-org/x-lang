import bytes
import cookiejar
import errors
import gurlx
import http
import mail
import mime
import netdns
import netip
import neturl
import strings
import testing
import textproto
import websocket

function buf(s: string) -> Bytes {
    return bytes.from_string(s)
}

function byte_at(data: Bytes, index: integer) -> integer {
    let mutable out = -1
    when bytes.get(data, index) is {
        Option.some(value: v) => { out = v }
        Option.none => { }
    }
    return out
}

function url_of(scheme: string, host: string, path: string) -> Url {
    return Url(scheme: scheme, host: host, port: 443, path: path, query: "", fragment: "")
}

function main() {
    test_websocket()
    test_mail()
    test_cookiejar()
    test_textproto()
    test_neturl()
    test_netdns()
    test_gurlx()
    test_mime()
    print("net2b hardening ok")
}

function test_websocket() {
    testing.equal(websocket.opcode_code(WsOpcode.text), 1, "ws opcode text")
    let key = "dGhlIHNhbXBsZSBub25jZQ=="
    let accept = "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="
    testing.is_true(websocket.validate_key(key), "ws valid key")
    testing.is_false(websocket.validate_key("short"), "ws short key")
    testing.is_false(websocket.validate_key("not valid base64!!!"), "ws bad base64 key")
    testing.is_true(websocket.verify_accept(key, accept), "ws verify accept")
    testing.is_false(websocket.verify_accept(key, "wrong"), "ws verify wrong accept")
    let resp = "HTTP/1.1 101 Switching Protocols\r\nX-Sec-WebSocket-Accept: fake\r\nSec-WebSocket-Accept: " + accept + "\r\n\r\nbody Sec-WebSocket-Accept: fake"
    when websocket.parse_accept_header(resp) is {
        Option.some(value: a) => { testing.equal(a, accept, "ws accept header scan") }
        Option.none => { testing.fail("ws accept header missing") }
    }
    let resp_body = "HTTP/1.1 101\r\n\r\nSec-WebSocket-Accept: " + accept
    when websocket.parse_accept_header(resp_body) is {
        Option.some(value: a) => { testing.fail("ws accepted body header") }
        Option.none => { }
    }
    let folded = "HTTP/1.1 101\r\nSec-WebSocket-Accept: " + accept + "\r\nConnection: keep-alive,\r\n Upgrade\r\n\r\n"
    let vals = websocket.header_values(folded, "sec-websocket-accept")
    testing.equal(vals.length(), 1, "ws header value count")
    testing.equal(vals[0], accept, "ws header value unfold case")
    testing.is_true(websocket.header_has_token(folded, "Connection", "upgrade"), "ws connection token multi")
    let req = "GET /chat HTTP/1.1\r\nHost: server.example.com\r\nUpgrade: websocket\r\nConnection: keep-alive, Upgrade\r\nSec-WebSocket-Key: " + key + "\r\nSec-WebSocket-Version: 13\r\n\r\n"
    when websocket.server_handshake(req) is {
        Result.ok(value: pair) => {
            let (response, returned_key) = pair
            testing.equal(returned_key, key, "ws server key")
            testing.is_true(strings.contains(response, accept), "ws server accept response")
            testing.is_true(strings.contains(response, "101"), "ws server 101 response")
        }
        Result.error(problem: e) => { testing.fail("ws server handshake: " + e.message) }
    }
    let bad_req = "GET /chat HTTP/1.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: " + key + "\r\nSec-WebSocket-Version: 13\r\n\r\n"
    testing.is_true(errors.is_kind(websocket.server_handshake(bad_req), ErrorKind.invalid_data), "ws missing host")
    let bad_req2 = "GET /chat HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: " + key + "\r\nSec-WebSocket-Key: " + key + "\r\nSec-WebSocket-Version: 13\r\n\r\n"
    testing.is_true(errors.is_kind(websocket.server_handshake(bad_req2), ErrorKind.invalid_data), "ws duplicate key")
    let bad_req3 = "GET /chat HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: short\r\nSec-WebSocket-Version: 13\r\n\r\n"
    testing.is_true(errors.is_kind(websocket.server_handshake(bad_req3), ErrorKind.invalid_data), "ws bad key")
    let payload = bytes.new()
    let mutable i = 0
    while i < 66000 {
        bytes.append(payload, i & 255)
        i += 1
    }
    let mask = bytes.new()
    bytes.append(mask, 17)
    bytes.append(mask, 34)
    bytes.append(mask, 51)
    bytes.append(mask, 68)
    when websocket.encode_frame(2, payload, mask) is {
        Result.ok(value: encoded) => {
            when websocket.parse_frame(encoded, true) is {
                Result.ok(value: parsed) => {
                    let (frame, consumed) = parsed
                    testing.equal(consumed, bytes.length(encoded), "ws long consumed")
                    testing.is_true(frame.masked, "ws long masked")
                    testing.equal(frame.opcode, 2, "ws long opcode")
                    testing.is_true(bytes.equal(frame.payload, payload), "ws long payload")
                }
                Result.error(problem: e) => { testing.fail("ws long parse: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("ws long encode: " + e.message) }
    }
    let short_mask = bytes.new()
    bytes.append(short_mask, 1)
    let masked = websocket.mask_bytes(buf("abcd"), short_mask)
    testing.equal(bytes.length(masked), 4, "ws short mask len")
    testing.equal(byte_at(masked, 0), 97 ^ 1, "ws short mask byte0")
    testing.equal(byte_at(masked, 1), 98, "ws short mask byte1 unchanged")
    testing.is_true(errors.is_kind(websocket.encode_frame(3, buf("x")), ErrorKind.invalid_input), "ws invalid opcode")
    let big = bytes.new()
    let mutable j = 0
    while j < 126 {
        bytes.append(big, 65)
        j += 1
    }
    testing.is_true(errors.is_kind(websocket.encode_frame(9, big), ErrorKind.invalid_input), "ws control too large")
    let reserved = bytes.new()
    bytes.append(reserved, 0xC1)
    bytes.append(reserved, 0)
    testing.is_true(errors.is_kind(websocket.parse_frame(reserved, false), ErrorKind.invalid_data), "ws reserved bits")
    let frag_ctrl = bytes.new()
    bytes.append(frag_ctrl, 0x09)
    bytes.append(frag_ctrl, 0)
    testing.is_true(errors.is_kind(websocket.parse_frame(frag_ctrl, false), ErrorKind.invalid_data), "ws fragmented control")
    let msb_len = bytes.new()
    bytes.append(msb_len, 0x82)
    bytes.append(msb_len, 127)
    bytes.append(msb_len, 128)
    let mutable z = 0
    while z < 7 {
        bytes.append(msb_len, 0)
        z += 1
    }
    testing.is_true(errors.is_kind(websocket.parse_frame(msb_len, false), ErrorKind.invalid_data), "ws 64bit msb length")
    let truncated = bytes.new()
    bytes.append(truncated, 0x82)
    bytes.append(truncated, 0x7E)
    when websocket.parse_frame(truncated, false) is {
        Result.ok(value: parsed) => {
            let (frame, consumed) = parsed
            testing.equal(consumed, 0, "ws truncated consumed zero")
        }
        Result.error(problem: e) => { testing.fail("ws truncated error: " + e.message) }
    }
}

function test_mail() {
    when mail.parse_address("john@example.com (John Doe)") is {
        Result.ok(value: a) => {
            testing.equal(a.name, "John Doe", "mail trailing comment name")
            testing.equal(a.address, "john@example.com", "mail trailing comment address")
        }
        Result.error(problem: e) => { testing.fail("mail comment: " + e.message) }
    }
    when mail.parse_address("John \"Q\" Public <\"a b\"@example.com>") is {
        Result.ok(value: a) => {
            testing.equal(a.name, "John Q Public", "mail quoted phrase")
            testing.equal(a.address, "a b@example.com", "mail quoted local")
            testing.equal(mail.address_string(a), "John Q Public <\"a b\"@example.com>", "mail address string quotes local")
        }
        Result.error(problem: e) => { testing.fail("mail quoted: " + e.message) }
    }
    when mail.parse_address("user@[192.0.2.1]") is {
        Result.ok(value: a) => { testing.equal(a.address, "user@[192.0.2.1]", "mail v4 literal") }
        Result.error(problem: e) => { testing.fail("mail v4 literal: " + e.message) }
    }
    when mail.parse_address("user@[IPv6:2001:db8::1]") is {
        Result.ok(value: a) => { testing.equal(a.address, "user@[IPv6:2001:db8::1]", "mail v6 literal") }
        Result.error(problem: e) => { testing.fail("mail v6 literal: " + e.message) }
    }
    testing.is_true(errors.is_kind(mail.parse_address("user@[192.0.2.999]"), ErrorKind.invalid_input), "mail bad literal")
    testing.is_true(errors.is_kind(mail.parse_address("Group: a@example.com, b@example.com;"), ErrorKind.invalid_input), "mail group multiple single parse")
    when mail.parse_address("Group: a@example.com;") is {
        Result.ok(value: a) => { testing.equal(a.address, "a@example.com", "mail single group parse") }
        Result.error(problem: e) => { testing.fail("mail group single: " + e.message) }
    }
    when mail.parse_address_list("Friends: a@example.com, b@example.com;, c@example.com") is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 3, "mail group list length")
            testing.equal(list[1].address, "b@example.com", "mail group list member")
            testing.equal(list[2].address, "c@example.com", "mail group list tail")
        }
        Result.error(problem: e) => { testing.fail("mail group list: " + e.message) }
    }
    testing.is_true(errors.is_kind(mail.parse_address("Group: a@example.com"), ErrorKind.invalid_input), "mail missing group semi")
    testing.is_true(errors.is_kind(mail.parse_address("not an address"), ErrorKind.invalid_input), "mail invalid address kind")
    when mail.parse_date("Mon, 02 Jan 2006 15:04:05 -0700 (MST)") is {
        Result.ok(value: d) => { testing.equal(d, "2006-01-02T15:04:05-07:00", "mail date comment zone") }
        Result.error(problem: e) => { testing.fail("mail date comment: " + e.message) }
    }
    when mail.parse_date("2 Jan 68 03:04 +0000") is {
        Result.ok(value: d) => { testing.equal(d, "2068-01-02T03:04:00+00:00", "mail two digit year 68") }
        Result.error(problem: e) => { testing.fail("mail year68: " + e.message) }
    }
    when mail.parse_date("2 Jan 69 03:04 +0000") is {
        Result.ok(value: d) => { testing.equal(d, "1969-01-02T03:04:00+00:00", "mail two digit year 69") }
        Result.error(problem: e) => { testing.fail("mail year69: " + e.message) }
    }
    when mail.parse_date("2 Jan 2006 03:04 XYZ") is {
        Result.ok(value: d) => { testing.equal(d, "2006-01-02T03:04:00+00:00", "mail unknown 3-letter zone UTC") }
        Result.error(problem: e) => { testing.fail("mail unknown zone: " + e.message) }
    }
    testing.is_true(errors.is_kind(mail.parse_date("29 Feb 2023 03:04 +0000"), ErrorKind.invalid_input), "mail leap day invalid")
    testing.is_true(errors.is_kind(mail.parse_date("2 Jan 2006 03:04 +0000 extra"), ErrorKind.invalid_input), "mail date trailing token")
    testing.is_true(errors.is_kind(mail.parse_date("Mon, 02 Jan 2006 15:04:05 +1:00"), ErrorKind.invalid_input), "mail zone bad digits")
    when mail.parse_date("2 Jan 2006 03:04 +0100\r\n") is {
        Result.ok(value: d) => { testing.equal(d, "2006-01-02T03:04:00+01:00", "mail date trailing crlf") }
        Result.error(problem: e) => { testing.fail("mail date crlf: " + e.message) }
    }
    let msg_bytes = buf("From: Alice <alice@example.com>\r\nX-Empty: \r\n folded\r\n\r\n")
    bytes.append(msg_bytes, 255)
    bytes.append(msg_bytes, 0)
    when mail.read_message(msg_bytes) is {
        Result.ok(value: msg) => {
            testing.equal(mail.header_get(msg.header, "X-Empty"), "folded", "mail empty old continuation")
            testing.equal(bytes.length(msg.body), 2, "mail binary body length")
            testing.equal(byte_at(msg.body, 0), 255, "mail binary body byte")
            testing.is_true(errors.is_kind(mail.header_address_list(msg.header, "X-Empty"), ErrorKind.invalid_input), "mail folded address error")
        }
        Result.error(problem: e) => { testing.fail("mail binary message: " + e.message) }
    }
    testing.is_true(errors.is_kind(mail.read_message(buf("hello")), ErrorKind.invalid_input), "mail malformed header line kind")
    testing.is_true(errors.is_kind(mail.read_message(buf(" Subject: hi\r\n\r\n")), ErrorKind.invalid_input), "mail leading continuation header")
    let dup_msg = buf("X: 1\r\nA: 1\r\nB: 2\r\nA: 3\r\n cont\r\n\r\n")
    when mail.read_message(dup_msg) is {
        Result.ok(value: msg) => {
            let vals = mail.header_values(msg.header, "A")
            testing.equal(vals.length(), 2, "mail duplicate header values")
            testing.equal(vals[1], "3 cont", "mail fold last duplicate")
            testing.is_true(errors.is_kind(mail.header_date(msg.header, "Missing"), ErrorKind.not_found), "mail missing header kind")
        }
        Result.error(problem: e) => { testing.fail("mail dup: " + e.message) }
    }
    let empty_hdr = buf("X-Empty:\r\n\r\nbody")
    when mail.read_message(empty_hdr) is {
        Result.ok(value: msg) => {
            testing.is_true(errors.is_kind(mail.header_date(msg.header, "X-Empty"), ErrorKind.not_found), "mail empty header date not present")
        }
        Result.error(problem: e) => { testing.fail("mail empty header msg: " + e.message) }
    }
    let encoded_msg = buf("To: =?utf-8?B?Sm9obiBEb2U=?= <john@example.com>\r\n\r\nbody")
    when mail.read_message(encoded_msg) is {
        Result.ok(value: msg) => {
            when mail.header_address_list(msg.header, "To") is {
                Result.ok(value: list) => {
                    testing.equal(list.length(), 1, "mail encoded header list len")
                    testing.equal(list[0].name, "John Doe", "mail encoded header name")
                }
                Result.error(problem: e) => { testing.fail("mail encoded header: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("mail encoded msg: " + e.message) }
    }
}

function test_cookiejar() {
    testing.is_true(cookiejar.domain_matches("A.Example.COM", "example.com"), "cookie domain case")
    testing.is_true(cookiejar.domain_matches("api.example.com", ".Example.COM"), "cookie domain leading dot")
    testing.is_false(cookiejar.domain_matches("x.127.0.0.1", "127.0.0.1"), "cookie ip no suffix")
    testing.is_false(cookiejar.domain_matches("badexample.com", "example.com"), "cookie domain boundary")
    testing.is_false(cookiejar.domain_matches("example.com", ""), "cookie empty domain no match")
    testing.equal(cookiejar.default_path("/a/b/c"), "/a/b", "cookie default path")
    testing.equal(cookiejar.default_path("/a"), "/", "cookie default path root")
    testing.is_true(cookiejar.path_matches("/a", "/a/b"), "cookie path prefix")
    testing.is_false(cookiejar.path_matches("/a", "/ab"), "cookie path boundary")
    let list = cookiejar.public_suffix_list_new(["com", "co.uk"])
    when cookiejar.new_with_options(CookiejarOptions(public_suffix_list: Option.some(value: list))) is {
        Result.ok(value: jar0) => {
            let mutable jar = jar0
            let url = url_of("https", "example.com", "/path/page")
            let cookies: [CookieJarCookie] = [
                cookiejar_cookie_with_path(cookiejar_cookie_new("__Secure-a", "1"), "/"),
                cookiejar_cookie_with_secure(cookiejar_cookie_with_path(cookiejar_cookie_new("__Secure-b", "2"), "/"), true),
                cookiejar_cookie_with_path(cookiejar_cookie_new("__Host-a", "3"), "/"),
                cookiejar_cookie_with_secure(cookiejar_cookie_with_path(cookiejar_cookie_new("__Host-b", "4"), "/"), true),
                cookiejar_cookie_with_secure(cookiejar_cookie_with_path(cookiejar_cookie_with_domain(cookiejar_cookie_new("__Host-c", "5"), "example.com"), "/"), true),
                cookiejar_cookie_with_secure(cookiejar_cookie_with_path(cookiejar_cookie_new("__Host-d", "6"), "/foo"), true),
                cookiejar_cookie_with_domain(cookiejar_cookie_new("dot", "7"), ".example.com"),
                cookiejar_cookie_with_domain(cookiejar_cookie_new("bad", "8"), "..example.com"),
                cookiejar_cookie_with_domain(cookiejar_cookie_new("bad2", "9"), "exa mple.com"),
                cookiejar_cookie_with_domain(cookiejar_cookie_new("bad3", "10"), "example.com."),
                cookiejar_cookie_with_http_only(cookiejar_cookie_new("http", "11"), true)
            ]
            cookiejar.jar_set_cookies(jar, url, cookies)
            let got = cookiejar.jar_cookies(jar, url_of("https", "example.com", "/path/x"))
            testing.equal(got.length(), 4, "cookie hardened count")
            let mutable saw_http_only = false
            let mutable i = 0
            while i < got.length() {
                if got[i].name == "http" then { saw_http_only = got[i].http_only }
                i += 1
            }
            testing.is_true(saw_http_only, "cookie http_only preserved")
            let sub = cookiejar.jar_cookies(jar, url_of("https", "api.example.com", "/path/x"))
            testing.equal(sub.length(), 1, "cookie subdomain count")
            testing.equal(sub[0].name, "dot", "cookie subdomain name")
            let http_got = cookiejar.jar_cookies(jar, url_of("http", "example.com", "/path/x"))
            testing.equal(http_got.length(), 2, "cookie http filters secure")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cookiejar.new_with_options(CookiejarOptions(public_suffix_list: Option.some(value: list))) is {
        Result.ok(value: jar0) => {
            let mutable jar = jar0
            let cs: [CookieJarCookie] = [cookiejar_cookie_with_domain(cookiejar_cookie_new("c", "v"), "com")]
            cookiejar.jar_set_cookies(jar, url_of("https", "com", "/"), cs)
            let got = cookiejar.jar_cookies(jar, url_of("https", "com", "/"))
            testing.equal(got.length(), 1, "cookie suffix equal host count")
            testing.is_true(got[0].host_only, "cookie suffix equal host host_only")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable jar2 = cookiejar.new_jar()
    let ip_cookies: [CookieJarCookie] = [
        cookiejar_cookie_with_domain(cookiejar_cookie_new("ip1", "1"), "127.0.0.1"),
        cookiejar_cookie_with_domain(cookiejar_cookie_new("ip2", "2"), ".127.0.0.1"),
        cookiejar_cookie_new("ip3", "3")
    ]
    cookiejar.jar_set_cookies(jar2, url_of("http", "127.0.0.1", "/"), ip_cookies)
    let ipgot = cookiejar.jar_cookies(jar2, url_of("http", "127.0.0.1", "/"))
    testing.equal(ipgot.length(), 2, "cookie ip count")
    testing.is_true(ipgot[0].host_only, "cookie ip host_only")
    let ck = CookieJarCookie(name: "n", value: "v", domain: ".Example.COM", path: "/x", secure: true, http_only: true, expires: "", max_age: 0, host_only: false)
    testing.is_true(cookiejar.cookie_matches_url(ck, url_of("https", "API.EXAMPLE.COM", "/x/y")), "cookie direct match")
    testing.is_false(cookiejar.cookie_matches_url(ck, url_of("http", "api.example.com", "/x/y")), "cookie direct secure http")
    testing.is_false(cookiejar.cookie_matches_url(ck, url_of("https", "api.example.com", "/xy")), "cookie direct path boundary")
    testing.is_true(cookiejar.same_site_allows("Strict", true, true, true, true), "ss strict same")
    testing.is_false(cookiejar.same_site_allows("Strict", false, true, true, true), "ss strict cross")
    testing.is_true(cookiejar.same_site_allows("Lax", false, true, true, true), "ss lax top safe")
    testing.is_false(cookiejar.same_site_allows("Lax", false, true, false, true), "ss lax top post")
    testing.is_false(cookiejar.same_site_matches("None", false, false, false, false), "ss none insecure")
    testing.is_true(cookiejar.same_site_matches("None", false, false, false, true), "ss none secure")
    testing.is_true(cookiejar.same_site_allows("", false, true, true, false), "ss default lax")
    testing.equal(cookiejar.parse_same_site(" LAX "), "lax", "ss parse")
}

function test_textproto() {
    let mutable empty_reader = textproto.new_reader_bytes(bytes.new())
    when textproto.read_mime_header(empty_reader) is {
        Result.ok(value: h) => { testing.fail("tp empty header accepted") }
        Result.error(problem: e) => { testing.equal(e.message, "EOF", "tp empty EOF message") }
    }
    let mutable blank_reader = textproto.new_reader_bytes(buf("\r\n"))
    when textproto.read_mime_header(blank_reader) is {
        Result.ok(value: h) => { testing.equal(http.headers_count(h), 0, "tp blank headers count") }
        Result.error(problem: e) => { testing.fail("tp blank: " + e.message) }
    }
    let mutable r = textproto.new_reader_bytes(buf("A: 1\r\nB: 2\r\nA: 3\r\n cont\r\nX:\r\n y\r\nZ: b\r\n\t\r\n\r\nbody"))
    when textproto.read_mime_header(r) is {
        Result.ok(value: h) => {
            let av = http.headers_get_all(h, "A")
            testing.equal(av.length(), 2, "tp repeated count")
            testing.equal(av[1], "3 cont", "tp continuation folds last")
            when http.headers_get(h, "X") is {
                Option.some(value: v) => { testing.equal(v, "y", "tp empty old continuation") }
                Option.none => { testing.fail("tp X missing") }
            }
            when http.headers_get(h, "Z") is {
                Option.some(value: v) => { testing.equal(v, "b ", "tp empty continuation space") }
                Option.none => { testing.fail("tp Z missing") }
            }
        }
        Result.error(problem: e) => { testing.fail("tp header: " + e.message) }
    }
    when textproto.read_line(r) is {
        Result.ok(value: opt) => {
            when opt is {
                Option.some(value: s) => { testing.equal(s, "body", "tp body remains after header") }
                Option.none => { testing.fail("tp body missing") }
            }
        }
        Result.error(problem: e) => { testing.fail("tp read body: " + e.message) }
    }
    let mutable r_mem = textproto.new_reader_bytes(buf("A: 1234567890\r\n\r\n"))
    testing.is_true(errors.is_kind(textproto.read_mime_header(r_mem, 10, 100), ErrorKind.invalid_data), "tp max memory kind")
    let mutable r_headers = textproto.new_reader_bytes(buf("A: 1\r\nB: 2\r\n\r\n"))
    when textproto.read_mime_header(r_headers, 1000000, 1) is {
        Result.ok(value: h) => { testing.fail("tp max headers accepted") }
        Result.error(problem: e) => { testing.equal(e.message, "message too large", "tp max headers message") }
    }
    let mutable r_lead = textproto.new_reader_bytes(buf(" A: b\r\n\r\n"))
    testing.is_true(errors.is_kind(textproto.read_mime_header(r_lead), ErrorKind.invalid_data), "tp leading whitespace error")
    let mutable r_nocolon = textproto.new_reader_bytes(buf("Bad line\r\n\r\n"))
    testing.is_true(errors.is_kind(textproto.read_mime_header(r_nocolon), ErrorKind.invalid_data), "tp missing colon error")
    let mutable r_nul = textproto.new_reader_bytes(buf("A: a\u0000b\r\n\r\n"))
    testing.is_true(errors.is_kind(textproto.read_mime_header(r_nul), ErrorKind.invalid_data), "tp invalid value byte")
    let mutable r_space_key = textproto.new_reader_bytes(buf("A b: c\r\n\r\n"))
    when textproto.read_mime_header(r_space_key) is {
        Result.ok(value: h) => {
            when http.headers_get(h, "A b") is {
                Option.some(value: v) => { testing.equal(v, "c", "tp key with space") }
                Option.none => { testing.fail("tp key with space missing") }
            }
        }
        Result.error(problem: e) => { testing.fail("tp space key: " + e.message) }
    }
    let mutable r_cont_eof = textproto.new_reader_bytes(buf("a\r\n "))
    testing.is_true(errors.is_kind(textproto.read_continued_line(r_cont_eof), ErrorKind.invalid_data), "tp continued line eof error")
}

function test_neturl() {
    testing.equal(neturl.escape_path("a b/c"), "a%20b/c", "url escape path space")
    testing.equal(neturl.escape_path("a'b(c)*"), "a%27b%28c%29%2A", "url escape path specials")
    testing.equal(neturl.escape_fragment("a'b?c"), "a%27b?c", "url escape fragment")
    testing.equal(neturl.escape_userinfo("a:b@c"), "a%3Ab%40c", "url escape userinfo")
    testing.equal(neturl.escape_path("a%2Fb"), "a%2Fb", "url escape preserves valid pct")
    testing.equal(neturl.escape_path("\u2603"), "%E2%98%83", "url escape unicode pct")
    when neturl.parse("http://exa%25mple.com/") is {
        Result.ok(value: u) => {
            testing.equal(u.host, "exa%mple.com", "url host pct decode")
            testing.equal(neturl.url_string(u), "http://exa%25mple.com/", "url host pct string")
        }
        Result.error(problem: e) => { testing.fail("url host pct: " + e.message) }
    }
    when neturl.parse("http://%E2%98%83.com/") is {
        Result.ok(value: u) => {
            testing.equal(u.host, "\u2603.com", "url unicode host")
            testing.equal(neturl.url_string(u), "http://%E2%98%83.com/", "url unicode host string")
        }
        Result.error(problem: e) => { testing.fail("url unicode host: " + e.message) }
    }
    when neturl.parse("http://[fe80::1%25en0]:8080/x") is {
        Result.ok(value: u) => {
            testing.equal(u.host, "fe80::1%en0", "url ipv6 zone host")
            testing.equal(u.port, 8080, "url ipv6 port")
            testing.equal(neturl.url_string(u), "http://[fe80::1%25en0]:8080/x", "url ipv6 zone string")
        }
        Result.error(problem: e) => { testing.fail("url ipv6 zone: " + e.message) }
    }
    testing.is_true(errors.is_kind(neturl.parse("http://[192.0.2.1]/"), ErrorKind.invalid_input), "url ipv4 bracket rejected")
    testing.is_true(errors.is_kind(neturl.parse("http://[fe80::1%20x]/"), ErrorKind.invalid_input), "url host bad pct escape")
    testing.is_true(errors.is_kind(neturl.parse("http://exa%20mple.com/"), ErrorKind.invalid_input), "url host low pct rejected")
    testing.is_true(errors.is_kind(neturl.parse("http://foo%2fbar/"), ErrorKind.invalid_input), "url host slash pct rejected")
    testing.is_true(errors.is_kind(neturl.parse("http://::1/"), ErrorKind.invalid_input), "url unbracketed ipv6")
    testing.is_true(errors.is_kind(neturl.parse("http://a:b:80/"), ErrorKind.invalid_input), "url multiple colon")
    testing.is_true(errors.is_kind(neturl.parse("http://us er@example.com/"), ErrorKind.invalid_input), "url invalid userinfo space")
    testing.is_true(errors.is_kind(neturl.parse("http://example.com:70000/"), ErrorKind.invalid_input), "url port range")
    testing.is_true(errors.is_kind(neturl.parse(":foo"), ErrorKind.invalid_input), "url missing scheme")
    testing.is_true(errors.is_kind(neturl.parse("1abc:foo"), ErrorKind.invalid_input), "url relative colon")
    testing.is_true(errors.is_kind(neturl.parse("http://example.com/%zz"), ErrorKind.invalid_input), "url bad path escape")
    when neturl.parse("http://user:p@ss@example.com/") is {
        Result.ok(value: u) => {
            when u.user is {
                Option.some(value: info) => {
                    testing.equal(gurlx.username(info), "user", "url userinfo @ name")
                    let (pw, has) = gurlx.password(info)
                    testing.is_true(has, "url userinfo @ has password")
                    testing.equal(pw, "p@ss", "url userinfo @ password")
                }
                Option.none => { testing.fail("url userinfo missing") }
            }
            testing.equal(neturl.url_string(u), "http://user:p%40ss@example.com/", "url userinfo @ string")
        }
        Result.error(problem: e) => { testing.fail("url userinfo @ parse: " + e.message) }
    }
    when neturl.parse("http://example.com/a!b'c(d)e*f") is {
        Result.ok(value: u) => {
            testing.equal(neturl.url_string(u), "http://example.com/a!b'c(d)e*f", "url raw path preserved")
            testing.equal(u.path, "/a!b'c(d)e*f", "url path decoded")
        }
        Result.error(problem: e) => { testing.fail("url raw path: " + e.message) }
    }
    when neturl.parse("http://example.com/a%2fb") is {
        Result.ok(value: u) => {
            testing.equal(u.path, "/a/b", "url pct slash decoded")
            testing.equal(u.raw_path, "/a%2fb", "url raw path hint")
            testing.equal(neturl.url_string(u), "http://example.com/a%2fb", "url pct slash string")
        }
        Result.error(problem: e) => { testing.fail("url pct slash: " + e.message) }
    }
    when neturl.parse("http://example.com/a b") is {
        Result.ok(value: u) => {
            testing.equal(neturl.url_string(u), "http://example.com/a%20b", "url space path string")
        }
        Result.error(problem: e) => { testing.fail("url space path: " + e.message) }
    }
    when neturl.parse("http://example.com/a%2520b") is {
        Result.ok(value: u) => {
            testing.equal(u.path, "/a%20b", "url double pct path")
            testing.equal(neturl.url_string(u), "http://example.com/a%2520b", "url double pct string")
        }
        Result.error(problem: e) => { testing.fail("url double pct: " + e.message) }
    }
    let roundtrips = ["http:///path", "http:/path", "foo:/bar", "foo:///bar", "///path", "//host/path", "*", "http://host"]
    let mutable ei = 0
    while ei < roundtrips.length() {
        when neturl.parse(roundtrips[ei]) is {
            Result.ok(value: u) => { testing.equal(neturl.url_string(u), roundtrips[ei], "url roundtrip " + roundtrips[ei]) }
            Result.error(problem: e) => { testing.fail("url roundtrip error " + roundtrips[ei] + ": " + e.message) }
        }
        ei += 1
    }
    let mutable manual = neturl.zero()
    manual.path = "a:b"
    testing.equal(neturl.url_string(manual), "./a:b", "url relative colon prefixed dot")
    let mutable manual2 = neturl.zero()
    manual2.path = "%20"
    testing.equal(neturl.url_string(manual2), "%2520", "url manual pct canonical encoded")
    when neturl.parse_request_uri("/a?b#c") is {
        Result.ok(value: u) => {
            testing.equal(u.path, "/a", "url req path")
            testing.equal(u.query, "b#c", "url req query hash")
        }
        Result.error(problem: e) => { testing.fail("url req: " + e.message) }
    }
    when neturl.parse_request_uri("/a#b?c") is {
        Result.ok(value: u) => {
            testing.equal(u.path, "/a#b", "url req hash path")
            testing.equal(u.query, "c", "url req query after hash")
            testing.equal(neturl.request_uri(u), "/a%23b?c", "url req uri")
        }
        Result.error(problem: e) => { testing.fail("url req2: " + e.message) }
    }
    when neturl.parse_request_uri("*") is {
        Result.ok(value: u) => { testing.equal(neturl.request_uri(u), "*", "url req star") }
        Result.error(problem: e) => { testing.fail("url req star: " + e.message) }
    }
    testing.is_true(errors.is_kind(neturl.parse_request_uri(""), ErrorKind.invalid_input), "url req empty")
    testing.is_true(errors.is_kind(neturl.parse_request_uri("foo"), ErrorKind.invalid_input), "url req relative")
    testing.equal(neturl.remove_dot_segments("/a/b/c/./../../g"), "/a/g", "url remove dots")
    testing.equal(neturl.remove_dot_segments("mid/content=5/../6"), "mid/6", "url remove dots relative")
    testing.equal(neturl.remove_dot_segments("/a//b"), "/a//b", "url remove dots double slash")
    let once = neturl.remove_dot_segments("/a/b/../c/./d")
    testing.equal(neturl.remove_dot_segments(once), once, "url remove dots idempotent")
    let mutable sb = new_string_builder()
    sb.append("/a")
    let mutable j = 0
    while j < 2000 {
        sb.append("/../a")
        j += 1
    }
    testing.equal(neturl.remove_dot_segments(sb.to_string()), "/a", "url long dot segments")
    when neturl.parse("http://example.com/a/b/c") is {
        Result.ok(value: base) => {
            when neturl.parse_url(base, "../../d/./e/../f") is {
                Result.ok(value: r) => { testing.equal(neturl.url_string(r), "http://example.com/d/f", "url resolve relative dots") }
                Result.error(problem: e) => { testing.fail("url resolve: " + e.message) }
            }
            when neturl.parse_url(base, "http://other.com/x/../y") is {
                Result.ok(value: r) => { testing.equal(neturl.url_string(r), "http://other.com/y", "url resolve absolute dots") }
                Result.error(problem: e) => { testing.fail("url resolve abs: " + e.message) }
            }
            when neturl.parse_url(base, "?q=1") is {
                Result.ok(value: r) => { testing.equal(neturl.url_string(r), "http://example.com/a/b/c?q=1", "url resolve query only") }
                Result.error(problem: e) => { testing.fail("url resolve query: " + e.message) }
            }
            when neturl.parse_url(base, "#frag") is {
                Result.ok(value: r) => {
                    testing.equal(r.path, "/a/b/c", "url resolve frag path")
                    testing.equal(r.fragment, "frag", "url resolve frag")
                }
                Result.error(problem: e) => { testing.fail("url resolve frag: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("url base: " + e.message) }
    }
    when neturl.parse("a/b/c") is {
        Result.ok(value: relbase) => {
            when neturl.parse("d") is {
                Result.ok(value: relref) => {
                    let res = neturl.resolve_reference(relbase, relref)
                    testing.equal(res.path, "/a/b/d", "url relative base resolved leading slash")
                }
                Result.error(problem: e) => { testing.fail("url relref: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("url relbase: " + e.message) }
    }
    when neturl.parse("http://example.com/path?") is {
        Result.ok(value: u) => {
            testing.is_true(u.force_query, "url force query")
            testing.equal(neturl.url_string(u), "http://example.com/path?", "url force query string")
            let mutable no_host = neturl.zero()
            no_host.scheme = "http"
            no_host.path = "/path"
            no_host.force_query = true
            no_host = neturl.url_with_omit_host(no_host, true)
            testing.equal(neturl.url_string(no_host), "http:/path?", "url omit host string")
            let mutable slash_host = neturl.zero()
            slash_host.scheme = "http"
            slash_host.path = "//x"
            slash_host = neturl.url_with_omit_host(slash_host, true)
            testing.equal(neturl.url_string(slash_host), "http:%2F/x", "url omit host double slash")
            let forced = neturl.url_with_force_query(u, false)
            testing.equal(neturl.url_string(forced), "http://example.com/path", "url clear force query")
        }
        Result.error(problem: e) => { testing.fail("url force: " + e.message) }
    }
}

function test_netdns() {
    when netdns.reverse_name("::ffff:192.0.2.1") is {
        Result.ok(value: r) => { testing.equal(r, "1.2.0.192.in-addr.arpa", "dns mapped reverse") }
        Result.error(problem: e) => { testing.fail("dns mapped reverse: " + e.message) }
    }
    let bad_ips = ["", "1.2.3", "1.2.3.4.5", "01.2.3.4", "fe80::1%eth0"]
    let mutable i = 0
    while i < bad_ips.length() {
        testing.is_true(errors.is_kind(netdns.reverse_name(bad_ips[i]), ErrorKind.invalid_data), "dns bad reverse " + string(i))
        i += 1
    }
    let resolver = netdns.resolver_new()
    when netdns.resolver_lookup_host(resolver, "192.0.2.7") is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 1, "dns host literal len")
            testing.equal(list[0], "192.0.2.7", "dns host literal value")
        }
        Result.error(problem: e) => { testing.fail("dns host literal: " + e.message) }
    }
    when netdns.resolver_lookup_host(resolver, "2001:DB8::1") is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 1, "dns host v6 literal len")
            testing.equal(list[0], "2001:DB8::1", "dns host v6 literal preserves input")
        }
        Result.error(problem: e) => { testing.fail("dns host v6 literal: " + e.message) }
    }
    testing.is_true(errors.is_kind(netdns.resolver_lookup_host(resolver, ""), ErrorKind.not_found), "dns empty host kind")
    when netdns.resolver_lookup_ip(resolver, "2001:db8::1") is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 1, "dns ip literal len")
            testing.equal(netip.addr_string(list[0].address), "2001:db8::1", "dns ip literal canonical")
        }
        Result.error(problem: e) => { testing.fail("dns ip literal: " + e.message) }
    }
    testing.is_true(errors.is_kind(netdns.resolver_lookup_ip(resolver, ""), ErrorKind.not_found), "dns empty ip kind")
}

function test_gurlx() {
    let info = gurlx.user_password("a b", "p@ss:w/rd+$&,;=%")
    testing.equal(gurlx.userinfo_string(info), "a%20b:p%40ss%3Aw%2Frd+$&,;=%25", "gurlx userinfo escaping")
    let parsed = gurlx.userinfo_from_text("a+b:p%2Bq")
    testing.equal(gurlx.username(parsed), "a+b", "gurlx raw plus preserved")
    let (pw, has) = gurlx.password(parsed)
    testing.is_true(has, "gurlx password flag")
    testing.equal(pw, "p+q", "gurlx pct plus decoded")
    testing.equal(gurlx.unescape_text("a+b%20c"), "a+b c", "gurlx unescape preserves plus")
    let u = gurlx.user_password("\u00E9", "\u2603")
    testing.equal(gurlx.userinfo_string(u), "%C3%A9:%E2%98%83", "gurlx userinfo utf8 pct")
    testing.equal(gurlx.clean_path("/a//b/../c/"), "/a/c", "gurlx clean path")
    testing.equal(gurlx.clean_path(gurlx.clean_path("/a//b/../c/")), "/a/c", "gurlx clean path idempotent")
}

function test_mime() {
    testing.is_true(errors.is_kind(mime.parse_media_type("text/plain; charset"), ErrorKind.invalid_input), "mime missing equals")
    testing.is_true(errors.is_kind(mime.parse_media_type("text/plain;; charset=utf-8"), ErrorKind.invalid_input), "mime double semicolon")
    testing.is_true(errors.is_kind(mime.parse_media_type("text/plain; a=\"unterminated"), ErrorKind.invalid_input), "mime unterminated quote")
    testing.is_true(errors.is_kind(mime.parse_media_type("text/plain; a=b; a=c"), ErrorKind.invalid_input), "mime duplicate param")
    testing.is_true(errors.is_kind(mime.parse_media_type("text/plain; a=b c"), ErrorKind.invalid_input), "mime unquoted space")
    testing.is_true(errors.is_kind(mime.parse_media_type("text / plain"), ErrorKind.invalid_input), "mime invalid token spaces")
    when mime.parse_media_type("text/plain;") is {
        Result.ok(value: mt) => { testing.equal(mt.type_text, "text", "mime trailing semi") }
        Result.error(problem: e) => { testing.fail("mime trailing semi: " + e.message) }
    }
    when mime.decode_word("=?utf-8?Q?=C3=A9?=") is {
        Result.ok(value: s) => { testing.equal(s, "\u00E9", "mime q utf8 decode") }
        Result.error(problem: e) => { testing.fail("mime q utf8: " + e.message) }
    }
    when mime.decode_word("=?utf-8?B?aGVsbG8=?= =?utf-8?B?d29ybGQ=?=") is {
        Result.ok(value: s) => { testing.equal(s, "helloworld", "mime adjacent words whitespace") }
        Result.error(problem: e) => { testing.fail("mime adjacent: " + e.message) }
    }
    when mime.decode_word("=?iso-8859-1?Q?caf=E9?=") is {
        Result.ok(value: s) => { testing.equal(s, "caf\u00E9", "mime latin1 word") }
        Result.error(problem: e) => { testing.fail("mime latin1: " + e.message) }
    }
    testing.is_true(errors.is_kind(mime.decode_word("=?bogus?Q?hi?="), ErrorKind.invalid_input), "mime unsupported charset")
    when mime.decode_word("=?utf-8?B?not-base64!?=") is {
        Result.ok(value: s) => { testing.equal(s, "=?utf-8?B?not-base64!?=", "mime invalid word preserved") }
        Result.error(problem: e) => { testing.fail("mime invalid word: " + e.message) }
    }
    let qword = mime.word_encoder_encode(MIME_Q_ENCODING, "a b\u00E9")
    when mime.decode_word(qword) is {
        Result.ok(value: s) => { testing.equal(s, "a b\u00E9", "mime q encoder roundtrip") }
        Result.error(problem: e) => { testing.fail("mime q encoder decode: " + e.message) }
    }
    testing.is_true(strings.contains(qword, "Q?a_b=C3=A9"), "mime q encoder format")
}
