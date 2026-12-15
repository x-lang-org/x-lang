// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/print.x
module runtime

import internal.strconv
import unsafe

// The compiler knows that a print of a value of this type
// should use printhex instead of printuint (decimal).
type Hex = uint64

// The compiler knows that a print of a value of this type should use
// printquoted instead of printstring.
type Quoted = string

function bytes(mutable s: string) -> [byte] {
    let mutable ret: [byte] = nil
    let mutable rp = (&ret) as unsafe::Pointer as &Slice
    let sp = string_struct_of(&s)
    rp.array = sp.str
    rp.len = sp.len
    rp.cap = sp.len
    return ret
}

//x:linkname print_backlog runtime.printBacklog
// print_backlog is a circular buffer of messages written with the builtin
// print* functions, for use in postmortem analysis of core dumps.
let mutable print_backlog: [byte; 512]

//x:linkname print_backlog_index runtime.printBacklogIndex
let mutable print_backlog_index: integer

//x:linkname record_for_panic runtime.recordForPanic
// record_for_panic maintains a circular buffer of messages written by the
// runtime leading up to a process crash, allowing the messages to be
// extracted from a core dump.
// The text written during a process crash (following "panic" or "fatal
// error") is not saved, since the task stacks will generally be readable
// from the runtime data structures in the core file.
function record_for_panic(b: [byte]) {
    printlock()
    if panicking.load() == 0 {
        {
            let mutable i = 0
            while i < b.length() {
                let n = print_backlog[print_backlog_index..].copy_from(b[i..])
                i += n
                print_backlog_index += n
                print_backlog_index %= print_backlog.length()
            }
        }
    }
    printunlock()
}

let mutable debuglock: Mutex_inner

function printlock() {
    let mutable mp = getg_inner().m
    mp.locks += 1
    mp.printlock += 1
    if mp.printlock == 1 {
        lock_inner(&debuglock)
    }
    mp.locks -= 1
}

function printunlock() {
    let mutable mp = getg_inner().m
    mp.printlock -= 1
    if mp.printlock == 0 {
        unlock_inner(&debuglock)
    }
}

// write to task-local buffer if diverting output,
// or else standard error.
function gwrite(b: [byte]) {
    if b.length() == 0 {
        return
    }
    record_for_panic(b)
    let mutable gp = getg_inner()
    if gp == nil or gp.writebuf == nil or gp.m.dying > 0 {
        write_err(b)
        return
    }
    let n = gp.writebuf[gp.writebuf.length()..<gp.writebuf.capacity()].copy_from(b)
    gp.writebuf = gp.writebuf[..<gp.writebuf.length() + n]
}

function printsp() {
    printstring(" ")
}

function printnl() {
    printstring("\n")
}

function printbool(v: boolean) {
    if v {
        printstring("true")
    } else {
        printstring("false")
    }
}

// float64 requires 1+17+1+1+1+3 = 24 bytes max (sign+digits+decimal point+e+sign+exponent digits).
const FLOAT64_BYTES = 24

function printfloat64(v: float) {
    let buf: [byte; FLOAT64_BYTES] = ([byte; 24])::zero()
    gwrite(strconv::append_float(buf[..<0], v, 'g', -1, 64))
}

// float32 requires 1+9+1+1+1+2 = 15 bytes max (sign+digits+decimal point+e+sign+exponent digits).
const FLOAT32_BYTES = 15

function printfloat32(v: float32) {
    let buf: [byte; FLOAT32_BYTES] = ([byte; 15])::zero()
    gwrite(strconv::append_float(buf[..<0], v as float, 'g', -1, 32))
}

// complex128 requires 24+24+1+1+1 = 51 bytes max (paren+float64+float64+i+paren).
const COMPLEX128_BYTES = 2 * FLOAT64_BYTES + 3

function printcomplex128(c: complex64) {
    let buf: [byte; COMPLEX128_BYTES] = ([byte; 51])::zero()
    gwrite(strconv::append_complex(buf[..<0], c, 'g', -1, 128))
}

// complex64 requires 15+15+1+1+1 = 33 bytes max (paren+float32+float32+i+paren).
const COMPLEX64_BYTES = 2 * FLOAT32_BYTES + 3

function printcomplex64(c: complex32) {
    let buf: [byte; COMPLEX64_BYTES] = ([byte; 33])::zero()
    gwrite(strconv::append_complex(buf[..<0], c as complex64, 'g', -1, 64))
}

function printuint(v: uint64) {
    let buf: [byte; 20] = ([byte; 20])::zero()
    let i = strconv::runtime_format_base10(buf[..], v)
    gwrite(buf[i..])
}

function printint(v: int64) {
    let neg = v < 0
    let mutable u = v as uint64
    if neg {
        u = -u
    }
    let mutable buf: [byte; 20] = ([byte; 20])::zero()
    let mutable i = strconv::runtime_format_base10(buf[..], u)
    if neg {
        i -= 1
        buf[i] = '-'
    }
    gwrite(buf[i..])
}

let minhexdigits = 0

function printhexopts(include0x: boolean, mindigits: integer, mutable v: uint64) {
    const DIG = "0123456789abcdef"
    let mutable buf: [byte; 100] = ([byte; 100])::zero()
    let mutable i = buf.length()
    {
        i -= 1
        while i > 0 {
            buf[i] = DIG[v % 16]
            if v < 16 and buf.length() - i >= mindigits {
                break
            }
            v /= 16
            i -= 1
        }
    }
    if include0x {
        i -= 1
        buf[i] = 'x'
        i -= 1
        buf[i] = '0'
    }
    gwrite(buf[i..])
}

function printhex(v: uint64) {
    printhexopts(true, minhexdigits, v)
}

function printquoted(s: string) {
    printlock()
    gwrite("\"" as [byte])
    for (i, r) in s {
        when r is {
            '\n' => {
                gwrite("\\n" as [byte])
                continue
            }
            '\r' => {
                gwrite("\\r" as [byte])
                continue
            }
            '\t' => {
                gwrite("\\t" as [byte])
                print()
                continue
            }
            '\\' | '"' => {
                gwrite(['\\' as byte, r as byte])
                continue
            }
            RUNE_ERROR => {
                {
                    let (_, j) = decoderune(s, i as uint)
                    if j == (i + 1) as uint {
                        gwrite(bytes("\\x"))
                        printhexopts(false, 2, s[i] as uint64)
                        continue
                    }
                }
            }
        }
        if r >= ' ' and r <= '~' {
            gwrite([r as byte])
        } else if r < 127 {
            gwrite(bytes("\\x"))
            printhexopts(false, 2, r as uint64)
        } else if r < 0x1_0000 {
            gwrite(bytes("\\u"))
            printhexopts(false, 4, r as uint64)
        } else {
            gwrite(bytes("\\U"))
            printhexopts(false, 8, r as uint64)
        }
    }
    gwrite(['"' as byte])
    printunlock()
}

function printpointer(p: unsafe::Pointer) {
    printhex(p as uintptr as uint64)
}

function printuintptr(p: uintptr) {
    printhex(p as uint64)
}

function printstring(s: string) {
    gwrite(bytes(s))
}

function printslice(mutable s: [byte]) {
    let sp = (&s) as unsafe::Pointer as &Slice
    print("[", s.length(), "/", s.capacity(), "]")
    printpointer(sp.array)
}

function printeface(e: Eface) {
    print("(", e.type, ",", e.data, ")")
}

function printiface(i: Iface) {
    print("(", i.tab, ",", i.data, ")")
}
