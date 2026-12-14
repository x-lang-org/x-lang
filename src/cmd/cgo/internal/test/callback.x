// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/callback.go
module cgotest

import "C" as c
import path
import runtime
import strings
import sync
import testing
import unsafe

// Pass a func value from nestedCall to goCallback using an integer token.
let mutable callback_mutex = sync::Mutex {}

let mutable callback_token: integer = 0

let mutable callback_funcs = ({integer: () -> unit})::new()

// nested_call calls into C, back into Go, and finally to f.
function nested_call(f: () -> unit) {
    callback_mutex.lock()
    callback_token += 1
    let mutable i = callback_token
    callback_funcs[i] = f
    callback_mutex.unlock()
    c::callback((&i) as unsafe::Pointer)
    callback_mutex.lock()
    callback_funcs.remove(i)
    callback_mutex.unlock()
}

//export goCallback
function go_callback(p: unsafe::Pointer) {
    let i = *(p as &integer)
    callback_mutex.lock()
    let f = callback_funcs[i]
    callback_mutex.unlock()
    if f == nil {
        panic("missing callback function")
    }
    f()
}

function test_callback(mutable t: &testing::T) {
    let mutable x = false
    nested_call(function() {
        x = true
    })
    if not x {
        t.common.fatal("nestedCall did not call func")
    }
}

function test_callback_gc(t: &testing::T) {
    nested_call(runtime::gc)
}

function test_callback_panic(mutable t: &testing::T) {
    if locked_os_thread() {
        t.common.fatal("locked OS thread on entry to TestCallbackPanic")
    }
    defer function() {
        let s = recover()
        if s == nil {
            t.common.fatal("did not panic")
        }
        if assert_as<string>(s) != "callback panic" {
            t.common.fatal("wrong panic:", s)
        }
        if locked_os_thread() {
            t.common.fatal("locked OS thread on exit from TestCallbackPanic")
        }
    }()
    nested_call(function() {
        panic("callback panic")
    })
    panic("nestedCall returned")
}

function test_callback_panic_loop(t: &testing::T) {
    {
        let mutable i = 0
        while i < 100000 {
            test_callback_panic(t)
            i += 1
        }
    }
}

function test_callback_panic_locked(mutable t: &testing::T) {
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    if not locked_os_thread() {
        t.common.fatal("runtime.LockOSThread didn't")
    }
    defer function() {
        let s = recover()
        if s == nil {
            t.common.fatal("did not panic")
        }
        if assert_as<string>(s) != "callback panic" {
            t.common.fatal("wrong panic:", s)
        }
        if not locked_os_thread() {
            t.common.fatal("lost lock on OS thread after panic")
        }
    }()
    nested_call(function() {
        panic("callback panic")
    })
    panic("nestedCall returned")
}

// Callback with zero arguments used to make the stack misaligned,
// which broke the garbage collector and other things.
function test_zero_arg_callback(mutable t: &testing::T) {
    defer function() {
        let s = recover()
        if s != nil {
            t.common.fatal("panic during callback:", s)
        }
    }()
    c::call_go_foo()
}

//export goFoo
function go_foo() {
    let x = 1
    {
        let mutable i = 0
        while i < 10000 {
            variadic(x, x, x)
            if x != 1 {
                panic("bad x")
            }
            i += 1
        }
    }
}

function variadic(x: [any]...) {
}

function test_blocking(mutable t: &testing::T) {
    let c = Channel<integer>::new()
    concurrently { function() {
        {
            let mutable i = 0
            while i < 10 {
                c.send(c.receive())
                i += 1
            }
        }
    }() }
    nested_call(function() {
        {
            let mutable i = 0
            while i < 10 {
                c.send(i)
                {
                    let j = c.receive()
                    if j != i {
                        t.common.errorf("out of sync %d != %d", j, i)
                    }
                }
                i += 1
            }
        }
    })
}

// Test that the stack can be unwound through a call out and call back
// into Go.
function test_callback_callers(mutable t: &testing::T) {
    if runtime::COMPILER != "gc" {
        t.common.skip("skipping for non-gc toolchain")
    }
    let pc = ([uintptr])::with_length(100)
    let mutable n = 0
    let name = [
        "runtime.cgocallbackg1", "runtime.cgocallbackg", "runtime.cgocallback",
        "runtime.systemstack_switch", "runtime.cgocall", "test._Cfunc_callback",
        "test.nestedCall.func1", "test.nestedCall", "test.testCallbackCallers",
        "test.TestCallbackCallers", "testing.tRunner", "runtime.goexit"
    ]
    nested_call(function() {
        n = runtime::callers(4, pc)
    })
    if n != name.length() {
        t.common.errorf("expected %d frames, got %d", name.length(), n)
    }
    {
        let mutable i = 0
        while i < n {
            let mutable f = runtime::func_for_pc(pc[i] - 1)
            if f == nil {
                t.common.fatalf("expected non-nil Func for pc %d", pc[i])
            }
            let mutable fname = f.name()
            if strings::has_prefix(fname, "_") {
                fname = path::base(f.name()[1..])
            }
            fname = strings::trim_prefix(fname, "cmd/cgo/internal/")
            let mutable namei = ""
            if i < name.length() {
                namei = name[i]
            }
            if fname != namei {
                t.common.errorf("stk[%d] = %q, want %q", i, fname, namei)
            }
            i += 1
        }
    }
}

function test_panic_from_c(mutable t: &testing::T) {
    defer function() {
        let r = recover()
        if r == nil {
            t.common.fatal("did not panic")
        }
        if assert_as<string>(r) != "panic from C" {
            t.common.fatal("wrong panic:", r)
        }
    }()
    c::call_panic()
}

// Test that C code can return a value if it calls a Go function that
// causes a stack copy.
function test_return_after_grow(mutable t: &testing::T) {
    let c = Channel<integer>::new()
    concurrently { function() {
        c.send(c::return_after_grow() as integer)
    }() }
    {
        let got = c.receive()
        let want = 123456
        if got != want {
            t.common.errorf("got %d want %d", got, want)
        }
    }
}

// Test that we can return a value from Go->C->Go if the Go code
// causes a stack copy.
function test_return_after_grow_from_go(mutable t: &testing::T) {
    let c = Channel<integer>::new()
    concurrently { function() {
        c.send(c::return_after_grow_from_go() as integer)
    }() }
    {
        let got = c.receive()
        let want = 129 * 128 / 2
        if got != want {
            t.common.errorf("got %d want %d", got, want)
        }
    }
}

//export goReturnVal
function go_return_val() -> c::Int {
    let mutable r: c::Int = any::zero()
    let mutable f: (integer) -> integer = nil
    f = function(i: integer) -> integer {
        let buf: [byte; 256] = ([byte; 256])::zero()
        use(buf[..])
        if i == 0 {
            return 0
        }
        return i + f(i - 1)
    }
    r = c::int(f(128))
    return r
}

// Test that C can pass in a Go string from a string constant.
function test_call_go_with_string(mutable t: &testing::T) {
    c::call_go_with_string()
    let want = "string passed from C to Go"
    if string_from_go != want {
        t.common.errorf("string passed through C is %s, want %s", string_from_go, want)
    }
}

let mutable string_from_go: string = ""

//export goWithString
function go_with_string(s: string) {
    string_from_go = s
}

function test_callback_stack(t: &testing::T) {
    for f in split_tests {
        f()
    }
}

//export goStackCheck
function go_stack_check() {
    let buf: [byte; 256] = ([byte; 256])::zero()
    use(buf[..])
}

export let mutable used: byte = 0

function use(buf: [byte]) {
    for c in buf {
        used += c
    }
}

let split_tests: [() -> unit] = [
    stack4, stack8, stack12, stack16, stack20, stack24, stack28, stack32, stack36, stack40,
    stack44, stack48, stack52, stack56, stack60, stack64, stack68, stack72, stack76, stack80,
    stack84, stack88, stack92, stack96, stack100, stack104, stack108, stack112, stack116,
    stack120, stack124, stack128, stack132, stack136, stack140, stack144, stack148, stack152,
    stack156, stack160, stack164, stack168, stack172, stack176, stack180, stack184, stack188,
    stack192, stack196, stack200, stack204, stack208, stack212, stack216, stack220, stack224,
    stack228, stack232, stack236, stack240, stack244, stack248, stack252, stack256, stack260,
    stack264, stack268, stack272, stack276, stack280, stack284, stack288, stack292, stack296,
    stack300, stack304, stack308, stack312, stack316, stack320, stack324, stack328, stack332,
    stack336, stack340, stack344, stack348, stack352, stack356, stack360, stack364, stack368,
    stack372, stack376, stack380, stack384, stack388, stack392, stack396, stack400, stack404,
    stack408, stack412, stack416, stack420, stack424, stack428, stack432, stack436, stack440,
    stack444, stack448, stack452, stack456, stack460, stack464, stack468, stack472, stack476,
    stack480, stack484, stack488, stack492, stack496, stack500, stack504, stack508, stack512,
    stack516, stack520, stack524, stack528, stack532, stack536, stack540, stack544, stack548,
    stack552, stack556, stack560, stack564, stack568, stack572, stack576, stack580, stack584,
    stack588, stack592, stack596, stack600, stack604, stack608, stack612, stack616, stack620,
    stack624, stack628, stack632, stack636, stack640, stack644, stack648, stack652, stack656,
    stack660, stack664, stack668, stack672, stack676, stack680, stack684, stack688, stack692,
    stack696, stack700, stack704, stack708, stack712, stack716, stack720, stack724, stack728,
    stack732, stack736, stack740, stack744, stack748, stack752, stack756, stack760, stack764,
    stack768, stack772, stack776, stack780, stack784, stack788, stack792, stack796, stack800,
    stack804, stack808, stack812, stack816, stack820, stack824, stack828, stack832, stack836,
    stack840, stack844, stack848, stack852, stack856, stack860, stack864, stack868, stack872,
    stack876, stack880, stack884, stack888, stack892, stack896, stack900, stack904, stack908,
    stack912, stack916, stack920, stack924, stack928, stack932, stack936, stack940, stack944,
    stack948, stack952, stack956, stack960, stack964, stack968, stack972, stack976, stack980,
    stack984, stack988, stack992, stack996, stack1000, stack1004, stack1008, stack1012,
    stack1016, stack1020, stack1024, stack1028, stack1032, stack1036, stack1040, stack1044,
    stack1048, stack1052, stack1056, stack1060, stack1064, stack1068, stack1072, stack1076,
    stack1080, stack1084, stack1088, stack1092, stack1096, stack1100, stack1104, stack1108,
    stack1112, stack1116, stack1120, stack1124, stack1128, stack1132, stack1136, stack1140,
    stack1144, stack1148, stack1152, stack1156, stack1160, stack1164, stack1168, stack1172,
    stack1176, stack1180, stack1184, stack1188, stack1192, stack1196, stack1200, stack1204,
    stack1208, stack1212, stack1216, stack1220, stack1224, stack1228, stack1232, stack1236,
    stack1240, stack1244, stack1248, stack1252, stack1256, stack1260, stack1264, stack1268,
    stack1272, stack1276, stack1280, stack1284, stack1288, stack1292, stack1296, stack1300,
    stack1304, stack1308, stack1312, stack1316, stack1320, stack1324, stack1328, stack1332,
    stack1336, stack1340, stack1344, stack1348, stack1352, stack1356, stack1360, stack1364,
    stack1368, stack1372, stack1376, stack1380, stack1384, stack1388, stack1392, stack1396,
    stack1400, stack1404, stack1408, stack1412, stack1416, stack1420, stack1424, stack1428,
    stack1432, stack1436, stack1440, stack1444, stack1448, stack1452, stack1456, stack1460,
    stack1464, stack1468, stack1472, stack1476, stack1480, stack1484, stack1488, stack1492,
    stack1496, stack1500, stack1504, stack1508, stack1512, stack1516, stack1520, stack1524,
    stack1528, stack1532, stack1536, stack1540, stack1544, stack1548, stack1552, stack1556,
    stack1560, stack1564, stack1568, stack1572, stack1576, stack1580, stack1584, stack1588,
    stack1592, stack1596, stack1600, stack1604, stack1608, stack1612, stack1616, stack1620,
    stack1624, stack1628, stack1632, stack1636, stack1640, stack1644, stack1648, stack1652,
    stack1656, stack1660, stack1664, stack1668, stack1672, stack1676, stack1680, stack1684,
    stack1688, stack1692, stack1696, stack1700, stack1704, stack1708, stack1712, stack1716,
    stack1720, stack1724, stack1728, stack1732, stack1736, stack1740, stack1744, stack1748,
    stack1752, stack1756, stack1760, stack1764, stack1768, stack1772, stack1776, stack1780,
    stack1784, stack1788, stack1792, stack1796, stack1800, stack1804, stack1808, stack1812,
    stack1816, stack1820, stack1824, stack1828, stack1832, stack1836, stack1840, stack1844,
    stack1848, stack1852, stack1856, stack1860, stack1864, stack1868, stack1872, stack1876,
    stack1880, stack1884, stack1888, stack1892, stack1896, stack1900, stack1904, stack1908,
    stack1912, stack1916, stack1920, stack1924, stack1928, stack1932, stack1936, stack1940,
    stack1944, stack1948, stack1952, stack1956, stack1960, stack1964, stack1968, stack1972,
    stack1976, stack1980, stack1984, stack1988, stack1992, stack1996, stack2000, stack2004,
    stack2008, stack2012, stack2016, stack2020, stack2024, stack2028, stack2032, stack2036,
    stack2040, stack2044, stack2048, stack2052, stack2056, stack2060, stack2064, stack2068,
    stack2072, stack2076, stack2080, stack2084, stack2088, stack2092, stack2096, stack2100,
    stack2104, stack2108, stack2112, stack2116, stack2120, stack2124, stack2128, stack2132,
    stack2136, stack2140, stack2144, stack2148, stack2152, stack2156, stack2160, stack2164,
    stack2168, stack2172, stack2176, stack2180, stack2184, stack2188, stack2192, stack2196,
    stack2200, stack2204, stack2208, stack2212, stack2216, stack2220, stack2224, stack2228,
    stack2232, stack2236, stack2240, stack2244, stack2248, stack2252, stack2256, stack2260,
    stack2264, stack2268, stack2272, stack2276, stack2280, stack2284, stack2288, stack2292,
    stack2296, stack2300, stack2304, stack2308, stack2312, stack2316, stack2320, stack2324,
    stack2328, stack2332, stack2336, stack2340, stack2344, stack2348, stack2352, stack2356,
    stack2360, stack2364, stack2368, stack2372, stack2376, stack2380, stack2384, stack2388,
    stack2392, stack2396, stack2400, stack2404, stack2408, stack2412, stack2416, stack2420,
    stack2424, stack2428, stack2432, stack2436, stack2440, stack2444, stack2448, stack2452,
    stack2456, stack2460, stack2464, stack2468, stack2472, stack2476, stack2480, stack2484,
    stack2488, stack2492, stack2496, stack2500, stack2504, stack2508, stack2512, stack2516,
    stack2520, stack2524, stack2528, stack2532, stack2536, stack2540, stack2544, stack2548,
    stack2552, stack2556, stack2560, stack2564, stack2568, stack2572, stack2576, stack2580,
    stack2584, stack2588, stack2592, stack2596, stack2600, stack2604, stack2608, stack2612,
    stack2616, stack2620, stack2624, stack2628, stack2632, stack2636, stack2640, stack2644,
    stack2648, stack2652, stack2656, stack2660, stack2664, stack2668, stack2672, stack2676,
    stack2680, stack2684, stack2688, stack2692, stack2696, stack2700, stack2704, stack2708,
    stack2712, stack2716, stack2720, stack2724, stack2728, stack2732, stack2736, stack2740,
    stack2744, stack2748, stack2752, stack2756, stack2760, stack2764, stack2768, stack2772,
    stack2776, stack2780, stack2784, stack2788, stack2792, stack2796, stack2800, stack2804,
    stack2808, stack2812, stack2816, stack2820, stack2824, stack2828, stack2832, stack2836,
    stack2840, stack2844, stack2848, stack2852, stack2856, stack2860, stack2864, stack2868,
    stack2872, stack2876, stack2880, stack2884, stack2888, stack2892, stack2896, stack2900,
    stack2904, stack2908, stack2912, stack2916, stack2920, stack2924, stack2928, stack2932,
    stack2936, stack2940, stack2944, stack2948, stack2952, stack2956, stack2960, stack2964,
    stack2968, stack2972, stack2976, stack2980, stack2984, stack2988, stack2992, stack2996,
    stack3000, stack3004, stack3008, stack3012, stack3016, stack3020, stack3024, stack3028,
    stack3032, stack3036, stack3040, stack3044, stack3048, stack3052, stack3056, stack3060,
    stack3064, stack3068, stack3072, stack3076, stack3080, stack3084, stack3088, stack3092,
    stack3096, stack3100, stack3104, stack3108, stack3112, stack3116, stack3120, stack3124,
    stack3128, stack3132, stack3136, stack3140, stack3144, stack3148, stack3152, stack3156,
    stack3160, stack3164, stack3168, stack3172, stack3176, stack3180, stack3184, stack3188,
    stack3192, stack3196, stack3200, stack3204, stack3208, stack3212, stack3216, stack3220,
    stack3224, stack3228, stack3232, stack3236, stack3240, stack3244, stack3248, stack3252,
    stack3256, stack3260, stack3264, stack3268, stack3272, stack3276, stack3280, stack3284,
    stack3288, stack3292, stack3296, stack3300, stack3304, stack3308, stack3312, stack3316,
    stack3320, stack3324, stack3328, stack3332, stack3336, stack3340, stack3344, stack3348,
    stack3352, stack3356, stack3360, stack3364, stack3368, stack3372, stack3376, stack3380,
    stack3384, stack3388, stack3392, stack3396, stack3400, stack3404, stack3408, stack3412,
    stack3416, stack3420, stack3424, stack3428, stack3432, stack3436, stack3440, stack3444,
    stack3448, stack3452, stack3456, stack3460, stack3464, stack3468, stack3472, stack3476,
    stack3480, stack3484, stack3488, stack3492, stack3496, stack3500, stack3504, stack3508,
    stack3512, stack3516, stack3520, stack3524, stack3528, stack3532, stack3536, stack3540,
    stack3544, stack3548, stack3552, stack3556, stack3560, stack3564, stack3568, stack3572,
    stack3576, stack3580, stack3584, stack3588, stack3592, stack3596, stack3600, stack3604,
    stack3608, stack3612, stack3616, stack3620, stack3624, stack3628, stack3632, stack3636,
    stack3640, stack3644, stack3648, stack3652, stack3656, stack3660, stack3664, stack3668,
    stack3672, stack3676, stack3680, stack3684, stack3688, stack3692, stack3696, stack3700,
    stack3704, stack3708, stack3712, stack3716, stack3720, stack3724, stack3728, stack3732,
    stack3736, stack3740, stack3744, stack3748, stack3752, stack3756, stack3760, stack3764,
    stack3768, stack3772, stack3776, stack3780, stack3784, stack3788, stack3792, stack3796,
    stack3800, stack3804, stack3808, stack3812, stack3816, stack3820, stack3824, stack3828,
    stack3832, stack3836, stack3840, stack3844, stack3848, stack3852, stack3856, stack3860,
    stack3864, stack3868, stack3872, stack3876, stack3880, stack3884, stack3888, stack3892,
    stack3896, stack3900, stack3904, stack3908, stack3912, stack3916, stack3920, stack3924,
    stack3928, stack3932, stack3936, stack3940, stack3944, stack3948, stack3952, stack3956,
    stack3960, stack3964, stack3968, stack3972, stack3976, stack3980, stack3984, stack3988,
    stack3992, stack3996, stack4000, stack4004, stack4008, stack4012, stack4016, stack4020,
    stack4024, stack4028, stack4032, stack4036, stack4040, stack4044, stack4048, stack4052,
    stack4056, stack4060, stack4064, stack4068, stack4072, stack4076, stack4080, stack4084,
    stack4088, stack4092, stack4096, stack4100, stack4104, stack4108, stack4112, stack4116,
    stack4120, stack4124, stack4128, stack4132, stack4136, stack4140, stack4144, stack4148,
    stack4152, stack4156, stack4160, stack4164, stack4168, stack4172, stack4176, stack4180,
    stack4184, stack4188, stack4192, stack4196, stack4200, stack4204, stack4208, stack4212,
    stack4216, stack4220, stack4224, stack4228, stack4232, stack4236, stack4240, stack4244,
    stack4248, stack4252, stack4256, stack4260, stack4264, stack4268, stack4272, stack4276,
    stack4280, stack4284, stack4288, stack4292, stack4296, stack4300, stack4304, stack4308,
    stack4312, stack4316, stack4320, stack4324, stack4328, stack4332, stack4336, stack4340,
    stack4344, stack4348, stack4352, stack4356, stack4360, stack4364, stack4368, stack4372,
    stack4376, stack4380, stack4384, stack4388, stack4392, stack4396, stack4400, stack4404,
    stack4408, stack4412, stack4416, stack4420, stack4424, stack4428, stack4432, stack4436,
    stack4440, stack4444, stack4448, stack4452, stack4456, stack4460, stack4464, stack4468,
    stack4472, stack4476, stack4480, stack4484, stack4488, stack4492, stack4496, stack4500,
    stack4504, stack4508, stack4512, stack4516, stack4520, stack4524, stack4528, stack4532,
    stack4536, stack4540, stack4544, stack4548, stack4552, stack4556, stack4560, stack4564,
    stack4568, stack4572, stack4576, stack4580, stack4584, stack4588, stack4592, stack4596,
    stack4600, stack4604, stack4608, stack4612, stack4616, stack4620, stack4624, stack4628,
    stack4632, stack4636, stack4640, stack4644, stack4648, stack4652, stack4656, stack4660,
    stack4664, stack4668, stack4672, stack4676, stack4680, stack4684, stack4688, stack4692,
    stack4696, stack4700, stack4704, stack4708, stack4712, stack4716, stack4720, stack4724,
    stack4728, stack4732, stack4736, stack4740, stack4744, stack4748, stack4752, stack4756,
    stack4760, stack4764, stack4768, stack4772, stack4776, stack4780, stack4784, stack4788,
    stack4792, stack4796, stack4800, stack4804, stack4808, stack4812, stack4816, stack4820,
    stack4824, stack4828, stack4832, stack4836, stack4840, stack4844, stack4848, stack4852,
    stack4856, stack4860, stack4864, stack4868, stack4872, stack4876, stack4880, stack4884,
    stack4888, stack4892, stack4896, stack4900, stack4904, stack4908, stack4912, stack4916,
    stack4920, stack4924, stack4928, stack4932, stack4936, stack4940, stack4944, stack4948,
    stack4952, stack4956, stack4960, stack4964, stack4968, stack4972, stack4976, stack4980,
    stack4984, stack4988, stack4992, stack4996, stack5000
]

// Edit .+1,$ | seq 4 4 5000 | sed 's/.*/func stack&() { var buf [&]byte; use(buf[:]); C.callGoStackCheck() }/'
function stack4() {
    let buf: [byte; 4] = ([byte; 4])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack8() {
    let buf: [byte; 8] = ([byte; 8])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack12() {
    let buf: [byte; 12] = ([byte; 12])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack16() {
    let buf: [byte; 16] = ([byte; 16])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack20() {
    let buf: [byte; 20] = ([byte; 20])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack24() {
    let buf: [byte; 24] = ([byte; 24])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack28() {
    let buf: [byte; 28] = ([byte; 28])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack32() {
    let buf: [byte; 32] = ([byte; 32])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack36() {
    let buf: [byte; 36] = ([byte; 36])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack40() {
    let buf: [byte; 40] = ([byte; 40])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack44() {
    let buf: [byte; 44] = ([byte; 44])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack48() {
    let buf: [byte; 48] = ([byte; 48])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack52() {
    let buf: [byte; 52] = ([byte; 52])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack56() {
    let buf: [byte; 56] = ([byte; 56])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack60() {
    let buf: [byte; 60] = ([byte; 60])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack64() {
    let buf: [byte; 64] = ([byte; 64])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack68() {
    let buf: [byte; 68] = ([byte; 68])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack72() {
    let buf: [byte; 72] = ([byte; 72])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack76() {
    let buf: [byte; 76] = ([byte; 76])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack80() {
    let buf: [byte; 80] = ([byte; 80])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack84() {
    let buf: [byte; 84] = ([byte; 84])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack88() {
    let buf: [byte; 88] = ([byte; 88])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack92() {
    let buf: [byte; 92] = ([byte; 92])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack96() {
    let buf: [byte; 96] = ([byte; 96])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack100() {
    let buf: [byte; 100] = ([byte; 100])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack104() {
    let buf: [byte; 104] = ([byte; 104])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack108() {
    let buf: [byte; 108] = ([byte; 108])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack112() {
    let buf: [byte; 112] = ([byte; 112])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack116() {
    let buf: [byte; 116] = ([byte; 116])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack120() {
    let buf: [byte; 120] = ([byte; 120])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack124() {
    let buf: [byte; 124] = ([byte; 124])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack128() {
    let buf: [byte; 128] = ([byte; 128])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack132() {
    let buf: [byte; 132] = ([byte; 132])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack136() {
    let buf: [byte; 136] = ([byte; 136])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack140() {
    let buf: [byte; 140] = ([byte; 140])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack144() {
    let buf: [byte; 144] = ([byte; 144])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack148() {
    let buf: [byte; 148] = ([byte; 148])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack152() {
    let buf: [byte; 152] = ([byte; 152])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack156() {
    let buf: [byte; 156] = ([byte; 156])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack160() {
    let buf: [byte; 160] = ([byte; 160])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack164() {
    let buf: [byte; 164] = ([byte; 164])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack168() {
    let buf: [byte; 168] = ([byte; 168])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack172() {
    let buf: [byte; 172] = ([byte; 172])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack176() {
    let buf: [byte; 176] = ([byte; 176])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack180() {
    let buf: [byte; 180] = ([byte; 180])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack184() {
    let buf: [byte; 184] = ([byte; 184])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack188() {
    let buf: [byte; 188] = ([byte; 188])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack192() {
    let buf: [byte; 192] = ([byte; 192])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack196() {
    let buf: [byte; 196] = ([byte; 196])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack200() {
    let buf: [byte; 200] = ([byte; 200])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack204() {
    let buf: [byte; 204] = ([byte; 204])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack208() {
    let buf: [byte; 208] = ([byte; 208])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack212() {
    let buf: [byte; 212] = ([byte; 212])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack216() {
    let buf: [byte; 216] = ([byte; 216])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack220() {
    let buf: [byte; 220] = ([byte; 220])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack224() {
    let buf: [byte; 224] = ([byte; 224])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack228() {
    let buf: [byte; 228] = ([byte; 228])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack232() {
    let buf: [byte; 232] = ([byte; 232])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack236() {
    let buf: [byte; 236] = ([byte; 236])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack240() {
    let buf: [byte; 240] = ([byte; 240])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack244() {
    let buf: [byte; 244] = ([byte; 244])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack248() {
    let buf: [byte; 248] = ([byte; 248])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack252() {
    let buf: [byte; 252] = ([byte; 252])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack256() {
    let buf: [byte; 256] = ([byte; 256])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack260() {
    let buf: [byte; 260] = ([byte; 260])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack264() {
    let buf: [byte; 264] = ([byte; 264])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack268() {
    let buf: [byte; 268] = ([byte; 268])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack272() {
    let buf: [byte; 272] = ([byte; 272])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack276() {
    let buf: [byte; 276] = ([byte; 276])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack280() {
    let buf: [byte; 280] = ([byte; 280])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack284() {
    let buf: [byte; 284] = ([byte; 284])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack288() {
    let buf: [byte; 288] = ([byte; 288])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack292() {
    let buf: [byte; 292] = ([byte; 292])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack296() {
    let buf: [byte; 296] = ([byte; 296])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack300() {
    let buf: [byte; 300] = ([byte; 300])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack304() {
    let buf: [byte; 304] = ([byte; 304])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack308() {
    let buf: [byte; 308] = ([byte; 308])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack312() {
    let buf: [byte; 312] = ([byte; 312])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack316() {
    let buf: [byte; 316] = ([byte; 316])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack320() {
    let buf: [byte; 320] = ([byte; 320])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack324() {
    let buf: [byte; 324] = ([byte; 324])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack328() {
    let buf: [byte; 328] = ([byte; 328])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack332() {
    let buf: [byte; 332] = ([byte; 332])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack336() {
    let buf: [byte; 336] = ([byte; 336])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack340() {
    let buf: [byte; 340] = ([byte; 340])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack344() {
    let buf: [byte; 344] = ([byte; 344])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack348() {
    let buf: [byte; 348] = ([byte; 348])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack352() {
    let buf: [byte; 352] = ([byte; 352])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack356() {
    let buf: [byte; 356] = ([byte; 356])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack360() {
    let buf: [byte; 360] = ([byte; 360])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack364() {
    let buf: [byte; 364] = ([byte; 364])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack368() {
    let buf: [byte; 368] = ([byte; 368])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack372() {
    let buf: [byte; 372] = ([byte; 372])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack376() {
    let buf: [byte; 376] = ([byte; 376])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack380() {
    let buf: [byte; 380] = ([byte; 380])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack384() {
    let buf: [byte; 384] = ([byte; 384])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack388() {
    let buf: [byte; 388] = ([byte; 388])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack392() {
    let buf: [byte; 392] = ([byte; 392])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack396() {
    let buf: [byte; 396] = ([byte; 396])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack400() {
    let buf: [byte; 400] = ([byte; 400])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack404() {
    let buf: [byte; 404] = ([byte; 404])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack408() {
    let buf: [byte; 408] = ([byte; 408])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack412() {
    let buf: [byte; 412] = ([byte; 412])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack416() {
    let buf: [byte; 416] = ([byte; 416])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack420() {
    let buf: [byte; 420] = ([byte; 420])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack424() {
    let buf: [byte; 424] = ([byte; 424])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack428() {
    let buf: [byte; 428] = ([byte; 428])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack432() {
    let buf: [byte; 432] = ([byte; 432])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack436() {
    let buf: [byte; 436] = ([byte; 436])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack440() {
    let buf: [byte; 440] = ([byte; 440])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack444() {
    let buf: [byte; 444] = ([byte; 444])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack448() {
    let buf: [byte; 448] = ([byte; 448])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack452() {
    let buf: [byte; 452] = ([byte; 452])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack456() {
    let buf: [byte; 456] = ([byte; 456])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack460() {
    let buf: [byte; 460] = ([byte; 460])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack464() {
    let buf: [byte; 464] = ([byte; 464])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack468() {
    let buf: [byte; 468] = ([byte; 468])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack472() {
    let buf: [byte; 472] = ([byte; 472])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack476() {
    let buf: [byte; 476] = ([byte; 476])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack480() {
    let buf: [byte; 480] = ([byte; 480])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack484() {
    let buf: [byte; 484] = ([byte; 484])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack488() {
    let buf: [byte; 488] = ([byte; 488])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack492() {
    let buf: [byte; 492] = ([byte; 492])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack496() {
    let buf: [byte; 496] = ([byte; 496])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack500() {
    let buf: [byte; 500] = ([byte; 500])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack504() {
    let buf: [byte; 504] = ([byte; 504])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack508() {
    let buf: [byte; 508] = ([byte; 508])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack512() {
    let buf: [byte; 512] = ([byte; 512])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack516() {
    let buf: [byte; 516] = ([byte; 516])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack520() {
    let buf: [byte; 520] = ([byte; 520])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack524() {
    let buf: [byte; 524] = ([byte; 524])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack528() {
    let buf: [byte; 528] = ([byte; 528])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack532() {
    let buf: [byte; 532] = ([byte; 532])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack536() {
    let buf: [byte; 536] = ([byte; 536])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack540() {
    let buf: [byte; 540] = ([byte; 540])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack544() {
    let buf: [byte; 544] = ([byte; 544])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack548() {
    let buf: [byte; 548] = ([byte; 548])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack552() {
    let buf: [byte; 552] = ([byte; 552])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack556() {
    let buf: [byte; 556] = ([byte; 556])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack560() {
    let buf: [byte; 560] = ([byte; 560])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack564() {
    let buf: [byte; 564] = ([byte; 564])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack568() {
    let buf: [byte; 568] = ([byte; 568])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack572() {
    let buf: [byte; 572] = ([byte; 572])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack576() {
    let buf: [byte; 576] = ([byte; 576])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack580() {
    let buf: [byte; 580] = ([byte; 580])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack584() {
    let buf: [byte; 584] = ([byte; 584])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack588() {
    let buf: [byte; 588] = ([byte; 588])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack592() {
    let buf: [byte; 592] = ([byte; 592])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack596() {
    let buf: [byte; 596] = ([byte; 596])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack600() {
    let buf: [byte; 600] = ([byte; 600])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack604() {
    let buf: [byte; 604] = ([byte; 604])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack608() {
    let buf: [byte; 608] = ([byte; 608])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack612() {
    let buf: [byte; 612] = ([byte; 612])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack616() {
    let buf: [byte; 616] = ([byte; 616])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack620() {
    let buf: [byte; 620] = ([byte; 620])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack624() {
    let buf: [byte; 624] = ([byte; 624])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack628() {
    let buf: [byte; 628] = ([byte; 628])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack632() {
    let buf: [byte; 632] = ([byte; 632])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack636() {
    let buf: [byte; 636] = ([byte; 636])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack640() {
    let buf: [byte; 640] = ([byte; 640])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack644() {
    let buf: [byte; 644] = ([byte; 644])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack648() {
    let buf: [byte; 648] = ([byte; 648])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack652() {
    let buf: [byte; 652] = ([byte; 652])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack656() {
    let buf: [byte; 656] = ([byte; 656])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack660() {
    let buf: [byte; 660] = ([byte; 660])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack664() {
    let buf: [byte; 664] = ([byte; 664])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack668() {
    let buf: [byte; 668] = ([byte; 668])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack672() {
    let buf: [byte; 672] = ([byte; 672])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack676() {
    let buf: [byte; 676] = ([byte; 676])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack680() {
    let buf: [byte; 680] = ([byte; 680])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack684() {
    let buf: [byte; 684] = ([byte; 684])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack688() {
    let buf: [byte; 688] = ([byte; 688])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack692() {
    let buf: [byte; 692] = ([byte; 692])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack696() {
    let buf: [byte; 696] = ([byte; 696])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack700() {
    let buf: [byte; 700] = ([byte; 700])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack704() {
    let buf: [byte; 704] = ([byte; 704])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack708() {
    let buf: [byte; 708] = ([byte; 708])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack712() {
    let buf: [byte; 712] = ([byte; 712])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack716() {
    let buf: [byte; 716] = ([byte; 716])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack720() {
    let buf: [byte; 720] = ([byte; 720])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack724() {
    let buf: [byte; 724] = ([byte; 724])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack728() {
    let buf: [byte; 728] = ([byte; 728])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack732() {
    let buf: [byte; 732] = ([byte; 732])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack736() {
    let buf: [byte; 736] = ([byte; 736])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack740() {
    let buf: [byte; 740] = ([byte; 740])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack744() {
    let buf: [byte; 744] = ([byte; 744])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack748() {
    let buf: [byte; 748] = ([byte; 748])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack752() {
    let buf: [byte; 752] = ([byte; 752])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack756() {
    let buf: [byte; 756] = ([byte; 756])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack760() {
    let buf: [byte; 760] = ([byte; 760])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack764() {
    let buf: [byte; 764] = ([byte; 764])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack768() {
    let buf: [byte; 768] = ([byte; 768])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack772() {
    let buf: [byte; 772] = ([byte; 772])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack776() {
    let buf: [byte; 776] = ([byte; 776])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack780() {
    let buf: [byte; 780] = ([byte; 780])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack784() {
    let buf: [byte; 784] = ([byte; 784])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack788() {
    let buf: [byte; 788] = ([byte; 788])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack792() {
    let buf: [byte; 792] = ([byte; 792])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack796() {
    let buf: [byte; 796] = ([byte; 796])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack800() {
    let buf: [byte; 800] = ([byte; 800])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack804() {
    let buf: [byte; 804] = ([byte; 804])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack808() {
    let buf: [byte; 808] = ([byte; 808])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack812() {
    let buf: [byte; 812] = ([byte; 812])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack816() {
    let buf: [byte; 816] = ([byte; 816])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack820() {
    let buf: [byte; 820] = ([byte; 820])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack824() {
    let buf: [byte; 824] = ([byte; 824])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack828() {
    let buf: [byte; 828] = ([byte; 828])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack832() {
    let buf: [byte; 832] = ([byte; 832])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack836() {
    let buf: [byte; 836] = ([byte; 836])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack840() {
    let buf: [byte; 840] = ([byte; 840])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack844() {
    let buf: [byte; 844] = ([byte; 844])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack848() {
    let buf: [byte; 848] = ([byte; 848])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack852() {
    let buf: [byte; 852] = ([byte; 852])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack856() {
    let buf: [byte; 856] = ([byte; 856])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack860() {
    let buf: [byte; 860] = ([byte; 860])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack864() {
    let buf: [byte; 864] = ([byte; 864])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack868() {
    let buf: [byte; 868] = ([byte; 868])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack872() {
    let buf: [byte; 872] = ([byte; 872])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack876() {
    let buf: [byte; 876] = ([byte; 876])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack880() {
    let buf: [byte; 880] = ([byte; 880])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack884() {
    let buf: [byte; 884] = ([byte; 884])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack888() {
    let buf: [byte; 888] = ([byte; 888])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack892() {
    let buf: [byte; 892] = ([byte; 892])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack896() {
    let buf: [byte; 896] = ([byte; 896])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack900() {
    let buf: [byte; 900] = ([byte; 900])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack904() {
    let buf: [byte; 904] = ([byte; 904])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack908() {
    let buf: [byte; 908] = ([byte; 908])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack912() {
    let buf: [byte; 912] = ([byte; 912])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack916() {
    let buf: [byte; 916] = ([byte; 916])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack920() {
    let buf: [byte; 920] = ([byte; 920])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack924() {
    let buf: [byte; 924] = ([byte; 924])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack928() {
    let buf: [byte; 928] = ([byte; 928])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack932() {
    let buf: [byte; 932] = ([byte; 932])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack936() {
    let buf: [byte; 936] = ([byte; 936])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack940() {
    let buf: [byte; 940] = ([byte; 940])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack944() {
    let buf: [byte; 944] = ([byte; 944])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack948() {
    let buf: [byte; 948] = ([byte; 948])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack952() {
    let buf: [byte; 952] = ([byte; 952])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack956() {
    let buf: [byte; 956] = ([byte; 956])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack960() {
    let buf: [byte; 960] = ([byte; 960])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack964() {
    let buf: [byte; 964] = ([byte; 964])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack968() {
    let buf: [byte; 968] = ([byte; 968])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack972() {
    let buf: [byte; 972] = ([byte; 972])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack976() {
    let buf: [byte; 976] = ([byte; 976])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack980() {
    let buf: [byte; 980] = ([byte; 980])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack984() {
    let buf: [byte; 984] = ([byte; 984])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack988() {
    let buf: [byte; 988] = ([byte; 988])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack992() {
    let buf: [byte; 992] = ([byte; 992])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack996() {
    let buf: [byte; 996] = ([byte; 996])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1000() {
    let buf: [byte; 1000] = ([byte; 1000])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1004() {
    let buf: [byte; 1004] = ([byte; 1004])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1008() {
    let buf: [byte; 1008] = ([byte; 1008])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1012() {
    let buf: [byte; 1012] = ([byte; 1012])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1016() {
    let buf: [byte; 1016] = ([byte; 1016])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1020() {
    let buf: [byte; 1020] = ([byte; 1020])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1024() {
    let buf: [byte; 1024] = ([byte; 1024])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1028() {
    let buf: [byte; 1028] = ([byte; 1028])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1032() {
    let buf: [byte; 1032] = ([byte; 1032])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1036() {
    let buf: [byte; 1036] = ([byte; 1036])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1040() {
    let buf: [byte; 1040] = ([byte; 1040])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1044() {
    let buf: [byte; 1044] = ([byte; 1044])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1048() {
    let buf: [byte; 1048] = ([byte; 1048])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1052() {
    let buf: [byte; 1052] = ([byte; 1052])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1056() {
    let buf: [byte; 1056] = ([byte; 1056])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1060() {
    let buf: [byte; 1060] = ([byte; 1060])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1064() {
    let buf: [byte; 1064] = ([byte; 1064])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1068() {
    let buf: [byte; 1068] = ([byte; 1068])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1072() {
    let buf: [byte; 1072] = ([byte; 1072])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1076() {
    let buf: [byte; 1076] = ([byte; 1076])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1080() {
    let buf: [byte; 1080] = ([byte; 1080])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1084() {
    let buf: [byte; 1084] = ([byte; 1084])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1088() {
    let buf: [byte; 1088] = ([byte; 1088])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1092() {
    let buf: [byte; 1092] = ([byte; 1092])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1096() {
    let buf: [byte; 1096] = ([byte; 1096])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1100() {
    let buf: [byte; 1100] = ([byte; 1100])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1104() {
    let buf: [byte; 1104] = ([byte; 1104])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1108() {
    let buf: [byte; 1108] = ([byte; 1108])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1112() {
    let buf: [byte; 1112] = ([byte; 1112])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1116() {
    let buf: [byte; 1116] = ([byte; 1116])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1120() {
    let buf: [byte; 1120] = ([byte; 1120])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1124() {
    let buf: [byte; 1124] = ([byte; 1124])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1128() {
    let buf: [byte; 1128] = ([byte; 1128])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1132() {
    let buf: [byte; 1132] = ([byte; 1132])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1136() {
    let buf: [byte; 1136] = ([byte; 1136])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1140() {
    let buf: [byte; 1140] = ([byte; 1140])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1144() {
    let buf: [byte; 1144] = ([byte; 1144])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1148() {
    let buf: [byte; 1148] = ([byte; 1148])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1152() {
    let buf: [byte; 1152] = ([byte; 1152])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1156() {
    let buf: [byte; 1156] = ([byte; 1156])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1160() {
    let buf: [byte; 1160] = ([byte; 1160])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1164() {
    let buf: [byte; 1164] = ([byte; 1164])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1168() {
    let buf: [byte; 1168] = ([byte; 1168])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1172() {
    let buf: [byte; 1172] = ([byte; 1172])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1176() {
    let buf: [byte; 1176] = ([byte; 1176])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1180() {
    let buf: [byte; 1180] = ([byte; 1180])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1184() {
    let buf: [byte; 1184] = ([byte; 1184])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1188() {
    let buf: [byte; 1188] = ([byte; 1188])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1192() {
    let buf: [byte; 1192] = ([byte; 1192])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1196() {
    let buf: [byte; 1196] = ([byte; 1196])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1200() {
    let buf: [byte; 1200] = ([byte; 1200])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1204() {
    let buf: [byte; 1204] = ([byte; 1204])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1208() {
    let buf: [byte; 1208] = ([byte; 1208])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1212() {
    let buf: [byte; 1212] = ([byte; 1212])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1216() {
    let buf: [byte; 1216] = ([byte; 1216])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1220() {
    let buf: [byte; 1220] = ([byte; 1220])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1224() {
    let buf: [byte; 1224] = ([byte; 1224])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1228() {
    let buf: [byte; 1228] = ([byte; 1228])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1232() {
    let buf: [byte; 1232] = ([byte; 1232])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1236() {
    let buf: [byte; 1236] = ([byte; 1236])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1240() {
    let buf: [byte; 1240] = ([byte; 1240])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1244() {
    let buf: [byte; 1244] = ([byte; 1244])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1248() {
    let buf: [byte; 1248] = ([byte; 1248])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1252() {
    let buf: [byte; 1252] = ([byte; 1252])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1256() {
    let buf: [byte; 1256] = ([byte; 1256])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1260() {
    let buf: [byte; 1260] = ([byte; 1260])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1264() {
    let buf: [byte; 1264] = ([byte; 1264])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1268() {
    let buf: [byte; 1268] = ([byte; 1268])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1272() {
    let buf: [byte; 1272] = ([byte; 1272])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1276() {
    let buf: [byte; 1276] = ([byte; 1276])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1280() {
    let buf: [byte; 1280] = ([byte; 1280])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1284() {
    let buf: [byte; 1284] = ([byte; 1284])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1288() {
    let buf: [byte; 1288] = ([byte; 1288])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1292() {
    let buf: [byte; 1292] = ([byte; 1292])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1296() {
    let buf: [byte; 1296] = ([byte; 1296])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1300() {
    let buf: [byte; 1300] = ([byte; 1300])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1304() {
    let buf: [byte; 1304] = ([byte; 1304])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1308() {
    let buf: [byte; 1308] = ([byte; 1308])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1312() {
    let buf: [byte; 1312] = ([byte; 1312])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1316() {
    let buf: [byte; 1316] = ([byte; 1316])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1320() {
    let buf: [byte; 1320] = ([byte; 1320])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1324() {
    let buf: [byte; 1324] = ([byte; 1324])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1328() {
    let buf: [byte; 1328] = ([byte; 1328])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1332() {
    let buf: [byte; 1332] = ([byte; 1332])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1336() {
    let buf: [byte; 1336] = ([byte; 1336])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1340() {
    let buf: [byte; 1340] = ([byte; 1340])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1344() {
    let buf: [byte; 1344] = ([byte; 1344])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1348() {
    let buf: [byte; 1348] = ([byte; 1348])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1352() {
    let buf: [byte; 1352] = ([byte; 1352])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1356() {
    let buf: [byte; 1356] = ([byte; 1356])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1360() {
    let buf: [byte; 1360] = ([byte; 1360])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1364() {
    let buf: [byte; 1364] = ([byte; 1364])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1368() {
    let buf: [byte; 1368] = ([byte; 1368])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1372() {
    let buf: [byte; 1372] = ([byte; 1372])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1376() {
    let buf: [byte; 1376] = ([byte; 1376])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1380() {
    let buf: [byte; 1380] = ([byte; 1380])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1384() {
    let buf: [byte; 1384] = ([byte; 1384])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1388() {
    let buf: [byte; 1388] = ([byte; 1388])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1392() {
    let buf: [byte; 1392] = ([byte; 1392])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1396() {
    let buf: [byte; 1396] = ([byte; 1396])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1400() {
    let buf: [byte; 1400] = ([byte; 1400])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1404() {
    let buf: [byte; 1404] = ([byte; 1404])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1408() {
    let buf: [byte; 1408] = ([byte; 1408])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1412() {
    let buf: [byte; 1412] = ([byte; 1412])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1416() {
    let buf: [byte; 1416] = ([byte; 1416])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1420() {
    let buf: [byte; 1420] = ([byte; 1420])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1424() {
    let buf: [byte; 1424] = ([byte; 1424])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1428() {
    let buf: [byte; 1428] = ([byte; 1428])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1432() {
    let buf: [byte; 1432] = ([byte; 1432])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1436() {
    let buf: [byte; 1436] = ([byte; 1436])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1440() {
    let buf: [byte; 1440] = ([byte; 1440])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1444() {
    let buf: [byte; 1444] = ([byte; 1444])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1448() {
    let buf: [byte; 1448] = ([byte; 1448])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1452() {
    let buf: [byte; 1452] = ([byte; 1452])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1456() {
    let buf: [byte; 1456] = ([byte; 1456])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1460() {
    let buf: [byte; 1460] = ([byte; 1460])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1464() {
    let buf: [byte; 1464] = ([byte; 1464])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1468() {
    let buf: [byte; 1468] = ([byte; 1468])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1472() {
    let buf: [byte; 1472] = ([byte; 1472])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1476() {
    let buf: [byte; 1476] = ([byte; 1476])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1480() {
    let buf: [byte; 1480] = ([byte; 1480])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1484() {
    let buf: [byte; 1484] = ([byte; 1484])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1488() {
    let buf: [byte; 1488] = ([byte; 1488])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1492() {
    let buf: [byte; 1492] = ([byte; 1492])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1496() {
    let buf: [byte; 1496] = ([byte; 1496])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1500() {
    let buf: [byte; 1500] = ([byte; 1500])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1504() {
    let buf: [byte; 1504] = ([byte; 1504])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1508() {
    let buf: [byte; 1508] = ([byte; 1508])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1512() {
    let buf: [byte; 1512] = ([byte; 1512])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1516() {
    let buf: [byte; 1516] = ([byte; 1516])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1520() {
    let buf: [byte; 1520] = ([byte; 1520])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1524() {
    let buf: [byte; 1524] = ([byte; 1524])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1528() {
    let buf: [byte; 1528] = ([byte; 1528])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1532() {
    let buf: [byte; 1532] = ([byte; 1532])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1536() {
    let buf: [byte; 1536] = ([byte; 1536])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1540() {
    let buf: [byte; 1540] = ([byte; 1540])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1544() {
    let buf: [byte; 1544] = ([byte; 1544])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1548() {
    let buf: [byte; 1548] = ([byte; 1548])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1552() {
    let buf: [byte; 1552] = ([byte; 1552])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1556() {
    let buf: [byte; 1556] = ([byte; 1556])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1560() {
    let buf: [byte; 1560] = ([byte; 1560])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1564() {
    let buf: [byte; 1564] = ([byte; 1564])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1568() {
    let buf: [byte; 1568] = ([byte; 1568])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1572() {
    let buf: [byte; 1572] = ([byte; 1572])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1576() {
    let buf: [byte; 1576] = ([byte; 1576])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1580() {
    let buf: [byte; 1580] = ([byte; 1580])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1584() {
    let buf: [byte; 1584] = ([byte; 1584])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1588() {
    let buf: [byte; 1588] = ([byte; 1588])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1592() {
    let buf: [byte; 1592] = ([byte; 1592])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1596() {
    let buf: [byte; 1596] = ([byte; 1596])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1600() {
    let buf: [byte; 1600] = ([byte; 1600])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1604() {
    let buf: [byte; 1604] = ([byte; 1604])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1608() {
    let buf: [byte; 1608] = ([byte; 1608])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1612() {
    let buf: [byte; 1612] = ([byte; 1612])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1616() {
    let buf: [byte; 1616] = ([byte; 1616])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1620() {
    let buf: [byte; 1620] = ([byte; 1620])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1624() {
    let buf: [byte; 1624] = ([byte; 1624])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1628() {
    let buf: [byte; 1628] = ([byte; 1628])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1632() {
    let buf: [byte; 1632] = ([byte; 1632])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1636() {
    let buf: [byte; 1636] = ([byte; 1636])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1640() {
    let buf: [byte; 1640] = ([byte; 1640])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1644() {
    let buf: [byte; 1644] = ([byte; 1644])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1648() {
    let buf: [byte; 1648] = ([byte; 1648])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1652() {
    let buf: [byte; 1652] = ([byte; 1652])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1656() {
    let buf: [byte; 1656] = ([byte; 1656])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1660() {
    let buf: [byte; 1660] = ([byte; 1660])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1664() {
    let buf: [byte; 1664] = ([byte; 1664])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1668() {
    let buf: [byte; 1668] = ([byte; 1668])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1672() {
    let buf: [byte; 1672] = ([byte; 1672])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1676() {
    let buf: [byte; 1676] = ([byte; 1676])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1680() {
    let buf: [byte; 1680] = ([byte; 1680])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1684() {
    let buf: [byte; 1684] = ([byte; 1684])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1688() {
    let buf: [byte; 1688] = ([byte; 1688])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1692() {
    let buf: [byte; 1692] = ([byte; 1692])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1696() {
    let buf: [byte; 1696] = ([byte; 1696])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1700() {
    let buf: [byte; 1700] = ([byte; 1700])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1704() {
    let buf: [byte; 1704] = ([byte; 1704])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1708() {
    let buf: [byte; 1708] = ([byte; 1708])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1712() {
    let buf: [byte; 1712] = ([byte; 1712])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1716() {
    let buf: [byte; 1716] = ([byte; 1716])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1720() {
    let buf: [byte; 1720] = ([byte; 1720])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1724() {
    let buf: [byte; 1724] = ([byte; 1724])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1728() {
    let buf: [byte; 1728] = ([byte; 1728])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1732() {
    let buf: [byte; 1732] = ([byte; 1732])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1736() {
    let buf: [byte; 1736] = ([byte; 1736])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1740() {
    let buf: [byte; 1740] = ([byte; 1740])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1744() {
    let buf: [byte; 1744] = ([byte; 1744])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1748() {
    let buf: [byte; 1748] = ([byte; 1748])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1752() {
    let buf: [byte; 1752] = ([byte; 1752])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1756() {
    let buf: [byte; 1756] = ([byte; 1756])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1760() {
    let buf: [byte; 1760] = ([byte; 1760])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1764() {
    let buf: [byte; 1764] = ([byte; 1764])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1768() {
    let buf: [byte; 1768] = ([byte; 1768])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1772() {
    let buf: [byte; 1772] = ([byte; 1772])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1776() {
    let buf: [byte; 1776] = ([byte; 1776])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1780() {
    let buf: [byte; 1780] = ([byte; 1780])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1784() {
    let buf: [byte; 1784] = ([byte; 1784])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1788() {
    let buf: [byte; 1788] = ([byte; 1788])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1792() {
    let buf: [byte; 1792] = ([byte; 1792])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1796() {
    let buf: [byte; 1796] = ([byte; 1796])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1800() {
    let buf: [byte; 1800] = ([byte; 1800])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1804() {
    let buf: [byte; 1804] = ([byte; 1804])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1808() {
    let buf: [byte; 1808] = ([byte; 1808])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1812() {
    let buf: [byte; 1812] = ([byte; 1812])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1816() {
    let buf: [byte; 1816] = ([byte; 1816])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1820() {
    let buf: [byte; 1820] = ([byte; 1820])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1824() {
    let buf: [byte; 1824] = ([byte; 1824])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1828() {
    let buf: [byte; 1828] = ([byte; 1828])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1832() {
    let buf: [byte; 1832] = ([byte; 1832])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1836() {
    let buf: [byte; 1836] = ([byte; 1836])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1840() {
    let buf: [byte; 1840] = ([byte; 1840])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1844() {
    let buf: [byte; 1844] = ([byte; 1844])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1848() {
    let buf: [byte; 1848] = ([byte; 1848])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1852() {
    let buf: [byte; 1852] = ([byte; 1852])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1856() {
    let buf: [byte; 1856] = ([byte; 1856])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1860() {
    let buf: [byte; 1860] = ([byte; 1860])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1864() {
    let buf: [byte; 1864] = ([byte; 1864])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1868() {
    let buf: [byte; 1868] = ([byte; 1868])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1872() {
    let buf: [byte; 1872] = ([byte; 1872])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1876() {
    let buf: [byte; 1876] = ([byte; 1876])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1880() {
    let buf: [byte; 1880] = ([byte; 1880])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1884() {
    let buf: [byte; 1884] = ([byte; 1884])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1888() {
    let buf: [byte; 1888] = ([byte; 1888])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1892() {
    let buf: [byte; 1892] = ([byte; 1892])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1896() {
    let buf: [byte; 1896] = ([byte; 1896])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1900() {
    let buf: [byte; 1900] = ([byte; 1900])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1904() {
    let buf: [byte; 1904] = ([byte; 1904])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1908() {
    let buf: [byte; 1908] = ([byte; 1908])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1912() {
    let buf: [byte; 1912] = ([byte; 1912])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1916() {
    let buf: [byte; 1916] = ([byte; 1916])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1920() {
    let buf: [byte; 1920] = ([byte; 1920])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1924() {
    let buf: [byte; 1924] = ([byte; 1924])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1928() {
    let buf: [byte; 1928] = ([byte; 1928])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1932() {
    let buf: [byte; 1932] = ([byte; 1932])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1936() {
    let buf: [byte; 1936] = ([byte; 1936])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1940() {
    let buf: [byte; 1940] = ([byte; 1940])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1944() {
    let buf: [byte; 1944] = ([byte; 1944])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1948() {
    let buf: [byte; 1948] = ([byte; 1948])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1952() {
    let buf: [byte; 1952] = ([byte; 1952])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1956() {
    let buf: [byte; 1956] = ([byte; 1956])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1960() {
    let buf: [byte; 1960] = ([byte; 1960])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1964() {
    let buf: [byte; 1964] = ([byte; 1964])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1968() {
    let buf: [byte; 1968] = ([byte; 1968])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1972() {
    let buf: [byte; 1972] = ([byte; 1972])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1976() {
    let buf: [byte; 1976] = ([byte; 1976])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1980() {
    let buf: [byte; 1980] = ([byte; 1980])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1984() {
    let buf: [byte; 1984] = ([byte; 1984])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1988() {
    let buf: [byte; 1988] = ([byte; 1988])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1992() {
    let buf: [byte; 1992] = ([byte; 1992])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack1996() {
    let buf: [byte; 1996] = ([byte; 1996])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2000() {
    let buf: [byte; 2000] = ([byte; 2000])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2004() {
    let buf: [byte; 2004] = ([byte; 2004])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2008() {
    let buf: [byte; 2008] = ([byte; 2008])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2012() {
    let buf: [byte; 2012] = ([byte; 2012])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2016() {
    let buf: [byte; 2016] = ([byte; 2016])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2020() {
    let buf: [byte; 2020] = ([byte; 2020])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2024() {
    let buf: [byte; 2024] = ([byte; 2024])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2028() {
    let buf: [byte; 2028] = ([byte; 2028])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2032() {
    let buf: [byte; 2032] = ([byte; 2032])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2036() {
    let buf: [byte; 2036] = ([byte; 2036])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2040() {
    let buf: [byte; 2040] = ([byte; 2040])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2044() {
    let buf: [byte; 2044] = ([byte; 2044])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2048() {
    let buf: [byte; 2048] = ([byte; 2048])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2052() {
    let buf: [byte; 2052] = ([byte; 2052])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2056() {
    let buf: [byte; 2056] = ([byte; 2056])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2060() {
    let buf: [byte; 2060] = ([byte; 2060])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2064() {
    let buf: [byte; 2064] = ([byte; 2064])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2068() {
    let buf: [byte; 2068] = ([byte; 2068])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2072() {
    let buf: [byte; 2072] = ([byte; 2072])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2076() {
    let buf: [byte; 2076] = ([byte; 2076])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2080() {
    let buf: [byte; 2080] = ([byte; 2080])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2084() {
    let buf: [byte; 2084] = ([byte; 2084])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2088() {
    let buf: [byte; 2088] = ([byte; 2088])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2092() {
    let buf: [byte; 2092] = ([byte; 2092])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2096() {
    let buf: [byte; 2096] = ([byte; 2096])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2100() {
    let buf: [byte; 2100] = ([byte; 2100])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2104() {
    let buf: [byte; 2104] = ([byte; 2104])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2108() {
    let buf: [byte; 2108] = ([byte; 2108])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2112() {
    let buf: [byte; 2112] = ([byte; 2112])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2116() {
    let buf: [byte; 2116] = ([byte; 2116])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2120() {
    let buf: [byte; 2120] = ([byte; 2120])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2124() {
    let buf: [byte; 2124] = ([byte; 2124])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2128() {
    let buf: [byte; 2128] = ([byte; 2128])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2132() {
    let buf: [byte; 2132] = ([byte; 2132])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2136() {
    let buf: [byte; 2136] = ([byte; 2136])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2140() {
    let buf: [byte; 2140] = ([byte; 2140])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2144() {
    let buf: [byte; 2144] = ([byte; 2144])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2148() {
    let buf: [byte; 2148] = ([byte; 2148])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2152() {
    let buf: [byte; 2152] = ([byte; 2152])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2156() {
    let buf: [byte; 2156] = ([byte; 2156])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2160() {
    let buf: [byte; 2160] = ([byte; 2160])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2164() {
    let buf: [byte; 2164] = ([byte; 2164])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2168() {
    let buf: [byte; 2168] = ([byte; 2168])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2172() {
    let buf: [byte; 2172] = ([byte; 2172])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2176() {
    let buf: [byte; 2176] = ([byte; 2176])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2180() {
    let buf: [byte; 2180] = ([byte; 2180])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2184() {
    let buf: [byte; 2184] = ([byte; 2184])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2188() {
    let buf: [byte; 2188] = ([byte; 2188])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2192() {
    let buf: [byte; 2192] = ([byte; 2192])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2196() {
    let buf: [byte; 2196] = ([byte; 2196])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2200() {
    let buf: [byte; 2200] = ([byte; 2200])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2204() {
    let buf: [byte; 2204] = ([byte; 2204])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2208() {
    let buf: [byte; 2208] = ([byte; 2208])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2212() {
    let buf: [byte; 2212] = ([byte; 2212])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2216() {
    let buf: [byte; 2216] = ([byte; 2216])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2220() {
    let buf: [byte; 2220] = ([byte; 2220])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2224() {
    let buf: [byte; 2224] = ([byte; 2224])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2228() {
    let buf: [byte; 2228] = ([byte; 2228])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2232() {
    let buf: [byte; 2232] = ([byte; 2232])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2236() {
    let buf: [byte; 2236] = ([byte; 2236])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2240() {
    let buf: [byte; 2240] = ([byte; 2240])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2244() {
    let buf: [byte; 2244] = ([byte; 2244])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2248() {
    let buf: [byte; 2248] = ([byte; 2248])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2252() {
    let buf: [byte; 2252] = ([byte; 2252])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2256() {
    let buf: [byte; 2256] = ([byte; 2256])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2260() {
    let buf: [byte; 2260] = ([byte; 2260])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2264() {
    let buf: [byte; 2264] = ([byte; 2264])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2268() {
    let buf: [byte; 2268] = ([byte; 2268])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2272() {
    let buf: [byte; 2272] = ([byte; 2272])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2276() {
    let buf: [byte; 2276] = ([byte; 2276])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2280() {
    let buf: [byte; 2280] = ([byte; 2280])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2284() {
    let buf: [byte; 2284] = ([byte; 2284])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2288() {
    let buf: [byte; 2288] = ([byte; 2288])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2292() {
    let buf: [byte; 2292] = ([byte; 2292])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2296() {
    let buf: [byte; 2296] = ([byte; 2296])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2300() {
    let buf: [byte; 2300] = ([byte; 2300])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2304() {
    let buf: [byte; 2304] = ([byte; 2304])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2308() {
    let buf: [byte; 2308] = ([byte; 2308])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2312() {
    let buf: [byte; 2312] = ([byte; 2312])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2316() {
    let buf: [byte; 2316] = ([byte; 2316])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2320() {
    let buf: [byte; 2320] = ([byte; 2320])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2324() {
    let buf: [byte; 2324] = ([byte; 2324])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2328() {
    let buf: [byte; 2328] = ([byte; 2328])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2332() {
    let buf: [byte; 2332] = ([byte; 2332])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2336() {
    let buf: [byte; 2336] = ([byte; 2336])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2340() {
    let buf: [byte; 2340] = ([byte; 2340])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2344() {
    let buf: [byte; 2344] = ([byte; 2344])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2348() {
    let buf: [byte; 2348] = ([byte; 2348])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2352() {
    let buf: [byte; 2352] = ([byte; 2352])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2356() {
    let buf: [byte; 2356] = ([byte; 2356])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2360() {
    let buf: [byte; 2360] = ([byte; 2360])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2364() {
    let buf: [byte; 2364] = ([byte; 2364])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2368() {
    let buf: [byte; 2368] = ([byte; 2368])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2372() {
    let buf: [byte; 2372] = ([byte; 2372])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2376() {
    let buf: [byte; 2376] = ([byte; 2376])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2380() {
    let buf: [byte; 2380] = ([byte; 2380])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2384() {
    let buf: [byte; 2384] = ([byte; 2384])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2388() {
    let buf: [byte; 2388] = ([byte; 2388])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2392() {
    let buf: [byte; 2392] = ([byte; 2392])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2396() {
    let buf: [byte; 2396] = ([byte; 2396])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2400() {
    let buf: [byte; 2400] = ([byte; 2400])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2404() {
    let buf: [byte; 2404] = ([byte; 2404])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2408() {
    let buf: [byte; 2408] = ([byte; 2408])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2412() {
    let buf: [byte; 2412] = ([byte; 2412])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2416() {
    let buf: [byte; 2416] = ([byte; 2416])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2420() {
    let buf: [byte; 2420] = ([byte; 2420])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2424() {
    let buf: [byte; 2424] = ([byte; 2424])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2428() {
    let buf: [byte; 2428] = ([byte; 2428])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2432() {
    let buf: [byte; 2432] = ([byte; 2432])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2436() {
    let buf: [byte; 2436] = ([byte; 2436])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2440() {
    let buf: [byte; 2440] = ([byte; 2440])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2444() {
    let buf: [byte; 2444] = ([byte; 2444])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2448() {
    let buf: [byte; 2448] = ([byte; 2448])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2452() {
    let buf: [byte; 2452] = ([byte; 2452])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2456() {
    let buf: [byte; 2456] = ([byte; 2456])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2460() {
    let buf: [byte; 2460] = ([byte; 2460])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2464() {
    let buf: [byte; 2464] = ([byte; 2464])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2468() {
    let buf: [byte; 2468] = ([byte; 2468])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2472() {
    let buf: [byte; 2472] = ([byte; 2472])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2476() {
    let buf: [byte; 2476] = ([byte; 2476])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2480() {
    let buf: [byte; 2480] = ([byte; 2480])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2484() {
    let buf: [byte; 2484] = ([byte; 2484])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2488() {
    let buf: [byte; 2488] = ([byte; 2488])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2492() {
    let buf: [byte; 2492] = ([byte; 2492])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2496() {
    let buf: [byte; 2496] = ([byte; 2496])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2500() {
    let buf: [byte; 2500] = ([byte; 2500])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2504() {
    let buf: [byte; 2504] = ([byte; 2504])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2508() {
    let buf: [byte; 2508] = ([byte; 2508])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2512() {
    let buf: [byte; 2512] = ([byte; 2512])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2516() {
    let buf: [byte; 2516] = ([byte; 2516])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2520() {
    let buf: [byte; 2520] = ([byte; 2520])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2524() {
    let buf: [byte; 2524] = ([byte; 2524])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2528() {
    let buf: [byte; 2528] = ([byte; 2528])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2532() {
    let buf: [byte; 2532] = ([byte; 2532])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2536() {
    let buf: [byte; 2536] = ([byte; 2536])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2540() {
    let buf: [byte; 2540] = ([byte; 2540])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2544() {
    let buf: [byte; 2544] = ([byte; 2544])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2548() {
    let buf: [byte; 2548] = ([byte; 2548])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2552() {
    let buf: [byte; 2552] = ([byte; 2552])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2556() {
    let buf: [byte; 2556] = ([byte; 2556])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2560() {
    let buf: [byte; 2560] = ([byte; 2560])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2564() {
    let buf: [byte; 2564] = ([byte; 2564])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2568() {
    let buf: [byte; 2568] = ([byte; 2568])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2572() {
    let buf: [byte; 2572] = ([byte; 2572])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2576() {
    let buf: [byte; 2576] = ([byte; 2576])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2580() {
    let buf: [byte; 2580] = ([byte; 2580])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2584() {
    let buf: [byte; 2584] = ([byte; 2584])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2588() {
    let buf: [byte; 2588] = ([byte; 2588])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2592() {
    let buf: [byte; 2592] = ([byte; 2592])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2596() {
    let buf: [byte; 2596] = ([byte; 2596])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2600() {
    let buf: [byte; 2600] = ([byte; 2600])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2604() {
    let buf: [byte; 2604] = ([byte; 2604])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2608() {
    let buf: [byte; 2608] = ([byte; 2608])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2612() {
    let buf: [byte; 2612] = ([byte; 2612])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2616() {
    let buf: [byte; 2616] = ([byte; 2616])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2620() {
    let buf: [byte; 2620] = ([byte; 2620])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2624() {
    let buf: [byte; 2624] = ([byte; 2624])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2628() {
    let buf: [byte; 2628] = ([byte; 2628])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2632() {
    let buf: [byte; 2632] = ([byte; 2632])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2636() {
    let buf: [byte; 2636] = ([byte; 2636])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2640() {
    let buf: [byte; 2640] = ([byte; 2640])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2644() {
    let buf: [byte; 2644] = ([byte; 2644])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2648() {
    let buf: [byte; 2648] = ([byte; 2648])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2652() {
    let buf: [byte; 2652] = ([byte; 2652])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2656() {
    let buf: [byte; 2656] = ([byte; 2656])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2660() {
    let buf: [byte; 2660] = ([byte; 2660])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2664() {
    let buf: [byte; 2664] = ([byte; 2664])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2668() {
    let buf: [byte; 2668] = ([byte; 2668])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2672() {
    let buf: [byte; 2672] = ([byte; 2672])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2676() {
    let buf: [byte; 2676] = ([byte; 2676])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2680() {
    let buf: [byte; 2680] = ([byte; 2680])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2684() {
    let buf: [byte; 2684] = ([byte; 2684])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2688() {
    let buf: [byte; 2688] = ([byte; 2688])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2692() {
    let buf: [byte; 2692] = ([byte; 2692])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2696() {
    let buf: [byte; 2696] = ([byte; 2696])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2700() {
    let buf: [byte; 2700] = ([byte; 2700])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2704() {
    let buf: [byte; 2704] = ([byte; 2704])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2708() {
    let buf: [byte; 2708] = ([byte; 2708])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2712() {
    let buf: [byte; 2712] = ([byte; 2712])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2716() {
    let buf: [byte; 2716] = ([byte; 2716])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2720() {
    let buf: [byte; 2720] = ([byte; 2720])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2724() {
    let buf: [byte; 2724] = ([byte; 2724])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2728() {
    let buf: [byte; 2728] = ([byte; 2728])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2732() {
    let buf: [byte; 2732] = ([byte; 2732])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2736() {
    let buf: [byte; 2736] = ([byte; 2736])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2740() {
    let buf: [byte; 2740] = ([byte; 2740])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2744() {
    let buf: [byte; 2744] = ([byte; 2744])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2748() {
    let buf: [byte; 2748] = ([byte; 2748])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2752() {
    let buf: [byte; 2752] = ([byte; 2752])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2756() {
    let buf: [byte; 2756] = ([byte; 2756])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2760() {
    let buf: [byte; 2760] = ([byte; 2760])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2764() {
    let buf: [byte; 2764] = ([byte; 2764])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2768() {
    let buf: [byte; 2768] = ([byte; 2768])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2772() {
    let buf: [byte; 2772] = ([byte; 2772])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2776() {
    let buf: [byte; 2776] = ([byte; 2776])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2780() {
    let buf: [byte; 2780] = ([byte; 2780])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2784() {
    let buf: [byte; 2784] = ([byte; 2784])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2788() {
    let buf: [byte; 2788] = ([byte; 2788])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2792() {
    let buf: [byte; 2792] = ([byte; 2792])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2796() {
    let buf: [byte; 2796] = ([byte; 2796])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2800() {
    let buf: [byte; 2800] = ([byte; 2800])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2804() {
    let buf: [byte; 2804] = ([byte; 2804])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2808() {
    let buf: [byte; 2808] = ([byte; 2808])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2812() {
    let buf: [byte; 2812] = ([byte; 2812])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2816() {
    let buf: [byte; 2816] = ([byte; 2816])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2820() {
    let buf: [byte; 2820] = ([byte; 2820])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2824() {
    let buf: [byte; 2824] = ([byte; 2824])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2828() {
    let buf: [byte; 2828] = ([byte; 2828])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2832() {
    let buf: [byte; 2832] = ([byte; 2832])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2836() {
    let buf: [byte; 2836] = ([byte; 2836])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2840() {
    let buf: [byte; 2840] = ([byte; 2840])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2844() {
    let buf: [byte; 2844] = ([byte; 2844])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2848() {
    let buf: [byte; 2848] = ([byte; 2848])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2852() {
    let buf: [byte; 2852] = ([byte; 2852])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2856() {
    let buf: [byte; 2856] = ([byte; 2856])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2860() {
    let buf: [byte; 2860] = ([byte; 2860])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2864() {
    let buf: [byte; 2864] = ([byte; 2864])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2868() {
    let buf: [byte; 2868] = ([byte; 2868])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2872() {
    let buf: [byte; 2872] = ([byte; 2872])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2876() {
    let buf: [byte; 2876] = ([byte; 2876])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2880() {
    let buf: [byte; 2880] = ([byte; 2880])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2884() {
    let buf: [byte; 2884] = ([byte; 2884])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2888() {
    let buf: [byte; 2888] = ([byte; 2888])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2892() {
    let buf: [byte; 2892] = ([byte; 2892])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2896() {
    let buf: [byte; 2896] = ([byte; 2896])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2900() {
    let buf: [byte; 2900] = ([byte; 2900])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2904() {
    let buf: [byte; 2904] = ([byte; 2904])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2908() {
    let buf: [byte; 2908] = ([byte; 2908])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2912() {
    let buf: [byte; 2912] = ([byte; 2912])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2916() {
    let buf: [byte; 2916] = ([byte; 2916])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2920() {
    let buf: [byte; 2920] = ([byte; 2920])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2924() {
    let buf: [byte; 2924] = ([byte; 2924])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2928() {
    let buf: [byte; 2928] = ([byte; 2928])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2932() {
    let buf: [byte; 2932] = ([byte; 2932])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2936() {
    let buf: [byte; 2936] = ([byte; 2936])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2940() {
    let buf: [byte; 2940] = ([byte; 2940])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2944() {
    let buf: [byte; 2944] = ([byte; 2944])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2948() {
    let buf: [byte; 2948] = ([byte; 2948])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2952() {
    let buf: [byte; 2952] = ([byte; 2952])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2956() {
    let buf: [byte; 2956] = ([byte; 2956])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2960() {
    let buf: [byte; 2960] = ([byte; 2960])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2964() {
    let buf: [byte; 2964] = ([byte; 2964])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2968() {
    let buf: [byte; 2968] = ([byte; 2968])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2972() {
    let buf: [byte; 2972] = ([byte; 2972])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2976() {
    let buf: [byte; 2976] = ([byte; 2976])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2980() {
    let buf: [byte; 2980] = ([byte; 2980])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2984() {
    let buf: [byte; 2984] = ([byte; 2984])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2988() {
    let buf: [byte; 2988] = ([byte; 2988])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2992() {
    let buf: [byte; 2992] = ([byte; 2992])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack2996() {
    let buf: [byte; 2996] = ([byte; 2996])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3000() {
    let buf: [byte; 3000] = ([byte; 3000])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3004() {
    let buf: [byte; 3004] = ([byte; 3004])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3008() {
    let buf: [byte; 3008] = ([byte; 3008])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3012() {
    let buf: [byte; 3012] = ([byte; 3012])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3016() {
    let buf: [byte; 3016] = ([byte; 3016])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3020() {
    let buf: [byte; 3020] = ([byte; 3020])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3024() {
    let buf: [byte; 3024] = ([byte; 3024])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3028() {
    let buf: [byte; 3028] = ([byte; 3028])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3032() {
    let buf: [byte; 3032] = ([byte; 3032])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3036() {
    let buf: [byte; 3036] = ([byte; 3036])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3040() {
    let buf: [byte; 3040] = ([byte; 3040])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3044() {
    let buf: [byte; 3044] = ([byte; 3044])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3048() {
    let buf: [byte; 3048] = ([byte; 3048])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3052() {
    let buf: [byte; 3052] = ([byte; 3052])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3056() {
    let buf: [byte; 3056] = ([byte; 3056])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3060() {
    let buf: [byte; 3060] = ([byte; 3060])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3064() {
    let buf: [byte; 3064] = ([byte; 3064])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3068() {
    let buf: [byte; 3068] = ([byte; 3068])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3072() {
    let buf: [byte; 3072] = ([byte; 3072])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3076() {
    let buf: [byte; 3076] = ([byte; 3076])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3080() {
    let buf: [byte; 3080] = ([byte; 3080])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3084() {
    let buf: [byte; 3084] = ([byte; 3084])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3088() {
    let buf: [byte; 3088] = ([byte; 3088])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3092() {
    let buf: [byte; 3092] = ([byte; 3092])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3096() {
    let buf: [byte; 3096] = ([byte; 3096])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3100() {
    let buf: [byte; 3100] = ([byte; 3100])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3104() {
    let buf: [byte; 3104] = ([byte; 3104])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3108() {
    let buf: [byte; 3108] = ([byte; 3108])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3112() {
    let buf: [byte; 3112] = ([byte; 3112])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3116() {
    let buf: [byte; 3116] = ([byte; 3116])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3120() {
    let buf: [byte; 3120] = ([byte; 3120])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3124() {
    let buf: [byte; 3124] = ([byte; 3124])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3128() {
    let buf: [byte; 3128] = ([byte; 3128])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3132() {
    let buf: [byte; 3132] = ([byte; 3132])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3136() {
    let buf: [byte; 3136] = ([byte; 3136])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3140() {
    let buf: [byte; 3140] = ([byte; 3140])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3144() {
    let buf: [byte; 3144] = ([byte; 3144])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3148() {
    let buf: [byte; 3148] = ([byte; 3148])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3152() {
    let buf: [byte; 3152] = ([byte; 3152])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3156() {
    let buf: [byte; 3156] = ([byte; 3156])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3160() {
    let buf: [byte; 3160] = ([byte; 3160])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3164() {
    let buf: [byte; 3164] = ([byte; 3164])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3168() {
    let buf: [byte; 3168] = ([byte; 3168])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3172() {
    let buf: [byte; 3172] = ([byte; 3172])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3176() {
    let buf: [byte; 3176] = ([byte; 3176])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3180() {
    let buf: [byte; 3180] = ([byte; 3180])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3184() {
    let buf: [byte; 3184] = ([byte; 3184])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3188() {
    let buf: [byte; 3188] = ([byte; 3188])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3192() {
    let buf: [byte; 3192] = ([byte; 3192])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3196() {
    let buf: [byte; 3196] = ([byte; 3196])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3200() {
    let buf: [byte; 3200] = ([byte; 3200])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3204() {
    let buf: [byte; 3204] = ([byte; 3204])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3208() {
    let buf: [byte; 3208] = ([byte; 3208])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3212() {
    let buf: [byte; 3212] = ([byte; 3212])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3216() {
    let buf: [byte; 3216] = ([byte; 3216])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3220() {
    let buf: [byte; 3220] = ([byte; 3220])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3224() {
    let buf: [byte; 3224] = ([byte; 3224])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3228() {
    let buf: [byte; 3228] = ([byte; 3228])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3232() {
    let buf: [byte; 3232] = ([byte; 3232])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3236() {
    let buf: [byte; 3236] = ([byte; 3236])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3240() {
    let buf: [byte; 3240] = ([byte; 3240])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3244() {
    let buf: [byte; 3244] = ([byte; 3244])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3248() {
    let buf: [byte; 3248] = ([byte; 3248])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3252() {
    let buf: [byte; 3252] = ([byte; 3252])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3256() {
    let buf: [byte; 3256] = ([byte; 3256])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3260() {
    let buf: [byte; 3260] = ([byte; 3260])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3264() {
    let buf: [byte; 3264] = ([byte; 3264])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3268() {
    let buf: [byte; 3268] = ([byte; 3268])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3272() {
    let buf: [byte; 3272] = ([byte; 3272])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3276() {
    let buf: [byte; 3276] = ([byte; 3276])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3280() {
    let buf: [byte; 3280] = ([byte; 3280])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3284() {
    let buf: [byte; 3284] = ([byte; 3284])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3288() {
    let buf: [byte; 3288] = ([byte; 3288])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3292() {
    let buf: [byte; 3292] = ([byte; 3292])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3296() {
    let buf: [byte; 3296] = ([byte; 3296])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3300() {
    let buf: [byte; 3300] = ([byte; 3300])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3304() {
    let buf: [byte; 3304] = ([byte; 3304])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3308() {
    let buf: [byte; 3308] = ([byte; 3308])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3312() {
    let buf: [byte; 3312] = ([byte; 3312])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3316() {
    let buf: [byte; 3316] = ([byte; 3316])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3320() {
    let buf: [byte; 3320] = ([byte; 3320])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3324() {
    let buf: [byte; 3324] = ([byte; 3324])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3328() {
    let buf: [byte; 3328] = ([byte; 3328])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3332() {
    let buf: [byte; 3332] = ([byte; 3332])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3336() {
    let buf: [byte; 3336] = ([byte; 3336])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3340() {
    let buf: [byte; 3340] = ([byte; 3340])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3344() {
    let buf: [byte; 3344] = ([byte; 3344])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3348() {
    let buf: [byte; 3348] = ([byte; 3348])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3352() {
    let buf: [byte; 3352] = ([byte; 3352])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3356() {
    let buf: [byte; 3356] = ([byte; 3356])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3360() {
    let buf: [byte; 3360] = ([byte; 3360])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3364() {
    let buf: [byte; 3364] = ([byte; 3364])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3368() {
    let buf: [byte; 3368] = ([byte; 3368])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3372() {
    let buf: [byte; 3372] = ([byte; 3372])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3376() {
    let buf: [byte; 3376] = ([byte; 3376])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3380() {
    let buf: [byte; 3380] = ([byte; 3380])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3384() {
    let buf: [byte; 3384] = ([byte; 3384])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3388() {
    let buf: [byte; 3388] = ([byte; 3388])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3392() {
    let buf: [byte; 3392] = ([byte; 3392])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3396() {
    let buf: [byte; 3396] = ([byte; 3396])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3400() {
    let buf: [byte; 3400] = ([byte; 3400])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3404() {
    let buf: [byte; 3404] = ([byte; 3404])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3408() {
    let buf: [byte; 3408] = ([byte; 3408])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3412() {
    let buf: [byte; 3412] = ([byte; 3412])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3416() {
    let buf: [byte; 3416] = ([byte; 3416])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3420() {
    let buf: [byte; 3420] = ([byte; 3420])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3424() {
    let buf: [byte; 3424] = ([byte; 3424])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3428() {
    let buf: [byte; 3428] = ([byte; 3428])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3432() {
    let buf: [byte; 3432] = ([byte; 3432])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3436() {
    let buf: [byte; 3436] = ([byte; 3436])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3440() {
    let buf: [byte; 3440] = ([byte; 3440])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3444() {
    let buf: [byte; 3444] = ([byte; 3444])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3448() {
    let buf: [byte; 3448] = ([byte; 3448])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3452() {
    let buf: [byte; 3452] = ([byte; 3452])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3456() {
    let buf: [byte; 3456] = ([byte; 3456])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3460() {
    let buf: [byte; 3460] = ([byte; 3460])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3464() {
    let buf: [byte; 3464] = ([byte; 3464])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3468() {
    let buf: [byte; 3468] = ([byte; 3468])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3472() {
    let buf: [byte; 3472] = ([byte; 3472])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3476() {
    let buf: [byte; 3476] = ([byte; 3476])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3480() {
    let buf: [byte; 3480] = ([byte; 3480])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3484() {
    let buf: [byte; 3484] = ([byte; 3484])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3488() {
    let buf: [byte; 3488] = ([byte; 3488])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3492() {
    let buf: [byte; 3492] = ([byte; 3492])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3496() {
    let buf: [byte; 3496] = ([byte; 3496])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3500() {
    let buf: [byte; 3500] = ([byte; 3500])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3504() {
    let buf: [byte; 3504] = ([byte; 3504])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3508() {
    let buf: [byte; 3508] = ([byte; 3508])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3512() {
    let buf: [byte; 3512] = ([byte; 3512])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3516() {
    let buf: [byte; 3516] = ([byte; 3516])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3520() {
    let buf: [byte; 3520] = ([byte; 3520])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3524() {
    let buf: [byte; 3524] = ([byte; 3524])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3528() {
    let buf: [byte; 3528] = ([byte; 3528])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3532() {
    let buf: [byte; 3532] = ([byte; 3532])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3536() {
    let buf: [byte; 3536] = ([byte; 3536])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3540() {
    let buf: [byte; 3540] = ([byte; 3540])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3544() {
    let buf: [byte; 3544] = ([byte; 3544])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3548() {
    let buf: [byte; 3548] = ([byte; 3548])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3552() {
    let buf: [byte; 3552] = ([byte; 3552])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3556() {
    let buf: [byte; 3556] = ([byte; 3556])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3560() {
    let buf: [byte; 3560] = ([byte; 3560])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3564() {
    let buf: [byte; 3564] = ([byte; 3564])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3568() {
    let buf: [byte; 3568] = ([byte; 3568])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3572() {
    let buf: [byte; 3572] = ([byte; 3572])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3576() {
    let buf: [byte; 3576] = ([byte; 3576])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3580() {
    let buf: [byte; 3580] = ([byte; 3580])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3584() {
    let buf: [byte; 3584] = ([byte; 3584])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3588() {
    let buf: [byte; 3588] = ([byte; 3588])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3592() {
    let buf: [byte; 3592] = ([byte; 3592])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3596() {
    let buf: [byte; 3596] = ([byte; 3596])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3600() {
    let buf: [byte; 3600] = ([byte; 3600])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3604() {
    let buf: [byte; 3604] = ([byte; 3604])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3608() {
    let buf: [byte; 3608] = ([byte; 3608])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3612() {
    let buf: [byte; 3612] = ([byte; 3612])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3616() {
    let buf: [byte; 3616] = ([byte; 3616])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3620() {
    let buf: [byte; 3620] = ([byte; 3620])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3624() {
    let buf: [byte; 3624] = ([byte; 3624])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3628() {
    let buf: [byte; 3628] = ([byte; 3628])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3632() {
    let buf: [byte; 3632] = ([byte; 3632])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3636() {
    let buf: [byte; 3636] = ([byte; 3636])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3640() {
    let buf: [byte; 3640] = ([byte; 3640])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3644() {
    let buf: [byte; 3644] = ([byte; 3644])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3648() {
    let buf: [byte; 3648] = ([byte; 3648])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3652() {
    let buf: [byte; 3652] = ([byte; 3652])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3656() {
    let buf: [byte; 3656] = ([byte; 3656])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3660() {
    let buf: [byte; 3660] = ([byte; 3660])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3664() {
    let buf: [byte; 3664] = ([byte; 3664])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3668() {
    let buf: [byte; 3668] = ([byte; 3668])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3672() {
    let buf: [byte; 3672] = ([byte; 3672])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3676() {
    let buf: [byte; 3676] = ([byte; 3676])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3680() {
    let buf: [byte; 3680] = ([byte; 3680])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3684() {
    let buf: [byte; 3684] = ([byte; 3684])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3688() {
    let buf: [byte; 3688] = ([byte; 3688])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3692() {
    let buf: [byte; 3692] = ([byte; 3692])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3696() {
    let buf: [byte; 3696] = ([byte; 3696])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3700() {
    let buf: [byte; 3700] = ([byte; 3700])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3704() {
    let buf: [byte; 3704] = ([byte; 3704])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3708() {
    let buf: [byte; 3708] = ([byte; 3708])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3712() {
    let buf: [byte; 3712] = ([byte; 3712])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3716() {
    let buf: [byte; 3716] = ([byte; 3716])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3720() {
    let buf: [byte; 3720] = ([byte; 3720])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3724() {
    let buf: [byte; 3724] = ([byte; 3724])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3728() {
    let buf: [byte; 3728] = ([byte; 3728])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3732() {
    let buf: [byte; 3732] = ([byte; 3732])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3736() {
    let buf: [byte; 3736] = ([byte; 3736])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3740() {
    let buf: [byte; 3740] = ([byte; 3740])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3744() {
    let buf: [byte; 3744] = ([byte; 3744])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3748() {
    let buf: [byte; 3748] = ([byte; 3748])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3752() {
    let buf: [byte; 3752] = ([byte; 3752])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3756() {
    let buf: [byte; 3756] = ([byte; 3756])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3760() {
    let buf: [byte; 3760] = ([byte; 3760])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3764() {
    let buf: [byte; 3764] = ([byte; 3764])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3768() {
    let buf: [byte; 3768] = ([byte; 3768])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3772() {
    let buf: [byte; 3772] = ([byte; 3772])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3776() {
    let buf: [byte; 3776] = ([byte; 3776])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3780() {
    let buf: [byte; 3780] = ([byte; 3780])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3784() {
    let buf: [byte; 3784] = ([byte; 3784])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3788() {
    let buf: [byte; 3788] = ([byte; 3788])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3792() {
    let buf: [byte; 3792] = ([byte; 3792])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3796() {
    let buf: [byte; 3796] = ([byte; 3796])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3800() {
    let buf: [byte; 3800] = ([byte; 3800])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3804() {
    let buf: [byte; 3804] = ([byte; 3804])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3808() {
    let buf: [byte; 3808] = ([byte; 3808])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3812() {
    let buf: [byte; 3812] = ([byte; 3812])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3816() {
    let buf: [byte; 3816] = ([byte; 3816])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3820() {
    let buf: [byte; 3820] = ([byte; 3820])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3824() {
    let buf: [byte; 3824] = ([byte; 3824])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3828() {
    let buf: [byte; 3828] = ([byte; 3828])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3832() {
    let buf: [byte; 3832] = ([byte; 3832])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3836() {
    let buf: [byte; 3836] = ([byte; 3836])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3840() {
    let buf: [byte; 3840] = ([byte; 3840])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3844() {
    let buf: [byte; 3844] = ([byte; 3844])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3848() {
    let buf: [byte; 3848] = ([byte; 3848])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3852() {
    let buf: [byte; 3852] = ([byte; 3852])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3856() {
    let buf: [byte; 3856] = ([byte; 3856])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3860() {
    let buf: [byte; 3860] = ([byte; 3860])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3864() {
    let buf: [byte; 3864] = ([byte; 3864])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3868() {
    let buf: [byte; 3868] = ([byte; 3868])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3872() {
    let buf: [byte; 3872] = ([byte; 3872])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3876() {
    let buf: [byte; 3876] = ([byte; 3876])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3880() {
    let buf: [byte; 3880] = ([byte; 3880])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3884() {
    let buf: [byte; 3884] = ([byte; 3884])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3888() {
    let buf: [byte; 3888] = ([byte; 3888])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3892() {
    let buf: [byte; 3892] = ([byte; 3892])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3896() {
    let buf: [byte; 3896] = ([byte; 3896])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3900() {
    let buf: [byte; 3900] = ([byte; 3900])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3904() {
    let buf: [byte; 3904] = ([byte; 3904])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3908() {
    let buf: [byte; 3908] = ([byte; 3908])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3912() {
    let buf: [byte; 3912] = ([byte; 3912])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3916() {
    let buf: [byte; 3916] = ([byte; 3916])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3920() {
    let buf: [byte; 3920] = ([byte; 3920])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3924() {
    let buf: [byte; 3924] = ([byte; 3924])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3928() {
    let buf: [byte; 3928] = ([byte; 3928])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3932() {
    let buf: [byte; 3932] = ([byte; 3932])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3936() {
    let buf: [byte; 3936] = ([byte; 3936])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3940() {
    let buf: [byte; 3940] = ([byte; 3940])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3944() {
    let buf: [byte; 3944] = ([byte; 3944])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3948() {
    let buf: [byte; 3948] = ([byte; 3948])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3952() {
    let buf: [byte; 3952] = ([byte; 3952])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3956() {
    let buf: [byte; 3956] = ([byte; 3956])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3960() {
    let buf: [byte; 3960] = ([byte; 3960])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3964() {
    let buf: [byte; 3964] = ([byte; 3964])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3968() {
    let buf: [byte; 3968] = ([byte; 3968])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3972() {
    let buf: [byte; 3972] = ([byte; 3972])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3976() {
    let buf: [byte; 3976] = ([byte; 3976])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3980() {
    let buf: [byte; 3980] = ([byte; 3980])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3984() {
    let buf: [byte; 3984] = ([byte; 3984])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3988() {
    let buf: [byte; 3988] = ([byte; 3988])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3992() {
    let buf: [byte; 3992] = ([byte; 3992])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack3996() {
    let buf: [byte; 3996] = ([byte; 3996])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4000() {
    let buf: [byte; 4000] = ([byte; 4000])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4004() {
    let buf: [byte; 4004] = ([byte; 4004])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4008() {
    let buf: [byte; 4008] = ([byte; 4008])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4012() {
    let buf: [byte; 4012] = ([byte; 4012])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4016() {
    let buf: [byte; 4016] = ([byte; 4016])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4020() {
    let buf: [byte; 4020] = ([byte; 4020])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4024() {
    let buf: [byte; 4024] = ([byte; 4024])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4028() {
    let buf: [byte; 4028] = ([byte; 4028])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4032() {
    let buf: [byte; 4032] = ([byte; 4032])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4036() {
    let buf: [byte; 4036] = ([byte; 4036])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4040() {
    let buf: [byte; 4040] = ([byte; 4040])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4044() {
    let buf: [byte; 4044] = ([byte; 4044])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4048() {
    let buf: [byte; 4048] = ([byte; 4048])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4052() {
    let buf: [byte; 4052] = ([byte; 4052])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4056() {
    let buf: [byte; 4056] = ([byte; 4056])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4060() {
    let buf: [byte; 4060] = ([byte; 4060])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4064() {
    let buf: [byte; 4064] = ([byte; 4064])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4068() {
    let buf: [byte; 4068] = ([byte; 4068])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4072() {
    let buf: [byte; 4072] = ([byte; 4072])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4076() {
    let buf: [byte; 4076] = ([byte; 4076])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4080() {
    let buf: [byte; 4080] = ([byte; 4080])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4084() {
    let buf: [byte; 4084] = ([byte; 4084])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4088() {
    let buf: [byte; 4088] = ([byte; 4088])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4092() {
    let buf: [byte; 4092] = ([byte; 4092])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4096() {
    let buf: [byte; 4096] = ([byte; 4096])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4100() {
    let buf: [byte; 4100] = ([byte; 4100])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4104() {
    let buf: [byte; 4104] = ([byte; 4104])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4108() {
    let buf: [byte; 4108] = ([byte; 4108])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4112() {
    let buf: [byte; 4112] = ([byte; 4112])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4116() {
    let buf: [byte; 4116] = ([byte; 4116])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4120() {
    let buf: [byte; 4120] = ([byte; 4120])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4124() {
    let buf: [byte; 4124] = ([byte; 4124])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4128() {
    let buf: [byte; 4128] = ([byte; 4128])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4132() {
    let buf: [byte; 4132] = ([byte; 4132])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4136() {
    let buf: [byte; 4136] = ([byte; 4136])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4140() {
    let buf: [byte; 4140] = ([byte; 4140])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4144() {
    let buf: [byte; 4144] = ([byte; 4144])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4148() {
    let buf: [byte; 4148] = ([byte; 4148])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4152() {
    let buf: [byte; 4152] = ([byte; 4152])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4156() {
    let buf: [byte; 4156] = ([byte; 4156])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4160() {
    let buf: [byte; 4160] = ([byte; 4160])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4164() {
    let buf: [byte; 4164] = ([byte; 4164])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4168() {
    let buf: [byte; 4168] = ([byte; 4168])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4172() {
    let buf: [byte; 4172] = ([byte; 4172])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4176() {
    let buf: [byte; 4176] = ([byte; 4176])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4180() {
    let buf: [byte; 4180] = ([byte; 4180])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4184() {
    let buf: [byte; 4184] = ([byte; 4184])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4188() {
    let buf: [byte; 4188] = ([byte; 4188])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4192() {
    let buf: [byte; 4192] = ([byte; 4192])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4196() {
    let buf: [byte; 4196] = ([byte; 4196])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4200() {
    let buf: [byte; 4200] = ([byte; 4200])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4204() {
    let buf: [byte; 4204] = ([byte; 4204])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4208() {
    let buf: [byte; 4208] = ([byte; 4208])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4212() {
    let buf: [byte; 4212] = ([byte; 4212])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4216() {
    let buf: [byte; 4216] = ([byte; 4216])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4220() {
    let buf: [byte; 4220] = ([byte; 4220])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4224() {
    let buf: [byte; 4224] = ([byte; 4224])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4228() {
    let buf: [byte; 4228] = ([byte; 4228])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4232() {
    let buf: [byte; 4232] = ([byte; 4232])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4236() {
    let buf: [byte; 4236] = ([byte; 4236])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4240() {
    let buf: [byte; 4240] = ([byte; 4240])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4244() {
    let buf: [byte; 4244] = ([byte; 4244])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4248() {
    let buf: [byte; 4248] = ([byte; 4248])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4252() {
    let buf: [byte; 4252] = ([byte; 4252])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4256() {
    let buf: [byte; 4256] = ([byte; 4256])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4260() {
    let buf: [byte; 4260] = ([byte; 4260])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4264() {
    let buf: [byte; 4264] = ([byte; 4264])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4268() {
    let buf: [byte; 4268] = ([byte; 4268])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4272() {
    let buf: [byte; 4272] = ([byte; 4272])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4276() {
    let buf: [byte; 4276] = ([byte; 4276])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4280() {
    let buf: [byte; 4280] = ([byte; 4280])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4284() {
    let buf: [byte; 4284] = ([byte; 4284])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4288() {
    let buf: [byte; 4288] = ([byte; 4288])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4292() {
    let buf: [byte; 4292] = ([byte; 4292])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4296() {
    let buf: [byte; 4296] = ([byte; 4296])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4300() {
    let buf: [byte; 4300] = ([byte; 4300])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4304() {
    let buf: [byte; 4304] = ([byte; 4304])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4308() {
    let buf: [byte; 4308] = ([byte; 4308])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4312() {
    let buf: [byte; 4312] = ([byte; 4312])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4316() {
    let buf: [byte; 4316] = ([byte; 4316])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4320() {
    let buf: [byte; 4320] = ([byte; 4320])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4324() {
    let buf: [byte; 4324] = ([byte; 4324])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4328() {
    let buf: [byte; 4328] = ([byte; 4328])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4332() {
    let buf: [byte; 4332] = ([byte; 4332])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4336() {
    let buf: [byte; 4336] = ([byte; 4336])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4340() {
    let buf: [byte; 4340] = ([byte; 4340])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4344() {
    let buf: [byte; 4344] = ([byte; 4344])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4348() {
    let buf: [byte; 4348] = ([byte; 4348])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4352() {
    let buf: [byte; 4352] = ([byte; 4352])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4356() {
    let buf: [byte; 4356] = ([byte; 4356])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4360() {
    let buf: [byte; 4360] = ([byte; 4360])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4364() {
    let buf: [byte; 4364] = ([byte; 4364])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4368() {
    let buf: [byte; 4368] = ([byte; 4368])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4372() {
    let buf: [byte; 4372] = ([byte; 4372])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4376() {
    let buf: [byte; 4376] = ([byte; 4376])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4380() {
    let buf: [byte; 4380] = ([byte; 4380])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4384() {
    let buf: [byte; 4384] = ([byte; 4384])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4388() {
    let buf: [byte; 4388] = ([byte; 4388])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4392() {
    let buf: [byte; 4392] = ([byte; 4392])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4396() {
    let buf: [byte; 4396] = ([byte; 4396])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4400() {
    let buf: [byte; 4400] = ([byte; 4400])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4404() {
    let buf: [byte; 4404] = ([byte; 4404])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4408() {
    let buf: [byte; 4408] = ([byte; 4408])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4412() {
    let buf: [byte; 4412] = ([byte; 4412])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4416() {
    let buf: [byte; 4416] = ([byte; 4416])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4420() {
    let buf: [byte; 4420] = ([byte; 4420])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4424() {
    let buf: [byte; 4424] = ([byte; 4424])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4428() {
    let buf: [byte; 4428] = ([byte; 4428])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4432() {
    let buf: [byte; 4432] = ([byte; 4432])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4436() {
    let buf: [byte; 4436] = ([byte; 4436])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4440() {
    let buf: [byte; 4440] = ([byte; 4440])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4444() {
    let buf: [byte; 4444] = ([byte; 4444])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4448() {
    let buf: [byte; 4448] = ([byte; 4448])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4452() {
    let buf: [byte; 4452] = ([byte; 4452])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4456() {
    let buf: [byte; 4456] = ([byte; 4456])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4460() {
    let buf: [byte; 4460] = ([byte; 4460])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4464() {
    let buf: [byte; 4464] = ([byte; 4464])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4468() {
    let buf: [byte; 4468] = ([byte; 4468])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4472() {
    let buf: [byte; 4472] = ([byte; 4472])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4476() {
    let buf: [byte; 4476] = ([byte; 4476])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4480() {
    let buf: [byte; 4480] = ([byte; 4480])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4484() {
    let buf: [byte; 4484] = ([byte; 4484])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4488() {
    let buf: [byte; 4488] = ([byte; 4488])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4492() {
    let buf: [byte; 4492] = ([byte; 4492])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4496() {
    let buf: [byte; 4496] = ([byte; 4496])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4500() {
    let buf: [byte; 4500] = ([byte; 4500])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4504() {
    let buf: [byte; 4504] = ([byte; 4504])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4508() {
    let buf: [byte; 4508] = ([byte; 4508])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4512() {
    let buf: [byte; 4512] = ([byte; 4512])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4516() {
    let buf: [byte; 4516] = ([byte; 4516])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4520() {
    let buf: [byte; 4520] = ([byte; 4520])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4524() {
    let buf: [byte; 4524] = ([byte; 4524])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4528() {
    let buf: [byte; 4528] = ([byte; 4528])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4532() {
    let buf: [byte; 4532] = ([byte; 4532])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4536() {
    let buf: [byte; 4536] = ([byte; 4536])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4540() {
    let buf: [byte; 4540] = ([byte; 4540])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4544() {
    let buf: [byte; 4544] = ([byte; 4544])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4548() {
    let buf: [byte; 4548] = ([byte; 4548])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4552() {
    let buf: [byte; 4552] = ([byte; 4552])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4556() {
    let buf: [byte; 4556] = ([byte; 4556])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4560() {
    let buf: [byte; 4560] = ([byte; 4560])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4564() {
    let buf: [byte; 4564] = ([byte; 4564])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4568() {
    let buf: [byte; 4568] = ([byte; 4568])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4572() {
    let buf: [byte; 4572] = ([byte; 4572])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4576() {
    let buf: [byte; 4576] = ([byte; 4576])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4580() {
    let buf: [byte; 4580] = ([byte; 4580])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4584() {
    let buf: [byte; 4584] = ([byte; 4584])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4588() {
    let buf: [byte; 4588] = ([byte; 4588])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4592() {
    let buf: [byte; 4592] = ([byte; 4592])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4596() {
    let buf: [byte; 4596] = ([byte; 4596])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4600() {
    let buf: [byte; 4600] = ([byte; 4600])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4604() {
    let buf: [byte; 4604] = ([byte; 4604])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4608() {
    let buf: [byte; 4608] = ([byte; 4608])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4612() {
    let buf: [byte; 4612] = ([byte; 4612])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4616() {
    let buf: [byte; 4616] = ([byte; 4616])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4620() {
    let buf: [byte; 4620] = ([byte; 4620])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4624() {
    let buf: [byte; 4624] = ([byte; 4624])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4628() {
    let buf: [byte; 4628] = ([byte; 4628])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4632() {
    let buf: [byte; 4632] = ([byte; 4632])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4636() {
    let buf: [byte; 4636] = ([byte; 4636])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4640() {
    let buf: [byte; 4640] = ([byte; 4640])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4644() {
    let buf: [byte; 4644] = ([byte; 4644])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4648() {
    let buf: [byte; 4648] = ([byte; 4648])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4652() {
    let buf: [byte; 4652] = ([byte; 4652])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4656() {
    let buf: [byte; 4656] = ([byte; 4656])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4660() {
    let buf: [byte; 4660] = ([byte; 4660])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4664() {
    let buf: [byte; 4664] = ([byte; 4664])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4668() {
    let buf: [byte; 4668] = ([byte; 4668])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4672() {
    let buf: [byte; 4672] = ([byte; 4672])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4676() {
    let buf: [byte; 4676] = ([byte; 4676])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4680() {
    let buf: [byte; 4680] = ([byte; 4680])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4684() {
    let buf: [byte; 4684] = ([byte; 4684])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4688() {
    let buf: [byte; 4688] = ([byte; 4688])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4692() {
    let buf: [byte; 4692] = ([byte; 4692])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4696() {
    let buf: [byte; 4696] = ([byte; 4696])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4700() {
    let buf: [byte; 4700] = ([byte; 4700])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4704() {
    let buf: [byte; 4704] = ([byte; 4704])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4708() {
    let buf: [byte; 4708] = ([byte; 4708])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4712() {
    let buf: [byte; 4712] = ([byte; 4712])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4716() {
    let buf: [byte; 4716] = ([byte; 4716])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4720() {
    let buf: [byte; 4720] = ([byte; 4720])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4724() {
    let buf: [byte; 4724] = ([byte; 4724])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4728() {
    let buf: [byte; 4728] = ([byte; 4728])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4732() {
    let buf: [byte; 4732] = ([byte; 4732])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4736() {
    let buf: [byte; 4736] = ([byte; 4736])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4740() {
    let buf: [byte; 4740] = ([byte; 4740])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4744() {
    let buf: [byte; 4744] = ([byte; 4744])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4748() {
    let buf: [byte; 4748] = ([byte; 4748])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4752() {
    let buf: [byte; 4752] = ([byte; 4752])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4756() {
    let buf: [byte; 4756] = ([byte; 4756])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4760() {
    let buf: [byte; 4760] = ([byte; 4760])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4764() {
    let buf: [byte; 4764] = ([byte; 4764])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4768() {
    let buf: [byte; 4768] = ([byte; 4768])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4772() {
    let buf: [byte; 4772] = ([byte; 4772])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4776() {
    let buf: [byte; 4776] = ([byte; 4776])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4780() {
    let buf: [byte; 4780] = ([byte; 4780])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4784() {
    let buf: [byte; 4784] = ([byte; 4784])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4788() {
    let buf: [byte; 4788] = ([byte; 4788])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4792() {
    let buf: [byte; 4792] = ([byte; 4792])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4796() {
    let buf: [byte; 4796] = ([byte; 4796])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4800() {
    let buf: [byte; 4800] = ([byte; 4800])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4804() {
    let buf: [byte; 4804] = ([byte; 4804])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4808() {
    let buf: [byte; 4808] = ([byte; 4808])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4812() {
    let buf: [byte; 4812] = ([byte; 4812])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4816() {
    let buf: [byte; 4816] = ([byte; 4816])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4820() {
    let buf: [byte; 4820] = ([byte; 4820])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4824() {
    let buf: [byte; 4824] = ([byte; 4824])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4828() {
    let buf: [byte; 4828] = ([byte; 4828])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4832() {
    let buf: [byte; 4832] = ([byte; 4832])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4836() {
    let buf: [byte; 4836] = ([byte; 4836])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4840() {
    let buf: [byte; 4840] = ([byte; 4840])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4844() {
    let buf: [byte; 4844] = ([byte; 4844])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4848() {
    let buf: [byte; 4848] = ([byte; 4848])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4852() {
    let buf: [byte; 4852] = ([byte; 4852])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4856() {
    let buf: [byte; 4856] = ([byte; 4856])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4860() {
    let buf: [byte; 4860] = ([byte; 4860])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4864() {
    let buf: [byte; 4864] = ([byte; 4864])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4868() {
    let buf: [byte; 4868] = ([byte; 4868])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4872() {
    let buf: [byte; 4872] = ([byte; 4872])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4876() {
    let buf: [byte; 4876] = ([byte; 4876])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4880() {
    let buf: [byte; 4880] = ([byte; 4880])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4884() {
    let buf: [byte; 4884] = ([byte; 4884])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4888() {
    let buf: [byte; 4888] = ([byte; 4888])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4892() {
    let buf: [byte; 4892] = ([byte; 4892])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4896() {
    let buf: [byte; 4896] = ([byte; 4896])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4900() {
    let buf: [byte; 4900] = ([byte; 4900])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4904() {
    let buf: [byte; 4904] = ([byte; 4904])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4908() {
    let buf: [byte; 4908] = ([byte; 4908])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4912() {
    let buf: [byte; 4912] = ([byte; 4912])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4916() {
    let buf: [byte; 4916] = ([byte; 4916])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4920() {
    let buf: [byte; 4920] = ([byte; 4920])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4924() {
    let buf: [byte; 4924] = ([byte; 4924])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4928() {
    let buf: [byte; 4928] = ([byte; 4928])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4932() {
    let buf: [byte; 4932] = ([byte; 4932])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4936() {
    let buf: [byte; 4936] = ([byte; 4936])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4940() {
    let buf: [byte; 4940] = ([byte; 4940])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4944() {
    let buf: [byte; 4944] = ([byte; 4944])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4948() {
    let buf: [byte; 4948] = ([byte; 4948])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4952() {
    let buf: [byte; 4952] = ([byte; 4952])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4956() {
    let buf: [byte; 4956] = ([byte; 4956])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4960() {
    let buf: [byte; 4960] = ([byte; 4960])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4964() {
    let buf: [byte; 4964] = ([byte; 4964])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4968() {
    let buf: [byte; 4968] = ([byte; 4968])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4972() {
    let buf: [byte; 4972] = ([byte; 4972])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4976() {
    let buf: [byte; 4976] = ([byte; 4976])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4980() {
    let buf: [byte; 4980] = ([byte; 4980])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4984() {
    let buf: [byte; 4984] = ([byte; 4984])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4988() {
    let buf: [byte; 4988] = ([byte; 4988])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4992() {
    let buf: [byte; 4992] = ([byte; 4992])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack4996() {
    let buf: [byte; 4996] = ([byte; 4996])::zero()
    use(buf[..])
    c::call_go_stack_check()
}

function stack5000() {
    let buf: [byte; 5000] = ([byte; 5000])::zero()
    use(buf[..])
    c::call_go_stack_check()
}
