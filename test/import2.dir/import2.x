// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Various declarations of exported variables and functions.

// X 0.0.1 — test/import2.dir/import2.x
module p

import unsafe as _

export let c1: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let c2: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let c3: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let c4: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let c5: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let c6: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let c7: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let c8: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let c9: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let c10: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let c11: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let c12: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let c13: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let r1: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let r3: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let r4: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let r5: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let r6: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let r7: Channel<Channel<integer>> = nil as Channel<Channel<integer>>

export let r8: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let r9: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let r10: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let r11: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let r12: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let r13: Channel<Channel<Channel<integer>>> = nil as Channel<Channel<Channel<integer>>>

export let mutable f1: () -> () -> integer

//x:linkname f2 main.F2
export extern function f2() -> () -> () -> integer

//x:linkname f3 main.F3
export extern function f3(_: () -> () -> integer)
