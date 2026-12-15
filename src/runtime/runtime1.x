// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/runtime1.x
module runtime

import internal.abi
import internal.bytealg
import internal.goarch
import internal.godebugs
import internal.runtime.atomic
import internal.strconv
import unsafe

const TRACEBACK_CRASH = 1

const TRACEBACK_ALL = 2

const TRACEBACK_SHIFT = 2

let mutable traceback_cache: uint32 = 2 << TRACEBACK_SHIFT

let mutable traceback_env: uint32

// gotraceback returns the current traceback settings.
// If level is 0, suppress all tracebacks.
// If level is 1, show tracebacks, but exclude runtime frames.
// If level is 2, show tracebacks including runtime frames.
// If all is set, print all task stacks. Otherwise, print just the current task.
// If crash is set, crash (core dump, etc) after tracebacking.
//x:nosplit
function gotraceback() -> (int32, boolean, boolean) {
    let mutable level: int32 = 0
    let mutable all: boolean = false
    let mutable crash: boolean = false
    let gp = getg_inner()
    let t = atomic::load(&traceback_cache)
    crash = t & TRACEBACK_CRASH != 0
    all = gp.m.throwing > THROW_TYPE_USER or t & TRACEBACK_ALL != 0
    if gp.m.traceback != 0 {
        level = gp.m.traceback as int32
    } else if gp.m.throwing >= THROW_TYPE_RUNTIME {
        level = 2
    } else {
        level = (t >> TRACEBACK_SHIFT) as int32
    }
    return (level, all, crash)
}

let mutable argc: int32

let mutable argv: &&byte

// nosplit for use in linux startup sysargs.
//x:nosplit
function argv_index(argv: &&byte, i: int32) -> &byte {
    return *(add(argv as unsafe::Pointer, (i as uintptr) * goarch::PTR_SIZE) as &&byte)
}

function args(c: int32, v: &&byte) {
    argc = c
    argv = v
    sysargs(c, v)
}

function goargs() {
    if GOOS == "windows" {
        return
    }
    argslice = ([string])::with_length(argc)
    {
        let mutable i = 0 as int32
        while i < argc {
            argslice[i] = gostringnocopy(argv_index(argv, i))
            i += 1
        }
    }
}

function goenvs_unix() {
    let mutable n = 0 as int32
    while argv_index(argv, argc + 1 + n) != nil {
        n += 1
    }
    envs_inner = ([string])::with_length(n)
    {
        let mutable i = 0 as int32
        while i < n {
            envs_inner[i] = gostring(argv_index(argv, argc + 1 + i))
            i += 1
        }
    }
}

function environ() -> [string] {
    return envs_inner
}

// TODO: These should be locals in testAtomic64, but we don't 8-byte
// align stack variables on 386.
let mutable test_z64: uint64

let mutable test_x64: uint64

//x:linkname test_atomic64 runtime.testAtomic64
function test_atomic64() {
    test_z64 = 42
    test_x64 = 0
    if atomic::cas64(&test_z64, test_x64, 1) {
        throw("cas64 failed")
    }
    if test_x64 != 0 {
        throw("cas64 failed")
    }
    test_x64 = 42
    if not atomic::cas64(&test_z64, test_x64, 1) {
        throw("cas64 failed")
    }
    if test_x64 != 42 or test_z64 != 1 {
        throw("cas64 failed")
    }
    if atomic::load64(&test_z64) != 1 {
        throw("load64 failed")
    }
    atomic::store64(&test_z64, (1 << 40) + 1)
    if atomic::load64(&test_z64) != (1 << 40) + 1 {
        throw("store64 failed")
    }
    if atomic::xadd64(&test_z64, (1 << 40) + 1) != (2 << 40) + 2 {
        throw("xadd64 failed")
    }
    if atomic::load64(&test_z64) != (2 << 40) + 2 {
        throw("xadd64 failed")
    }
    if atomic::xchg64(&test_z64, (3 << 40) + 3) != (2 << 40) + 2 {
        throw("xchg64 failed")
    }
    if atomic::load64(&test_z64) != (3 << 40) + 3 {
        throw("xchg64 failed")
    }
}

function check() {
    let a: int8 = 0
    let b: uint8 = 0
    let c: int16 = 0
    let d: uint16 = 0
    let e: int32 = 0
    let f: uint32 = 0
    let g: int64 = 0
    let h: uint64 = 0
    let mutable i: float32 = 0.0
    let mutable i1: float32 = 0.0
    let mutable j: float = 0.0
    let mutable j1: float = 0.0
    let k: unsafe::Pointer = nil
    let l: &uint16 = nil
    let mutable m: [byte; 4] = ([byte; 4])::zero()
    struct X1t {
        x: uint8,
    }
    struct Y1t {
        x1: X1t,
        y: uint8,
    }
    let x1 = X1t {}
    let y1 = Y1t {}
    if unsafe::sizeof(a) != 1 {
        throw("bad a")
    }
    if unsafe::sizeof(b) != 1 {
        throw("bad b")
    }
    if unsafe::sizeof(c) != 2 {
        throw("bad c")
    }
    if unsafe::sizeof(d) != 2 {
        throw("bad d")
    }
    if unsafe::sizeof(e) != 4 {
        throw("bad e")
    }
    if unsafe::sizeof(f) != 4 {
        throw("bad f")
    }
    if unsafe::sizeof(g) != 8 {
        throw("bad g")
    }
    if unsafe::sizeof(h) != 8 {
        throw("bad h")
    }
    if unsafe::sizeof(i) != 4 {
        throw("bad i")
    }
    if unsafe::sizeof(j) != 8 {
        throw("bad j")
    }
    if unsafe::sizeof(k) != goarch::PTR_SIZE {
        throw("bad k")
    }
    if unsafe::sizeof(l) != goarch::PTR_SIZE {
        throw("bad l")
    }
    if unsafe::sizeof(x1) != 1 {
        throw("bad unsafe.Sizeof x1")
    }
    if unsafe::offsetof(y1.y) != 1 {
        throw("bad offsetof y1.y")
    }
    if unsafe::sizeof(y1) != 2 {
        throw("bad unsafe.Sizeof y1")
    }
    let mutable z: uint32 = 0
    z = 1
    if not atomic::cas(&z, 1, 2) {
        throw("cas1")
    }
    if z != 2 {
        throw("cas2")
    }
    z = 4
    if atomic::cas(&z, 5, 6) {
        throw("cas3")
    }
    if z != 4 {
        throw("cas4")
    }
    z = 0xffffffff
    if not atomic::cas(&z, 0xffffffff, 0xfffffffe) {
        throw("cas5")
    }
    if z != 0xfffffffe {
        throw("cas6")
    }
    m = ([byte; 4]) { 1, 1, 1, 1 }
    atomic::or8(&m[1], 0xf0)
    if m[0] != 1 or m[1] != 0xf1 or m[2] != 1 or m[3] != 1 {
        throw("atomicor8")
    }
    m = ([byte; 4]) { 0xff, 0xff, 0xff, 0xff }
    atomic::and8(&m[1], 0x1)
    if m[0] != 0xff or m[1] != 0x1 or m[2] != 0xff or m[3] != 0xff {
        throw("atomicand8")
    }
    *((&j) as unsafe::Pointer as &uint64) = ~(0 as uint64)
    if j == j {
        throw("float64nan")
    }
    if not (j != j) {
        throw("float64nan1")
    }
    *((&j1) as unsafe::Pointer as &uint64) = ~(1 as uint64)
    if j == j1 {
        throw("float64nan2")
    }
    if not (j != j1) {
        throw("float64nan3")
    }
    *((&i) as unsafe::Pointer as &uint32) = ~(0 as uint32)
    if i == i {
        throw("float32nan")
    }
    if i == i {
        throw("float32nan1")
    }
    *((&i1) as unsafe::Pointer as &uint32) = ~(1 as uint32)
    if i == i1 {
        throw("float32nan2")
    }
    if i == i1 {
        throw("float32nan3")
    }
    test_atomic64()
    if FIXED_STACK != round2(FIXED_STACK) {
        throw("FixedStack is not power-of-2")
    }
}

struct DbgVar {
    name: string,
    value: &int32,
    atomic: &atomic::Int32,
    def: int32,
}

// Holds variables parsed from GODEBUG env var,
// except for "memprofilerate" since there is an
// existing int var for that value, which may
// already have an initial value.
let mutable debug: struct { cgocheck: int32, clobberfree: int32, containermaxprocs: int32, decoratemappings: int32, disablethp: int32, dontfreezetheworld: int32, efence: int32, gccheckmark: int32, gcpacertrace: int32, gcshrinkstackoff: int32, gcstoptheworld: int32, gctrace: int32, invalidptr: int32, madvdontneed: int32, scavtrace: int32, scheddetail: int32, schedtrace: int32, tracebackancestors: int32, updatemaxprocs: int32, asyncpreemptoff: int32, harddecommit: int32, adaptivestackstart: int32, tracefpunwindoff: int32, traceadvanceperiod: int32, trace_check_stack_ownership: int32, profstackdepth: int32, dataindependenttiming: int32, malloc: boolean, inittrace: int32, sbrk: int32, checkfinalizers: int32, traceallocfree: atomic::Int32, panicnil: atomic::Int32, tracebacklabels: atomic::Int32 }

let dbgvars: [&DbgVar] = [
    &DbgVar { name: "adaptivestackstart", value: &debug.adaptivestackstart },
    &DbgVar { name: "asyncpreemptoff", value: &debug.asyncpreemptoff },
    &DbgVar { name: "cgocheck", value: &debug.cgocheck },
    &DbgVar { name: "clobberfree", value: &debug.clobberfree },
    &DbgVar { name: "containermaxprocs", value: &debug.containermaxprocs, def: 1 },
    &DbgVar { name: "dataindependenttiming", value: &debug.dataindependenttiming },
    &DbgVar { name: "decoratemappings", value: &debug.decoratemappings, def: 1 },
    &DbgVar { name: "disablethp", value: &debug.disablethp },
    &DbgVar { name: "dontfreezetheworld", value: &debug.dontfreezetheworld },
    &DbgVar { name: "checkfinalizers", value: &debug.checkfinalizers },
    &DbgVar { name: "efence", value: &debug.efence },
    &DbgVar { name: "gccheckmark", value: &debug.gccheckmark },
    &DbgVar { name: "gcpacertrace", value: &debug.gcpacertrace },
    &DbgVar { name: "gcshrinkstackoff", value: &debug.gcshrinkstackoff },
    &DbgVar { name: "gcstoptheworld", value: &debug.gcstoptheworld },
    &DbgVar { name: "gctrace", value: &debug.gctrace },
    &DbgVar { name: "harddecommit", value: &debug.harddecommit },
    &DbgVar { name: "inittrace", value: &debug.inittrace },
    &DbgVar { name: "invalidptr", value: &debug.invalidptr },
    &DbgVar { name: "madvdontneed", value: &debug.madvdontneed },
    &DbgVar { name: "panicnil", atomic: &debug.panicnil },
    &DbgVar { name: "profstackdepth", value: &debug.profstackdepth, def: 128 },
    &DbgVar { name: "sbrk", value: &debug.sbrk },
    &DbgVar { name: "scavtrace", value: &debug.scavtrace },
    &DbgVar { name: "scheddetail", value: &debug.scheddetail },
    &DbgVar { name: "schedtrace", value: &debug.schedtrace },
    &DbgVar { name: "traceadvanceperiod", value: &debug.traceadvanceperiod },
    &DbgVar { name: "traceallocfree", atomic: &debug.traceallocfree },
    &DbgVar { name: "tracecheckstackownership", value: &debug.trace_check_stack_ownership },
    &DbgVar { name: "tracebackancestors", value: &debug.tracebackancestors },
    &DbgVar { name: "tracebacklabels", atomic: &debug.tracebacklabels, def: 1 },
    &DbgVar { name: "tracefpunwindoff", value: &debug.tracefpunwindoff },
    &DbgVar { name: "updatemaxprocs", value: &debug.updatemaxprocs, def: 1 }
]

//x:linkname parse_runtime_debug_vars runtime.parseRuntimeDebugVars
function parse_runtime_debug_vars(godebug: string) {
    debug.cgocheck = 1
    debug.invalidptr = 1
    debug.adaptivestackstart = 1
    if GOOS == "linux" {
        debug.madvdontneed = 1
    }
    debug.traceadvanceperiod = DEFAULT_TRACE_ADVANCE_PERIOD
    for v in dbgvars {
        if v.def != 0 {
            if v.value != nil {
                *v.value = v.def
            } else if v.atomic != nil {
                v.atomic.store(v.def)
            }
        }
    }
    parsegodebug(godebug_default, nil)
    parsegodebug(godebug, nil)
    debug.malloc = debug.inittrace | debug.sbrk | debug.checkfinalizers != 0
    debug.profstackdepth = min(debug.profstackdepth, MAX_PROF_STACK_DEPTH)
    if debug.gccheckmark > 0 {
        debug.asyncpreemptoff = 1
    }
}

//x:linkname finish_debug_vars_setup runtime.finishDebugVarsSetup
function finish_debug_vars_setup() {
    let mutable p = &string::zero()
    *p = gogetenv("GODEBUG")
    godebug_env.store(p)
    set_traceback(gogetenv("GOTRACEBACK"))
    traceback_env = traceback_cache
}

// reparsedebugvars reparses the runtime's debug variables
// because the environment variable has been changed to env.
function reparsedebugvars(env: string) {
    let seen = ({string: boolean})::new()
    parsegodebug(env, seen)
    parsegodebug(godebug_default, seen)
    for v in dbgvars {
        if v.atomic != nil and not seen[v.name] {
            v.atomic.store(0)
        }
    }
}

//x:linkname invalid_godebug runtime.invalidGODEBUG
// If an invalid GODEBUG setting is found during startup time,
// invalidGODEBUG is set to that setting so it can be reported
// when initialization has progressed sufficiently.
let mutable invalid_godebug: struct { key: string, value: string, removed: integer }

// parsegodebug parses the godebug string, updating variables listed in dbgvars.
// If seen == nil, this is startup time and we process the string left to right
// overwriting older settings with newer ones.
// If seen != nil, $GODEBUG has changed and we are doing an
// incremental update. To avoid flapping in the case where a value is
// set multiple times (perhaps in the default and the environment,
// or perhaps twice in the environment), we process the string right-to-left
// and only change values not already seen. After doing this for both
// the environment and the default settings, the caller must also call
// cleargodebug(seen) to reset any now-unset values back to their defaults.
function parsegodebug(godebug: string, mutable seen: {string: boolean}) {
    {
        let mutable p = godebug
        while p != "" {
            let mutable field: string = ""
            if seen == nil {
                let i = bytealg::index_byte_string(p, ',')
                if i < 0 {
                    (field, p) = (p, "")
                } else {
                    (field, p) = (p[..<i], p[i + 1..])
                }
            } else {
                let mutable i = p.length() - 1
                while i >= 0 and p[i] != ',' {
                    i -= 1
                }
                if i < 0 {
                    (p, field) = ("", p)
                } else {
                    (p, field) = (p[..<i], p[i + 1..])
                }
            }
            let i = bytealg::index_byte_string(field, '=')
            if i < 0 {
                continue
            }
            let key = field[..<i]
            let value = field[i + 1..]
            if seen == nil {
                for info in godebugs::removed {
                    if info.name == key {
                        if info.old(value) {
                            invalid_godebug.key = key
                            invalid_godebug.value = value
                            invalid_godebug.removed = info.removed
                            return
                        }
                        break
                    }
                }
            }
            if seen[key] {
                continue
            }
            if seen != nil {
                seen[key] = true
            }
            if seen == nil and key == "memprofilerate" {
                {
                    let (n, err) = strconv::atoi(value)
                    if err == nil {
                        mem_profile_rate = n
                    }
                }
            } else {
                for v in dbgvars {
                    if v.name == key {
                        {
                            let (n, err) = strconv::parse_int(value, 10, 32)
                            if err == nil {
                                if seen == nil and v.value != nil {
                                    *v.value = n as int32
                                } else if v.atomic != nil {
                                    v.atomic.store(n as int32)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if debug.cgocheck > 1 {
        throw("cgocheck > 1 mode is no longer supported at runtime. Use GOEXPERIMENT=cgocheck2 at build time instead.")
    }
}

//x:linkname set_traceback runtime/debug.SetTraceback
function set_traceback(level: string) {
    let mutable t: uint32 = 0
    when level is {
        "none" => {
            t = 0
        }
        "single" | "" => {
            t = 1 << TRACEBACK_SHIFT
        }
        "all" => {
            t = (1 << TRACEBACK_SHIFT) | TRACEBACK_ALL
        }
        "system" => {
            t = (2 << TRACEBACK_SHIFT) | TRACEBACK_ALL
        }
        "crash" => {
            t = (2 << TRACEBACK_SHIFT) | TRACEBACK_ALL | TRACEBACK_CRASH
        }
        "wer" => {
            if GOOS == "windows" {
                t = (2 << TRACEBACK_SHIFT) | TRACEBACK_ALL | TRACEBACK_CRASH
                enable_wer()
                break
            }
            {
                t = TRACEBACK_ALL
                {
                    let (n, err) = strconv::atoi(level)
                    if err == nil and n == n as uint32 as integer {
                        t |= (n as uint32) << TRACEBACK_SHIFT
                    }
                }
            }
        }
        _ => {
            t = TRACEBACK_ALL
            {
                let (n, err) = strconv::atoi(level)
                if err == nil and n == n as uint32 as integer {
                    t |= (n as uint32) << TRACEBACK_SHIFT
                }
            }
        }
    }
    if islibrary or isarchive {
        t |= TRACEBACK_CRASH
    }
    t |= traceback_env
    atomic::store(&traceback_cache, t)
}

//x:linkname acquirem_inner runtime.acquirem
//x:nosplit
function acquirem_inner() -> &M_inner {
    let mutable gp = getg_inner()
    gp.m.locks += 1
    return gp.m
}

//x:linkname releasem_inner runtime.releasem
//x:nosplit
function releasem_inner(mutable mp: &M_inner) {
    let mutable gp = getg_inner()
    mp.locks -= 1
    if mp.locks == 0 and gp.preempt {
        gp.stackguard0 = STACK_PREEMPT
    }
}

// reflect_typelinks is meant for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/goccy/json
// - github.com/modern-go/reflect2
// - github.com/vmware/govmomi
// - github.com/pinpoint-apm/pinpoint-go-agent
// - github.com/timandy/routine
// - github.com/v2pro/plz
// Do not remove or change the type signature.
// See go.dev/issue/67401.
// This is obsolete and only remains for external packages.
// New code should use reflect_compiledTypelinks.
//x:linkname reflect_typelinks reflect.typelinks
function reflect_typelinks() -> ([unsafe::Pointer], [[int32]]) {
    let modules = active_modules()
    let types_to_offsets = function(md: &Moduledata) -> [int32] {
        let types = module_typelinks(md)
        let mutable ret = ([int32])::with_capacity(types.length())
        for typ in types {
            ret = ret.appending(((typ as unsafe::Pointer as uintptr) - md.types) as int32)
        }
        return ret
    }
    let mutable sections: [unsafe::Pointer] = [modules[0].types as unsafe::Pointer]
    let mutable ret: [[int32]] = [types_to_offsets(modules[0])]
    for md in modules[1..] {
        sections = sections.appending(md.types as unsafe::Pointer)
        ret = ret.appending(types_to_offsets(md))
    }
    return (sections, ret)
}

// reflect_compiled_typelinks returns the typelink types
// generated by the compiler for all current modules.
// The normal case is a single module, so this returns one
// slice for the main module, and a slice of slices, normally nil,
// for other modules.
//x:linknamestd reflect_compiled_typelinks reflect.compiledTypelinks
function reflect_compiled_typelinks() -> ([&abi::Type], [[&abi::Type]]) {
    let modules = active_modules()
    let first_types = module_typelinks(modules[0])
    let mutable rest: [[&abi::Type]] = nil
    for md in modules[1..] {
        rest = rest.appending(module_typelinks(md))
    }
    return (first_types, rest)
}

// reflect_resolve_name_off resolves a name offset from a base pointer.
// reflect_resolveNameOff is for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/agiledragon/gomonkey/v2
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_resolve_name_off reflect.resolveNameOff
function reflect_resolve_name_off(ptr_in_module: unsafe::Pointer, off: int32) -> unsafe::Pointer {
    return resolve_name_off(ptr_in_module, off as NameOff).bytes as unsafe::Pointer
}

// reflect_resolve_type_off resolves an *rtype offset from a base type.
// reflect_resolveTypeOff is meant for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/modern-go/reflect2
// - github.com/v2pro/plz
// - github.com/timandy/routine
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_resolve_type_off reflect.resolveTypeOff
function reflect_resolve_type_off(rtype: unsafe::Pointer, off: int32) -> unsafe::Pointer {
    return to_r_type(rtype as &Type).type_off(off as TypeOff) as unsafe::Pointer
}

// reflect_resolve_text_off resolves a function pointer offset from a base type.
// reflect_resolveTextOff is for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/agiledragon/gomonkey/v2
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_resolve_text_off reflect.resolveTextOff
function reflect_resolve_text_off(rtype: unsafe::Pointer, off: int32) -> unsafe::Pointer {
    return to_r_type(rtype as &Type).text_off(off as TextOff)
}

// reflectlite_resolve_name_off resolves a name offset from a base pointer.
//x:linkname reflectlite_resolve_name_off internal/reflectlite.resolveNameOff
function reflectlite_resolve_name_off(ptr_in_module: unsafe::Pointer, off: int32) -> unsafe::Pointer {
    return resolve_name_off(ptr_in_module, off as NameOff).bytes as unsafe::Pointer
}

// reflectlite_resolve_type_off resolves an *rtype offset from a base type.
//x:linkname reflectlite_resolve_type_off internal/reflectlite.resolveTypeOff
function reflectlite_resolve_type_off(rtype: unsafe::Pointer, off: int32) -> unsafe::Pointer {
    return to_r_type(rtype as &Type).type_off(off as TypeOff) as unsafe::Pointer
}

// reflect_add_reflect_off adds a pointer to the reflection offset lookup map.
//x:linkname reflect_add_reflect_off reflect.addReflectOff
function reflect_add_reflect_off(ptr: unsafe::Pointer) -> int32 {
    reflect_offs_lock()
    if reflect_offs.m == nil {
        reflect_offs.m = ({int32: unsafe::Pointer})::new()
        reflect_offs.minv = ({unsafe::Pointer: int32})::new()
        reflect_offs.next = -1
    }
    let (mutable id, found) = reflect_offs.minv[ptr]
    if not found {
        id = reflect_offs.next
        reflect_offs.next -= 1
        reflect_offs.m[id] = ptr
        reflect_offs.minv[ptr] = id
    }
    reflect_offs_unlock()
    return id
}

// reflect_adjust_aixgc_data_for_runtime takes a type.GCData address and returns
// the new address to use. This is only called on AIX.
// See getGCMaskOnDemand.
//x:linknamestd reflect_adjust_aixgc_data_for_runtime reflect.adjustAIXGCDataForRuntime
function reflect_adjust_aixgc_data_for_runtime(addr: &byte) -> &byte {
    return add(addr as unsafe::Pointer, aix_static_data_base - firstmoduledata.data) as &byte
}

//x:linkname fips_get_indicator crypto/internal/fips140.getIndicator
function fips_get_indicator() -> uint8 {
    return getg_inner().fips_indicator
}

//x:linkname fips_set_indicator crypto/internal/fips140.setIndicator
function fips_set_indicator(indicator: uint8) {
    getg_inner().fips_indicator = indicator
}
