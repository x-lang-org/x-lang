// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/textproto/pipeline.go
module textproto

import sync

// A Pipeline manages a pipelined in-order request/response sequence.
// To use a Pipeline p to manage multiple clients on a connection,
// each client should run:
// id := p.Next()	// take a number
// p.StartRequest(id)	// wait for turn to send request
// «send request»
// p.EndRequest(id)	// notify Pipeline that request is sent
// p.StartResponse(id)	// wait for turn to read response
// «read response»
// p.EndResponse(id)	// notify Pipeline that response is read
// A pipelined server can use the same calls to ensure that
// responses computed in parallel are written in the correct order.
export struct Pipeline {
    mu: sync::Mutex,
    id: uint,
    request: Sequencer,
    response: Sequencer,
}

// Pipeline.next returns the next id for a request/response pair.
export function (mutable p: &Pipeline).next() -> uint {
    p.mu.lock()
    let id = p.id
    p.id += 1
    p.mu.unlock()
    return id
}

// Pipeline.start_request blocks until it is time to send (or, if this is a server, receive)
// the request with the given id.
export function (mutable p: &Pipeline).start_request(id: uint) {
    p.request.start(id)
}

// Pipeline.end_request notifies p that the request with the given id has been sent
// (or, if this is a server, received).
export function (mutable p: &Pipeline).end_request(id: uint) {
    p.request.end(id)
}

// Pipeline.start_response blocks until it is time to receive (or, if this is a server, send)
// the request with the given id.
export function (mutable p: &Pipeline).start_response(id: uint) {
    p.response.start(id)
}

// Pipeline.end_response notifies p that the response with the given id has been received
// (or, if this is a server, sent).
export function (mutable p: &Pipeline).end_response(id: uint) {
    p.response.end(id)
}

// A sequencer schedules a sequence of numbered events that must
// happen in order, one after the other. The event numbering must start
// at 0 and increment without skipping. The event number wraps around
// safely as long as there are not 2^32 simultaneous events pending.
struct Sequencer {
    mu: sync::Mutex,
    id: uint,
    wait: {uint: Channel<struct {}>},
}

// Sequencer.start waits until it is time for the event numbered id to begin.
// That is, except for the first event, it waits until End(id-1) has
// been called.
export function (mutable s: &Sequencer).start(id: uint) {
    s.mu.lock()
    if s.id == id {
        s.mu.unlock()
        return
    }
    let c = Channel<struct {}>::new()
    if s.wait == nil {
        s.wait = ({uint: Channel<struct {}>})::new()
    }
    s.wait[id] = c
    s.mu.unlock()
    c.receive()
}

// Sequencer.end notifies the sequencer that the event numbered id has completed,
// allowing it to schedule the event numbered id+1.  It is a run-time error
// to call End with an id that is not the number of the active event.
export function (mutable s: &Sequencer).end(mutable id: uint) {
    s.mu.lock()
    if s.id != id {
        s.mu.unlock()
        panic("out of sync")
    }
    id += 1
    s.id = id
    if s.wait == nil {
        s.wait = ({uint: Channel<struct {}>})::new()
    }
    let (c, ok) = s.wait[id]
    if ok {
        s.wait.remove(id)
    }
    s.mu.unlock()
    if ok {
        c.close()
    }
}
