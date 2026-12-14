// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/auth/userauth.go
module auth

import cmd.internal.quoted
import fmt
import maps
import net.http
import net.url
import os.exec
import strings

// run_auth_command executes a user provided GOAUTH command, parses its output, and
// returns a mapping of prefix → http.Header.
// It uses the client to verify the credential and passes the status to the
// command's stdin.
// res is used for the GOAUTH command's stdin.
function run_auth_command(command: string, url: string, res: &http::Response) -> ({string: http::Header}, Error) {
    if command == "" {
        panic("GOAUTH invoked an empty authenticator command:" + command)
    }
    let (mutable cmd, mutable err) = build_command(command)
    if err != nil {
        return (nil, err)
    }
    if url != "" {
        cmd.args = cmd.args.appending(url)
    }
    cmd.stderr = &strings::Builder {}
    if res != nil and write_response_to_stdin(cmd, res) != nil {
        return (nil, fmt::errorf("could not run command %s: %v\n%s", command, err, cmd.stderr))
    }
    let mutable out: [byte] = nil
    (out, err) = cmd.output()
    if err != nil {
        return (nil, fmt::errorf("could not run command %s: %v\n%s", command, err, cmd.stderr))
    }
    let mutable credentials: {string: http::Header} = nil
    (credentials, err) = parse_user_auth(out as string)
    if err != nil {
        return (nil, fmt::errorf("cannot parse output of GOAUTH command %s: %v", command, err))
    }
    return (credentials, nil)
}

// parse_user_auth parses the output from a GOAUTH command and
// returns a mapping of prefix → http.Header without the leading "https://"
// or an error if the data does not follow the expected format.
// Returns a nil error and an empty map if the data is empty.
// See the expected format in 'go help goauth'.
function parse_user_auth(mutable data: string) -> ({string: http::Header}, Error) {
    let credentials = ({string: http::Header})::new()
    while data != "" {
        let mutable line: string = ""
        let mutable ok: boolean = false
        let mutable urls: [string] = nil
        loop {
            (line, data, ok) = strings::cut(data, "\n")
            if not ok {
                return (nil, fmt::errorf("invalid format: missing empty line after URLs"))
            }
            if line == "" {
                break
            }
            let (mutable u, err) = url::parse_request_uri(line)
            if err != nil {
                return (nil, fmt::errorf("could not parse URL %s: %v", line, err))
            }
            urls = urls.appending(u.string())
        }
        let header = http::Header::new()
        loop {
            (line, data, ok) = strings::cut(data, "\n")
            if not ok {
                return (nil, fmt::errorf("invalid format: missing empty line after headers"))
            }
            if line == "" {
                break
            }
            let (name, mutable value, ok) = strings::cut(line, ": ")
            value = strings::trim_space(value)
            if not ok or not valid_header_field_name(name) or not valid_header_field_value(value) {
                return (nil, fmt::errorf("invalid format: invalid header line"))
            }
            header.add(name, value)
        }
        maps::copy(credentials, map_headers_to_prefixes(urls, header))
    }
    return (credentials, nil)
}

// map_headers_to_prefixes returns a mapping of prefix → http.Header without
// the leading "https://".
function map_headers_to_prefixes(prefixes: [string], header: http::Header) -> {string: http::Header} {
    let mutable prefix_to_headers = ({string: http::Header})::with_capacity(prefixes.length())
    for p in prefixes {
        p = strings::trim_prefix(p, "https://")
        prefix_to_headers[p] = header.clone()
    }
    return prefix_to_headers
}

function build_command(command: string) -> (&exec::Cmd, Error) {
    let (words, err) = quoted::split(command)
    if err != nil {
        return (nil, fmt::errorf("cannot parse GOAUTH command %s: %v", command, err))
    }
    let cmd = exec::command(words[0], words[1..]...)
    return (cmd, nil)
}

// write_response_to_stdin writes the HTTP response to the command's stdin.
function write_response_to_stdin(mutable cmd: &exec::Cmd, res: &http::Response) -> Error {
    let mutable output = strings::Builder {}
    output.write_string(res.proto + " " + res.status + "\n")
    for (k, v) in res.header {
        output.write_string(k + ": " + strings::join(v, ", ") + "\n")
    }
    output.write_string("\n")
    cmd.stdin = strings::new_reader(output.string())
    return nil
}
