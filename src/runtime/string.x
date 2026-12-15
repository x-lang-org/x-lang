// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/string.x
module runtime

import internal.abi
import internal.bytealg
import internal.goarch
import internal.goos
import internal.runtime.math
import internal.runtime.sys
import internal.strconv
import unsafe

// The constant is known to the compiler.
// There is no fundamental theory behind this number.
const TMP_STRING_BUF_SIZE = 32

type TmpBuf = [byte; TMP_STRING_BUF_SIZE]

// concatstrings implements a Go string concatenation x+y+z+...
// The operands are passed in the slice a.
// If buf != nil, the compiler has determined that the result does not
// escape the calling function, so the string data can be stored in buf
// if small enough.
function concatstrings(buf: &TmpBuf, a: [string]) -> string {
    let mutable idx = 0
    let mutable l = 0
    let mutable count = 0
    for (i, x) in a {
        let n = x.length()
        if n == 0 {
            continue
        }
        if l + n < l {
            throw("string concatenation too long")
        }
        l += n
        count += 1
        idx = i
    }
    if count == 0 {
        return ""
    }
    if count == 1 and (buf != nil or not string_data_on_stack(a[idx])) {
        return a[idx]
    }
    let (s, mutable b) = rawstringtmp(buf, l)
    for x in a {
        let n = b.copy_from(x)
        b = b[n..]
    }
    return s
}

// concatstring2 helps make the callsite smaller (compared to concatstrings),
// and we think this is currently more valuable than omitting one call in the
// chain, the same goes for concatstring{3,4,5}.
function concatstring2(buf: &TmpBuf, a0: string, a1: string) -> string {
    return concatstrings(buf, [a0, a1])
}

function concatstring3(buf: &TmpBuf, a0: string, a1: string, a2: string) -> string {
    return concatstrings(buf, [a0, a1, a2])
}

function concatstring4(buf: &TmpBuf, a0: string, a1: string, a2: string, a3: string) -> string {
    return concatstrings(buf, [a0, a1, a2, a3])
}

function concatstring5(buf: &TmpBuf, a0: string, a1: string, a2: string, a3: string, a4: string) -> string {
    return concatstrings(buf, [a0, a1, a2, a3, a4])
}

// concatbytes implements a Go string concatenation x+y+z+... returning a slice
// of bytes.
// The operands are passed in the slice a.
function concatbytes(mutable buf: &TmpBuf, a: [string]) -> [byte] {
    let mutable l = 0
    for x in a {
        let n = x.length()
        if l + n < l {
            throw("string concatenation too long")
        }
        l += n
    }
    if l == 0 {
        return ([byte])::with_length(0)
    }
    let mutable b: [byte] = nil
    if buf != nil and l <= buf.length() {
        *buf = TmpBuf::zero()
        b = buf[..<l]
    } else {
        b = rawbyteslice(l)
    }
    let mutable offset = 0
    for x in a {
        b[offset..].copy_from(x)
        offset += x.length()
    }
    return b
}

// concatbyte2 helps make the callsite smaller (compared to concatbytes),
// and we think this is currently more valuable than omitting one call in
// the chain, the same goes for concatbyte{3,4,5}.
function concatbyte2(buf: &TmpBuf, a0: string, a1: string) -> [byte] {
    return concatbytes(buf, [a0, a1])
}

function concatbyte3(buf: &TmpBuf, a0: string, a1: string, a2: string) -> [byte] {
    return concatbytes(buf, [a0, a1, a2])
}

function concatbyte4(buf: &TmpBuf, a0: string, a1: string, a2: string, a3: string) -> [byte] {
    return concatbytes(buf, [a0, a1, a2, a3])
}

function concatbyte5(buf: &TmpBuf, a0: string, a1: string, a2: string, a3: string, a4: string) -> [byte] {
    return concatbytes(buf, [a0, a1, a2, a3, a4])
}

// slicebytetostring converts a byte slice to a string.
// It is inserted by the compiler into generated code.
// ptr is a pointer to the first element of the slice;
// n is the length of the slice.
// Buf is a fixed-size buffer for the result,
// it is not nil if the result does not escape.
function slicebytetostring(buf: &TmpBuf, ptr: &byte, n: integer) -> string {
    if n == 0 {
        return ""
    }
    if RACEENABLED_inner {
        racereadrangepc(ptr as unsafe::Pointer, n as uintptr, sys::get_caller_pc(), abi::func_pcabi_internal(slicebytetostring))
    }
    if MSANENABLED {
        msanread(ptr as unsafe::Pointer, n as uintptr)
    }
    if ASANENABLED {
        asanread(ptr as unsafe::Pointer, n as uintptr)
    }
    if n == 1 {
        let mutable p = (&staticuint64s[*ptr]) as unsafe::Pointer
        if goarch::BIG_ENDIAN {
            p = add(p, 7)
        }
        return unsafe::string(p as &byte, 1)
    }
    let mutable p: unsafe::Pointer = nil
    if buf != nil and n <= buf.length() {
        p = buf as unsafe::Pointer
    } else {
        p = mallocgc(n as uintptr, nil, false)
    }
    memmove_inner(p, ptr as unsafe::Pointer, n as uintptr)
    return unsafe::string(p as &byte, n)
}

//x:linkname string_data_on_stack runtime.stringDataOnStack
// string_data_on_stack reports whether the string's data is
// stored on the current task's stack.
function string_data_on_stack(s: string) -> boolean {
    let ptr = unsafe::string_data(s) as unsafe::Pointer as uintptr
    let stk = getg_inner().stack
    return stk.lo <= ptr and ptr < stk.hi
}

function rawstringtmp(buf: &TmpBuf, l: integer) -> (string, [byte]) {
    let mutable s: string = ""
    let mutable b: [byte] = nil
    if buf != nil and l <= buf.length() {
        b = buf[..<l]
        s = slicebytetostringtmp(&b[0], b.length())
    } else {
        (s, b) = rawstring(l)
    }
    return (s, b)
}

// slicebytetostringtmp returns a "string" referring to the actual [byte] bytes.
// Callers need to ensure that the returned string will not be used after
// the calling task modifies the original slice or synchronizes with
// another task.
// The function is only called when instrumenting
// and otherwise intrinsified by the compiler.
// Some internal compiler optimizations use this function.
// - Used for m[T1{... Tn{..., string(k), ...} ...}] and m[string(k)]
// where k is [byte], T1 to Tn is a nesting of struct and array literals.
// - Used for "<"+string(b)+">" concatenation where b is [byte].
// - Used for string(b)=="foo" comparison where b is [byte].
function slicebytetostringtmp(ptr: &byte, n: integer) -> string {
    if RACEENABLED_inner and n > 0 {
        racereadrangepc(ptr as unsafe::Pointer, n as uintptr, sys::get_caller_pc(), abi::func_pcabi_internal(slicebytetostringtmp))
    }
    if MSANENABLED and n > 0 {
        msanread(ptr as unsafe::Pointer, n as uintptr)
    }
    if ASANENABLED and n > 0 {
        asanread(ptr as unsafe::Pointer, n as uintptr)
    }
    return unsafe::string(ptr, n)
}

function stringtoslicebyte(mutable buf: &TmpBuf, s: string) -> [byte] {
    let mutable b: [byte] = nil
    if buf != nil and s.length() <= buf.length() {
        *buf = TmpBuf::zero()
        b = buf[..<s.length()]
    } else {
        b = rawbyteslice(s.length())
    }
    b.copy_from(s)
    return b
}

function stringtoslicerune(mutable buf: &[character; TMP_STRING_BUF_SIZE], s: string) -> [character] {
    let mutable n = 0
    for _ in s {
        n += 1
    }
    let mutable a: [character] = nil
    if buf != nil and n <= buf.length() {
        *buf = ([character; TMP_STRING_BUF_SIZE])::zero()
        a = buf[..<n]
    } else {
        a = rawruneslice(n)
    }
    n = 0
    for r in s {
        a[n] = r
        n += 1
    }
    return a
}

function slicerunetostring(buf: &TmpBuf, mutable a: [character]) -> string {
    if RACEENABLED_inner and a.length() > 0 {
        racereadrangepc((&a[0]) as unsafe::Pointer, (a.length() as uintptr) * unsafe::sizeof(a[0]), sys::get_caller_pc(), abi::func_pcabi_internal(slicerunetostring))
    }
    if MSANENABLED and a.length() > 0 {
        msanread((&a[0]) as unsafe::Pointer, (a.length() as uintptr) * unsafe::sizeof(a[0]))
    }
    if ASANENABLED and a.length() > 0 {
        asanread((&a[0]) as unsafe::Pointer, (a.length() as uintptr) * unsafe::sizeof(a[0]))
    }
    let dum: [byte; 4] = ([byte; 4])::zero()
    let mutable size1 = 0
    for r in a {
        size1 += encoderune(dum[..], r)
    }
    let (s, b) = rawstringtmp(buf, size1 + 3)
    let mutable size2 = 0
    for r in a {
        if size2 >= size1 {
            break
        }
        size2 += encoderune(b[size2..], r)
    }
    return s[..<size2]
}

struct StringStruct {
    str: unsafe::Pointer,
    len: integer,
}

// Variant with *byte pointer type for DWARF debugging.
struct StringStructDWARF {
    str: &byte,
    len: integer,
}

//x:linkname string_struct_of runtime.stringStructOf
function string_struct_of(sp: &string) -> &StringStruct {
    return sp as unsafe::Pointer as &StringStruct
}

function intstring(buf: &[byte; 4], mutable v: int64) -> string {
    let mutable s: string = ""
    let mutable b: [byte] = nil
    if buf != nil {
        b = buf[..]
        s = slicebytetostringtmp(&b[0], b.length())
    } else {
        (s, b) = rawstring(4)
    }
    if v as character as int64 != v {
        v = RUNE_ERROR
    }
    let n = encoderune(b, v as character)
    return s[..<n]
}

// rawstring allocates storage for a new string. The returned
// string and byte slice both refer to the same storage.
// The storage is not zeroed. Callers should use
// b to set the string contents and then drop b.
function rawstring(size: integer) -> (string, [byte]) {
    let p = mallocgc(size as uintptr, nil, false)
    return (unsafe::string(p as &byte, size), unsafe::slice(p as &byte, size))
}

// rawbyteslice allocates a new byte slice. The byte slice is not zeroed.
function rawbyteslice(size: integer) -> [byte] {
    let mutable b: [byte] = nil
    let cap = roundupsize(size as uintptr, true)
    let p = mallocgc(cap, nil, false)
    if cap != size as uintptr {
        memclr_no_heap_pointers_inner(add(p, size as uintptr), cap - (size as uintptr))
    }
    *((&b) as unsafe::Pointer as &Slice) = Slice { array: p, len: size, cap: cap as integer }
    return b
}

// rawruneslice allocates a new character slice. The character slice is not zeroed.
function rawruneslice(size: integer) -> [character] {
    let mutable b: [character] = nil
    if size as uintptr > MAX_ALLOC / 4 {
        throw("out of memory")
    }
    let mem = roundupsize((size as uintptr) * 4, true)
    let p = mallocgc(mem, nil, false)
    if mem != (size as uintptr) * 4 {
        memclr_no_heap_pointers_inner(add(p, (size as uintptr) * 4), mem - (size as uintptr) * 4)
    }
    *((&b) as unsafe::Pointer as &Slice) = Slice { array: p, len: size, cap: (mem / 4) as integer }
    return b
}

// used by cmd/cgo
function gobytes(p: &byte, n: integer) -> [byte] {
    let mutable b: [byte] = nil
    if n == 0 {
        return ([byte])::with_length(0)
    }
    if n < 0 or n as uintptr > MAX_ALLOC {
        panic("gobytes: length out of range" as ErrorString)
    }
    let bp = mallocgc(n as uintptr, nil, false)
    memmove_inner(bp, p as unsafe::Pointer, n as uintptr)
    *((&b) as unsafe::Pointer as &Slice) = Slice { array: bp, len: n, cap: n }
    return b
}

// This is exported via linkname to assembly in syscall (for Plan9) and cgo.
//x:linkname gostring runtime.gostring
function gostring(p: &byte) -> string {
    let l = findnull(p)
    if l == 0 {
        return ""
    }
    let (s, mutable b) = rawstring(l)
    memmove_inner((&b[0]) as unsafe::Pointer, p as unsafe::Pointer, l as uintptr)
    return s
}

// internal_syscall_gostring is a version of gostring for internal/syscall/unix.
//x:linkname internal_syscall_gostring internal/syscall/unix.gostring
function internal_syscall_gostring(p: &byte) -> string {
    return gostring(p)
}

function gostringn(p: &byte, l: integer) -> string {
    if l == 0 {
        return ""
    }
    let (s, mutable b) = rawstring(l)
    memmove_inner((&b[0]) as unsafe::Pointer, p as unsafe::Pointer, l as uintptr)
    return s
}

//x:linkname parse_byte_count_inner runtime.parseByteCount
// parse_byte_count_inner parses a string that represents a count of bytes.
// s must match the following regular expression:
// ^[0-9]+(([KMGT]i)?B)?$
// In other words, an integer byte count with an optional unit
// suffix. Acceptable suffixes include one of
// - KiB, MiB, GiB, TiB which represent binary IEC/ISO 80000 units, or
// - B, which just represents bytes.
// Returns an int64 because that's what its callers want and receive,
// but the result is always non-negative.
function parse_byte_count_inner(s: string) -> (int64, boolean) {
    if s == "" {
        return (0, false)
    }
    let last = s[s.length() - 1]
    if last >= '0' and last <= '9' {
        let (n, err) = strconv::parse_int(s, 10, 64)
        if err != nil or n < 0 {
            return (0, false)
        }
        return (n, true)
    }
    if last != 'B' or s.length() < 2 {
        return (0, false)
    }
    {
        let c = s[s.length() - 2]
        if c >= '0' and c <= '9' {
            let (n, err) = strconv::parse_int(s[..<s.length() - 1], 10, 64)
            if err != nil or n < 0 {
                return (0, false)
            }
            return (n, true)
        } else if c != 'i' {
            return (0, false)
        }
    }
    if s.length() < 4 {
        return (0, false)
    }
    let mutable power = 0
    when s[s.length() - 3] is {
        'K' => {
            power = 1
        }
        'M' => {
            power = 2
        }
        'G' => {
            power = 3
        }
        'T' => {
            power = 4
        }
        _ => {
            return (0, false)
        }
    }
    let mutable m = 1 as uint64
    {
        let mutable i = 0
        while i < power {
            m *= 1024
            i += 1
        }
    }
    let (n, err) = strconv::parse_int(s[..<s.length() - 3], 10, 64)
    if err != nil or n < 0 {
        return (0, false)
    }
    let mutable un = n as uint64
    if un > math::MAX_UINT64 / m {
        return (0, false)
    }
    un *= m
    if un > math::MAX_INT64 as uint64 {
        return (0, false)
    }
    return (un as int64, true)
}

//x:nosplit
function findnull(s: &byte) -> integer {
    if s == nil {
        return 0
    }
    if GOOS == "plan9" {
        let p = s as unsafe::Pointer as &[byte; MAX_ALLOC / 2 - 1]
        let mutable l = 0
        while p[l] != 0 {
            l += 1
        }
        return l
    }
    // PAGE_SIZE is the unit we scan at a time looking for NULL.
    // It must be the minimum page size for any architecture Go
    // runs on. It's okay (just a minor performance loss) if the
    // actual system page size is larger than this value.
    // For Android, we set the page size to the MTE size, as MTE
    // might be enforced. See issue 59090.
    const PAGE_SIZE = 4096 * (1 - goos::IS_ANDROID) + 16 * goos::IS_ANDROID
    let mutable offset = 0
    let mutable ptr = s as unsafe::Pointer
    let mutable safe_len = (PAGE_SIZE - (ptr as uintptr) % PAGE_SIZE) as integer
    loop {
        let t = *((&StringStruct { str: ptr, len: safe_len }) as unsafe::Pointer as &string)
        {
            let i = bytealg::index_byte_string(t, 0)
            if i != -1 {
                return offset + i
            }
        }
        ptr = ((ptr as uintptr) + (safe_len as uintptr)) as unsafe::Pointer
        offset += safe_len
        safe_len = PAGE_SIZE
    }
}

function findnullw(s: &uint16) -> integer {
    if s == nil {
        return 0
    }
    let p = s as unsafe::Pointer as &[uint16; MAX_ALLOC / 2 / 2 - 1]
    let mutable l = 0
    while p[l] != 0 {
        l += 1
    }
    return l
}

//x:nosplit
function gostringnocopy(str: &byte) -> string {
    let mutable ss = StringStruct { str: str as unsafe::Pointer, len: findnull(str) }
    let s = *((&ss) as unsafe::Pointer as &string)
    return s
}

function gostringw(strw: &uint16) -> string {
    let buf: [byte; 8] = ([byte; 8])::zero()
    let str = strw as unsafe::Pointer as &[uint16; MAX_ALLOC / 2 / 2 - 1]
    let mutable n1 = 0
    {
        let mutable i = 0
        while str[i] != 0 {
            n1 += encoderune(buf[..], str[i] as character)
            i += 1
        }
    }
    let (s, mutable b) = rawstring(n1 + 4)
    let mutable n2 = 0
    {
        let mutable i = 0
        while str[i] != 0 {
            if n2 >= n1 {
                break
            }
            n2 += encoderune(b[n2..], str[i] as character)
            i += 1
        }
    }
    b[n2] = 0
    return s[..<n2]
}
