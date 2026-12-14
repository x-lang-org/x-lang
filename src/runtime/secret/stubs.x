// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.runtimesecret && (arm64 || amd64)
// testing stubs, these are implemented in assembly in
// asm_$GOARCH.s
//
// Note that this file is also used as a template to build a
// crashing binary that tries to leave secrets in places where
// they are supposed to be erased. see crash_test.go for more info

// Translated from go1.27.5 src/runtime/secret/stubs.go
module secret

import unsafe

//go:linkname load_registers runtime/secret.loadRegisters
// Load data from p into test registers.
//go:noescape
extern function load_registers(p: unsafe::Pointer)

//go:linkname spill_registers runtime/secret.spillRegisters
// Spill data from test registers into p.
// Returns the amount of space filled in.
//go:noescape
extern function spill_registers(p: unsafe::Pointer) -> uintptr

//go:linkname use_secret runtime/secret.useSecret
// Load secret into all registers.
//go:noescape
extern function use_secret(secret: [byte])

// callback from assembly
function delay() {
    sleep(1_000_000)
}

// linknamed to avoid package importing time
// for just testing code
//go:linkname sleep time.Sleep
extern function sleep(_: int64)
