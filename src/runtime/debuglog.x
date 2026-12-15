// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file provides an internal debug logging facility. The debug
// log is a lightweight, in-memory, per-M ring buffer. By default, the
// runtime prints the debug log on panic.
//
// To print something to the debug log, call dlog to obtain a dlogger
// and use the methods on that to add values. The values will be
// space-separated in the output (much like println).
//
// This facility can be enabled by passing -tags debuglog when
// building. Without this tag, dlog calls compile to nothing.
//
// Implementation notes
//
// There are two implementations of the dlog interface: dloggerImpl and
// dloggerFake. dloggerFake is a no-op implementation. dlogger is type-aliased
// to one or the other depending on the debuglog build tag. However, both types
// always exist and are always built. This helps ensure we compile as much of
// the implementation as possible in the default build configuration, while also
// enabling us to achieve good test coverage of the real debuglog implementation
// even when the debuglog build tag is not set.

// X 0.0.1 — src/runtime/debuglog.x
module runtime

import internal.abi
import internal.byteorder
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// DEBUG_LOG_BYTES_inner is the size of each per-M ring buffer. This is
// allocated off-heap to avoid blowing up the M and hence the GC'd
// heap size.
const DEBUG_LOG_BYTES_inner = 16 << 10

// DEBUG_LOG_STRING_LIMIT_inner is the maximum number of bytes in a string.
// Above this, the string will be truncated with "..(n more bytes).."
const DEBUG_LOG_STRING_LIMIT_inner = DEBUG_LOG_BYTES_inner / 8

//x:linkname dlog_inner runtime.dlog
// dlog_inner returns a debug logger. The caller can use methods on the
// returned logger to add values, which will be space-separated in the
// final output, much like println. The caller must call end() to
// finish the message.
// dlog can be used from highly-constrained corners of the runtime: it
// is safe to use in the signal handler, from within the write
// barrier, from within the stack implementation, and in places that
// must be recursively nosplit.
// This will be compiled away if built without the debuglog build tag.
// However, argument construction may not be. If any of the arguments
// are not literals or trivial expressions, consider protecting the
// call with "if dlogEnabled".
//x:nosplit
//x:nowritebarrierrec
function dlog_inner() -> Dlogger_inner {
    return dlog1()
}

//x:linkname dlog_fake runtime.dlogFake
//x:nosplit
//x:nowritebarrierrec
function dlog_fake() -> DloggerFake {
    return DloggerFake {}
}

//x:linkname dlog_impl runtime.dlogImpl
//x:nosplit
//x:nowritebarrierrec
function dlog_impl() -> &DloggerImpl {
    let tick = cputicks_inner() as uint64
    let nano = nanotime_inner() as uint64
    let mutable l = get_cached_dlogger()
    if l == nil {
        let allp = (&all_dloggers) as unsafe::Pointer as &uintptr
        let all = atomic::loaduintptr(allp) as unsafe::Pointer as &DloggerImpl
        {
            let mutable l1 = all
            while l1 != nil {
                if l1.owned.load() == 0 and l1.owned.compare_and_swap(0, 1) {
                    l = l1
                    break
                }
                l1 = l1.all_link
            }
        }
    }
    if l == nil {
        l = sys_alloc_os(unsafe::sizeof(DloggerImpl {}), "debug log") as &DloggerImpl
        if l == nil {
            throw("failed to allocate debug log")
        }
        l.w.r.data = &l.w.data
        l.owned.store(1)
        let headp = (&all_dloggers) as unsafe::Pointer as &uintptr
        loop {
            let head = atomic::loaduintptr(headp)
            l.all_link = head as unsafe::Pointer as &DloggerImpl
            if atomic::casuintptr(headp, head, l as unsafe::Pointer as uintptr) {
                break
            }
        }
    }
    // If the time delta is getting too high, write a new sync
    // packet. We set the limit so we don't write more than 6
    // bytes of delta in the record header.
    const DELTA_LIMIT = (1 << (3 * 7)) - 1
    if tick - l.w.tick > DELTA_LIMIT or nano - l.w.nano > DELTA_LIMIT {
        l.w.write_sync(tick, nano)
    }
    l.w.ensure(DEBUG_LOG_HEADER_SIZE)
    l.w.write += DEBUG_LOG_HEADER_SIZE
    l.w.uvarint(tick - l.w.tick)
    l.w.uvarint(nano - l.w.nano)
    let gp = getg_inner()
    if gp != nil and gp.m != nil and gp.m.p != 0 {
        l.w.varint(gp.m.p.ptr().id as int64)
    } else {
        l.w.varint(-1)
    }
    return l
}

// A dloggerImpl writes to the debug log.
// To obtain a dloggerImpl, call dlog(). When done with the dloggerImpl, call
// end().
struct DloggerImpl {
    _: sys::NotInHeap,
    w: DebugLogWriter,
    all_link: &DloggerImpl,
    owned: atomic::Uint32,
}

//x:linkname all_dloggers runtime.allDloggers
// all_dloggers is a list of all dloggers, linked through
// dlogger.allLink. This is accessed atomically. This is prepend only,
// so it doesn't need to protect against ABA races.
let mutable all_dloggers: &DloggerImpl

// A dloggerFake is a no-op implementation of dlogger.
struct DloggerFake {}

//x:nosplit
function (l: DloggerFake).end() {
}

//x:nosplit
function (mutable l: &DloggerImpl).end_inner() {
    let size = l.w.write - l.w.r.end
    if not l.w.write_frame_at(l.w.r.end, size) {
        throw("record too large")
    }
    l.w.r.end = l.w.write
    if put_cached_dlogger(l) {
        return
    }
    l.owned.store(0)
}

const DEBUG_LOG_UNKNOWN = 1

const DEBUG_LOG_BOOL_TRUE = 2

const DEBUG_LOG_BOOL_FALSE = 3

const DEBUG_LOG_INT = 4

const DEBUG_LOG_UINT = 5

const DEBUG_LOG_HEX = 6

const DEBUG_LOG_PTR = 7

const DEBUG_LOG_STRING = 8

const DEBUG_LOG_CONST_STRING = 9

const DEBUG_LOG_HEXDUMP = 10

const DEBUG_LOG_OVERFLOW = 11

const DEBUG_LOG_PC = 12

const DEBUG_LOG_TRACEBACK = 13

//x:nosplit
function (l: DloggerFake).b(x: boolean) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).b_inner(x: boolean) -> &DloggerImpl {
    if x {
        l.w.byte(DEBUG_LOG_BOOL_TRUE)
    } else {
        l.w.byte(DEBUG_LOG_BOOL_FALSE)
    }
    return l
}

//x:nosplit
function (l: DloggerFake).i(x: integer) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).i_inner(x: integer) -> &DloggerImpl {
    return l.i64(x as int64)
}

//x:nosplit
function (l: DloggerFake).i8(x: int8) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).i8(x: int8) -> &DloggerImpl {
    return l.i64(x as int64)
}

//x:nosplit
function (l: DloggerFake).i16(x: int16) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).i16_inner(x: int16) -> &DloggerImpl {
    return l.i64(x as int64)
}

//x:nosplit
function (l: DloggerFake).i32(x: int32) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).i32(x: int32) -> &DloggerImpl {
    return l.i64(x as int64)
}

//x:nosplit
function (l: DloggerFake).i64(x: int64) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).i64(x: int64) -> &DloggerImpl {
    l.w.byte(DEBUG_LOG_INT)
    l.w.varint(x)
    return l
}

//x:nosplit
function (l: DloggerFake).u(x: uint) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).u(x: uint) -> &DloggerImpl {
    return l.u64_inner(x as uint64)
}

//x:nosplit
function (l: DloggerFake).uptr(x: uintptr) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).uptr(x: uintptr) -> &DloggerImpl {
    return l.u64_inner(x as uint64)
}

//x:nosplit
function (l: DloggerFake).u8(x: uint8) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).u8(x: uint8) -> &DloggerImpl {
    return l.u64_inner(x as uint64)
}

//x:nosplit
function (l: DloggerFake).u16(x: uint16) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).u16(x: uint16) -> &DloggerImpl {
    return l.u64_inner(x as uint64)
}

//x:nosplit
function (l: DloggerFake).u32(x: uint32) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).u32(x: uint32) -> &DloggerImpl {
    return l.u64_inner(x as uint64)
}

//x:nosplit
function (l: DloggerFake).u64(x: uint64) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).u64_inner(x: uint64) -> &DloggerImpl {
    l.w.byte(DEBUG_LOG_UINT)
    l.w.uvarint(x)
    return l
}

//x:nosplit
function (l: DloggerFake).hex(x: uint64) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).hex_inner(x: uint64) -> &DloggerImpl {
    l.w.byte(DEBUG_LOG_HEX)
    l.w.uvarint(x)
    return l
}

//x:nosplit
function (l: DloggerFake).p(x: any) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).p_inner(mutable x: any) -> &DloggerImpl {
    l.w.byte(DEBUG_LOG_PTR)
    if x == nil {
        l.w.uvarint(0)
    } else {
        let mutable v = eface_of(&x)
        when v.type.kind() is {
            abi::CHAN | abi::FUNC | abi::MAP | abi::POINTER | abi::UNSAFE_POINTER => {
                l.w.uvarint(v.data as uintptr as uint64)
            }
            _ => {
                throw("not a pointer type")
            }
        }
    }
    return l
}

//x:nosplit
function (l: DloggerFake).s(x: string) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).s_inner(x: string) -> &DloggerImpl {
    let str_data = unsafe::string_data(x)
    let datap = &firstmoduledata
    if x.length() > 4 and datap.etext <= str_data as unsafe::Pointer as uintptr and str_data as unsafe::Pointer as uintptr < datap.end {
        l.w.byte(DEBUG_LOG_CONST_STRING)
        l.w.uvarint(x.length() as uint64)
        l.w.uvarint(((str_data as unsafe::Pointer as uintptr) - datap.etext) as uint64)
    } else {
        l.w.byte(DEBUG_LOG_STRING)
        let mutable b: [byte] = nil
        let mutable bb = (&b) as unsafe::Pointer as &Slice
        bb.array = str_data as unsafe::Pointer
        (bb.len, bb.cap) = (x.length(), x.length())
        if b.length() > DEBUG_LOG_STRING_LIMIT_inner {
            b = b[..<DEBUG_LOG_STRING_LIMIT_inner]
        }
        l.w.uvarint(b.length() as uint64)
        l.w.bytes(b)
        if b.length() != x.length() {
            l.w.byte(DEBUG_LOG_OVERFLOW)
            l.w.uvarint((x.length() - b.length()) as uint64)
        }
    }
    return l
}

//x:nosplit
function (l: DloggerFake).hexdump(p: unsafe::Pointer, bytes: uintptr) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).hexdump(p: unsafe::Pointer, bytes: uintptr) -> &DloggerImpl {
    let mutable b: [byte] = nil
    let mutable bb = (&b) as unsafe::Pointer as &Slice
    bb.array = p as unsafe::Pointer
    (bb.len, bb.cap) = (bytes as integer, bytes as integer)
    if b.length() > DEBUG_LOG_STRING_LIMIT_inner {
        b = b[..<DEBUG_LOG_STRING_LIMIT_inner]
    }
    l.w.byte(DEBUG_LOG_HEXDUMP)
    l.w.uvarint(p as uintptr as uint64)
    l.w.uvarint(b.length() as uint64)
    l.w.bytes(b)
    if b.length() as uintptr != bytes {
        l.w.byte(DEBUG_LOG_OVERFLOW)
        l.w.uvarint((bytes as uint64) - (b.length() as uint64))
    }
    return l
}

//x:nosplit
function (l: DloggerFake).pc(x: uintptr) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).pc_inner(x: uintptr) -> &DloggerImpl {
    l.w.byte(DEBUG_LOG_PC)
    l.w.uvarint(x as uint64)
    return l
}

//x:nosplit
function (l: DloggerFake).traceback(x: [uintptr]) -> DloggerFake {
    return l
}

//x:nosplit
function (mutable l: &DloggerImpl).traceback(x: [uintptr]) -> &DloggerImpl {
    l.w.byte(DEBUG_LOG_TRACEBACK)
    l.w.uvarint(x.length() as uint64)
    for pc in x {
        l.w.uvarint(pc as uint64)
    }
    return l
}

// A debugLogWriter is a ring buffer of binary debug log records.
// A log record consists of a 2-byte framing header and a sequence of
// fields. The framing header gives the size of the record as a little
// endian 16-bit value. Each field starts with a byte indicating its
// type, followed by type-specific data. If the size in the framing
// header is 0, it's a sync record consisting of two little endian
// 64-bit values giving a new time base.
// Because this is a ring buffer, new records will eventually
// overwrite old records. Hence, it maintains a reader that consumes
// the log as it gets overwritten. That reader state is where an
// actual log reader would start.
struct DebugLogWriter {
    _: sys::NotInHeap,
    write: uint64,
    data: DebugLogBuf,
    tick: uint64,
    nano: uint64,
    r: DebugLogReader,
    buf: [byte; 10],
}

struct DebugLogBuf {
    _: sys::NotInHeap,
    b: [byte; DEBUG_LOG_BYTES_inner],
}

// DEBUG_LOG_HEADER_SIZE is the number of bytes in the framing
// header of every dlog record.
const DEBUG_LOG_HEADER_SIZE = 2

// DEBUG_LOG_SYNC_SIZE is the number of bytes in a sync record.
const DEBUG_LOG_SYNC_SIZE = DEBUG_LOG_HEADER_SIZE + 2 * 8

//x:nosplit
function (mutable l: &DebugLogWriter).ensure(n: uint64) {
    while l.write + n >= l.r.begin + (l.data.b.length() as uint64) {
        if l.r.skip() == ~(0 as uint64) {
            throw("record wrapped around")
        }
    }
}

//x:nosplit
function (mutable l: &DebugLogWriter).write_frame_at(pos: uint64, size: uint64) -> boolean {
    l.data.b[pos % (l.data.b.length() as uint64)] = size as uint8
    l.data.b[(pos + 1) % (l.data.b.length() as uint64)] = (size >> 8) as uint8
    return size <= 0xFFFF
}

//x:nosplit
function (mutable l: &DebugLogWriter).write_sync(tick: uint64, nano: uint64) {
    (l.tick, l.nano) = (tick, nano)
    l.ensure(DEBUG_LOG_HEADER_SIZE)
    l.write_frame_at(l.write, 0)
    l.write += DEBUG_LOG_HEADER_SIZE
    l.write_uint64_le(tick)
    l.write_uint64_le(nano)
    l.r.end = l.write
}

//x:nosplit
function (mutable l: &DebugLogWriter).write_uint64_le(x: uint64) {
    let b: [byte; 8] = ([byte; 8])::zero()
    byteorder::le_put_uint64(b[..], x)
    l.bytes(b[..])
}

//x:nosplit
function (mutable l: &DebugLogWriter).byte(x: byte) {
    l.ensure(1)
    let pos = l.write
    l.write += 1
    l.data.b[pos % (l.data.b.length() as uint64)] = x
}

//x:nosplit
function (mutable l: &DebugLogWriter).bytes(mutable x: [byte]) {
    l.ensure(x.length() as uint64)
    let mutable pos = l.write
    l.write += x.length() as uint64
    while x.length() > 0 {
        let n = l.data.b[pos % (l.data.b.length() as uint64)..].copy_from(x)
        pos += n as uint64
        x = x[n..]
    }
}

//x:nosplit
function (mutable l: &DebugLogWriter).varint(x: int64) {
    let mutable u: uint64 = 0
    if x < 0 {
        u = (~(x as uint64) << 1) | 1
    } else {
        u = (x as uint64) << 1
    }
    l.uvarint(u)
}

//x:nosplit
function (mutable l: &DebugLogWriter).uvarint(mutable u: uint64) {
    let mutable i = 0
    while u >= 0x80 {
        l.buf[i] = (u as byte) | 0x80
        u >>= 7
        i += 1
    }
    l.buf[i] = u as byte
    i += 1
    l.bytes(l.buf[..<i])
}

struct DebugLogReader {
    data: &DebugLogBuf,
    begin: uint64,
    end: uint64,
    tick: uint64,
    nano: uint64,
}

//x:nosplit
function (mutable r: &DebugLogReader).skip() -> uint64 {
    if r.begin + DEBUG_LOG_HEADER_SIZE > r.end {
        return ~(0 as uint64)
    }
    let mutable size = r.read_uint16_le_at(r.begin) as uint64
    if size == 0 {
        r.tick = r.read_uint64_le_at(r.begin + DEBUG_LOG_HEADER_SIZE)
        r.nano = r.read_uint64_le_at(r.begin + DEBUG_LOG_HEADER_SIZE + 8)
        size = DEBUG_LOG_SYNC_SIZE
    }
    if r.begin + size > r.end {
        return ~(0 as uint64)
    }
    r.begin += size
    return size
}

//x:nosplit
function (r: &DebugLogReader).read_uint16_le_at(pos: uint64) -> uint16 {
    return (r.data.b[pos % (r.data.b.length() as uint64)] as uint16) | ((r.data.b[(pos + 1) % (r.data.b.length() as uint64)] as uint16) << 8)
}

//x:nosplit
function (r: &DebugLogReader).read_uint64_le_at(mutable pos: uint64) -> uint64 {
    let mutable b: [byte; 8] = ([byte; 8])::zero()
    for i in 0..<b.length() {
        b[i] = r.data.b[pos % (r.data.b.length() as uint64)]
        pos += 1
    }
    return byteorder::le_uint64(b[..])
}

function (mutable r: &DebugLogReader).peek() -> uint64 {
    let mutable size = 0 as uint64
    while size == 0 {
        if r.begin + DEBUG_LOG_HEADER_SIZE > r.end {
            return ~(0 as uint64)
        }
        size = r.read_uint16_le_at(r.begin) as uint64
        if size != 0 {
            break
        }
        if r.begin + DEBUG_LOG_SYNC_SIZE > r.end {
            return ~(0 as uint64)
        }
        r.tick = r.read_uint64_le_at(r.begin + DEBUG_LOG_HEADER_SIZE)
        r.nano = r.read_uint64_le_at(r.begin + DEBUG_LOG_HEADER_SIZE + 8)
        r.begin += DEBUG_LOG_SYNC_SIZE
    }
    if r.begin + size > r.end {
        return ~(0 as uint64)
    }
    let mutable pos = r.begin + DEBUG_LOG_HEADER_SIZE
    let mutable u: uint64 = 0
    {
        let mutable i = 0 as uint
        loop {
            let b = r.data.b[pos % (r.data.b.length() as uint64)]
            pos += 1
            u |= ((b & ~(0x80 as byte)) as uint64) << i
            if b & 0x80 == 0 {
                break
            }
            i += 7
        }
    }
    if pos > r.begin + size {
        return ~(0 as uint64)
    }
    return r.tick + u
}

function (mutable r: &DebugLogReader).header() -> (uint64, uint64, uint64, integer) {
    let mutable end: uint64 = 0
    let mutable tick: uint64 = 0
    let mutable nano: uint64 = 0
    let mutable p: integer = 0
    let size = r.read_uint16_le_at(r.begin) as uint64
    end = r.begin + size
    r.begin += DEBUG_LOG_HEADER_SIZE
    tick = r.uvarint() + r.tick
    nano = r.uvarint() + r.nano
    p = r.varint() as integer
    return (end, tick, nano, p)
}

function (mutable r: &DebugLogReader).uvarint() -> uint64 {
    let mutable u: uint64 = 0
    {
        let mutable i = 0 as uint
        loop {
            let b = r.data.b[r.begin % (r.data.b.length() as uint64)]
            r.begin += 1
            u |= ((b & ~(0x80 as byte)) as uint64) << i
            if b & 0x80 == 0 {
                break
            }
            i += 7
        }
    }
    return u
}

function (mutable r: &DebugLogReader).varint() -> int64 {
    let u = r.uvarint()
    let mutable v: int64 = 0
    if u & 1 == 0 {
        v = (u >> 1) as int64
    } else {
        v = ~((u >> 1) as int64)
    }
    return v
}

function (mutable r: &DebugLogReader).print_val() -> boolean {
    let typ = r.data.b[r.begin % (r.data.b.length() as uint64)]
    r.begin += 1
    when typ is {
        DEBUG_LOG_UNKNOWN => {
            print("<unknown kind>")
        }
        DEBUG_LOG_BOOL_TRUE => {
            print(true)
        }
        DEBUG_LOG_BOOL_FALSE => {
            print(false)
        }
        DEBUG_LOG_INT => {
            print(r.varint())
        }
        DEBUG_LOG_UINT => {
            print(r.uvarint())
        }
        DEBUG_LOG_HEX | DEBUG_LOG_PTR => {
            print(r.uvarint() as Hex)
        }
        DEBUG_LOG_STRING => {
            let mutable sl = r.uvarint()
            if r.begin + sl > r.end {
                r.begin = r.end
                print("<string length corrupted>")
                break
            }
            while sl > 0 {
                let mutable b = r.data.b[r.begin % (r.data.b.length() as uint64)..]
                if b.length() as uint64 > sl {
                    b = b[..<sl]
                }
                r.begin += b.length() as uint64
                sl -= b.length() as uint64
                gwrite(b)
            }
        }
        DEBUG_LOG_CONST_STRING => {
            let len = r.uvarint() as integer
            let mutable ptr = r.uvarint() as uintptr
            ptr += firstmoduledata.etext
            let mutable str = StringStruct { str: ptr as unsafe::Pointer, len: len }
            let s = *((&str) as unsafe::Pointer as &string)
            print(s)
        }
        DEBUG_LOG_OVERFLOW => {
            print("..(", r.uvarint(), " more bytes)..")
        }
        DEBUG_LOG_HEXDUMP => {
            let p = r.uvarint() as uintptr
            let mutable bl = r.uvarint()
            if r.begin + bl > r.end {
                r.begin = r.end
                print("<hexdump length corrupted>")
                break
            }
            println()
            let mutable hd = Hexdumper { addr: p }
            while bl > 0 {
                let mutable b = r.data.b[r.begin % (r.data.b.length() as uint64)..]
                if b.length() as uint64 > bl {
                    b = b[..<bl]
                }
                r.begin += b.length() as uint64
                bl -= b.length() as uint64
                hd.write(b)
            }
            hd.close()
        }
        DEBUG_LOG_PC => {
            print_debug_log_pc(r.uvarint() as uintptr, false)
        }
        DEBUG_LOG_TRACEBACK => {
            let n = r.uvarint() as integer
            {
                let mutable i = 0
                while i < n {
                    print("\n\t")
                    print_debug_log_pc(r.uvarint() as uintptr, true)
                    i += 1
                }
            }
        }
        _ => {
            print("<unknown field type ", typ as Hex, " pos ", r.begin - 1, " end ", r.end, ">\n")
            return false
        }
    }
    return true
}

//x:linkname print_debug_log runtime.printDebugLog
// print_debug_log prints the debug log.
function print_debug_log() {
    if DLOG_ENABLED_inner {
        print_debug_log_impl()
    }
}

//x:linkname print_debug_log_impl runtime.printDebugLogImpl
function print_debug_log_impl() {
    printlock()
    let allp = (&all_dloggers) as unsafe::Pointer as &uintptr
    let all = atomic::loaduintptr(allp) as unsafe::Pointer as &DloggerImpl
    let mutable n = 0
    {
        let mutable l = all
        while l != nil {
            n += 1
            l = l.all_link
        }
    }
    if n == 0 {
        printunlock()
        return
    }
    let state1 = sys_alloc_os(unsafe::sizeof(ReadState_debuglog_0 {}) * (n as uintptr), "debug log")
    if state1 == nil {
        println("failed to allocate read state for", n, "logs")
        printunlock()
        return
    }
    let mutable state = (state1 as &[ReadState_debuglog_0; 1 << 20])[..<n]
    {
        let mutable l = all
        for i in 0..<state.length() {
            let mutable s = &state[i]
            s.debug_log_reader = l.w.r
            s.first = true
            s.lost = l.w.r.begin
            s.next_tick = s.debug_log_reader.peek()
            l = l.all_link
        }
    }
    loop {
        let mutable best = struct { tick: uint64, i: integer } {}
        best.tick = ~(0 as uint64)
        for i in 0..<state.length() {
            if state[i].next_tick < best.tick {
                best.tick = state[i].next_tick
                best.i = i
            }
        }
        if best.tick == ~(0 as uint64) {
            break
        }
        let mutable s = &state[best.i]
        if s.first {
            print(">> begin log ", best.i)
            if s.lost != 0 {
                print("; lost first ", s.lost >> 10, "KB")
            }
            print(" <<\n")
            s.first = false
        }
        let (mutable end, _, nano, p) = s.debug_log_reader.header()
        let old_end = s.debug_log_reader.end
        s.debug_log_reader.end = end
        print("[")
        let tmpbuf: [byte; 21] = ([byte; 21])::zero()
        let mutable pnano = (nano as int64) - runtime_init_time
        if pnano < 0 {
            pnano = 0
        }
        let mutable pnano_bytes = itoa_div(tmpbuf[..], pnano as uint64, 9)
        print(slicebytetostringtmp(noescape((&pnano_bytes[0]) as unsafe::Pointer) as &byte, pnano_bytes.length()))
        print(" P ", p, "] ")
        {
            let mutable i = 0
            while s.debug_log_reader.begin < s.debug_log_reader.end {
                if i > 0 {
                    print(" ")
                }
                if not s.debug_log_reader.print_val() {
                    print("<aborting P log>")
                    end = old_end
                    break
                }
                i += 1
            }
        }
        println()
        s.debug_log_reader.begin = end
        s.debug_log_reader.end = old_end
        s.next_tick = s.debug_log_reader.peek()
    }
    printunlock()
}

//x:linkname print_debug_log_pc runtime.printDebugLogPC
// print_debug_log_pc prints a single symbolized PC. If returnPC is true,
// pc is a return PC that must first be converted to a call PC.
function print_debug_log_pc(mutable pc: uintptr, return_pc: boolean) {
    let fn = findfunc(pc)
    if return_pc and (not fn.valid() or pc > fn.entry()) {
        pc -= 1
    }
    print(pc as Hex)
    if not fn.valid() {
        print(" [unknown PC]")
    } else {
        let name = funcname(fn)
        let (file, line) = funcline(fn, pc)
        print(" [", name, "+", (pc - fn.entry()) as Hex, " ", file, ":", line, "]")
    }
}

// Prepare read state for all logs.
struct ReadState_debuglog_0 {
    debug_log_reader: DebugLogReader,
    first: boolean,
    lost: uint64,
    next_tick: uint64,
}

function (self_recv: &ReadState_debuglog_0).header() -> (uint64, uint64, uint64, integer) {
    return self_recv.debug_log_reader.header()
}

function (self_recv: &ReadState_debuglog_0).peek() -> uint64 {
    return self_recv.debug_log_reader.peek()
}

function (self_recv: &ReadState_debuglog_0).print_val() -> boolean {
    return self_recv.debug_log_reader.print_val()
}

function (self_recv: &ReadState_debuglog_0).read_uint16_le_at(pos: uint64) -> uint16 {
    return self_recv.debug_log_reader.read_uint16_le_at(pos)
}

function (self_recv: &ReadState_debuglog_0).read_uint64_le_at(pos: uint64) -> uint64 {
    return self_recv.debug_log_reader.read_uint64_le_at(pos)
}

function (self_recv: &ReadState_debuglog_0).skip() -> uint64 {
    return self_recv.debug_log_reader.skip()
}

function (self_recv: &ReadState_debuglog_0).uvarint() -> uint64 {
    return self_recv.debug_log_reader.uvarint()
}

function (self_recv: &ReadState_debuglog_0).varint() -> int64 {
    return self_recv.debug_log_reader.varint()
}
