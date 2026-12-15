// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cacheprog defines the protocol for a GOCACHEPROG program.
//
// By default, the go command manages a build cache stored in the file system
// itself. GOCACHEPROG can be set to the name of a command (with optional
// space-separated flags) that implements the go command build cache externally.
// This permits defining a different cache policy.
//
// The go command will start the GOCACHEPROG as a subprocess and communicate
// with it via JSON messages over stdin/stdout. The subprocess's stderr will be
// connected to the go command's stderr.
//
// The subprocess should immediately send a [Response] with its capabilities.
// After that, the go command will send a stream of [Request] messages and the
// subprocess should reply to each [Request] with a [Response] message.

// X 0.0.1 — src/cmd/go/internal/cacheprog/cacheprog.x
module cacheprog

import io
import time

// Cmd is a command that can be issued to a child process.
// If the interface needs to grow, the go command can add new commands or new
// versioned commands like "get2" in the future. The initial `Response` from
// the child process indicates which commands it supports.
export type Cmd = string

// CMD_PUT tells the cache program to store an object in the cache.
// `Request.action_id` is the cache key of this object. The cache should
// store `Request.output_id` and `Request.body` under this key for a
// later "get" request. It must also store the Body in a file in the local
// file system and return the path to that file in `Response.disk_path`,
// which must exist at least until a "close" request.
export const CMD_PUT = "put" as Cmd

// CMD_GET tells the cache program to retrieve an object from the cache.
// `Request.action_id` specifies the key of the object to get. If the
// cache does not contain this object, it should set `Response.miss` to
// true. Otherwise, it should populate the fields of `Response`,
// including setting `Response.output_id` to the OutputID of the original
// "put" request and `Response.disk_path` to the path of a local file
// containing the Body of the original "put" request. That file must
// continue to exist at least until a "close" request.
export const CMD_GET = "get" as Cmd

// CMD_CLOSE requests that the cache program exit gracefully.
// The cache program should reply to this request and then exit
// (thus closing its stdout).
export const CMD_CLOSE = "close" as Cmd

// Request is the JSON-encoded message that's sent from the go command to
// the GOCACHEPROG child process over stdin. Each JSON object is on its own
// line. A ProgRequest of Type "put" with BodySize > 0 will be followed by a
//line containing a base64-encoded JSON string literal of the body.
export struct Request {
    export id: int64,
    export command: Cmd,
    export action_id: [byte] `json:",omitempty"`,
    export output_id: [byte] `json:",omitempty"`,
    export body: io::Reader `json:"-"`,
    export body_size: int64 `json:",omitempty"`,
}

// Response is the JSON response from the child process to the go command.
// With the exception of the first protocol message that the child writes to its
// stdout with ID==0 and KnownCommands populated, these are only sent in
// response to a Request from the go command.
// Responses can be sent in any order. The ID must match the request they're
// replying to.
export struct Response {
    export id: int64,
    export err: string `json:",omitempty"`,
    export known_commands: [Cmd] `json:",omitempty"`,
    export miss: boolean `json:",omitempty"`,
    export output_id: [byte] `json:",omitempty"`,
    export size: int64 `json:",omitempty"`,
    export time: &time::Time `json:",omitempty"`,
    export disk_path: string `json:",omitempty"`,
}
