// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/multi_handler.go
module slog

import context
import errors

// new_multi_handler creates a `MultiHandler` with the given Handlers.
export function new_multi_handler(handlers: [Handler]...) -> &MultiHandler {
    let h = ([Handler])::with_length(handlers.length())
    h.copy_from(handlers)
    return &MultiHandler { multi: h }
}

// MultiHandler is a `Handler` that invokes all the given Handlers.
// Its Enabled method reports whether any of the handlers' Enabled methods return true.
// Its Handle, WithAttrs and WithGroup methods call the corresponding method on each of the enabled handlers.
export struct MultiHandler {
    multi: [Handler],
}

export function (h: &MultiHandler).enabled(ctx: context::Context, l: Level) -> boolean {
    for i in 0..<h.multi.length() {
        if h.multi[i].enabled(ctx, l) {
            return true
        }
    }
    return false
}

export function (h: &MultiHandler).handle(ctx: context::Context, r: Record) -> Error {
    let mutable errs: [Error] = nil
    for i in 0..<h.multi.length() {
        if h.multi[i].enabled(ctx, r.level) {
            {
                let err = h.multi[i].handle(ctx, r.clone())
                if err != nil {
                    errs = errs.appending(err)
                }
            }
        }
    }
    return errors::join(errs...)
}

export function (h: &MultiHandler).with_attrs(attrs: [Attr]) -> Handler {
    let mutable handlers = ([Handler])::with_capacity(h.multi.length())
    for i in 0..<h.multi.length() {
        handlers = handlers.appending(h.multi[i].with_attrs(attrs))
    }
    return &MultiHandler { multi: handlers }
}

export function (h: &MultiHandler).with_group(name: string) -> Handler {
    let mutable handlers = ([Handler])::with_capacity(h.multi.length())
    for i in 0..<h.multi.length() {
        handlers = handlers.appending(h.multi[i].with_group(name))
    }
    return &MultiHandler { multi: handlers }
}
