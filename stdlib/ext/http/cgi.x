// X standard library: Go net/http/cgi (module cgi)
//
// CGI/1.1 host handler (executes a CGI program per request with a RFC 3875
// environment and parses its response) and child helpers
// (Request/RequestFromMap/Serve) for programs running under a web server.

module cgi

import bytes
import errors
import http
import io
import maps
import net
import nethttp
import neturl
import os
import osx
import parse
import path
import process
import strings
import time
import tls

record CgiHandler {
    args: [string],
    dir: string,
    env: [string],
    inherit_env: [string],
    logger: Option<function(string) -> unit>,
    path: string,
    path_location_handler: Option<NethttpHandler>,
    root: string,
    stderr: Option<function(Bytes) -> unit>,
}

record CgiHeaderState {
    headers: [HttpHeaders],
    status_code: integer,
    header_count: integer,
    saw_blank: boolean,
    body_offset: integer,
    error_text: string,
}

function cgi_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function cgi_log(handler: CgiHandler, message: string) {
    when handler.logger is {
        Option.some(value: logger) => { logger(message) }
        Option.none => { }
    }
}

function cgi_tls_state() -> TlsConnectionState {
    return TlsConnectionState(
        version: 0,
        cipher_suite: 0,
        handshake_complete: true,
        server_name: "",
        peer_certificates: [],
        verified_chains: false,
        did_resume: false,
        curve_id: 0,
        negotiated_protocol: "",
        local_certificate: Option.none,
        negotiated_protocol_is_mutual: false,
        ech_accepted: false,
        hello_retry_request: false,
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: [],
        tls_unique: bytes.new(),
        exporter_master_secret: bytes.new())
}

function cgi_upper_underscore(key: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < key.length() {
        let ch = key[i]
        let code = ch as integer
        if code >= 97 and code <= 122 then {
            out.append_char((code - 32) as character)
        } else if ch == '-' or ch == '=' then {
            out.append_char('_')
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function cgi_env_add(mutable env: [string], key: string, value: string) {
    env.push(key + "=" + value)
}

function cgi_remove_leading_duplicates(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        let item = items[i]
        let eq = strings.find(item, "=")
        let mutable duplicate = false
        when eq is {
            Option.some(value: pos) => {
                let prefix = item[from 0 until pos + 1]
                let mutable j = i + 1
                while j < items.length() {
                    if strings.starts_with(items[j], prefix) then {
                        duplicate = true
                        break
                    }
                    j += 1
                }
            }
            Option.none => { }
        }
        if not duplicate then { out.push(item) }
        i += 1
    }
    return out
}

function cgi_trailing_port(host: string) -> string {
    let colon = strings.last_index_char(host, ':')
    when colon is {
        Option.some(value: pos) => {
            let tail = host[from pos + 1 until host.length()]
            if tail.length() > 0 then {
                let mutable all_digits = true
                let mutable i = 0
                while i < tail.length() {
                    let code = tail[i] as integer
                    if code < 48 or code > 57 then { all_digits = false }
                    i += 1
                }
                if all_digits then { return tail }
            }
        }
        Option.none => { }
    }
    return ""
}

function cgi_host_without_port(host: string) -> string {
    let colon = strings.last_index_char(host, ':')
    when colon is {
        Option.some(value: pos) => {
            if not strings.starts_with(host, "[") then {
                return host[from 0 until pos]
            }
        }
        Option.none => { }
    }
    return host
}

function cgi_build_env(handler: CgiHandler, req: NethttpRequest) -> [string] {
    let mutable env: [string] = []
    let mutable root = handler.root
    while strings.ends_with(root, "/") {
        root = root[from 0 until root.length() - 1]
    }
    let mutable path_info = req.url.path
    if strings.starts_with(path_info, root) then {
        path_info = path_info[from root.length() until path_info.length()]
    }
    let mutable port = "80"
    when req.tls is {
        Option.some(value: state) => { port = "443" }
        Option.none => { }
    }
    let trailing = cgi_trailing_port(req.host)
    if trailing.length() > 0 then { port = trailing }
    cgi_env_add(env, "SERVER_SOFTWARE", "go")
    cgi_env_add(env, "SERVER_PROTOCOL", "HTTP/1.1")
    cgi_env_add(env, "HTTP_HOST", req.host)
    cgi_env_add(env, "GATEWAY_INTERFACE", "CGI/1.1")
    cgi_env_add(env, "REQUEST_METHOD", req.method)
    cgi_env_add(env, "QUERY_STRING", req.url.query)
    cgi_env_add(env, "REQUEST_URI", neturl.request_uri(req.url))
    cgi_env_add(env, "PATH_INFO", path_info)
    cgi_env_add(env, "SCRIPT_NAME", root)
    cgi_env_add(env, "SCRIPT_FILENAME", handler.path)
    cgi_env_add(env, "SERVER_PORT", port)
    let split_remote = net.split_host_port(req.remote_addr)
    when split_remote is {
        Result.ok(value: pair) => {
            let (remote_ip, remote_port) = pair
            cgi_env_add(env, "REMOTE_ADDR", remote_ip)
            cgi_env_add(env, "REMOTE_HOST", remote_ip)
            cgi_env_add(env, "REMOTE_PORT", remote_port)
        }
        Result.error(problem: e) => {
            cgi_env_add(env, "REMOTE_ADDR", req.remote_addr)
            cgi_env_add(env, "REMOTE_HOST", req.remote_addr)
        }
    }
    let split_host = net.split_host_port(req.host)
    when split_host is {
        Result.ok(value: pair) => {
            let (host_domain, host_port) = pair
            cgi_env_add(env, "SERVER_NAME", host_domain)
        }
        Result.error(problem: e) => {
            cgi_env_add(env, "SERVER_NAME", req.host)
        }
    }
    when req.tls is {
        Option.some(value: state) => { cgi_env_add(env, "HTTPS", "on") }
        Option.none => { }
    }
    // Collect HTTP_* headers preserving the RFC 3875 transformation.
    let mutable header_groups: {string: string} = {}
    let mutable header_order: [string] = []
    let mutable i = 0
    while i < req.header.items.length() {
        let item = req.header.items[i]
        let key = cgi_upper_underscore(item.name)
        if key != "PROXY" then {
            let env_key = "HTTP_" + key
            let separator = "; "
            let mutable join_sep = ", "
            if key == "COOKIE" then { join_sep = "; " }
            if env_key in header_groups then {
                header_groups[env_key] = header_groups[env_key] + join_sep + item.value
            } else {
                header_groups[env_key] = item.value
                header_order.push(env_key)
            }
        }
        i += 1
    }
    i = 0
    while i < header_order.length() {
        let key = header_order[i]
        cgi_env_add(env, key, header_groups[key])
        i += 1
    }
    if req.content_length > 0 then {
        cgi_env_add(env, "CONTENT_LENGTH", string(req.content_length))
    }
    let content_type = nethttp.header_get(req.header, "Content-Type")
    if content_type.length() > 0 then {
        cgi_env_add(env, "CONTENT_TYPE", content_type)
    }
    let mutable env_path = os.environment_or("PATH", "")
    if env_path.length() == 0 then {
        env_path = "/bin:/usr/bin:/usr/ucb:/usr/bsd:/usr/local/bin"
    }
    cgi_env_add(env, "PATH", env_path)
    let mutable ii = 0
    while ii < handler.inherit_env.length() {
        let name = handler.inherit_env[ii]
        let inherited = os.environment_or(name, "")
        if inherited.length() > 0 then {
            cgi_env_add(env, name, inherited)
        }
        ii += 1
    }
    let mutable defaults: [string] = []
    if os.is_windows() then {
        defaults = ["SystemRoot", "COMSPEC", "PATHEXT", "WINDIR"]
    } else {
        defaults = ["LD_LIBRARY_PATH"]
    }
    ii = 0
    while ii < defaults.length() {
        let inherited = os.environment_or(defaults[ii], "")
        if inherited.length() > 0 then {
            cgi_env_add(env, defaults[ii], inherited)
        }
        ii += 1
    }
    ii = 0
    while ii < handler.env.length() {
        env.push(handler.env[ii])
        ii += 1
    }
    return cgi_remove_leading_duplicates(env)
}

// Parse CGI response header bytes.  Returns the parsed headers/status and the
// byte offset where the body starts.
function cgi_parse_response_headers(data: Bytes) -> Result<CgiHeaderState, Error> {
    let total = bytes.length(data)
    let mutable pos = 0
    let mutable saw_blank = false
    let mutable header_count = 0
    let mutable status_code = 0
    let mutable headers = http.headers()
    let mutable body_offset = total
    while pos <= total {
        let mutable line_end = -1
        let mutable scan = pos
        while scan < total {
            if _runtime_bytes_get(data, scan) == 10 then {
                line_end = scan
                break
            }
            scan += 1
        }
        let mutable line_bytes: Bytes = bytes.new(0)
        if line_end < 0 then {
            if pos >= total then { break }
            line_bytes = bytes.slice(data, pos, total)
            pos = total
        } else {
            let mutable end = line_end
            if end > pos and _runtime_bytes_get(data, end - 1) == 13 then { end -= 1 }
            line_bytes = bytes.slice(data, pos, end)
            pos = line_end + 1
        }
        let line_text_result = bytes.to_string(line_bytes)
        let mutable line_text = ""
        when line_text_result is {
            Result.ok(value: text) => { line_text = text }
            Result.error(problem: e) => {
                return Result.error(problem: cgi_error("cgi: error reading headers"))
            }
        }
        if line_text.length() == 0 then {
            saw_blank = true
            body_offset = pos
            break
        }
        header_count += 1
        let colon = strings.find(line_text, ":")
        when colon is {
            Option.some(value: index) => {
                let name = line_text[from 0 until index]
                let mutable value = strings.trim(line_text[from index + 1 until line_text.length()])
                if http.valid_token(name) then {
                    if strings.to_ascii_lower(name) == "status" then {
                        if value.length() < 3 then {
                            return Result.error(problem: cgi_error("cgi: bogus status (short): " + value))
                        }
                        let code_text = value[from 0 until 3]
                        when parse.integer(code_text) is {
                            Result.ok(value: code) => { status_code = code }
                            Result.error(problem: e) => {
                                return Result.error(problem: cgi_error("cgi: bogus status: " + value))
                            }
                        }
                    } else {
                        when http.headers_add(headers, name, value) is {
                            Result.ok(value: updated) => { headers = updated }
                            Result.error(problem: e) => {
                                return Result.error(problem: cgi_error("cgi: invalid header"))
                            }
                        }
                    }
                }
            }
            Option.none => { }
        }
        if line_end < 0 then { break }
    }
    return Result.ok(value: CgiHeaderState(
        headers: [headers],
        status_code: status_code,
        header_count: header_count,
        saw_blank: saw_blank,
        body_offset: body_offset,
        error_text: ""))
}

function cgi_handle_internal_redirect(handler: CgiHandler, writer: NethttpResponseWriter, req: NethttpRequest, location: string) {
    let resolved = neturl.parse_url(req.url, location)
    let mutable target_url = req.url
    when resolved is {
        Result.ok(value: u) => { target_url = u }
        Result.error(problem: e) => {
            nethttp.error(writer, "cgi: error resolving local URI path", 500)
            return
        }
    }
    let mutable target_text = neturl.url_string(target_url)
    let mutable new_req = nethttp.blank_request()
    when nethttp.new_request_with_context(req.context, "GET", target_text, bytes.new()) is {
        Result.ok(value: created) => { new_req = created }
        Result.error(problem: e) => {
            nethttp.error(writer, "cgi: error resolving local URI path", 500)
            return
        }
    }
    new_req.host = target_url.host
    new_req.remote_addr = req.remote_addr
    new_req.tls = req.tls
    when handler.path_location_handler is {
        Option.some(value: redirect_handler) => {
            let callback = redirect_handler.serve
            callback(writer, new_req)
        }
        Option.none => { }
    }
}

function cgi_apply_child_env(env: [string]) -> [(string, Option<string>)] {
    let mutable saved: [(string, Option<string>)] = []
    let mutable i = 0
    while i < env.length() {
        let item = env[i]
        let eq = strings.find(item, "=")
        when eq is {
            Option.some(value: pos) => {
                let key = item[from 0 until pos]
                if key.length() > 0 then {
                    let prior = os.environment(key)
                    let value = item[from pos + 1 until item.length()]
                    let applied = os.set_environment(key, value)
                    when applied is {
                        Result.ok(value: _) => { saved.push((key, prior)) }
                        Result.error(problem: e) => { }
                    }
                }
            }
            Option.none => { }
        }
        i += 1
    }
    return saved
}

function cgi_restore_child_env(saved: [(string, Option<string>)]) {
    let mutable i = 0
    while i < saved.length() {
        let (key, prior) = saved[i]
        when prior is {
            Option.some(value: old_value) => {
                let restored = os.set_environment(key, old_value)
            }
            Option.none => {
                let removed = os.remove_environment(key)
            }
        }
        i += 1
    }
}

function cgi_handler_serve_http(handler: CgiHandler, writer: NethttpResponseWriter, req: NethttpRequest) {
    if req.transfer_encoding.length() > 0 and strings.to_ascii_lower(req.transfer_encoding[0]) == "chunked" then {
        nethttp.response_writer_write_header(writer, 400)
        let _ = nethttp.response_writer_write_string(writer, "Chunked request bodies are not supported by CGI.")
        return
    }
    let env = cgi_build_env(handler, req)
    let mutable program = handler.path
    let mutable cwd = handler.dir
    if cwd.length() == 0 then {
        let directory = path.directory_name_style(program, os.is_windows())
        if directory.length() == 0 then { cwd = "." } else { cwd = directory }
        program = path.base_name_style(program, os.is_windows())
    }
    let mutable stdin_data = bytes.new(0)
    if req.content_length != 0 then {
        stdin_data = bytes.copy(req.body)
    }
    let saved_env = cgi_apply_child_env(env)
    let run_result = process.run(program, handler.args, stdin_data, cwd)
    cgi_restore_child_env(saved_env)
    let mutable output: Bytes = bytes.new(0)
    let mutable stderr_data: Bytes = bytes.new(0)
    when run_result is {
        Result.ok(value: result) => {
            output = result.stdout
            stderr_data = result.stderr
        }
        Result.error(problem: e) => {
            cgi_log(handler, "CGI error: " + e.message)
            nethttp.error(writer, "CGI error: " + e.message, 500)
            return
        }
    }
    when handler.stderr is {
        Option.some(value: sink) => { if bytes.length(stderr_data) > 0 then { sink(stderr_data) } }
        Option.none => { }
    }
    let parsed = cgi_parse_response_headers(output)
    let mutable state = CgiHeaderState(headers: [http.headers()], status_code: 0, header_count: 0, saw_blank: false, body_offset: 0, error_text: "")
    let mutable parse_failed = false
    when parsed is {
        Result.ok(value: ok_state) => { state = ok_state }
        Result.error(problem: e) => {
            parse_failed = true
            cgi_log(handler, "CGI error: " + e.message)
            nethttp.response_writer_write_header(writer, 500)
        }
    }
    if parse_failed then { return }
    if state.header_count == 0 or not state.saw_blank then {
        let mutable err_detail = ""
        when bytes.to_string(stderr_data) is {
            Result.ok(value: text) => { err_detail = text }
            Result.error(problem: e) => { }
        }
        cgi_log(handler, "CGI error: cgi: no headers")
        nethttp.error(writer, "CGI error: cgi: no headers stderr=" + err_detail, 500)
        return
    }
    let mutable response_headers = http.headers()
    if state.headers.length() > 0 then { response_headers = state.headers[0] }
    let location = nethttp.header_get(response_headers, "Location")
    let mutable status_code = state.status_code
    let mutable handled_redirect = false
    if location.length() > 0 and strings.starts_with(location, "/") then {
        when handler.path_location_handler is {
            Option.some(value: target) => {
                cgi_handle_internal_redirect(handler, writer, req, location)
                handled_redirect = true
            }
            Option.none => { }
        }
    }
    if handled_redirect then { return }
    if location.length() > 0 and status_code == 0 then { status_code = 302 }
    if status_code == 0 and nethttp.header_get(response_headers, "Content-Type").length() == 0 then {
        cgi_log(handler, "CGI error: cgi: missing required Content-Type in headers")
        nethttp.response_writer_write_header(writer, 500)
        return
    }
    if status_code == 0 then { status_code = 200 }
    let mutable hi = 0
    while hi < response_headers.items.length() {
        let item = response_headers.items[hi]
        let _ = nethttp.response_writer_add_header(writer, item.name, item.value)
        hi += 1
    }
    nethttp.response_writer_write_header(writer, status_code)
    let body = bytes.slice(output, state.body_offset, bytes.length(output))
    let _ = nethttp.response_writer_write(writer, body)
}

// ------------------------------------------------------------- child helpers

function cgi_request_from_map_params(params: {string: string}) -> Result<NethttpRequest, Error> {
    let method = maps.get_or(params, "REQUEST_METHOD", "")
    if method.length() == 0 then {
        return Result.error(problem: cgi_error("cgi: no REQUEST_METHOD in environment"))
    }
    let proto = maps.get_or(params, "SERVER_PROTOCOL", "")
    let mutable major = 1
    let mutable minor = 1
    if proto == "INCLUDED" then {
        major = 1
        minor = 0
    } else {
        let parsed_version = nethttp.parse_http_version(proto)
        let (pmaj, pmin, ok) = parsed_version
        if not ok then {
            return Result.error(problem: cgi_error("cgi: invalid SERVER_PROTOCOL version"))
        }
        major = pmaj
        minor = pmin
    }
    let mutable req = nethttp.blank_request()
    req.method = method
    req.proto = proto
    req.proto_major = major
    req.proto_minor = minor
    req.close = true
    req.trailer = http.headers()
    req.header = http.headers()
    req.host = maps.get_or(params, "HTTP_HOST", "")
    let length_text = maps.get_or(params, "CONTENT_LENGTH", "")
    if length_text.length() > 0 then {
        when parse.integer(length_text) is {
            Result.ok(value: length) => { req.content_length = length }
            Result.error(problem: e) => {
                return Result.error(problem: cgi_error("cgi: bad CONTENT_LENGTH in environment: " + length_text))
            }
        }
    }
    let content_type = maps.get_or(params, "CONTENT_TYPE", "")
    if content_type.length() > 0 then {
        when http.headers_set(req.header, "Content-Type", content_type) is {
            Result.ok(value: h) => { req.header = h }
            Result.error(problem: e) => { }
        }
    }
    let keys = maps.keys(params)
    let mutable ki = 0
    while ki < keys.length() {
        let key = keys[ki]
        if key != "HTTP_HOST" and strings.starts_with(key, "HTTP_") then {
            let suffix = key[from 5 until key.length()]
            let header_name = strings.replace(suffix, "_", "-")
            when http.headers_add(req.header, header_name, params[key]) is {
                Result.ok(value: h) => { req.header = h }
                Result.error(problem: e) => { }
            }
        }
        ki += 1
    }
    let mutable uri_text = maps.get_or(params, "REQUEST_URI", "")
    if uri_text.length() == 0 then {
        uri_text = maps.get_or(params, "SCRIPT_NAME", "") + maps.get_or(params, "PATH_INFO", "")
        let query = maps.get_or(params, "QUERY_STRING", "")
        if query.length() > 0 then { uri_text = uri_text + "?" + query }
    }
    let https_value = maps.get_or(params, "HTTPS", "")
    let mutable is_tls = false
    if https_value == "on" or https_value == "ON" or https_value == "1" then {
        is_tls = true
        req.tls = Option.some(value: cgi_tls_state())
    }
    let mutable uri_url: Option<NeturlUrl> = Option.none
    if req.host.length() > 0 then {
        let scheme = "http"
        let mutable prefix = "http://"
        if is_tls then {
            prefix = "https://"
        }
        let rawurl = prefix + req.host + uri_text
        when neturl.parse(rawurl) is {
            Result.ok(value: u) => { uri_url = Option.some(value: u) }
            Result.error(problem: e) => {
                return Result.error(problem: cgi_error("cgi: failed to parse host and REQUEST_URI into a URL: " + rawurl))
            }
        }
    }
    when uri_url is {
        Option.some(value: u) => { req.url = u }
        Option.none => {
            when neturl.parse(uri_text) is {
                Result.ok(value: u) => { req.url = u }
                Result.error(problem: e) => {
                    return Result.error(problem: cgi_error("cgi: failed to parse REQUEST_URI into a URL: " + uri_text))
                }
            }
        }
    }
    let remote_addr = maps.get_or(params, "REMOTE_ADDR", "")
    let remote_port = maps.get_or(params, "REMOTE_PORT", "")
    let mutable port_number = 0
    when parse.integer(remote_port) is {
        Result.ok(value: p) => { port_number = p }
        Result.error(problem: e) => { }
    }
    req.remote_addr = net.join_host_port(remote_addr, string(port_number))
    req.request_uri = uri_text
    return Result.ok(value: req)
}

function cgi_request_from_map(params: {string: string}) -> Result<NethttpRequest, Error> {
    return cgi_request_from_map_params(params)
}

function cgi_environment_map() -> {string: string} {
    let mutable params: {string: string} = {}
    let env_result = osx.environ()
    when env_result is {
        Result.ok(value: items) => {
            let mutable i = 0
            while i < items.length() {
                let cut = strings.find(items[i], "=")
                when cut is {
                    Option.some(value: pos) => {
                        let key = items[i][from 0 until pos]
                        let value = items[i][from pos + 1 until items[i].length()]
                        params[key] = value
                    }
                    Option.none => { }
                }
                i += 1
            }
        }
        Result.error(problem: e) => { }
    }
    return params
}

function cgi_request() -> Result<NethttpRequest, Error> {
    let params = cgi_environment_map()
    let built = cgi_request_from_map_params(params)
    let mutable req = nethttp.blank_request()
    when built is {
        Result.ok(value: r) => { req = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if req.content_length > 0 then {
        let body_result = io.read_exact(io.stdin(), req.content_length)
        when body_result is {
            Result.ok(value: data) => {
                req.body = data
                req.content_length = bytes.length(data)
                let snapshot = bytes.copy(data)
                req.get_body = Option.some(value: function () -> Result<Bytes, Error> {
                    return Result.ok(value: bytes.copy(snapshot))
                })
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: req)
}

function cgi_serve(handler: Option<NethttpHandler>) -> Result<unit, Error> {
    let request_result = cgi_request()
    let mutable req = nethttp.blank_request()
    when request_result is {
        Result.ok(value: r) => { req = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable target = nethttp.mux_as_handler(nethttp.default_serve_mux())
    when handler is {
        Option.some(value: h) => { target = h }
        Option.none => { }
    }
    let mutable writer = nethttp.new_response_writer()
    let callback = target.serve
    callback(writer, req)
    let result = nethttp.response_writer_result(writer)
    let mutable out = new_string_builder()
    out.append("Status: ")
    out.append(string(result.status_code))
    out.append(" ")
    out.append(nethttp.status_text(result.status_code))
    out.append("\r\n")
    let mutable i = 0
    while i < result.header.items.length() {
        let item = result.header.items[i]
        out.append(item.name)
        out.append(": ")
        out.append(item.value)
        out.append("\r\n")
        i += 1
    }
    out.append("\r\n")
    let head = bytes.from_string(out.to_string())
    let written = io.write_all(io.stdout(), head)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return io.write_all(io.stdout(), result.body)
}
