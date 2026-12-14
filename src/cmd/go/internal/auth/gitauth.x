// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gitauth uses 'git credential' to implement the GOAUTH protocol.
//
// See https://git-scm.com/docs/gitcredentials or run 'man gitcredentials' for
// information on how to configure 'git credential'.

// Translated from go1.27.5 src/cmd/go/internal/auth/gitauth.go
module auth

import bytes
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.web.intercept
import fmt
import log
import net.http
import net.url
import os.exec
import strings

const MAX_TRIES = 3

// run_git_auth retrieves credentials for the given url using
// 'git credential fill', validates them with a HEAD request
// (using the provided client) and updates the credential helper's cache.
// It returns the matching credential prefix, the http.Header with the
// Basic Authentication header set, or an error.
// The caller must not mutate the header.
function run_git_auth(client: &http::Client, dir: string, url: string) -> (string, http::Header, Error) {
    if url == "" {
        return ("", nil, fmt::errorf("no explicit url was passed"))
    }
    if dir == "" {
        panic("'git' invoked in an arbitrary directory")
    }
    let mutable cmd = exec::command("git", "credential", "fill")
    cmd.dir = dir
    cmd.stdin = strings::new_reader(fmt::sprintf("url=%s\n", url))
    let (out, mutable err) = cmd.combined_output()
    if err != nil {
        return ("", nil, fmt::errorf("'git credential fill' failed (url=%s): %w\n%s", url, err, out))
    }
    let (parsed_prefix, username, password) = parse_git_auth(out)
    if parsed_prefix == "" {
        return ("", nil, fmt::errorf("'git credential fill' failed for url=%s, could not parse url\n", url))
    }
    if not strings::has_prefix(url, parsed_prefix) {
        return ("", nil, fmt::errorf("requested a credential for %s, but 'git credential fill' provided one for %s\n", url, parsed_prefix))
    }
    let mutable req: &http::Request = nil
    (req, err) = http::new_request("HEAD", parsed_prefix, nil)
    if err != nil {
        return ("", nil, fmt::errorf("internal error constructing HTTP HEAD request: %v\n", err))
    }
    req.set_basic_auth(username, password)
    intercept::request(req)
    concurrently { update_git_credential_helper(client, req, out) }
    return (parsed_prefix, req.header, nil)
}

// parse_git_auth parses the output of 'git credential fill', extracting
// the URL prefix, user, and password.
// Any of these values may be empty if parsing fails.
function parse_git_auth(data: [byte]) -> (string, string, string) {
    let mutable username: string = ""
    let mutable password: string = ""
    let mutable prefix = &url::URL {}
    for line in strings::split_seq(data as string, "\n") {
        let (key, value, ok) = strings::cut(strings::trim_space(line), "=")
        if not ok {
            continue
        }
        when key is {
            "protocol" => {
                prefix.scheme = value
            }
            "host" => {
                prefix.host = value
            }
            "path" => {
                prefix.path = value
            }
            "username" => {
                username = value
            }
            "password" => {
                password = value
            }
            "url" => {
                let (u, err) = url::parse_request_uri(value)
                if err != nil {
                    if cfg::build_x {
                        log::printf("malformed URL from 'git credential fill' (%v): %q\n", err, value)
                    }
                    continue
                }
                prefix = u
            }
        }
    }
    return (prefix.string(), username, password)
}

// update_git_credential_helper validates the given credentials by sending a HEAD request
// and updates the git credential helper's cache accordingly. It retries the
// request up to maxTries times.
function update_git_credential_helper(mutable client: &http::Client, req: &http::Request, credential_output: [byte]) {
    for _ in 0..<MAX_TRIES {
        let (release, mutable err) = base::acquire_net()
        if err != nil {
            return
        }
        let mutable res: &http::Response = nil
        (res, err) = client.do(req)
        if err != nil {
            release()
            continue
        }
        res.body.close()
        release()
        if res.status_code == http::STATUS_OK or res.status_code == http::STATUS_UNAUTHORIZED {
            approve_or_reject_credential(credential_output, res.status_code == http::STATUS_OK)
            break
        }
    }
}

// approve_or_reject_credential approves or rejects the provided credential using
// 'git credential approve/reject'.
function approve_or_reject_credential(credential_output: [byte], approve: boolean) {
    let mutable action = "reject"
    if approve {
        action = "approve"
    }
    let mutable cmd = exec::command("git", "credential", action)
    cmd.stdin = bytes::new_reader(credential_output)
    cmd.run()
}
