// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/oncefunc_test.go
module sync_test

import bytes
import math
import runtime
import runtime.debug
import sync
import sync.atomic
import testing
import unsafe as _

//go:linkname test_once_func sync.TestOnceFunc
export function test_once_func(mutable t: &testing::T) {
    let mutable calls = 0
    let of = function() {
        calls += 1
    }
    let mutable f = sync::once_func(of)
    let mutable allocs = testing::allocs_per_run(10, f)
    if calls != 1 {
        t.errorf("want calls==1, got %d", calls)
    }
    if allocs != 0 {
        t.errorf("want 0 allocations per call to f, got %v", allocs)
    }
    allocs = testing::allocs_per_run(10, function() {
        f = sync::once_func(of)
    })
    if allocs > 2 {
        t.errorf("want at most 2 allocations per call to OnceFunc, got %v", allocs)
    }
}

//go:linkname test_once_value sync.TestOnceValue
export function test_once_value(mutable t: &testing::T) {
    let mutable calls = 0
    let of = function() -> integer {
        calls += 1
        return calls
    }
    let mutable f = sync::once_value(of)
    let mutable allocs = testing::allocs_per_run(10, function() {
        f()
    })
    let value = f()
    if calls != 1 {
        t.errorf("want calls==1, got %d", calls)
    }
    if value != 1 {
        t.errorf("want value==1, got %d", value)
    }
    if allocs != 0 {
        t.errorf("want 0 allocations per call to f, got %v", allocs)
    }
    allocs = testing::allocs_per_run(10, function() {
        f = sync::once_value(of)
    })
    if allocs > 2 {
        t.errorf("want at most 2 allocations per call to OnceValue, got %v", allocs)
    }
}

//go:linkname test_once_values sync.TestOnceValues
export function test_once_values(mutable t: &testing::T) {
    let mutable calls = 0
    let of = function() -> (integer, integer) {
        calls += 1
        return (calls, calls + 1)
    }
    let mutable f = sync::once_values(of)
    let mutable allocs = testing::allocs_per_run(10, function() {
        f()
    })
    let (v1, v2) = f()
    if calls != 1 {
        t.errorf("want calls==1, got %d", calls)
    }
    if v1 != 1 or v2 != 2 {
        t.errorf("want v1==1 and v2==2, got %d and %d", v1, v2)
    }
    if allocs != 0 {
        t.errorf("want 0 allocations per call to f, got %v", allocs)
    }
    allocs = testing::allocs_per_run(10, function() {
        f = sync::once_values(of)
    })
    if allocs > 2 {
        t.errorf("want at most 2 allocations per call to OnceValues, got %v", allocs)
    }
}

//go:linkname test_once_panic_x sync.testOncePanicX
function test_once_panic_x(mutable t: &testing::T, calls: &integer, f: () -> unit) {
    test_once_panic_with(t, calls, f, function(label: string, p: any) {
        if p != "x" {
            t.fatalf("%s: want panic %v, got %v", label, "x", p)
        }
    })
}

//go:linkname test_once_panic_with sync.testOncePanicWith
function test_once_panic_with(mutable t: &testing::T, calls: &integer, f: () -> unit, check: (string, any) -> unit) {
    for label in ["first time", "second time"] {
        let mutable p: any = nil
        let mutable panicked = true
        function() {
            defer function() {
                p = recover()
            }()
            f()
            panicked = false
        }()
        if not panicked {
            t.fatalf("%s: f did not panic", label)
        }
        check(label, p)
    }
    if *calls != 1 {
        t.errorf("want calls==1, got %d", *calls)
    }
}

//go:linkname test_once_func_panic sync.TestOnceFuncPanic
export function test_once_func_panic(t: &testing::T) {
    let mutable calls = 0
    let f = sync::once_func(function() {
        calls += 1
        panic("x")
    })
    test_once_panic_x(t, &calls, f)
}

//go:linkname test_once_value_panic sync.TestOnceValuePanic
export function test_once_value_panic(t: &testing::T) {
    let mutable calls = 0
    let f = sync::once_value(function() -> integer {
        calls += 1
        panic("x")
    })
    test_once_panic_x(t, &calls, function() {
        f()
    })
}

//go:linkname test_once_values_panic sync.TestOnceValuesPanic
export function test_once_values_panic(t: &testing::T) {
    let mutable calls = 0
    let f = sync::once_values(function() -> (integer, integer) {
        calls += 1
        panic("x")
    })
    test_once_panic_x(t, &calls, function() {
        f()
    })
}

//go:linkname test_once_func_panic_nil sync.TestOnceFuncPanicNil
export function test_once_func_panic_nil(mutable t: &testing::T) {
    let mutable calls = 0
    let f = sync::once_func(function() {
        calls += 1
        panic(nil)
    })
    test_once_panic_with(t, &calls, f, function(label: string, p: any) {
        when p is {
            nil | &runtime::PanicNilError => {
                return
            }
        }
        t.fatalf("%s: want nil panic, got %v", label, p)
    })
}

//go:linkname test_once_func_goexit sync.TestOnceFuncGoexit
export function test_once_func_goexit(mutable t: &testing::T) {
    let mutable calls = 0
    let f = sync::once_func(function() {
        calls += 1
        runtime::goexit()
    })
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 2 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                defer function() {
                    recover()
                }()
                f()
            }() }
            wg.wait()
            i += 1
        }
    }
    if calls != 1 {
        t.errorf("want calls==1, got %d", calls)
    }
}

//go:linkname test_once_func_panic_traceback sync.TestOnceFuncPanicTraceback
export function test_once_func_panic_traceback(mutable t: &testing::T) {
    let f = sync::once_func(once_func_panic)
    defer function() {
        {
            let p = recover()
            if p != "x" {
                t.fatalf("want panic %v, got %v", "x", p)
            }
        }
        let stack = debug::stack()
        let want = "sync_test.onceFuncPanic"
        if not bytes::contains(stack, want as [byte]) {
            t.fatalf("want stack containing %v, got:\n%s", want, stack as string)
        }
    }()
    f()
}

//go:linkname once_func_panic sync.onceFuncPanic
function once_func_panic() {
    panic("x")
}

//go:linkname test_once_xgc sync.TestOnceXGC
export function test_once_xgc(mutable t: &testing::T) {
    let fns = {
        "OnceFunc": function(mutable buf: [byte]) -> () -> unit {
            return sync::once_func(function() {
                buf[0] = 1
            })
        },
        "OnceValue": function(mutable buf: [byte]) -> () -> unit {
            let f = sync::once_value(function() -> any {
                buf[0] = 1
                return nil
            })
            return function() {
                f()
            }
        },
        "OnceValues": function(mutable buf: [byte]) -> () -> unit {
            let f = sync::once_values(function() -> (any, any) {
                buf[0] = 1
                return (nil, nil)
            })
            return function() {
                f()
            }
        },
        "OnceFunc panic": function(mutable buf: [byte]) -> () -> unit {
            return sync::once_func(function() {
                buf[0] = 1
                panic("test panic")
            })
        },
        "OnceValue panic": function(mutable buf: [byte]) -> () -> unit {
            let f = sync::once_value(function() -> any {
                buf[0] = 1
                panic("test panic")
            })
            return function() {
                f()
            }
        },
        "OnceValues panic": function(mutable buf: [byte]) -> () -> unit {
            let f = sync::once_values(function() -> (any, any) {
                buf[0] = 1
                panic("test panic")
            })
            return function() {
                f()
            }
        },
    }
    for (n, fn) in fns {
        t.run(n, function(mutable t: &testing::T) {
            let mutable buf = ([byte])::with_length(1024)
            let mutable gc = atomic::Bool {}
            runtime::add_cleanup(&buf[0], function(mutable g: &atomic::Bool) {
                g.store(true)
            }, &gc)
            let f = fn(buf)
            run_cleanups()
            if gc.load() != false {
                t.fatal("wrapped function garbage collected too early")
            }
            function() {
                defer function() {
                    recover()
                }()
                f()
            }()
            run_cleanups()
            if gc.load() != true {
                t.fatal("wrapped function should be garbage collected, but still live")
            }
            function() {
                defer function() {
                    recover()
                }()
                f()
            }()
        })
    }
}

//go:linkname run_cleanups sync.runCleanups
// run_cleanups performs garbage collection and waits for all cleanups to run.
function run_cleanups() {
    runtime::gc()
    runtime_block_until_empty_cleanup_queue(math::MAX_INT64)
}

//go:linkname runtime_block_until_empty_cleanup_queue sync.runtime_blockUntilEmptyCleanupQueue
extern function runtime_block_until_empty_cleanup_queue(_: int64) -> boolean

//go:linkname once_func sync.onceFunc
let once_func = sync::once_func(function() {
})

//go:linkname once_func_once sync.onceFuncOnce
let mutable once_func_once: sync::Once

//go:linkname once_func_func sync.onceFuncFunc
let mutable once_func_func: () -> unit

//go:linkname do_once_func sync.doOnceFunc
function do_once_func() {
    once_func_once.do(function() {
    })
}

//go:linkname benchmark_once_func sync.BenchmarkOnceFunc
export function benchmark_once_func(mutable b: &testing::B) {
    b.run("v=Once", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                do_once_func()
                i += 1
            }
        }
    })
    b.run("v=Global", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                once_func()
                i += 1
            }
        }
    })
    b.run("v=Local", function(mutable b: &testing::B) {
        b.report_allocs()
        let f = sync::once_func(function() {
        })
        {
            let mutable i = 0
            while i < b.n {
                f()
                i += 1
            }
        }
    })
    b.run("v=Make", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                once_func_func = sync::once_func(function() {
                })
                i += 1
            }
        }
    })
}

//go:linkname once_value sync.onceValue
let once_value = sync::once_value(function() -> integer {
    return 42
})

//go:linkname once_value_once sync.onceValueOnce
let mutable once_value_once: sync::Once

//go:linkname once_value_value sync.onceValueValue
let mutable once_value_value: integer

//go:linkname once_value_func sync.onceValueFunc
let mutable once_value_func: () -> integer

//go:linkname do_once_value sync.doOnceValue
function do_once_value() -> integer {
    once_value_once.do(function() {
        once_value_value = 42
    })
    return once_value_value
}

//go:linkname benchmark_once_value sync.BenchmarkOnceValue
export function benchmark_once_value(mutable b: &testing::B) {
    b.run("v=Once", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                {
                    let want = 42
                    let got = do_once_value()
                    if want != got {
                        b.fatalf("want %d, got %d", want, got)
                    }
                }
                i += 1
            }
        }
    })
    b.run("v=Global", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                {
                    let want = 42
                    let got = once_value()
                    if want != got {
                        b.fatalf("want %d, got %d", want, got)
                    }
                }
                i += 1
            }
        }
    })
    b.run("v=Local", function(mutable b: &testing::B) {
        b.report_allocs()
        let once_value_1 = sync::once_value(function() -> integer {
            return 42
        })
        {
            let mutable i = 0
            while i < b.n {
                {
                    let want = 42
                    let got = once_value_1()
                    if want != got {
                        b.fatalf("want %d, got %d", want, got)
                    }
                }
                i += 1
            }
        }
    })
    b.run("v=Make", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                once_value_func = sync::once_value(function() -> integer {
                    return 42
                })
                i += 1
            }
        }
    })
}

const ONCE_VALUES_WANT1 = 42

const ONCE_VALUES_WANT2 = true

//go:linkname once_values sync.onceValues
let once_values = sync::once_values(function() -> (integer, boolean) {
    return (ONCE_VALUES_WANT1, ONCE_VALUES_WANT2)
})

//go:linkname once_values_once sync.onceValuesOnce
let mutable once_values_once: sync::Once

//go:linkname once_values_value1 sync.onceValuesValue1
let mutable once_values_value1: integer

//go:linkname once_values_value2 sync.onceValuesValue2
let mutable once_values_value2: boolean

//go:linkname once_values_func sync.onceValuesFunc
let mutable once_values_func: () -> (integer, boolean)

//go:linkname do_once_values sync.doOnceValues
function do_once_values() -> (integer, boolean) {
    once_values_once.do(function() {
        once_values_value1 = ONCE_VALUES_WANT1
        once_values_value2 = ONCE_VALUES_WANT2
    })
    return (once_values_value1, once_values_value2)
}

//go:linkname benchmark_once_values sync.BenchmarkOnceValues
export function benchmark_once_values(mutable b: &testing::B) {
    b.run("v=Once", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                {
                    let (got1, got2) = do_once_values()
                    if got1 != ONCE_VALUES_WANT1 {
                        b.fatalf("value 1: got %d, want %d", got1, ONCE_VALUES_WANT1)
                    } else if got2 != ONCE_VALUES_WANT2 {
                        b.fatalf("value 2: got %v, want %v", got2, ONCE_VALUES_WANT2)
                    }
                }
                i += 1
            }
        }
    })
    b.run("v=Global", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                {
                    let (got1, got2) = once_values()
                    if got1 != ONCE_VALUES_WANT1 {
                        b.fatalf("value 1: got %d, want %d", got1, ONCE_VALUES_WANT1)
                    } else if got2 != ONCE_VALUES_WANT2 {
                        b.fatalf("value 2: got %v, want %v", got2, ONCE_VALUES_WANT2)
                    }
                }
                i += 1
            }
        }
    })
    b.run("v=Local", function(mutable b: &testing::B) {
        b.report_allocs()
        let once_values_1 = sync::once_values(function() -> (integer, boolean) {
            return (ONCE_VALUES_WANT1, ONCE_VALUES_WANT2)
        })
        {
            let mutable i = 0
            while i < b.n {
                {
                    let (got1, got2) = once_values_1()
                    if got1 != ONCE_VALUES_WANT1 {
                        b.fatalf("value 1: got %d, want %d", got1, ONCE_VALUES_WANT1)
                    } else if got2 != ONCE_VALUES_WANT2 {
                        b.fatalf("value 2: got %v, want %v", got2, ONCE_VALUES_WANT2)
                    }
                }
                i += 1
            }
        }
    })
    b.run("v=Make", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                once_values_func = sync::once_values(function() -> (integer, boolean) {
                    return (ONCE_VALUES_WANT1, ONCE_VALUES_WANT2)
                })
                i += 1
            }
        }
    })
}
