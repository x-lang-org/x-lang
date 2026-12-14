// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/tick.go
module time

import unsafe

// A Ticker holds a channel that delivers “ticks” of a clock
// at intervals.
export struct Ticker {
    export c: Channel<Time>,
    init_ticker: boolean,
}

//go:linkname new_ticker time.NewTicker
// new_ticker returns a new `Ticker` containing a channel that will send
// the current time on the channel after each tick. The period of the
// ticks is specified by the duration argument. The ticker will adjust
// the time interval or drop ticks to make up for slow receivers.
// The duration d must be greater than zero; if not, NewTicker will
// panic.
// Before Go 1.23, the garbage collector did not recover
// tickers that had not yet expired or been stopped, so code often
// immediately deferred t.Stop after calling NewTicker, to make
// the ticker recoverable when it was no longer needed.
// As of Go 1.23, the garbage collector can recover unreferenced
// tickers, even if they haven't been stopped.
// The Stop method is no longer necessary to help the garbage collector.
// (Code may of course still want to call Stop to stop the ticker for other reasons.)
export function new_ticker(d: Duration) -> &Ticker {
    if d <= 0 {
        panic("non-positive interval for NewTicker")
    }
    let c = Channel<Time>::new(1)
    let mutable t = new_timer_inner(when_val(d), d as int64, send_time, c, sync_timer(c)) as unsafe::Pointer as &Ticker
    t.c = c
    return t
}

// Ticker.stop turns off a ticker. After Stop, no more ticks will be sent.
// Stop does not close the channel, to permit calling `Ticker.reset`,
// and to prevent a concurrent task reading from the channel
// from seeing an erroneous "tick".
export function (t: &Ticker).stop() {
    if not t.init_ticker {
        return
    }
    stop_timer(t as unsafe::Pointer as &Timer)
}

// Ticker.reset stops a ticker and resets its period to the specified duration.
// The next tick will arrive after the new period elapses. The duration d
// must be greater than zero; if not, Reset will panic.
export function (t: &Ticker).reset(d: Duration) {
    if d <= 0 {
        panic("non-positive interval for Ticker.Reset")
    }
    if not t.init_ticker {
        panic("time: Reset called on uninitialized Ticker")
    }
    reset_timer(t as unsafe::Pointer as &Timer, when_val(d), d as int64)
}

//go:linkname tick time.Tick
// tick is a convenience wrapper for `new_ticker` providing access to the ticking
// channel only. Unlike NewTicker, Tick will return nil if d <= 0.
// Before Go 1.23, this documentation warned that the underlying
// `Ticker` would never be recovered by the garbage collector, and that
// if efficiency was a concern, code should use NewTicker instead and
// call `Ticker.stop` when the ticker is no longer needed.
// As of Go 1.23, the garbage collector can recover unreferenced
// tickers, even if they haven't been stopped.
// The Stop method is no longer necessary to help the garbage collector.
// There is no longer any reason to prefer NewTicker when Tick will do.
export function tick(d: Duration) -> Channel<Time> {
    if d <= 0 {
        return nil
    }
    return new_ticker(d).c
}
