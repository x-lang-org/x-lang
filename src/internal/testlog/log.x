// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package testlog provides a back-channel communication path
// between tests and package os, so that cmd/go can see which
// environment variables and files a test consults.

// Translated from go1.27.5 src/internal/testlog/log.go
module testlog

import sync.atomic

// Interface is the interface required of test loggers.
// The os package will invoke the interface's methods to indicate that
// it is inspecting the given environment variables or files.
// Multiple tasks may call these methods simultaneously.
export interface Interface {
    function getenv(key: string)
    function stat(file: string)
    function open(file: string)
    function chdir(dir: string)
}

// logger_inner is the current logger Interface.
// We use an atomic.Pointer in case test startup
// is racing with tasks started during init.
// That must not cause a race detector failure,
// although it will still result in limited visibility
// into exactly what those tasks do.
let mutable logger_inner = atomic::Pointer<Interface> {}

// set_logger sets the test logger implementation for the current process.
// It must be called only once, at process startup.
export function set_logger(mutable impl: Interface) {
    if not logger_inner.compare_and_swap(nil, &impl) {
        panic("testlog: SetLogger must be called only once")
    }
}

// logger returns the current test logger implementation.
// It returns nil if there is no logger.
export function logger() -> Interface {
    let impl = logger_inner.load()
    if impl == nil {
        return nil
    }
    return *impl
}

// getenv calls Logger().Getenv, if a logger has been set.
export function getenv(name: string) {
    {
        let log = logger()
        if log != nil {
            log.getenv(name)
        }
    }
}

// open calls Logger().Open, if a logger has been set.
export function open(name: string) {
    {
        let log = logger()
        if log != nil {
            log.open(name)
        }
    }
}

// stat calls Logger().Stat, if a logger has been set.
export function stat(name: string) {
    {
        let log = logger()
        if log != nil {
            log.stat(name)
        }
    }
}
