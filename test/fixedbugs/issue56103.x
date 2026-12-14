// errorcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56103.x
module p

// Self recursion.
interface I {
    private function m() -> interface { I }
}

interface _ extends I {}

// Mutual recursion.
interface J {
    private function m() -> interface { K }
}

interface K {
    private function m() -> interface { J }
}

interface A {
    private function m() -> interface { A; B }
}

interface B {
    private function m() -> interface { A; B }
}

// Self recursion through other types.
function _() {
    interface I {
        private function m() -> &interface { I }
    }
}

function _() {
    interface I {
        private function m() -> [interface { I }]
    }
}

function _() {
    interface I {
        private function m() -> [interface { I }; 0]
    }
}

function _() {
    interface I {
        private function m() -> Channel<interface { I }>
    }
}

function _() {
    interface I {
        private function m() -> {interface { I }: integer}
    }
}

function _() {
    interface I {
        private function m() -> {integer: interface { I }}
    }
}

function _() {
    interface I {
        private function m() -> (interface { I }) -> unit
    }
}

function _() {
    interface I {
        private function m() -> () -> interface { I }
    }
}

function _() {
    interface I {
        private function m() -> struct { i: interface { I } }
    }
}
