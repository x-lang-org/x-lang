// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

function main() {
    asm_main()
}

extern function asm_main()

extern function start_self()

extern function start_chain()

extern function chain0()

extern function chain1()

extern function chain2()

extern function chain_end()

extern function start_rec()

extern function start_rec0()
