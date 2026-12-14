// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/atomic/example_test.go
module atomic_test

import sync
import sync.atomic
import time
import unsafe as _

//go:linkname load_config sync/atomic.loadConfig
function load_config() -> {string: string} {
    return ({string: string})::new()
}

function requests() -> Channel<integer> {
    return Channel<integer>::new()
}

//go:linkname example_value_config sync/atomic.ExampleValue_config
// The following example shows how to use Value for periodic program config updates
// and propagation of the changes to worker tasks.
export function example_value_config() {
    let mutable config = atomic::Value {}
    config.store(load_config())
    concurrently { function() {
        loop {
            time::sleep(10 * time::SECOND)
            config.store(load_config())
        }
    }() }
    {
        let mutable i = 0
        while i < 10 {
            concurrently { function() {
                for r in requests() {
                    let c = config.load()
                    (_, _) = (r, c)
                }
            }() }
            i += 1
        }
    }
}

//go:linkname example_value_read_mostly sync/atomic.ExampleValue_readMostly
// The following example shows how to maintain a scalable frequently read,
// but infrequently updated data structure using copy-on-write idiom.
export function example_value_read_mostly() {
    type Map = {string: string}
    let mutable m = atomic::Value {}
    m.store(Map::new())
    let mutable mu = sync::Mutex {}
    let read = function(key: string) -> string {
        let m1 = assert_as<Map>(m.load())
        return m1[key]
    }
    let insert = function(key: string, val: string) {
        mu.lock()
        defer mu.unlock()
        let m1 = assert_as<Map>(m.load())
        let mutable m2 = Map::new()
        for (k, v) in m1 {
            m2[k] = v
        }
        m2[key] = val
        m.store(m2)
    }
    (_, _) = (read, insert)
}
