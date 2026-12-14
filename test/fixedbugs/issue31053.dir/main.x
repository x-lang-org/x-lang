// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31053.dir/main.x
module p

import "./f1"

function main() {
    let mutable f = f1::Foo {
        done_chan: nil,
        done_chan: nil,
        name: "hey",
        name: "there",
        no_such_private: true,
        no_such_public: true,
        foo: true,
        hook: function() {
        },
        unexported: function() {
        },
        exported: function() {
        },
    }
    f.done_chan = nil
    f.done_chan = nil
    f.name = nil
    _ = f.done_chan
    _ = f.done_chan
    _ = f.name
    _ = f.name
    _ = f.no_such_private
    _ = f.no_such_public
    _ = f.foo
    _ = f.exported
    _ = f.exported
    _ = f.unexported
    _ = f.unexported
    f.unexported = 10
    f.unexported()
    _ = f.hook
}
