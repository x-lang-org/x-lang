// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file

// X 0.0.1 — test/fixedbugs/bug222.dir/chanbug.x
module chanbug

export let mutable c: Channel<Channel<integer>>

export let mutable d: Channel<() -> unit>

export let mutable e: () -> Channel<integer>

export let mutable f: () -> () -> unit
