// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements the host side of CGI (being the webserver
// parent process).
// Package cgi implements CGI (Common Gateway Interface) as specified
// in RFC 3875.
//
// Note that using CGI means starting a new process to handle each
// request, which is typically less efficient than using a
// long-running server. This package is intended primarily for
// compatibility with existing systems.

// Translated from go1.27.5 src/net/http/cgi/host.go
module cgi

import bufio
import fmt
import io
import log
import net
import net.http
import net.textproto
import os
import os.exec
import path.filepath
import regexp
import runtime
import strconv
import strings
import "golang.org/x/net/http/httpguts"

let mutable trailing_port = regexp::must_compile(":([0-9]+)$")

let os_default_inherit_env = function() -> [string] {
    when runtime::GOOS is {
        "darwin" | "ios" => {
            return ["DYLD_LIBRARY_PATH"]
        }
        "android" | "linux" | "freebsd" | "netbsd" | "openbsd" => {
            return ["LD_LIBRARY_PATH"]
        }
        "hpux" => {
            return ["LD_LIBRARY_PATH", "SHLIB_PATH"]
        }
        "irix" => {
            return ["LD_LIBRARY_PATH", "LD_LIBRARYN32_PATH", "LD_LIBRARY64_PATH"]
        }
        "illumos" | "solaris" => {
            return ["LD_LIBRARY_PATH", "LD_LIBRARY_PATH_32", "LD_LIBRARY_PATH_64"]
        }
        "windows" => {
            return ["SystemRoot", "COMSPEC", "PATHEXT", "WINDIR"]
        }
    }
    return nil
}()

// Handler runs an executable in a subprocess with a CGI environment.
export struct Handler {
    export path: string,
    export root: string,
    export dir: string,
    export env: [string],
    export inherit_env: [string],
    export logger: &log::Logger,
    export args: [string],
    export stderr: io::Writer,
    export path_location_handler: http::Handler,
}

function (h: &Handler).stderr_inner() -> io::Writer {
    if h.stderr != nil {
        return h.stderr
    }
    return os::stderr
}

// remove_leading_duplicates remove leading duplicate in environments.
// It's possible to override environment like following.
// cgi.Handler{
// ...
// Env: []string{"SCRIPT_FILENAME=foo.php"},
// }
function remove_leading_duplicates(env: [string]) -> [string] {
    let mutable ret: [string] = nil
    for (i, e) in env {
        let mutable found = false
        {
            let eq = strings::index_byte(e, '=')
            if eq != -1 {
                let keq = e[..<eq + 1]
                for e2 in env[i + 1..] {
                    if strings::has_prefix(e2, keq) {
                        found = true
                        break
                    }
                }
            }
        }
        if not found {
            ret = ret.appending(e)
        }
    }
    return ret
}

export function (mutable h: &Handler).serve_http(rw: http::ResponseWriter, mutable req: &http::Request) {
    if req.transfer_encoding.length() > 0 and req.transfer_encoding[0] == "chunked" {
        rw.write_header(http::STATUS_BAD_REQUEST)
        rw.write("Chunked request bodies are not supported by CGI." as [byte])
        return
    }
    let root = strings::trim_right(h.root, "/")
    let path_info = strings::trim_prefix(req.url.path, root)
    let mutable port = "80"
    if req.tls != nil {
        port = "443"
    }
    {
        let matches = trailing_port.find_string_submatch(req.host)
        if matches.length() != 0 {
            port = matches[1]
        }
    }
    let mutable env = [
        "SERVER_SOFTWARE=go", "SERVER_PROTOCOL=HTTP/1.1", "HTTP_HOST=" + req.host,
        "GATEWAY_INTERFACE=CGI/1.1", "REQUEST_METHOD=" + req.method,
        "QUERY_STRING=" + req.url.raw_query, "REQUEST_URI=" + req.url.request_uri(),
        "PATH_INFO=" + path_info, "SCRIPT_NAME=" + root, "SCRIPT_FILENAME=" + h.path,
        "SERVER_PORT=" + port
    ]
    {
        let (remote_ip, remote_port, err) = net::split_host_port(req.remote_addr)
        if err == nil {
            env = env.appending_all(["REMOTE_ADDR=" + remote_ip, "REMOTE_HOST=" + remote_ip, "REMOTE_PORT=" + remote_port])
        } else {
            env = env.appending_all(["REMOTE_ADDR=" + req.remote_addr, "REMOTE_HOST=" + req.remote_addr])
        }
    }
    {
        let (host_domain, _, err) = net::split_host_port(req.host)
        if err == nil {
            env = env.appending("SERVER_NAME=" + host_domain)
        } else {
            env = env.appending("SERVER_NAME=" + req.host)
        }
    }
    if req.tls != nil {
        env = env.appending("HTTPS=on")
    }
    for (k, v) in req.header {
        k = strings::map(upper_case_and_underscore, k)
        if k == "PROXY" {
            continue
        }
        let mutable join_str = ", "
        if k == "COOKIE" {
            join_str = "; "
        }
        env = env.appending("HTTP_" + k + "=" + strings::join(v, join_str))
    }
    if req.content_length > 0 {
        env = env.appending(fmt::sprintf("CONTENT_LENGTH=%d", req.content_length))
    }
    {
        let ctype = req.header.get("Content-Type")
        if ctype != "" {
            env = env.appending("CONTENT_TYPE=" + ctype)
        }
    }
    let mutable env_path = os::getenv("PATH")
    if env_path == "" {
        env_path = "/bin:/usr/bin:/usr/ucb:/usr/bsd:/usr/local/bin"
    }
    env = env.appending("PATH=" + env_path)
    for e in h.inherit_env {
        {
            let v = os::getenv(e)
            if v != "" {
                env = env.appending(e + "=" + v)
            }
        }
    }
    for e in os_default_inherit_env {
        {
            let v = os::getenv(e)
            if v != "" {
                env = env.appending(e + "=" + v)
            }
        }
    }
    if h.env != nil {
        env = env.extend(h.env)
    }
    env = remove_leading_duplicates(env)
    let mutable cwd: string = ""
    let mutable path: string = ""
    if h.dir != "" {
        path = h.path
        cwd = h.dir
    } else {
        (cwd, path) = filepath::split(h.path)
    }
    if cwd == "" {
        cwd = "."
    }
    let internal_error = function(err: Error) {
        rw.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
        h.printf("CGI error: %v", err)
    }
    let mutable cmd = &exec::Cmd { path: path, args: [h.path].extend(h.args), dir: cwd, env: env, stderr: h.stderr_inner() }
    if req.content_length != 0 {
        cmd.stdin = req.body
    }
    let (stdout_read, mutable err) = cmd.stdout_pipe()
    if err != nil {
        internal_error(err)
        return
    }
    err = cmd.start()
    if err != nil {
        internal_error(err)
        return
    }
    {
        let hook = test_hook_start_process
        if hook != nil {
            hook(cmd.process)
        }
    }
    defer cmd.wait()
    defer stdout_read.close()
    let mutable linebody = bufio::new_reader_size(stdout_read, 1024)
    let headers = http::Header::new()
    let mutable status_code = 0
    let mutable header_lines = 0
    let mutable saw_blank_line = false
    loop {
        let (line, is_prefix, err) = linebody.read_line()
        if is_prefix {
            rw.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
            h.printf("cgi: long header line from subprocess.")
            return
        }
        if err == io::eof {
            break
        }
        if err != nil {
            rw.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
            h.printf("cgi: error reading headers: %v", err)
            return
        }
        if line.length() == 0 {
            saw_blank_line = true
            break
        }
        header_lines += 1
        let (header, mutable val, ok) = strings::cut(line as string, ":")
        if not ok {
            h.printf("cgi: bogus header line: %s", line)
            continue
        }
        if not httpguts::valid_header_field_name(header) {
            h.printf("cgi: invalid header name: %q", header)
            continue
        }
        val = textproto::trim_string(val)
        when {
            header == "Status" => {
                if val.length() < 3 {
                    h.printf("cgi: bogus status (short): %q", val)
                    return
                }
                let (code, err) = strconv::atoi(val[0..<3])
                if err != nil {
                    h.printf("cgi: bogus status: %q", val)
                    h.printf("cgi: line was %q", line)
                    return
                }
                status_code = code
            }
            _ => {
                headers.add(header, val)
            }
        }
    }
    if header_lines == 0 or not saw_blank_line {
        rw.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
        h.printf("cgi: no headers")
        return
    }
    {
        let loc = headers.get("Location")
        if loc != "" {
            if strings::has_prefix(loc, "/") and h.path_location_handler != nil {
                h.handle_internal_redirect(rw, req, loc)
                return
            }
            if status_code == 0 {
                status_code = http::STATUS_FOUND
            }
        }
    }
    if status_code == 0 and headers.get("Content-Type") == "" {
        rw.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
        h.printf("cgi: missing required Content-Type in headers")
        return
    }
    if status_code == 0 {
        status_code = http::STATUS_OK
    }
    for (k, vv) in headers {
        for v in vv {
            rw.header().add(k, v)
        }
    }
    rw.write_header(status_code)
    (_, err) = io::copy(rw, linebody)
    if err != nil {
        h.printf("cgi: copy error: %v", err)
        cmd.process.kill()
    }
}

function (mutable h: &Handler).printf(format: string, v: [any]...) {
    if h.logger != nil {
        h.logger.printf(format, v...)
    } else {
        log::printf(format, v...)
    }
}

function (mutable h: &Handler).handle_internal_redirect(rw: http::ResponseWriter, mutable req: &http::Request, path: string) {
    let (url, err) = req.url.parse(path)
    if err != nil {
        rw.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
        h.printf("cgi: error resolving local URI path %q: %v", path, err)
        return
    }
    let new_req = &http::Request {
        method: "GET",
        url: url,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: http::Header::new(),
        host: url.host,
        remote_addr: req.remote_addr,
        tls: req.tls,
    }
    h.path_location_handler.serve_http(rw, new_req)
}

function upper_case_and_underscore(r: character) -> character {
    when {
        r >= 'a' and r <= 'z' => {
            return r - ('a' - 'A')
        }
        r == '-' => {
            return '_'
        }
        r == '=' => {
            return '_'
        }
    }
    return r
}

let mutable test_hook_start_process: (&os::Process) -> unit
