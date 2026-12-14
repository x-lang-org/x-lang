// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/inl_test.go
module test

import bufio
import internal.testenv
import io
import math.bits
import regexp
import runtime
import strings
import testing

// test_intended_inlining tests that specific functions are inlined.
// This allows refactoring for code clarity and re-use without fear that
// changes to the compiler will cause silent performance regressions.
export function test_intended_inlining(mutable t: &testing::T) {
    if testing::short() and testenv::builder() == "" {
        t.common.skip("skipping in short mode")
    }
    testenv::must_have_go_run(t)
    t.parallel()
    let mutable want = {
        "runtime": [
            "add", "acquirem", "add1", "addb", "adjustpanics", "adjustpointer", "alignDown", "alignUp",
            "chanbuf", "fastlog2", "float64bits", "funcspdelta", "getm", "getMCache",
            "heapSetTypeNoHeader", "heapSetTypeSmallHeader", "itabHashFunc", "nextslicecap",
            "noescape", "pcvalueCacheKey", "rand32", "readUnaligned64", "releasem", "roundupsize",
            "stackmapdata", "stringStructOf", "subtract1", "subtractb", "(*waitq).enqueue",
            "funcInfo.entry", "cgoInRange", "gclinkptr.ptr", "gcUsesSpanInlineMarkBits",
            "guintptr.ptr", "heapBitsSlice", "markBits.isMarked", "muintptr.ptr", "puintptr.ptr",
            "spanHeapBitsRange", "spanOf", "spanOfUnchecked", "typePointers.nextFast",
            "(*gcWork).putObjFast", "(*gcWork).tryGetObjFast", "(*guintptr).set",
            "(*markBits).advance", "(*mspan).allocBitsForIndex", "(*mspan).base",
            "(*mspan).markBitsForBase", "(*mspan).markBitsForIndex", "(*mspan).writeUserArenaHeapBits",
            "(*muintptr).set", "(*puintptr).set", "(*wbBuf).get1", "(*wbBuf).get2", "traceLocker.ok",
            "traceEnabled"
        ],
        "bytes": [
            "(*Buffer).Bytes", "(*Buffer).Cap", "(*Buffer).Len", "(*Buffer).Grow", "(*Buffer).Next",
            "(*Buffer).Read", "(*Buffer).ReadByte", "(*Buffer).Reset", "(*Buffer).String",
            "(*Buffer).UnreadByte", "(*Buffer).tryGrowByReslice"
        ],
        "internal/abi": ["(*Type).IsDirectIface", "UseInterfaceSwitchCache"],
        "internal/runtime/math": ["MulUintptr"],
        "internal/runtime/maps": ["readUnaligned32", "readUnaligned64"],
        "internal/runtime/sys": [],
        "compress/flate": ["(*dictDecoder).tryWriteCopy"],
        "encoding/base64": ["assemble32", "assemble64"],
        "unicode/utf8": [
            "DecodeRune", "DecodeRuneInString", "FullRune", "FullRuneInString", "RuneLen",
            "AppendRune", "ValidRune"
        ],
        "unicode/utf16": ["Decode"],
        "reflect": [
            "Value.Bool", "Value.Bytes", "Value.CanAddr", "Value.CanComplex", "Value.CanFloat",
            "Value.CanInt", "Value.CanInterface", "Value.CanSet", "Value.CanUint", "Value.Cap",
            "Value.Complex", "Value.Float", "Value.Int", "Value.Interface", "Value.IsNil",
            "Value.IsValid", "Value.Kind", "Value.Len", "Value.MapRange", "Value.OverflowComplex",
            "Value.OverflowFloat", "Value.OverflowInt", "Value.OverflowUint", "Value.String",
            "Value.Type", "Value.Uint", "Value.UnsafeAddr", "Value.pointer", "add", "align",
            "flag.mustBe", "flag.mustBeAssignable", "flag.mustBeExported", "flag.kind", "flag.ro"
        ],
        "regexp": ["(*bitState).push"],
        "math/big": ["bigEndianWord"],
        "math/rand": ["(*rngSource).Int63", "(*rngSource).Uint64"],
        "net": ["(*UDPConn).ReadFromUDP"],
        "sync": ["OnceFunc", "OnceFunc.func1"],
        "sync/atomic": [
            "(*Bool).Load", "(*Bool).Store", "(*Bool).Swap", "(*Int32).Add", "(*Int32).CompareAndSwap",
            "(*Int32).Load", "(*Int32).Store", "(*Int32).Swap", "(*Int64).Add",
            "(*Int64).CompareAndSwap", "(*Int64).Load", "(*Int64).Store", "(*Int64).Swap",
            "(*Uint32).Add", "(*Uint32).CompareAndSwap", "(*Uint32).Load", "(*Uint32).Store",
            "(*Uint32).Swap", "(*Uint64).Add", "(*Uint64).CompareAndSwap", "(*Uint64).Load",
            "(*Uint64).Store", "(*Uint64).Swap", "(*Uintptr).Add", "(*Uintptr).CompareAndSwap",
            "(*Uintptr).Load", "(*Uintptr).Store", "(*Uintptr).Swap",
            "(*Pointer[go.shape.int]).CompareAndSwap", "(*Pointer[go.shape.int]).Load",
            "(*Pointer[go.shape.int]).Store", "(*Pointer[go.shape.int]).Swap"
        ],
        "testing": ["(*B).Loop"],
        "time": ["Duration.String"],
        "path": ["Base", "scanChunk"],
        "path/filepath": ["scanChunk"],
        "internal/strconv": ["prescale", "uscale"],
    }
    if runtime::GOARCH != "386" and runtime::GOARCH != "loong64" and runtime::GOARCH != "mips64" and runtime::GOARCH != "mips64le" and runtime::GOARCH != "riscv64" {
        want["runtime"] = want["runtime"].appending("nextFreeFast")
    }
    if runtime::GOARCH != "386" {
        want["internal/runtime/sys"] = want["internal/runtime/sys"].appending("TrailingZeros64")
        want["internal/runtime/sys"] = want["internal/runtime/sys"].appending("TrailingZeros32")
        want["internal/runtime/sys"] = want["internal/runtime/sys"].appending("Bswap32")
    }
    if runtime::GOARCH == "amd64" or runtime::GOARCH == "arm64" or runtime::GOARCH == "loong64" or runtime::GOARCH == "mips" or runtime::GOARCH == "mips64" or runtime::GOARCH == "ppc64" or runtime::GOARCH == "riscv64" or runtime::GOARCH == "s390x" {
        want["runtime"] = want["runtime"].appending("traceAcquire")
    }
    if bits::UINT_SIZE == 64 {
        want["internal/runtime/maps"] = want["internal/runtime/maps"].appending("mix")
        want["sync/atomic"] = want["sync/atomic"].appending("(*Bool).CompareAndSwap")
    }
    when runtime::GOARCH is {
        "386" | "wasm" | "arm" => {
        }
        _ => {
            want["sync"] = ["(*Mutex).Lock", "(*Mutex).Unlock", "(*RWMutex).RLock", "(*RWMutex).RUnlock", "(*Once).Do"]
        }
    }
    if runtime::GOARCH != "wasm" {
        want["runtime"] = want["runtime"].appending_all(["key8", "(*mLockProfile).store"])
        if bits::UINT_SIZE == 64 {
            want["runtime"] = want["runtime"].appending_all(["mutexSampleContention", "(*mLockProfile).end"])
        }
    }
    let must = ({string: boolean})::new()
    let mutable not_inlined_reason = ({string: string})::new()
    let mutable pkgs = ([string])::with_capacity(want.length())
    for (pname, fnames) in want {
        pkgs = pkgs.appending(pname)
        for fname in fnames {
            let full_name = pname + "." + fname
            {
                let (_, ok) = not_inlined_reason[full_name]
                if ok {
                    t.common.errorf("duplicate func: %s", full_name)
                }
            }
            not_inlined_reason[full_name] = "unknown reason"
        }
    }
    let args = ["build", "-gcflags=-m -m", "-tags=math_big_pure_go"].extend(pkgs)
    let mutable cmd = testenv::clean_cmd_env(testenv::command(t, testenv::go_tool_path(t), args...))
    let (pr, mutable pw) = io::pipe()
    cmd.stdout = pw
    cmd.stderr = pw
    let cmd_err = Channel<Error>::new(1)
    concurrently { function() {
        cmd_err.send(cmd.run())
        pw.close()
    }() }
    let mutable scanner = bufio::new_scanner(pr)
    let mutable cur_pkg = ""
    let mutable can_inline = regexp::must_compile(": can inline ([^ ]*)")
    let mutable have_inlined = regexp::must_compile(": inlining call to ([^ ]*)")
    let mutable cannot_inline = regexp::must_compile(": cannot inline ([^ ]*): (.*)")
    while scanner.scan() {
        let line = scanner.text()
        if strings::has_prefix(line, "# ") {
            cur_pkg = line[2..]
            continue
        }
        {
            let m = have_inlined.find_string_submatch(line)
            if m != nil {
                let fname = m[1]
                not_inlined_reason.remove(cur_pkg + "." + fname)
                continue
            }
        }
        {
            let m = can_inline.find_string_submatch(line)
            if m != nil {
                let fname = m[1]
                let fullname = cur_pkg + "." + fname
                {
                    let (_, ok) = must[fullname]
                    if not ok {
                        not_inlined_reason.remove(fullname)
                        continue
                    }
                }
            }
        }
        {
            let m = cannot_inline.find_string_submatch(line)
            if m != nil {
                let fname = m[1]
                let reason = m[2]
                let full_name = cur_pkg + "." + fname
                {
                    let (_, ok) = not_inlined_reason[full_name]
                    if ok {
                        not_inlined_reason[full_name] = reason
                    }
                }
                continue
            }
        }
    }
    {
        let err = cmd_err.receive()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            t.common.fatal(err)
        }
    }
    for (full_name, reason) in not_inlined_reason {
        t.common.errorf("%s was not inlined: %s", full_name, reason)
    }
}

function collect_inl_cands(msgs: string) -> {string: struct {}} {
    let mutable rv = ({string: struct {}})::new()
    let lines = strings::split(msgs, "\n")
    let mutable re = regexp::must_compile("^\\S+\\s+can\\s+inline\\s+(\\S+)")
    for line in lines {
        let m = re.find_string_submatch(line)
        if m != nil {
            rv[m[1]] = struct {}
        }
    }
    return rv
}

export function test_issue56044(mutable t: &testing::T) {
    if testing::short() {
        t.common.skipf("skipping test: too long for short mode")
    }
    testenv::must_have_go_build(t)
    let modes = ["-covermode=set", "-covermode=atomic"]
    for mode in modes {
        let mutable args = ["build", "-gcflags=runtime=-m", "runtime"]
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), args...)
        let (mutable b, mutable err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("build failed (%v): %s", err, b)
        }
        let mbase = collect_inl_cands(b as string)
        args = ["build", "-gcflags=runtime=-m", mode, "runtime"]
        cmd = testenv::command(t, testenv::go_tool_path(t), args...)
        (b, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("build failed (%v): %s", err, b)
        }
        let mcov = collect_inl_cands(b as string)
        for k in mbase.keys() {
            {
                let (_, ok) = mcov[k]
                if not ok {
                    t.common.errorf("error: did not find %s in coverage -m output", k)
                }
            }
        }
    }
}
