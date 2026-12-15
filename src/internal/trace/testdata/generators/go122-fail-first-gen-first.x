// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Regression test for #55160.
//
// The issue is that the parser reads ahead to the first batch of the
// next generation to find generation boundaries, but if it finds an
// error, it needs to delay handling that error until later. Previously
// it would handle that error immediately and a totally valid generation
// would be skipped for parsing and rejected because of an error in a
// batch in the following generation.
//
// This test captures this behavior by making both the first generation
// and second generation bad. It requires that the issue in the first
// generation, which is caught when actually ordering events, be reported
// instead of the second one.

module main

import internal.trace.internal.testgen
import internal.trace.tracev2
import internal.trace.version

function main() {
    testgen::main(version::GO122, gen)
}

function gen(mutable t: &testgen::Trace) {
    t.raw_event(tracev2::EV_EVENT_BATCH, nil, 1, 0, 0, 5)
    t.raw_event(tracev2::EV_FREQUENCY, nil, 15625000)
    t.raw_event(tracev2::EV_EVENT_BATCH, nil, 1, 0, 0, 5)
    t.raw_event(tracev2::EV_GO_CREATE, nil, 0, 1, 0, 0)
    t.raw_event(tracev2::EV_EVENT_BATCH, nil, 2, 0, 0, 50)
    t.expect_failure("expected a proc but didn't have one")
}
