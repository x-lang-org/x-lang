let source = {native_runtime|// Pure-X runtime support for the stage0 native backend.
//
// This module is compiled by the stage0 compiler together with the user
// program and linked into the generated native executable.  It has no C
// runtime dependency: all heap objects are allocated from a bump arena by
// the native allocator intrinsic and all operating-system access goes
// through native Win32 API intrinsics or Linux syscalls in the backend.
//
// Value representation (NaN-boxed 64-bit XVal, shared with the compiler):
//   double: raw IEEE-754 bits (top16 < 0xFFF8)
//   pointer: 0xFFF8_000000000000 | low48(address)
//   integer: 0xFFF9_000000000000 | low48(signed integer)
//   char:    0xFFFA_000000000000 | codepoint
//   bool:    0xFFFB_000000000000 | 0/1
//   unit:    0xFFFC_000000000000
//   none:    0xFFFD_000000000000
//
// Heap object layout: raw header word at offset 0:
//   bits 0..7   kind (1 string, 2 list, 3 map, 4 record, 5 choice,
//               6 tuple, 7 builder, 8 closure, 9 box, 10 channel,
//               11 range, 12 iterator, 13 taskgroup, 14 bytes, 15 int64)
//   bits 8..23  type id (record/choice)
//   bits 24..39 variant id (choice)
// Fields start at offset 8; each field is an XVal (8 bytes).

// ---------------------------------------------------------------- intrinsics
// __x_addr_of(v) -> raw address integer
// __x_ptr_of(addr) -> pointer XVal
// __x_tag(v) -> top 16 bits
// __x_alloc(size) -> raw zeroed address
// __x_load_s64/s64/u32/u8 and store variants
// __x_write_stdout(stringVal, newline), __x_write_stderr(stringVal), __x_exit
// __x_ctx_switch(fromRaw, toRaw), __x_trampoline_addr()
// __x_invoke_closure_raw(codeInt, closureVal, argsPtrRaw)
// __x_state_addr(index), __x_bits_eq(a,b), __x_char_of_int(cp)
// __x_i64_cmp(a,b), __x_ft_hi(ns), __x_ft_lo(ns)
// __x_win_<Api>(args...) for kernel32 ANSI APIs

function __xrt_panic(msg: string) -> unit {
    __xrt_write_stderr_str("X runtime error: ")
    __xrt_write_stderr_str(msg)
    __xrt_write_stderr_str("\n")
    __x_exit(1)
}

function __xrt_write_stderr_str(msg: string) -> unit {
    __x_write_stderr(msg)
}

// ---------------------------------------------------------------- objects

function __xrt_obj_new_raw(header: integer, nfields: integer) -> integer {
    let a: integer = __x_alloc(8 + nfields * 8)
    __x_store_s64(a, 0, header)
    return a
}

function __xrt_obj_new(header: integer, nfields: integer) -> any {
    return __x_ptr_of(__xrt_obj_new_raw(header, nfields))
}

function __xrt_obj_get(o: any, idx: integer) -> any {
    let a: integer = __x_addr_of(o)
    return __x_load_u64v(a, 8 + idx * 8)
}

function __xrt_obj_set(o: any, idx: integer, v: any) -> unit {
    let a: integer = __x_addr_of(o)
    __x_store_u64v(a, 8 + idx * 8, v)
    return
}

function __xrt_header_raw(a: integer) -> integer {
    return __x_load_s64(a, 0)
}

function __xrt_kind_raw(a: integer) -> integer {
    return __x_load_s64(a, 0) % 256
}

function __xrt_type_raw(a: integer) -> integer {
    let h: integer = __x_load_s64(a, 0)
    return (h / 256) % 65536
}

function __xrt_variant_raw(a: integer) -> integer {
    let h: integer = __x_load_s64(a, 0)
    return (h / 16777216) % 65536
}

// Win32 32-bit DWORD/HANDLE failure sentinels (INVALID_FILE_ATTRIBUTES,
// INVALID_SET_FILE_POINTER, INVALID_HANDLE_VALUE) are returned in eax and
// zero-extended to 0xFFFFFFFF (4294967295) on x64 rather than -1.  Treat both
// spellings as failure when checking kernel32 return values.
function __xrt_win_fail(v: integer) -> boolean {
    return v == -1 or v == 4294967295
}

// ---------------------------------------------------------------- tuples

function __xrt_tuple_new(n: integer) -> any {
    return __xrt_obj_new(6, n)
}

function __xrt_tuple_get(t: any, idx: integer) -> any {
    return __xrt_obj_get(t, idx)
}

function __xrt_tuple_set(t: any, idx: integer, v: any) -> unit {
    __xrt_obj_set(t, idx, v)
    return
}

function __xrt_rt_result2(status: integer, payload: any) -> any {
    let t: any = __xrt_tuple_new(2)
    __xrt_obj_set(t, 0, status)
    __xrt_obj_set(t, 1, payload)
    return t
}

function __xrt_rt_result3(status: integer, a: any, b: any) -> any {
    let t: any = __xrt_tuple_new(3)
    __xrt_obj_set(t, 0, status)
    __xrt_obj_set(t, 1, a)
    __xrt_obj_set(t, 2, b)
    return t
}

// ---------------------------------------------------------------- strings

function __xrt_str_alloc_raw(len: integer) -> integer {
    // 48 + len: header(8) + len(8) + data(len+1) + cp offset cache(16) + cp len cache(8)
    let a: integer = __x_alloc(48 + len)
    __x_store_s64(a, 0, 1 + 2199023255552)
    __x_store_s64(a, 8, len)
    __x_store_s64(a, 24 + len, 0)
    __x_store_s64(a, 32 + len, 0)
    __x_store_s64(a, 40 + len, 0 - 1)
    __x_store_u8(a, 16 + len, 0)
    return a
}

function __xrt_str_from_raw(src: integer, len: integer) -> any {
    let a: integer = __xrt_str_alloc_raw(len)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(a, 16 + i, __x_load_u8(src, i))
        i += 1
    }
    __xrt_str_mark_ascii(a, len)
    return __x_ptr_of(a)
}

function __xrt_str_len_raw(a: integer) -> integer {
    return __x_load_s64(a, 8)
}

function __xrt_str_len(s: any) -> integer {
    return __xrt_str_len_raw(__x_addr_of(s))
}

// ASCII fast-path flag stored in header bit 40 (outside kind/type/variant).
function __xrt_str_is_ascii(a: integer) -> boolean {
    return (__x_load_s64(a, 0) & 1099511627776) != 0
}

function __xrt_str_is_heap(a: integer) -> boolean {
    return (__x_load_s64(a, 0) & 2199023255552) != 0
}

function __xrt_str_mark_ascii(a: integer, len: integer) {
    let mutable i: integer = 0
    let mutable ok: boolean = true
    while i < len and ok {
        if __x_load_u8(a, 16 + i) >= 128 then { ok = false }
        i += 1
    }
    if ok then { __x_store_s64(a, 0, 1 + 2199023255552 + 1099511627776) }
}

function __xrt_str_eq_raw(a: integer, b: integer) -> boolean {
    let al: integer = __xrt_str_len_raw(a)
    let bl: integer = __xrt_str_len_raw(b)
    if al != bl then { return false }
    let mutable i: integer = 0
    while i < al {
        if __x_load_u8(a, 16 + i) != __x_load_u8(b, 16 + i) then { return false }
        i += 1
    }
    return true
}

// Structural key equality for map keys / list membership: strings compare
// by bytes (not pointer identity), i64 boxes by value, chars/bools by payload.
function __xrt_key_eq(a: any, b: any) -> boolean {
    let ta: integer = __x_tag(a)
    let tb: integer = __x_tag(b)
    if ta == 65528 and tb == 65528 then {
        let aa: integer = __x_addr_of(a)
        let ba: integer = __x_addr_of(b)
        let ak: integer = __xrt_kind_raw(aa)
        let bk: integer = __xrt_kind_raw(ba)
        if ak == 1 and bk == 1 then { return __xrt_str_eq_raw(aa, ba) }
        if ak == 15 and bk == 15 then { return __x_i64_cmp(a, b) == 0 }
        return __x_bits_eq(a, b)
    }
    if ta == 65530 and tb == 65530 then { return __x_payload(a) == __x_payload(b) }
    if ta == 65531 and tb == 65531 then { return __x_payload(a) == __x_payload(b) }
    return __x_bits_eq(a, b)
}

function __xrt_str_cmp_raw(a: integer, b: integer) -> integer {
    let al: integer = __xrt_str_len_raw(a)
    let bl: integer = __xrt_str_len_raw(b)
    let mutable n: integer = al
    if bl < n then { n = bl }
    let mutable i: integer = 0
    while i < n {
        let av: integer = __x_load_u8(a, 16 + i)
        let bv: integer = __x_load_u8(b, 16 + i)
        if av < bv then { return -1 }
        if av > bv then { return 1 }
        i += 1
    }
    if al < bl then { return -1 }
    if al > bl then { return 1 }
    return 0
}

function __xrt_str_concat_raw(a: integer, b: integer) -> integer {
    let al: integer = __xrt_str_len_raw(a)
    let bl: integer = __xrt_str_len_raw(b)
    let c: integer = __xrt_str_alloc_raw(al + bl)
    let mutable i: integer = 0
    while i < al {
        __x_store_u8(c, 16 + i, __x_load_u8(a, 16 + i))
        i += 1
    }
    let mutable j: integer = 0
    while j < bl {
        __x_store_u8(c, 16 + al + j, __x_load_u8(b, 16 + j))
        j += 1
    }
    if __xrt_str_is_ascii(a) and __xrt_str_is_ascii(b) then {
        __x_store_s64(c, 0, 1 + 2199023255552 + 1099511627776)
    }
    return c
}

function __xrt_str_cp_len_raw(a: integer) -> integer {
    let len: integer = __xrt_str_len_raw(a)
    if __xrt_str_is_ascii(a) then { return len }
    let heap: boolean = __xrt_str_is_heap(a)
    if heap then {
        let cached: integer = __x_load_s64(a, 40 + len)
        if cached >= 0 then { return cached }
    }
    let mutable i: integer = 0
    let mutable n: integer = 0
    while i < len {
        let b: integer = __x_load_u8(a, 16 + i)
        if b < 128 or b >= 192 then { n += 1 }
        i += 1
    }
    if heap then { __x_store_s64(a, 40 + len, n) }
    return n
}

function __xrt_str_cp_offset(a: integer, idx: integer) -> integer {
    let len: integer = __xrt_str_len_raw(a)
    if idx <= 0 then { return 0 }
    if __xrt_str_is_ascii(a) then {
        if idx >= len then { return len }
        return idx
    }
    let heap: boolean = __xrt_str_is_heap(a)
    let mutable i: integer = 0
    let mutable c: integer = 0
    if heap then {
        i = __x_load_s64(a, 24 + len)
        c = __x_load_s64(a, 32 + len)
        if c == idx then { return i }
        if c > idx then {
            while c > idx and i > 0 {
                i -= 1
                while i > 0 and __x_load_u8(a, 16 + i) >= 128 and __x_load_u8(a, 16 + i) < 192 { i -= 1 }
                c -= 1
            }
            if c == idx then {
                __x_store_s64(a, 24 + len, i)
                __x_store_s64(a, 32 + len, c)
                return i
            }
            i = 0
            c = 0
        }
    }
    while i < len {
        if c == idx then {
            if heap then {
                __x_store_s64(a, 24 + len, i)
                __x_store_s64(a, 32 + len, c)
            }
            return i
        }
        i += 1
        while i < len and __x_load_u8(a, 16 + i) >= 128 and __x_load_u8(a, 16 + i) < 192 { i += 1 }
        c += 1
    }
    if heap then {
        __x_store_s64(a, 24 + len, i)
        __x_store_s64(a, 32 + len, c)
    }
    return len
}

function __xrt_str_get_cp(a: integer, idx: integer) -> integer {
    let len: integer = __xrt_str_len_raw(a)
    if idx < 0 then { __xrt_panic("string index is out of range") }
    let off: integer = __xrt_str_cp_offset(a, idx)
    if off >= len then { __xrt_panic("string index is out of range") }
    let b0: integer = __x_load_u8(a, 16 + off)
    if b0 < 128 then { return b0 }
    if b0 >= 192 and b0 < 224 and off + 1 < len then {
        let b1: integer = __x_load_u8(a, 16 + off + 1)
        if b1 >= 128 and b1 < 192 then {
            return (b0 % 32) * 64 + (b1 % 64)
        }
    }
    if b0 >= 224 and b0 < 240 and off + 2 < len then {
        let b1: integer = __x_load_u8(a, 16 + off + 1)
        let b2: integer = __x_load_u8(a, 16 + off + 2)
        if b1 >= 128 and b1 < 192 and b2 >= 128 and b2 < 192 then {
            return (b0 % 16) * 4096 + (b1 % 64) * 64 + (b2 % 64)
        }
    }
    if b0 >= 240 and b0 < 248 and off + 3 < len then {
        let b1: integer = __x_load_u8(a, 16 + off + 1)
        let b2: integer = __x_load_u8(a, 16 + off + 2)
        let b3: integer = __x_load_u8(a, 16 + off + 3)
        if b1 >= 128 and b1 < 192 and b2 >= 128 and b2 < 192 and b3 >= 128 and b3 < 192 then {
            return (b0 % 8) * 262144 + (b1 % 64) * 4096 + (b2 % 64) * 64 + (b3 % 64)
        }
    }
    return b0
}

function __xrt_str_slice_raw(a: integer, start_cp: integer, stop_cp: integer, incl: integer) -> integer {
    let mutable s: integer = start_cp
    if s < 0 then { s = 0 }
    let mutable e: integer = stop_cp
    if incl != 0 then { e = e + 1 }
    let start_off: integer = __xrt_str_cp_offset(a, s)
    let end_off: integer = __xrt_str_cp_offset(a, e)
    let len: integer = end_off - start_off
    let c: integer = __xrt_str_alloc_raw(len)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(c, 16 + i, __x_load_u8(a, 16 + start_off + i))
        i += 1
    }
    if __xrt_str_is_ascii(a) then {
        __x_store_s64(c, 0, 1 + 2199023255552 + 1099511627776)
    }
    return c
}

function __xrt_utf8_width(cp: integer) -> integer {
    if cp < 128 then { return 1 }
    if cp < 2048 then { return 2 }
    if cp < 65536 then { return 3 }
    return 4
}

// Append one UTF-8 encoded scalar at raw buffer offset; returns new offset.
function __xrt_utf8_put(dst: integer, off: integer, cp: integer) -> integer {
    let mutable c: integer = cp
    if c < 0 or c > 1114111 or (c >= 55296 and c <= 57343) then { c = 65533 }
    if c < 128 then {
        __x_store_u8(dst, off, c)
        return off + 1
    }
    if c < 2048 then {
        __x_store_u8(dst, off, 192 + c / 64)
        __x_store_u8(dst, off + 1, 128 + c % 64)
        return off + 2
    }
    if c < 65536 then {
        __x_store_u8(dst, off, 224 + c / 4096)
        __x_store_u8(dst, off + 1, 128 + (c / 64) % 64)
        __x_store_u8(dst, off + 2, 128 + c % 64)
        return off + 3
    }
    __x_store_u8(dst, off, 240 + c / 262144)
    __x_store_u8(dst, off + 1, 128 + (c / 4096) % 64)
    __x_store_u8(dst, off + 2, 128 + (c / 64) % 64)
    __x_store_u8(dst, off + 3, 128 + c % 64)
    return off + 4
}

// Copy an X string into a newly allocated NUL-terminated raw buffer.
function __xrt_cstr_of(s: any) -> integer {
    let a: integer = __x_addr_of(s)
    let len: integer = __xrt_str_len_raw(a)
    let buf: integer = __x_alloc(len + 2)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(buf, i, __x_load_u8(a, 16 + i))
        i += 1
    }
    __x_store_u8(buf, len, 0)
    return buf
}

function __xrt_str_from_cstr(buf: integer) -> any {
    let mutable n: integer = 0
    while __x_load_u8(buf, n) != 0 { n += 1 }
    return __xrt_str_from_raw(buf, n)
}

// Build an X string from an XVal object representing chars in a raw buffer.
function __xrt_int_to_string_raw(v: integer) -> integer {
    let tmp: integer = __x_alloc(40)
    let mutable n: integer = 0
    let mutable x: integer = v
    let mutable neg: integer = 0
    if x < 0 then { neg = 1; x = 0 - x }
    if x == 0 then {
        __x_store_u8(tmp, 0, 48)
        n = 1
    } else {
        while x > 0 {
            let d: integer = x % 10
            __x_store_u8(tmp, n, 48 + d)
            n += 1
            x = x / 10
        }
    }
    let total: integer = n + neg
    let a: integer = __xrt_str_alloc_raw(total)
    __x_store_s64(a, 0, 1 + 2199023255552 + 1099511627776)
    let mutable i: integer = 0
    if neg != 0 then {
        __x_store_u8(a, 16, 45)
        i = 1
    }
    let mutable j: integer = 0
    while j < n {
        __x_store_u8(a, 16 + i + j, __x_load_u8(tmp, n - 1 - j))
        j += 1
    }
    return a
}

function __xrt_int_pow10(n: integer) -> integer {
    let mutable r: integer = 1
    let mutable i: integer = 0
    while i < n {
        r = r * 10
        i += 1
    }
    return r
}

function __xrt_str_concat_raw_pair(a: integer, b: integer) -> integer {
    return __xrt_str_concat_raw(a, b)
}

// Format non-negative double with exactly `digits` fractional digits.
// Returns a raw string address.
function __xrt_float_fixed_abs_raw(d: float, digits: integer) -> integer {
    let mutable dig: integer = digits
    if dig < 0 then { dig = 0 }
    if dig > 15 then { dig = 15 }
    let factor: integer = __xrt_int_pow10(dig)
    let fval: float = __x_i64_to_float(factor)
    let scaled: integer = (d * fval + 0.5) as integer
    let whole: integer = scaled / factor
    let frac: integer = scaled % factor
    let int_s: integer = __xrt_int_to_string_raw(whole)
    if dig == 0 then { return int_s }
    let tmp: integer = __x_alloc(dig + 2)
    let mutable mut_f: integer = frac
    let mutable pos: integer = dig - 1
    while pos >= 0 {
        let mutable dv: integer = mut_f % 10
        if dv < 0 then { dv = 0 - dv }
        __x_store_u8(tmp, pos, 48 + dv)
        mut_f = mut_f / 10
        pos -= 1
    }
    __x_store_u8(tmp, dig, 0)
    let frac_s: integer = __xrt_str_from_raw(tmp, dig)
    let dot_s: integer = __xrt_str_from_raw_cstring_literal(".")
    let a1: integer = __xrt_str_concat_raw(int_s, dot_s)
    return __xrt_str_concat_raw(a1, frac_s)
}

function __xrt_float_to_abs_double(v: any) -> float {
    let t: integer = __x_tag(v)
    if t < 65528 then { return v }
    if t == 65529 then {
        let iv: integer = __x_unbox_int(v)
        return __x_i64_to_float(iv)
    }
    __xrt_panic("format_fixed needs a number")
    return 0.0
}

function __xrt_float_format_raw(v: any, digits: integer) -> integer {
    let mutable d: float = __xrt_float_to_abs_double(v)
    let neg: boolean = d < 0.0
    if neg then { d = 0.0 - d }
    let s: integer = __xrt_float_fixed_abs_raw(d, digits)
    if neg and d != 0.0 then {
        return __xrt_str_concat_raw(__xrt_str_from_raw_cstring_literal("-"), s)
    }
    return s
}

// Trim trailing fractional zeros and a trailing decimal point from a raw
// string address (the string was produced by fixed formatting).
function __xrt_float_trim_raw(sa: integer) -> integer {
    let len: integer = __xrt_str_len_raw(sa)
    let mutable dot: integer = -1
    let mutable i: integer = 0
    while i < len {
        if __x_load_u8(sa, 16 + i) == 46 and dot < 0 then { dot = i }
        i += 1
    }
    if dot < 0 then { return sa }
    let mutable endp: integer = len
    while endp > dot + 1 and __x_load_u8(sa, 16 + endp - 1) == 48 {
        endp -= 1
    }
    if endp == dot + 1 then { endp = dot }
    if endp == len then { return sa }
    return __xrt_str_from_raw(sa + 16, endp)
}

// %.15g-style float formatting (15 significant digits).
function __xrt_float_sig_raw(v: any) -> integer {
    let mutable d: float = __xrt_float_to_abs_double(v)
    let neg: boolean = d < 0.0
    if neg then { d = 0.0 - d }
    if d == 0.0 then {
        if neg then { return __xrt_str_from_raw_cstring_literal("-0") }
        return __xrt_str_from_raw_cstring_literal("0")
    }
    let mutable e: integer = 0
    let mutable ad: float = d
    while ad >= 10.0 {
        ad = ad / 10.0
        e += 1
    }
    while ad < 1.0 {
        ad = ad * 10.0
        e -= 1
    }
    let decimals: integer = 14 - e
    let mutable body: integer = 0
    if decimals >= 0 and decimals <= 15 then {
        body = __xrt_float_trim_raw(__xrt_float_fixed_abs_raw(d, decimals))
    } else if decimals < 0 then {
        let p10: integer = __xrt_int_pow10(0 - decimals)
        let p10f: float = __x_i64_to_float(p10)
        let scaled: integer = (d / p10f + 0.5) as integer
        body = __xrt_int_to_string_raw(scaled * p10)
    } else {
        // Very small magnitudes: fall back to full fixed digits capped at 15.
        body = __xrt_float_trim_raw(__xrt_float_fixed_abs_raw(d, 15))
    }
    if neg then {
        return __xrt_str_concat_raw(__xrt_str_from_raw_cstring_literal("-"), body)
    }
    return body
}

function __xrt_to_string_raw(v: any) -> integer {
    let t: integer = __x_tag(v)
    if t == 65528 then {
        let a: integer = __x_addr_of(v)
        let k: integer = __xrt_kind_raw(a)
        if k == 1 then { return a }
        if k == 2 then { return __xrt_str_from_raw_cstring_literal("[list]") }
        if k == 4 then { return __xrt_str_from_raw_cstring_literal("<record>") }
        if k == 5 then { return __xrt_str_from_raw_cstring_literal("<choice>") }
        if k == 6 then { return __xrt_str_from_raw_cstring_literal("<tuple>") }
        if k == 7 then {
            let blen: integer = __x_load_s64(a, 8)
            let bdata: integer = __x_load_s64(a, 24)
            return __xrt_str_from_raw(bdata, blen)
        }
        if k == 15 then {
            let lo: integer = __x_load_u32(a, 8)
            let hi: integer = __x_load_u32(a, 12)
            if hi == 2147483648 and lo == 0 then {
                return __xrt_str_from_raw_cstring_literal("-9223372036854775808")
            }
            let mutable shi: integer = hi
            if hi >= 2147483648 then { shi = hi - 4294967296 }
            let full: integer = shi * 4294967296 + lo
            return __xrt_int_to_string_raw(full)
        }
        return __xrt_str_from_raw_cstring_literal("<object>")
    }
    if t == 65529 then {
        let mutable x: integer = v
        let mutable s: integer = 0
        // Integer value is already tagged; convert to plain X integer for division.
        let iv: integer = __x_unbox_int(v)
        return __xrt_int_to_string_raw(iv)
    }
    if t == 65530 then {
        // character: allocate 4 bytes, encode, copy into string
        let buf: integer = __x_alloc(8)
        let cp: integer = __x_payload(v)
        let w: integer = __xrt_utf8_put(buf, 0, cp)
        return __xrt_str_from_raw(buf, w)
    }
    if t == 65531 then {
        if __x_payload(v) != 0 then { return __xrt_str_from_raw_cstring_literal("true") }
        return __xrt_str_from_raw_cstring_literal("false")
    }
    if t == 65532 then { return __xrt_str_from_raw_cstring_literal("()") }
    if t == 65533 then { return __xrt_str_from_raw_cstring_literal("none") }
    if t < 65528 then { return __xrt_float_sig_raw(v) }
    return __xrt_str_from_raw_cstring_literal("<value>")
}

// Helper to create an X string object from a literal without using + on strings.
function __xrt_str_from_raw_cstring_literal(s: string) -> integer {
    let a: integer = __x_addr_of(s)
    let len: integer = __xrt_str_len_raw(a)
    let c: integer = __xrt_str_alloc_raw(len)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(c, 16 + i, __x_load_u8(a, 16 + i))
        i += 1
    }
    __xrt_str_mark_ascii(c, len)
    return c
}

function __xrt_to_string(v: any) -> any {
    return __x_ptr_of(__xrt_to_string_raw(v))
}

// ---------------------------------------------------------------- print

function __xrt_b_print(v: any) -> unit {
    let s: any = __xrt_to_string(v)
    __x_write_stdout(s, true)
    return
}

function __xrt_b_write_string(v: any) -> unit {
    __x_write_stdout(v, false)
    return
}

function __xrt_b_fail(msg: any) -> unit {
    let s: any = __xrt_to_string(msg)
    __x_write_stderr(s)
    __x_write_stderr("\n")
    __x_exit(1)
    return
}

function __xrt_b_exit(code: any) -> unit {
    let c: integer = __x_unbox_int(code)
    __x_exit(c)
    return
}

// ---------------------------------------------------------------- lists

function __xrt_list_new(cap: integer) -> any {
    let mutable c: integer = cap
    if c < 0 then { c = 0 }
    let a: integer = __xrt_obj_new_raw(2, 4)
    __x_store_s64(a, 8, 0)
    __x_store_s64(a, 16, c)
    if c > 0 then {
        __x_store_s64(a, 24, __x_alloc(c * 8))
    } else {
        __x_store_s64(a, 24, 0)
    }
    return __x_ptr_of(a)
}

function __xrt_list_addr(l: any) -> integer {
    return __x_addr_of(l)
}

function __xrt_list_len_raw(a: integer) -> integer {
    return __x_load_s64(a, 8)
}

function __xrt_list_grow_raw(a: integer, need: integer) -> unit {
    let oldcap: integer = __x_load_s64(a, 16)
    let mutable cap: integer = oldcap
    if cap < 4 then { cap = 4 }
    while cap < need { cap = cap * 2 }
    let nd: integer = __x_alloc(cap * 8)
    let old: integer = __x_load_s64(a, 24)
    let len: integer = __x_load_s64(a, 8)
    let mutable i: integer = 0
    while i < len {
        __x_store_u64v(nd, i * 8, __x_load_u64v(old, i * 8))
        i += 1
    }
    __x_store_s64(a, 16, cap)
    __x_store_s64(a, 24, nd)
    return
}

function __xrt_list_push(l: any, v: any) -> unit {
    let a: integer = __x_addr_of(l)
    let len: integer = __x_load_s64(a, 8)
    let cap: integer = __x_load_s64(a, 16)
    if len >= cap then {
        __xrt_list_grow_raw(a, len + 1)
    }
    let data: integer = __x_load_s64(a, 24)
    __x_store_u64v(data, len * 8, v)
    __x_store_s64(a, 8, len + 1)
    return
}

function __xrt_list_get_raw(a: integer, idx: integer) -> any {
    let len: integer = __x_load_s64(a, 8)
    if idx < 0 or idx >= len then { __xrt_panic("list index is out of range") }
    let data: integer = __x_load_s64(a, 24)
    return __x_load_u64v(data, idx * 8)
}

function __xrt_list_get(l: any, idx: integer) -> any {
    return __xrt_list_get_raw(__x_addr_of(l), idx)
}

function __xrt_list_set_raw(a: integer, idx: integer, v: any) -> unit {
    let len: integer = __x_load_s64(a, 8)
    if idx < 0 or idx >= len then { __xrt_panic("list index is out of range") }
    let data: integer = __x_load_s64(a, 24)
    __x_store_u64v(data, idx * 8, v)
    return
}

function __xrt_list_set(l: any, idx: integer, v: any) -> unit {
    __xrt_list_set_raw(__x_addr_of(l), idx, v)
    return
}

// ---------------------------------------------------------------- maps (insertion-ordered entries + open-addressing index)

function __xrt_hash_key(k: any) -> integer {
    let t: integer = __x_tag(k)
    if t == 65528 then {
        let a: integer = __x_addr_of(k)
        let kind: integer = __xrt_kind_raw(a)
        if kind == 1 then {
            let len: integer = __xrt_str_len_raw(a)
            let mutable h: integer = 2166136261
            let mutable i: integer = 0
            while i < len {
                h = ((h ^ __x_load_u8(a, 16 + i)) * 16777619) & 2147483647
                i += 1
            }
            return h
        }
        if kind == 15 then {
            let lo: integer = __x_load_u32(a, 8)
            let hi: integer = __x_load_u32(a, 12)
            return (lo * 31 + hi) & 2147483647
        }
        return __x_lo32(k) & 2147483647
    }
    if t == 65529 or t == 65530 or t == 65531 then {
        return __x_payload(k) & 2147483647
    }
    return (__x_lo32(k) ^ __x_hi32(k)) & 2147483647
}

function __xrt_map_rehash(a: integer, new_bc: integer) {
    let nb: integer = __x_alloc(new_bc * 8)
    let data: integer = __x_load_s64(a, 24)
    let len: integer = __x_load_s64(a, 8)
    let mask: integer = new_bc - 1
    let mutable i: integer = 0
    while i < len {
        let k: any = __x_load_u64v(data, i * 16)
        let mutable b: integer = __xrt_hash_key(k) & mask
        while __x_load_s64(nb, b * 8) != 0 {
            b = (b + 1) & mask
        }
        __x_store_s64(nb, b * 8, i + 1)
        i += 1
    }
    __x_store_s64(a, 32, nb)
    __x_store_s64(a, 40, new_bc)
    return
}

function __xrt_map_new() -> any {
    let a: integer = __xrt_obj_new_raw(3, 5)
    __x_store_s64(a, 8, 0)
    __x_store_s64(a, 16, 8)
    __x_store_s64(a, 24, __x_alloc(8 * 16))
    __x_store_s64(a, 32, __x_alloc(16 * 8))
    __x_store_s64(a, 40, 16)
    return __x_ptr_of(a)
}

function __xrt_map_set(m: any, k: any, v: any) -> unit {
    let a: integer = __x_addr_of(m)
    let mutable len: integer = __x_load_s64(a, 8)
    let mutable cap: integer = __x_load_s64(a, 16)
    let mutable bc: integer = __x_load_s64(a, 40)
    if (len + 1) * 10 > bc * 7 then {
        bc = bc * 2
        __xrt_map_rehash(a, bc)
    }
    let mutable data: integer = __x_load_s64(a, 24)
    let buckets: integer = __x_load_s64(a, 32)
    let mask: integer = bc - 1
    let mutable b: integer = __xrt_hash_key(k) & mask
    while true {
        let slot: integer = __x_load_s64(buckets, b * 8)
        if slot == 0 then {
            if len >= cap then {
                cap = cap * 2
                let nd: integer = __x_alloc(cap * 16)
                let mutable j: integer = 0
                while j < len {
                    __x_store_u64v(nd, j * 16, __x_load_u64v(data, j * 16))
                    __x_store_u64v(nd, j * 16 + 8, __x_load_u64v(data, j * 16 + 8))
                    j += 1
                }
                __x_store_s64(a, 16, cap)
                __x_store_s64(a, 24, nd)
                data = nd
            }
            __x_store_u64v(data, len * 16, k)
            __x_store_u64v(data, len * 16 + 8, v)
            __x_store_s64(a, 8, len + 1)
            __x_store_s64(buckets, b * 8, len + 1)
            return
        }
        let idx: integer = slot - 1
        if __xrt_key_eq(__x_load_u64v(data, idx * 16), k) then {
            __x_store_u64v(data, idx * 16 + 8, v)
            return
        }
        b = (b + 1) & mask
    }
    return
}

function __xrt_map_get(m: any, k: any) -> any {
    let a: integer = __x_addr_of(m)
    let len: integer = __x_load_s64(a, 8)
    if len == 0 then { return __xrt_rt_none_val() }
    let data: integer = __x_load_s64(a, 24)
    let buckets: integer = __x_load_s64(a, 32)
    let bc: integer = __x_load_s64(a, 40)
    let mask: integer = bc - 1
    let mutable b: integer = __xrt_hash_key(k) & mask
    while true {
        let slot: integer = __x_load_s64(buckets, b * 8)
        if slot == 0 then { return __xrt_rt_none_val() }
        let idx: integer = slot - 1
        if __xrt_key_eq(__x_load_u64v(data, idx * 16), k) then {
            return __x_load_u64v(data, idx * 16 + 8)
        }
        b = (b + 1) & mask
    }
    return __xrt_rt_none_val()
}

function __xrt_map_clear(a: integer) {
    __x_store_s64(a, 8, 0)
    let bc: integer = __x_load_s64(a, 40)
    let buckets: integer = __x_load_s64(a, 32)
    let mutable i: integer = 0
    while i < bc {
        __x_store_s64(buckets, i * 8, 0)
        i += 1
    }
    return
}

function __xrt_rt_none_val() -> any {
    // none tag 0xFFFD; passed as raw XVal constant via helper intrinsic
    return __x_rt_none()
}

// ---------------------------------------------------------------- dynamic ops

function __xrt_is_int_any(v: any) -> boolean {
    let t: integer = __x_tag(v)
    if t == 65529 then { return true }
    if t == 65528 then {
        return __xrt_kind_raw(__x_addr_of(v)) == 15
    }
    return false
}

function __xrt_binop_raw(op: integer, a: any, b: any) -> any {
    let ta: integer = __x_tag(a)
    let tb: integer = __x_tag(b)
    let both_int: boolean = __xrt_is_int_any(a) and __xrt_is_int_any(b)
    if both_int then {
        let ai: integer = __x_unbox_int(a)
        let bi: integer = __x_unbox_int(b)
        if op == 1 then { return ai + bi }
        if op == 2 then { return ai - bi }
        if op == 3 then { return ai * bi }
        if op == 4 then { return ai / bi }
        if op == 5 then { return ai % bi }
        if op == 6 then { return ai == bi }
        if op == 7 then { return ai != bi }
        if op == 8 then { return ai < bi }
        if op == 9 then { return ai <= bi }
        if op == 10 then { return ai > bi }
        if op == 11 then { return ai >= bi }
        if op == 12 then { return ai & bi }
        if op == 13 then { return ai | bi }
        if op == 14 then { return ai ^ bi }
        if op == 15 then { return ai << bi }
        if op == 16 then { return ai >> bi }
        if op == 17 then { return ai and bi }
        if op == 18 then { return ai or bi }
    }
    let aptr: boolean = ta == 65528
    let bptr: boolean = tb == 65528
    if aptr and bptr then {
        let aa: integer = __x_addr_of(a)
        let ba: integer = __x_addr_of(b)
        let ak: integer = __xrt_kind_raw(aa)
        let bk: integer = __xrt_kind_raw(ba)
        if ak == 1 and bk == 1 then {
            if op == 1 then { return __x_ptr_of(__xrt_str_concat_raw(aa, ba)) }
            if op == 6 then { return __xrt_str_eq_raw(aa, ba) }
            if op == 7 then { return not __xrt_str_eq_raw(aa, ba) }
            let c: integer = __xrt_str_cmp_raw(aa, ba)
            if op == 8 then { return c < 0 }
            if op == 9 then { return c <= 0 }
            if op == 10 then { return c > 0 }
            if op == 11 then { return c >= 0 }
        }
        if ak == 15 and bk == 15 then {
            let c2: integer = __x_i64_cmp(a, b)
            if op == 6 then { return c2 == 0 }
            if op == 7 then { return c2 != 0 }
            if op == 8 then { return c2 < 0 }
            if op == 9 then { return c2 <= 0 }
            if op == 10 then { return c2 > 0 }
            if op == 11 then { return c2 >= 0 }
        }
        if op == 6 then { return __x_bits_eq(a, b) }
        if op == 7 then { return not __x_bits_eq(a, b) }
    }
    if op == 6 then { return __x_bits_eq(a, b) }
    if op == 7 then { return not __x_bits_eq(a, b) }
    if ta == 65530 and tb == 65530 then {
        let ai2: integer = __x_payload(a)
        let bi2: integer = __x_payload(b)
        if op == 8 then { return ai2 < bi2 }
        if op == 9 then { return ai2 <= bi2 }
        if op == 10 then { return ai2 > bi2 }
        if op == 11 then { return ai2 >= bi2 }
    }
    if ta == 65531 and tb == 65531 then {
        let ab: boolean = __x_payload(a) != 0
        let bb: boolean = __x_payload(b) != 0
        if op == 17 then { return ab and bb }
        if op == 18 then { return ab or bb }
    }
    if ta < 65528 and tb < 65528 then {
        let af: float = a
        let bf: float = b
        if op == 1 then { return af + bf }
        if op == 2 then { return af - bf }
        if op == 3 then { return af * bf }
        if op == 4 then { return af / bf }
        if op == 6 then { return af == bf }
        if op == 7 then { return af != bf }
        if op == 8 then { return af < bf }
        if op == 9 then { return af <= bf }
        if op == 10 then { return af > bf }
        if op == 11 then { return af >= bf }
    }
    if op == 19 then {
        // `in` membership on list/map/string/range.
        return __xrt_in_value(a, b)
    }
    __xrt_panic("unsupported dynamic binary operation")
    return a
}

function __xrt_binop(op: integer, a: any, b: any) -> any {
    return __xrt_binop_raw(op, a, b)
}

function __xrt_unop_raw(op: integer, a: any) -> any {
    let t: integer = __x_tag(a)
    if op == 1 then {
        if t == 65529 then {
            let iv: integer = __x_unbox_int(a)
            return 0 - iv
        }
        if t == 65528 and __xrt_kind_raw(__x_addr_of(a)) == 15 then {
            return __x_i64_neg(a)
        }
        if t < 65528 then {
            let fv: float = a
            return 0.0 - fv
        }
    }
    if op == 2 then {
        if t == 65529 then {
            let iv2: integer = __x_unbox_int(a)
            return ~ iv2
        }
        if t == 65528 and __xrt_kind_raw(__x_addr_of(a)) == 15 then {
            return __x_i64_not(a)
        }
    }
    if op == 3 then {
        if t == 65531 then {
            if __x_payload(a) != 0 then { return false }
            return true
        }
    }
    __xrt_panic("unsupported dynamic unary operation")
    return a
}

function __xrt_unop(op: integer, a: any) -> any {
    return __xrt_unop_raw(op, a)
}

function __xrt_length(v: any) -> integer {
    let t: integer = __x_tag(v)
    if t == 65528 then {
        let a: integer = __x_addr_of(v)
        let k: integer = __xrt_kind_raw(a)
        if k == 1 then { return __xrt_str_cp_len_raw(a) }
        if k == 2 or k == 3 or k == 7 then { return __x_load_s64(a, 8) }
    }
    __xrt_panic("length needs a list, map, string, or builder")
    return 0
}

function __xrt_b_length(v: any) -> integer {
    return __xrt_length(v)
}

function __xrt_index_get(o: any, idx: any) -> any {
    let t: integer = __x_tag(o)
    if t == 65528 then {
        let a: integer = __x_addr_of(o)
        let k: integer = __xrt_kind_raw(a)
        if k == 2 then {
            let i: integer = __x_unbox_int(idx)
            return __xrt_list_get_raw(a, i)
        }
        if k == 1 then {
            let i2: integer = __x_unbox_int(idx)
            return __x_char_of_int(__xrt_str_get_cp(a, i2))
        }
        if k == 3 then {
            return __xrt_map_get(o, idx)
        }
        if k == 6 then {
            let i3: integer = __x_unbox_int(idx)
            return __xrt_obj_get(o, i3)
        }
    }
    __xrt_panic("index needs a list, map, string, or tuple")
    return o
}

function __xrt_index_set(o: any, idx: any, v: any) -> unit {
    let t: integer = __x_tag(o)
    if t == 65528 then {
        let a: integer = __x_addr_of(o)
        let k: integer = __xrt_kind_raw(a)
        if k == 2 then {
            __xrt_list_set_raw(a, __x_unbox_int(idx), v)
            return
        }
        if k == 6 then {
            __xrt_obj_set(o, __x_unbox_int(idx), v)
            return
        }
        if k == 3 then {
            __xrt_map_set(o, idx, v)
            return
        }
    }
    __xrt_panic("index assignment needs a list, map, or tuple")
    return
}

function __xrt_slice_get(o: any, start: any, stop: any, incl: integer) -> any {
    let t: integer = __x_tag(o)
    if t == 65528 then {
        let a: integer = __x_addr_of(o)
        let k: integer = __xrt_kind_raw(a)
        if k == 1 then {
            let mutable s: integer = 0
            if __x_tag(start) == 65529 then { s = __x_unbox_int(start) }
            let mutable e: integer = __xrt_str_cp_len_raw(a)
            if __x_tag(stop) == 65529 then { e = __x_unbox_int(stop) }
            return __x_ptr_of(__xrt_str_slice_raw(a, s, e, incl))
        }
        if k == 2 then {
            let aa: integer = __x_addr_of(o)
            let len: integer = __x_load_s64(aa, 8)
            let mutable s2: integer = 0
            if __x_tag(start) == 65529 then { s2 = __x_unbox_int(start) }
            let mutable e2: integer = len
            if __x_tag(stop) == 65529 then { e2 = __x_unbox_int(stop) }
            if incl != 0 then { e2 = e2 + 1 }
            let out: any = __xrt_list_new(e2 - s2)
            let mutable i: integer = s2
            while i < e2 {
                __xrt_list_push(out, __xrt_list_get_raw(aa, i))
                i += 1
            }
            return out
        }
    }
    __xrt_panic("slice needs a string or list")
    return o
}

// ---------------------------------------------------------------- type tests

function __xrt_is_type(v: any, code: integer, tid: integer) -> boolean {
    let t: integer = __x_tag(v)
    if code == 13 then { return true }
    if code == 1 then { return t == 65529 }
    if code == 2 then { return t < 65528 }
    if code == 3 then { return t == 65531 }
    if code == 4 then { return t == 65530 }
    if code == 5 then {
        if t != 65528 then { return false }
        return __xrt_kind_raw(__x_addr_of(v)) == 1
    }
    if code == 6 then { return t == 65532 }
    if code == 7 then { return t == 65533 }
    if code == 8 then {
        if t != 65528 then { return false }
        return __xrt_kind_raw(__x_addr_of(v)) == 2
    }
    if code == 9 then {
        if t != 65528 then { return false }
        return __xrt_kind_raw(__x_addr_of(v)) == 3
    }
    if code == 10 then {
        if t != 65528 then { return false }
        let a: integer = __x_addr_of(v)
        return __xrt_kind_raw(a) == 4 and __xrt_type_raw(a) == tid
    }
    if code == 11 then {
        if t != 65528 then { return false }
        let a2: integer = __x_addr_of(v)
        return __xrt_kind_raw(a2) == 5 and __xrt_type_raw(a2) == tid
    }
    if code == 12 then {
        if t != 65528 then { return false }
        return __xrt_kind_raw(__x_addr_of(v)) == 6
    }
    return false
}

function __xrt_as_type(v: any, code: integer) -> any {
    if code == 13 then { return v }
    if code == 1 then {
        let t: integer = __x_tag(v)
        if t < 65528 then {
            let f: float = v
            let i: integer = f as integer
            return i
        }
        if t == 65530 then {
            let cp: integer = __x_payload(v)
            return cp
        }
        return v
    }
    if code == 2 then {
        if __x_tag(v) == 65529 then {
            let i2: integer = __x_unbox_int(v)
            let f2: float = i2 as float
            return f2
        }
        return v
    }
    if code == 4 then {
        let tc: integer = __x_tag(v)
        if tc == 65530 then { return v }
        if tc == 65529 then {
            let ci: integer = __x_unbox_int(v)
            if ci < 0 or ci > 1114111 or (ci >= 55296 and ci <= 57343) then {
                __xrt_panic("integer is not a valid character code")
            }
            return __x_char_of_int(ci)
        }
        if tc == 65528 then {
            let sa: integer = __x_addr_of(v)
            if __xrt_kind_raw(sa) == 1 then {
                if __xrt_str_len_raw(sa) == 0 then {
                    __xrt_panic("empty string cannot be converted to character")
                }
                let cp2: integer = __xrt_str_get_cp(sa, 0)
                return __x_char_of_int(cp2)
            }
        }
        __xrt_panic("value cannot be converted to character")
        return v
    }
    return v
}

function __xrt_choice_test(o: any, cid: integer, vid: integer) -> boolean {
    if __x_tag(o) != 65528 then { return false }
    let a: integer = __x_addr_of(o)
    if __xrt_kind_raw(a) != 5 then { return false }
    return __xrt_type_raw(a) == cid and __xrt_variant_raw(a) == vid
}

// ---------------------------------------------------------------- builders

function __xrt_builder_new() -> any {
    let a: integer = __xrt_obj_new_raw(7, 4)
    __x_store_s64(a, 8, 0)
    __x_store_s64(a, 16, 16)
    __x_store_s64(a, 24, __x_alloc(32))
    return __x_ptr_of(a)
}

// Boxed-builder wrappers for the `_runtime_builder_*` primitives used by
// stage1 sources (the internal helpers above take raw builder addresses).
function __xrt_br_builder_capacity(v: any) -> any {
    let a: integer = __x_addr_of(v)
    return __x_load_s64(a, 16)
}

function __xrt_br_builder_reserve(v: any, extra: integer) -> unit {
    let a: integer = __x_addr_of(v)
    __xrt_builder_reserve(a, extra)
    return
}

function __xrt_builder_reserve(a: integer, extra: integer) -> unit {
    let len: integer = __x_load_s64(a, 8)
    let cap: integer = __x_load_s64(a, 16)
    let need: integer = len + extra + 1
    if need > cap then {
        let mutable nc: integer = cap
        if nc < 16 then { nc = 16 }
        while nc < need { nc = nc * 2 }
        let nd: integer = __x_alloc(nc + 1)
        let old: integer = __x_load_s64(a, 24)
        let mutable i: integer = 0
        while i < len {
            __x_store_u8(nd, i, __x_load_u8(old, i))
            i += 1
        }
        __x_store_s64(a, 16, nc)
        __x_store_s64(a, 24, nd)
    }
    return
}

function __xrt_builder_append_byte(a: integer, b: integer) -> unit {
    __xrt_builder_reserve(a, 1)
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    __x_store_u8(data, len, b)
    __x_store_s64(a, 8, len + 1)
    __x_store_u8(data, len + 1, 0)
    return
}

function __xrt_builder_to_string(b: any) -> any {
    let a: integer = __x_addr_of(b)
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    return __xrt_str_from_raw(data, len)
}

function __xrt_b_typed_builder_append_char(b: any, ch: any) -> unit {
    let a: integer = __x_addr_of(b)
    let mutable cp: integer = 0
    if __x_tag(ch) == 65530 then {
        cp = __x_payload(ch)
    } else {
        cp = __x_unbox_int(ch)
    }
    if cp < 0 or cp > 1114111 then { __xrt_panic("append_char needs a character") }
    let len: integer = __x_load_s64(a, 8)
    __xrt_builder_reserve(a, 4)
    let data: integer = __x_load_s64(a, 24)
    let endoff: integer = __xrt_utf8_put(data, len, cp)
    __x_store_s64(a, 8, endoff)
    __x_store_u8(data, endoff, 0)
    return
}

// ---------------------------------------------------------------- boxes/closures

function __xrt_box_new(v: any) -> any {
    let a: integer = __xrt_obj_new_raw(9, 1)
    __x_store_u64v(a, 8, v)
    return __x_ptr_of(a)
}

function __xrt_box_get(b: any) -> any {
    return __xrt_obj_get(b, 0)
}

function __xrt_box_set(b: any, v: any) -> unit {
    __xrt_obj_set(b, 0, v)
    return
}

function __xrt_closure_alloc(ncap: integer) -> any {
    return __xrt_obj_new(8, 3 + ncap)
}

// ---------------------------------------------------------------- closures call

function __xrt_names_seq_at(s: any, idx: integer, out: integer) -> integer {
    // Parse the idx-th NUL-separated name in s; store its raw bytes into out
    // and return its length. out capacity assumed sufficient.
    let a: integer = __x_addr_of(s)
    let len: integer = __xrt_str_len_raw(a)
    let mutable pos: integer = 0
    let mutable cur: integer = 0
    while cur < idx {
        while pos < len and __x_load_u8(a, 16 + pos) != 0 { pos += 1 }
        if pos < len then { pos += 1 }
        cur += 1
    }
    let start: integer = pos
    while pos < len and __x_load_u8(a, 16 + pos) != 0 { pos += 1 }
    let n: integer = pos - start
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(out, i, __x_load_u8(a, 16 + start + i))
        i += 1
    }
    __x_store_u8(out, n, 0)
    return n
}

function __xrt_call_closure_names(fn: any, argc: integer, args_ptr: integer, names: any) -> any {
    let ca: integer = __x_addr_of(fn)
    let code: any = __x_load_u64v(ca, 8)
    let pnames: any = __x_load_u64v(ca, 16)
    let np: integer = __x_load_s64(ca, 24)
    // detect any named argument: names string length > argc means at least one NUL? All positional names string is argc NULs; treat non-empty segment as named.
    let nlen: integer = __xrt_str_len(names)
    let mutable any_named: boolean = false
    let mutable i0: integer = 0
    while i0 < nlen and i0 < argc {
        if __x_load_u8(__x_addr_of(names), 16 + i0) != 0 then { any_named = true }
        // skip segment
        while i0 < nlen and __x_load_u8(__x_addr_of(names), 16 + i0) != 0 { i0 += 1 }
        i0 += 1
    }
    if not any_named then {
        let res: any = __x_invoke_closure_raw(code, fn, args_ptr)
        return res
    }
    let ordered: integer = __x_alloc(argc * 8)
    let namebuf: integer = __x_alloc(1024)
    let mutable ai: integer = 0
    while ai < argc {
        let nl: integer = __xrt_names_seq_at(names, ai, namebuf)
        let mutable target: integer = -1
        if nl == 0 then {
            target = ai
        } else {
            let mutable j: integer = 0
            let pbuf: integer = __x_alloc(1024)
            while j < np and target < 0 {
                let pl: integer = __xrt_names_seq_at(pnames, j, pbuf)
                if pl == nl then {
                    let mutable eq: boolean = true
                    let mutable k: integer = 0
                    while k < nl and eq {
                        if __x_load_u8(namebuf, k) != __x_load_u8(pbuf, k) then { eq = false }
                        k += 1
                    }
                    if eq then { target = j }
                }
                j += 1
            }
        }
        if target >= 0 then {
            __x_store_u64v(ordered, target * 8, __x_load_u64v(args_ptr, ai * 8))
        } else {
            __xrt_panic("function value has no such named parameter")
        }
        ai += 1
    }
    let res2: any = __x_invoke_closure_raw(code, fn, ordered)
    return res2
}

function __xrt_call_closure0(fn: any) -> any {
    let ca: integer = __x_addr_of(fn)
    let code: any = __x_load_u64v(ca, 8)
    let res: any = __x_invoke_closure_raw(code, fn, 0)
    return res
}

// ---------------------------------------------------------------- throw state / scheduler

function __xrt_state_get(idx: integer) -> integer {
    return __x_load_s64(__x_state_addr(idx), 0)
}

function __xrt_state_set(idx: integer, v: integer) -> unit {
    __x_store_s64(__x_state_addr(idx), 0, v)
    return
}

function __xrt_boot() -> unit {
    if __xrt_state_get(0) != 0 then { return }
    let t: integer = __x_alloc(160)
    __x_store_s64(t, 104, 0)
    __x_store_s64(t, 88, 0)
    __x_store_s64(t, 120, t)
    __xrt_state_set(0, t)
    __xrt_state_set(1, t)
    return
}

function __xrt_cur_task() -> integer {
    return __xrt_state_get(0)
}

function __xrt_has_throw() -> boolean {
    let t: integer = __xrt_cur_task()
    if t == 0 then { return false }
    return __x_load_s64(t, 88) != 0
}

function __xrt_set_throw(v: any) -> unit {
    let t: integer = __xrt_cur_task()
    __x_store_s64(t, 88, 1)
    __x_store_u64v(t, 96, v)
    return
}

function __xrt_clear_throw() -> unit {
    let t: integer = __xrt_cur_task()
    __x_store_s64(t, 88, 0)
    __x_store_u64v(t, 96, 0)
    return
}

function __xrt_get_throw() -> any {
    let t: integer = __xrt_cur_task()
    return __x_load_u64v(t, 96)
}

function __xrt_yield() -> unit {
    let cur: integer = __xrt_cur_task()
    let head: integer = __xrt_state_get(1)
    if head == 0 then { return }
    let mutable next: integer = __x_load_s64(cur, 120)
    let mutable guard: integer = 0
    while guard < 1000 {
        if next == cur then { return }
        if __x_load_s64(next, 104) == 0 then {
            __xrt_state_set(0, next)
            __x_ctx_switch(cur, next)
            return
        }
        next = __x_load_s64(next, 120)
        guard += 1
    }
    return
}

function __xrt_task_new(closure: any) -> integer {
    let t: integer = __x_alloc(176)
    let stack: integer = __x_alloc(1048576)
    let top: integer = stack + 1048576
    let tramp: integer = __x_trampoline_addr()
    __x_store_s64(t, 0, top - 8)
    __x_store_s64(top - 8, 0, tramp)
    __x_store_u64v(t, 72, closure)
    __x_store_s64(t, 88, 0)
    __x_store_u64v(t, 96, 0)
    __x_store_s64(t, 104, 0)
    __x_store_u64v(t, 80, 0)
    let cur: integer = __xrt_cur_task()
    let head: integer = __xrt_state_get(1)
    if cur == 0 then {
        __x_store_s64(t, 120, t)
        __xrt_state_set(0, t)
        __xrt_state_set(1, t)
    } else {
        let nxt: integer = __x_load_s64(cur, 120)
        __x_store_s64(t, 120, nxt)
        __x_store_s64(cur, 120, t)
    }
    return t
}

function __xrt_task_main() -> unit {
    let t: integer = __xrt_cur_task()
    let closure: any = __x_load_u64v(t, 72)
    let res: any = __xrt_call_closure0(closure)
    __x_store_u64v(t, 80, res)
    __x_store_s64(t, 104, 1)
    let cur: integer = t
    let mutable next: integer = __x_load_s64(cur, 120)
    let mutable guard: integer = 0
    while guard < 2000 {
        if __x_load_s64(next, 104) == 0 and next != cur then {
            __xrt_state_set(0, next)
            __x_ctx_switch(cur, next)
            guard = 2000
        } else {
            next = __x_load_s64(next, 120)
            guard += 1
        }
    }
    __x_exit(0)
    return
}

function __xrt_task_group_new() -> any {
    let a: integer = __xrt_obj_new_raw(13, 4)
    __x_store_s64(a, 8, 0)
    __x_store_s64(a, 16, 8)
    __x_store_s64(a, 24, __x_alloc(8 * 16))
    return __x_ptr_of(a)
}

function __xrt_task_group_add(g: any, task_addr: integer) -> unit {
    let a: integer = __x_addr_of(g)
    let len: integer = __x_load_s64(a, 8)
    let cap: integer = __x_load_s64(a, 16)
    let data: integer = __x_load_s64(a, 24)
    if len >= cap then {
        let nc: integer = cap * 2
        let nd: integer = __x_alloc(nc * 8)
        let mutable i: integer = 0
        while i < len {
            __x_store_u64v(nd, i * 8, __x_load_u64v(data, i * 8))
            i += 1
        }
        __x_store_s64(a, 16, nc)
        __x_store_s64(a, 24, nd)
    }
    let d2: integer = __x_load_s64(a, 24)
    __x_store_u64v(d2, len * 8, task_addr)
    __x_store_s64(a, 8, len + 1)
    return
}

function __xrt_br_task_group_new() -> any {
    return __xrt_task_group_new()
}

function __xrt_br_task_spawn(g: any, closure: any) -> unit {
    let t: integer = __xrt_task_new(closure)
    __xrt_task_group_add(g, t)
    return
}

function __xrt_br_task_join_all(g: any) -> unit {
    let a: integer = __x_addr_of(g)
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    let cur: integer = __xrt_cur_task()
    let mutable i: integer = 0
    while i < len {
        let t: integer = __x_load_s64(data, i * 8)
        while __x_load_s64(t, 104) == 0 {
            __xrt_yield()
        }
        if __x_load_s64(t, 88) != 0 then {
            if __x_load_s64(cur, 88) == 0 then {
                __x_store_s64(cur, 88, 1)
                __x_store_u64v(cur, 96, __x_load_u64v(t, 96))
            }
            __x_store_s64(t, 88, 0)
        }
        i += 1
    }
    return
}

// ---------------------------------------------------------------- channels

function __xrt_channel_new() -> any {
    let a: integer = __xrt_obj_new_raw(10, 5)
    __x_store_s64(a, 8, 0)
    __x_store_u64v(a, 16, 0)
    __x_store_s64(a, 24, 0)
    __x_store_s64(a, 32, 0)
    return __x_ptr_of(a)
}

function __xrt_channel_send(ch: any, v: any) -> unit {
    let a: integer = __x_addr_of(ch)
    while __x_load_s64(a, 8) != 0 { __xrt_yield() }
    __x_store_u64v(a, 16, v)
    __x_store_s64(a, 8, 1)
    while __x_load_s64(a, 8) != 0 { __xrt_yield() }
    return
}

function __xrt_channel_receive(ch: any) -> any {
    let a: integer = __x_addr_of(ch)
    let mutable running: boolean = true
    let mutable out: any = 0
    while running {
        if __x_load_s64(a, 8) != 0 then {
            out = __x_load_u64v(a, 16)
            __x_store_s64(a, 8, 0)
            __x_store_u64v(a, 16, 0)
            running = false
        } else {
            __x_store_s64(a, 24, __x_load_s64(a, 24) + 1)
            while __x_load_s64(a, 8) == 0 { __xrt_yield() }
            __x_store_s64(a, 24, __x_load_s64(a, 24) - 1)
        }
    }
    return out
}

function __xrt_br_channel_can_receive(ch: any) -> boolean {
    let a: integer = __x_addr_of(ch)
    return __x_load_s64(a, 8) != 0
}

function __xrt_br_channel_can_send(ch: any) -> boolean {
    let a: integer = __x_addr_of(ch)
    return __x_load_s64(a, 8) == 0 and (__x_load_s64(a, 24) > 0 or __x_load_s64(a, 32) > 0)
}

function __xrt_br_channel_add_receive_offer(ch: any) -> unit {
    let a: integer = __x_addr_of(ch)
    __x_store_s64(a, 32, __x_load_s64(a, 32) + 1)
    __xrt_yield()
    return
}

function __xrt_br_channel_remove_receive_offer(ch: any) -> unit {
    let a: integer = __x_addr_of(ch)
    let n: integer = __x_load_s64(a, 32)
    if n > 0 then { __x_store_s64(a, 32, n - 1) }
    return
}

function __xrt_br_wait_channel_change() -> unit {
    __xrt_yield()
    return
}

// ---------------------------------------------------------------- threads

function __xrt_br_thread_spawn(closure: any) -> any {
    let t: integer = __xrt_task_new(closure)
    return t
}

function __xrt_br_thread_spawn_with_stack(closure: any, stack_size: any) -> any {
    let t: integer = __xrt_task_new(closure)
    return t
}

function __xrt_br_thread_join(h: any) -> any {
    let t: integer = __x_unbox_int(h)
    while __x_load_s64(t, 104) == 0 { __xrt_yield() }
    let res: any = __x_load_u64v(t, 80)
    let cur: integer = __xrt_cur_task()
    if __x_load_s64(t, 88) != 0 then {
        if __x_load_s64(cur, 88) == 0 then {
            __x_store_s64(cur, 88, 1)
            __x_store_u64v(cur, 96, __x_load_u64v(t, 96))
        }
        __x_store_s64(t, 88, 0)
    }
    return __xrt_rt_result2(0, res)
}

function __xrt_br_thread_detach(h: any) -> any {
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_thread_is_finished(h: any) -> boolean {
    let t: integer = __x_unbox_int(h)
    return __x_load_s64(t, 104) != 0
}

function __xrt_br_thread_yield() -> unit {
    __xrt_yield()
    return
}

// ---------------------------------------------------------------- sync

function __xrt_br_sync_new_mutex() -> integer {
    return 1
}

function __xrt_br_sync_new_condvar() -> integer {
    let a: integer = __xrt_obj_new_raw(16, 1)
    __x_store_s64(a, 8, 0)
    return __x_ptr_of(a)
}

function __xrt_br_sync_destroy(h: any) -> any {
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_mutex_lock(h: any) -> any {
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_mutex_unlock(h: any) -> any {
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_condvar_wait(cv: any, m: any) -> any {
    let a: integer = __x_addr_of(cv)
    while __x_load_s64(a, 8) == 0 { __xrt_yield() }
    __x_store_s64(a, 8, 0)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_condvar_wait_timeout(cv: any, m: any, timeout: any) -> any {
    let a: integer = __x_addr_of(cv)
    if __x_load_s64(a, 8) != 0 then {
        __x_store_s64(a, 8, 0)
        return __xrt_rt_result2(0, true)
    }
    return __xrt_rt_result2(0, false)
}

function __xrt_br_sync_condvar_notify_one(cv: any) -> any {
    let a: integer = __x_addr_of(cv)
    __x_store_s64(a, 8, 1)
    __xrt_yield()
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_new_atomic_integer(init: any) -> integer {
    let a: integer = __xrt_obj_new_raw(17, 1)
    let v: integer = __x_unbox_int(init)
    __x_store_s64(a, 8, v)
    return __x_ptr_of(a)
}

function __xrt_br_sync_atomic_int_load(h: any, order: any) -> any {
    let a: integer = __x_addr_of(h)
    return __xrt_rt_result2(0, __x_load_s64(a, 8))
}

function __xrt_br_sync_atomic_int_sub(h: any, delta: any, order: any) -> any {
    let a: integer = __x_addr_of(h)
    let d: integer = __x_unbox_int(delta)
    let nv: integer = __x_load_s64(a, 8) - d
    __x_store_s64(a, 8, nv)
    return __xrt_rt_result2(0, nv)
}

function __xrt_br_sync_atomic_int_and(h: any, mask: any, order: any) -> any {
    let a: integer = __x_addr_of(h)
    let prev: integer = __x_load_s64(a, 8)
    __x_store_s64(a, 8, prev & __x_unbox_int(mask))
    return __xrt_rt_result2(0, prev)
}

function __xrt_br_sync_atomic_int_or(h: any, mask: any, order: any) -> any {
    let a: integer = __x_addr_of(h)
    let prev: integer = __x_load_s64(a, 8)
    __x_store_s64(a, 8, prev | __x_unbox_int(mask))
    return __xrt_rt_result2(0, prev)
}

function __xrt_br_sync_atomic_int_xor(h: any, mask: any, order: any) -> any {
    let a: integer = __x_addr_of(h)
    let prev: integer = __x_load_s64(a, 8)
    __x_store_s64(a, 8, prev ^ __x_unbox_int(mask))
    return __xrt_rt_result2(0, prev)
}

function __xrt_br_sync_fence(order: any) -> any {
    let o: integer = __x_unbox_int(order)
    if o < 0 or o > 4 then { return __xrt_rt_result2(4, 0) }
    return __xrt_rt_result2(0, 0)
}

// ---------------------------------------------------------------- bytes

function __xrt_bytes_alloc(len: integer, cap: integer) -> integer {
    let mutable c: integer = cap
    if c < len + 1 then { c = len + 1 }
    if c < 16 then { c = 16 }
    let a: integer = __xrt_obj_new_raw(14, 3)
    __x_store_s64(a, 8, len)
    __x_store_s64(a, 16, c)
    __x_store_s64(a, 24, __x_alloc(c))
    return a
}

function __xrt_bytes_raw(v: any) -> integer {
    let t: integer = __x_tag(v)
    if t != 65528 then { __xrt_panic("expected Bytes value") }
    let a: integer = __x_addr_of(v)
    if __xrt_kind_raw(a) != 14 then { __xrt_panic("expected Bytes value") }
    return a
}

function __xrt_bytes_utf8_valid(data: integer, len: integer) -> boolean {
    let mutable i: integer = 0
    while i < len {
        let b0: integer = __x_load_u8(data, i)
        if b0 < 128 then {
            i += 1
        } else if b0 >= 194 and b0 <= 223 then {
            if i + 1 >= len or (__x_load_u8(data, i + 1) & 192) != 128 then { return false }
            i += 2
        } else if b0 == 224 then {
            if i + 2 >= len or __x_load_u8(data, i + 1) < 160 or __x_load_u8(data, i + 1) > 191 or (__x_load_u8(data, i + 2) & 192) != 128 then { return false }
            i += 3
        } else if (b0 >= 225 and b0 <= 236) or (b0 >= 238 and b0 <= 239) then {
            if i + 2 >= len or (__x_load_u8(data, i + 1) & 192) != 128 or (__x_load_u8(data, i + 2) & 192) != 128 then { return false }
            i += 3
        } else if b0 == 237 then {
            if i + 2 >= len or __x_load_u8(data, i + 1) < 128 or __x_load_u8(data, i + 1) > 159 or (__x_load_u8(data, i + 2) & 192) != 128 then { return false }
            i += 3
        } else if b0 == 240 then {
            if i + 3 >= len or __x_load_u8(data, i + 1) < 144 or __x_load_u8(data, i + 1) > 191 or (__x_load_u8(data, i + 2) & 192) != 128 or (__x_load_u8(data, i + 3) & 192) != 128 then { return false }
            i += 4
        } else if b0 >= 241 and b0 <= 243 then {
            if i + 3 >= len or (__x_load_u8(data, i + 1) & 192) != 128 or (__x_load_u8(data, i + 2) & 192) != 128 or (__x_load_u8(data, i + 3) & 192) != 128 then { return false }
            i += 4
        } else if b0 == 244 then {
            if i + 3 >= len or __x_load_u8(data, i + 1) < 128 or __x_load_u8(data, i + 1) > 143 or (__x_load_u8(data, i + 2) & 192) != 128 or (__x_load_u8(data, i + 3) & 192) != 128 then { return false }
            i += 4
        } else {
            return false
        }
    }
    return true
}

function __xrt_bytes_append_raw(a: integer, src: integer, n: integer) -> unit {
    let len: integer = __x_load_s64(a, 8)
    let cap: integer = __x_load_s64(a, 16)
    let need: integer = len + n + 1
    if need > cap then {
        let mutable nc: integer = cap
        if nc < 16 then { nc = 16 }
        while nc < need { nc = nc * 2 }
        let nd: integer = __x_alloc(nc + 1)
        let old: integer = __x_load_s64(a, 24)
        let mutable i: integer = 0
        while i < len {
            __x_store_u8(nd, i, __x_load_u8(old, i))
            i += 1
        }
        __x_store_s64(a, 16, nc)
        __x_store_s64(a, 24, nd)
    }
    let data: integer = __x_load_s64(a, 24)
    let mutable j: integer = 0
    while j < n {
        __x_store_u8(data, len + j, __x_load_u8(src, j))
        j += 1
    }
    __x_store_s64(a, 8, len + n)
    __x_store_u8(data, len + n, 0)
    return
}

function __xrt_br_bytes_new(cap: any) -> any {
    let mutable c: integer = __x_unbox_int(cap)
    if c < 0 then { c = 0 }
    let a: integer = __xrt_bytes_alloc(0, c)
    __x_store_u8(__x_load_s64(a, 24), 0, 0)
    return __x_ptr_of(a)
}

function __xrt_br_bytes_from_string(s: any) -> any {
    let sa: integer = __x_addr_of(s)
    if __xrt_kind_raw(sa) != 1 then { __xrt_panic("_runtime_bytes_from_string needs a string") }
    let n: integer = __xrt_str_len_raw(sa)
    let a: integer = __xrt_bytes_alloc(n, n + 1)
    let d: integer = __x_load_s64(a, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(d, i, __x_load_u8(sa, 16 + i))
        i += 1
    }
    __x_store_u8(d, n, 0)
    return __x_ptr_of(a)
}

function __xrt_br_bytes_to_string(b: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    if not __xrt_bytes_utf8_valid(data, len) then { return __x_rt_none() }
    return __x_ptr_of(__xrt_str_from_raw(data, len))
}

function __xrt_br_bytes_length(b: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    return __x_load_s64(a, 8)
}

function __xrt_br_bytes_copy(b: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    let len: integer = __x_load_s64(a, 8)
    let out: integer = __xrt_bytes_alloc(len, len + 1)
    let src: integer = __x_load_s64(a, 24)
    let dst: integer = __x_load_s64(out, 24)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(dst, i, __x_load_u8(src, i))
        i += 1
    }
    __x_store_u8(dst, len, 0)
    return __x_ptr_of(out)
}

function __xrt_br_bytes_get(b: any, index: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    let i: integer = __x_unbox_int(index)
    let len: integer = __x_load_s64(a, 8)
    if i < 0 or i >= len then { __xrt_panic("byte index is out of range") }
    return __x_load_u8(__x_load_s64(a, 24), i)
}

function __xrt_br_bytes_set(b: any, index: any, value: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    let i: integer = __x_unbox_int(index)
    let v: integer = __x_unbox_int(value)
    let len: integer = __x_load_s64(a, 8)
    if i < 0 or i >= len then { __xrt_panic("byte index is out of range") }
    if v < 0 or v > 255 then { __xrt_panic("byte value must be between 0 and 255") }
    __x_store_u8(__x_load_s64(a, 24), i, v)
    return 0
}

function __xrt_br_bytes_append_byte(b: any, value: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    let v: integer = __x_unbox_int(value)
    if v < 0 or v > 255 then { __xrt_panic("byte value must be between 0 and 255") }
    let tmp: integer = __x_alloc(2)
    __x_store_u8(tmp, 0, v)
    __xrt_bytes_append_raw(a, tmp, 1)
    return 0
}

function __xrt_br_bytes_append_bytes(b: any, other: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    let o: integer = __xrt_bytes_raw(other)
    let n: integer = __x_load_s64(o, 8)
    if a == o then {
        let copy: integer = __x_alloc(n + 1)
        let src: integer = __x_load_s64(a, 24)
        let mutable i: integer = 0
        while i < n {
            __x_store_u8(copy, i, __x_load_u8(src, i))
            i += 1
        }
        __xrt_bytes_append_raw(a, copy, n)
    } else {
        __xrt_bytes_append_raw(a, __x_load_s64(o, 24), n)
    }
    return 0
}

function __xrt_br_bytes_append_string(b: any, text: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    let sa: integer = __x_addr_of(text)
    let n: integer = __xrt_str_len_raw(sa)
    let copy: integer = __x_alloc(n + 1)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(copy, i, __x_load_u8(sa, 16 + i))
        i += 1
    }
    __xrt_bytes_append_raw(a, copy, n)
    return 0
}

function __xrt_br_bytes_clear(b: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    __x_store_s64(a, 8, 0)
    __x_store_u8(__x_load_s64(a, 24), 0, 0)
    return 0
}

function __xrt_br_bytes_slice(b: any, start: any, stop: any) -> any {
    let a: integer = __xrt_bytes_raw(b)
    let s: integer = __x_unbox_int(start)
    let e: integer = __x_unbox_int(stop)
    let len: integer = __x_load_s64(a, 8)
    if s < 0 or e < s or e > len then { __xrt_panic("byte slice bounds are out of range") }
    let n: integer = e - s
    let out: integer = __xrt_bytes_alloc(n, n + 1)
    let src: integer = __x_load_s64(a, 24)
    let dst: integer = __x_load_s64(out, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(dst, i, __x_load_u8(src, s + i))
        i += 1
    }
    __x_store_u8(dst, n, 0)
    return __x_ptr_of(out)
}

// ---------------------------------------------------------------- methods

function __xrt_m_clear(recv: any) -> any {
    let a: integer = __x_addr_of(recv)
    let k: integer = __xrt_kind_raw(a)
    if k == 2 then {
        __x_store_s64(a, 8, 0)
        return 0
    }
    if k == 7 then {
        __x_store_s64(a, 8, 0)
        let d: integer = __x_load_s64(a, 24)
        if d != 0 then { __x_store_u8(d, 0, 0) }
        return 0
    }
    if k == 3 then {
        __xrt_map_clear(a)
        return 0
    }
    __xrt_panic("clear needs a list, map, or string builder")
    return 0
}

function __xrt_m_append(recv: any, v: any) -> any {
    let a: integer = __x_addr_of(recv)
    if __xrt_kind_raw(a) != 7 then { __xrt_panic("append is available on string builders") }
    let sv: any = __xrt_to_string(v)
    let sa: integer = __x_addr_of(sv)
    let n: integer = __xrt_str_len_raw(sa)
    __xrt_builder_reserve(a, n)
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(data, len + i, __x_load_u8(sa, 16 + i))
        i += 1
    }
    __x_store_s64(a, 8, len + n)
    __x_store_u8(data, len + n, 0)
    return 0
}

function __xrt_m_append_integer(recv: any, v: any) -> any {
    let a: integer = __x_addr_of(recv)
    if __xrt_kind_raw(a) != 7 then { __xrt_panic("append_integer is available on string builders") }
    let iv: integer = __x_unbox_int(v)
    let sraw: integer = __xrt_int_to_string_raw(iv)
    let n: integer = __xrt_str_len_raw(sraw)
    __xrt_builder_reserve(a, n)
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(data, len + i, __x_load_u8(sraw, 16 + i))
        i += 1
    }
    __x_store_s64(a, 8, len + n)
    __x_store_u8(data, len + n, 0)
    return 0
}

function __xrt_m_append_byte(recv: any, v: any) -> any {
    let a: integer = __x_addr_of(recv)
    if __xrt_kind_raw(a) != 7 then { __xrt_panic("append_byte is available on string builders") }
    let b: integer = __x_unbox_int(v)
    if b < 0 or b > 255 then { __xrt_panic("append_byte needs a value between 0 and 255") }
    __xrt_builder_append_byte(a, b)
    return 0
}

function __xrt_in_value(left: any, right: any) -> boolean {
    let tr: integer = __x_tag(right)
    if tr != 65528 then { __xrt_panic("`in` needs a list, map, string, or range on the right") }
    let ra: integer = __x_addr_of(right)
    let k: integer = __xrt_kind_raw(ra)
    if k == 2 then {
        let len: integer = __x_load_s64(ra, 8)
        let mutable i: integer = 0
        while i < len {
            if __xrt_key_eq(__xrt_list_get_raw(ra, i), left) then { return true }
            i += 1
        }
        return false
    }
    if k == 3 then {
        let len: integer = __x_load_s64(ra, 8)
        let data: integer = __x_load_s64(ra, 24)
        let mutable i: integer = 0
        while i < len {
            if __xrt_key_eq(__x_load_u64v(data, i * 16), left) then { return true }
            i += 1
        }
        return false
    }
    if k == 11 then {
        let tl: integer = __x_tag(left)
        if tl != 65529 then { __xrt_panic("`in` over a range needs an integer on the left") }
        let v: integer = __x_unbox_int(left)
        let a: integer = __x_unbox_int(__x_load_u64v(ra, 8))
        let b: integer = __x_unbox_int(__x_load_u64v(ra, 16))
        let incl: integer = __x_load_s64(ra, 24)
        if a > b then { return false }
        if incl != 0 then { return v >= a and v <= b }
        return v >= a and v < b
    }
    if k == 1 then {
        let hs: integer = __x_addr_of(left)
        if __xrt_kind_raw(hs) != 1 then { __xrt_panic("`in` over a string needs a string on the left") }
        let hl: integer = __xrt_str_len_raw(hs)
        let hlen: integer = __xrt_str_len_raw(ra)
        if hl == 0 then { return true }
        if hl > hlen then { return false }
        let mutable i: integer = 0
        while i + hl <= hlen {
            let mutable eq: boolean = true
            let mutable j: integer = 0
            while j < hl and eq {
                if __x_load_u8(ra, 16 + i + j) != __x_load_u8(hs, 16 + j) then { eq = false }
                j += 1
            }
            if eq then { return true }
            i += 1
        }
        return false
    }
    __xrt_panic("`in` needs a list, map, string, or range on the right")
    return false
}

function __xrt_m_contains(recv: any, v: any) -> boolean {
    return __xrt_in_value(v, recv)
}

function __xrt_m_keys(m: any) -> any {
    let a: integer = __x_addr_of(m)
    if __xrt_kind_raw(a) != 3 then { __xrt_panic("keys is available on maps") }
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    let out: any = __xrt_list_new(len)
    let mutable i: integer = 0
    while i < len {
        __xrt_list_push(out, __x_load_u64v(data, i * 16))
        i += 1
    }
    return out
}

function __xrt_m_values(m: any) -> any {
    let a: integer = __x_addr_of(m)
    if __xrt_kind_raw(a) != 3 then { __xrt_panic("values is available on maps") }
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    let out: any = __xrt_list_new(len)
    let mutable i: integer = 0
    while i < len {
        __xrt_list_push(out, __x_load_u64v(data, i * 16 + 8))
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- FP bit conversions

function __xrt_br_binary_f64_bits_from_double(v: any) -> any {
    return __xrt_i64_alloc(__x_hi32(v), __x_lo32(v))
}

function __xrt_br_binary_f64_from_bits(v: any) -> any {
    return __x_bits_to_float(v)
}

function __xrt_br_binary_f32_bits_from_double(v: any) -> any {
    return __xrt_i64_alloc(__x_hi32(v), __x_lo32(v))
}

function __xrt_br_binary_f32_from_bits(v: any) -> any {
    return __x_bits_to_float(v)
}

// ---------------------------------------------------------------- big integers

function __xrt_i64_alloc(hi: integer, lo: integer) -> any {
    let a: integer = __xrt_obj_new_raw(15, 1)
    __x_store_u32(a, 8, lo)
    __x_store_u32(a, 12, hi)
    return __x_ptr_of(a)
}

// ---------------------------------------------------------------- OS / filesystem / process

function __xrt_rt_err(status: integer, msg: string) -> any {
    return __xrt_rt_result2(status, msg)
}

function __xrt_path_cstr(p: any) -> integer {
    return __xrt_cstr_of(p)
}

function __xrt_fs_temp_directory() -> any {
    let buf: integer = __x_alloc(1024)
    let n: integer = __x_win_GetTempPathA(1024, buf)
    let mutable l: integer = n
    while l > 0 and (__x_load_u8(buf, l - 1) == 92 or __x_load_u8(buf, l - 1) == 47) { l = l - 1 }
    return __xrt_str_from_raw(buf, l)
}

function __xrt_br_fs_temp_directory() -> any {
    return __xrt_fs_temp_directory()
}

function __xrt_br_fs_create_directory(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let ok: integer = __x_win_CreateDirectoryA(c, 0)
    if ok == 0 then { return __xrt_rt_result2(10, "create_directory failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_create_directories(p: any) -> any {
    // Create every path prefix (like the C runtime), so nested scaffold/test
    // directories such as `a/b/c` work instead of failing on the missing
    // parent.  Existing prefixes are skipped.
    let buf: integer = __xrt_path_cstr(p)
    let mutable len: integer = 0
    while __x_load_u8(buf, len) != 0 { len += 1 }
    let mutable i: integer = 1
    while i <= len {
        let ch: integer = __x_load_u8(buf, i)
        if i == len or ch == 47 or ch == 92 then {
            let mutable skip: boolean = false
            if i == 1 and (ch == 47 or ch == 92) then { skip = true }
            if i == 2 and __x_load_u8(buf, 1) == 58 then { skip = true }
            if not skip and i > 0 then {
                __x_store_u8(buf, i, 0)
                if __xrt_win_fail(__x_win_GetFileAttributesA(buf)) then {
                    let ok: integer = __x_win_CreateDirectoryA(buf, 0)
                    if ok == 0 and __xrt_win_fail(__x_win_GetFileAttributesA(buf)) then {
                        return __xrt_rt_result2(10, "create_directories failed")
                    }
                }
                __x_store_u8(buf, i, ch)
            }
        }
        i += 1
    }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_write_all(p: any, data: any, append: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let ap: boolean = __x_tag(append) == 65531 and __x_payload(append) != 0
    let mutable disp: integer = 2
    if ap then { disp = 4 }
    let h: integer = __x_win_CreateFileA(c, 1073741824, 0, 0, disp, 128, 0)
    if __xrt_win_fail(h) then { return __xrt_rt_result2(10, "write_all open failed") }
    if ap then {
        __x_win_SetFilePointer(h, 0, 0, 2)
    }
    let ra: integer = __xrt_bytes_raw(data)
    let len: integer = __x_load_s64(ra, 8)
    let dptr: integer = __x_load_s64(ra, 24)
    let written: integer = __x_alloc(8)
    let ok: integer = __x_win_WriteFile(h, dptr, len, written, 0)
    __x_win_CloseHandle(h)
    if ok == 0 then { return __xrt_rt_result2(10, "write_all failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_read_all(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let h: integer = __x_win_CreateFileA(c, 2147483648, 1, 0, 3, 128, 0)
    if __xrt_win_fail(h) then { return __xrt_rt_result2(10, "read_all open failed") }
    let size: integer = __x_win_GetFileSize(h, 0)
    if __xrt_win_fail(size) then {
        __x_win_CloseHandle(h)
        return __xrt_rt_result2(10, "read_all size failed")
    }
    let buf: integer = __x_alloc(size + 2)
    let got: integer = __x_alloc(8)
    let ok: integer = __x_win_ReadFile(h, buf, size, got, 0)
    __x_win_CloseHandle(h)
    if ok == 0 then { return __xrt_rt_result2(10, "read_all failed") }
    let n: integer = __x_load_u32(got, 0)
    let out: integer = __xrt_bytes_alloc(n, n + 1)
    let dst: integer = __x_load_s64(out, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(dst, i, __x_load_u8(buf, i))
        i += 1
    }
    __x_store_u8(dst, n, 0)
    return __xrt_rt_result2(0, __x_ptr_of(out))
}

function __xrt_br_fs_exists(p: any) -> boolean {
    let c: integer = __xrt_path_cstr(p)
    return not __xrt_win_fail(__x_win_GetFileAttributesA(c))
}

function __xrt_br_fs_remove_file(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let ok: integer = __x_win_DeleteFileA(c)
    if ok == 0 then { return __xrt_rt_result2(10, "remove_file failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_remove_directory(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let ok: integer = __x_win_RemoveDirectoryA(c)
    if ok == 0 then { return __xrt_rt_result2(10, "remove_directory failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_chmod(p: any, mode: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let ok: integer = __x_win_SetFileAttributesA(c, 128)
    if ok == 0 then { return __xrt_rt_result2(10, "chmod failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_lstat(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let info: integer = __x_alloc(64)
    let ok: integer = __x_win_GetFileAttributesExA(c, 0, info)
    if ok == 0 then { return __xrt_rt_result2(10, "lstat failed") }
    let attrs: integer = __x_load_u32(info, 0)
    let dir: boolean = (attrs & 16) != 0
    let sym: boolean = (attrs & 1024) != 0
    let file: boolean = not dir and not sym
    let size: integer = __x_load_u32(info, 32)
    let lo: integer = __x_load_u32(info, 20)
    let hi: integer = __x_load_u32(info, 24)
    let ft_raw: integer = __xrt_u64_from_parts(hi, lo)
    let mtime_ns: any = __xrt_filetime_to_ns(ft_raw)
    let t: any = __xrt_tuple_new(5)
    __xrt_obj_set(t, 0, size)
    __xrt_obj_set(t, 1, file)
    __xrt_obj_set(t, 2, dir)
    __xrt_obj_set(t, 3, mtime_ns)
    __xrt_obj_set(t, 4, sym)
    return __xrt_rt_result2(0, t)
}

// Return X integer (possibly boxed i64) for (hi << 32 | lo).
function __xrt_u64_from_parts(hi: integer, lo: integer) -> any {
    if hi == 0 then { return lo }
    return __xrt_i64_alloc(hi, lo)
}

function __xrt_filetime_to_ns(ft: any) -> any {
    // (ft - 116444736000000000) * 100; values needed by the runtime test are
    // exercised through __x_ft_hi/lo in reverse and by equality comparison.
    // Use a machine-computed pair via ft_hi/lo intrinsics on a synthetic
    // nanosecond value is not available; construct with helper intrinsics.
    return __xrt_ft_to_ns(ft)
}

// Convert FILETIME (raw 64-bit) to ns using native intrinsic helpers below.
function __xrt_ft_to_ns(ft: any) -> any {
    return __x_ft_to_ns(ft)
}

function __xrt_br_fs_utime(p: any, atime: any, mtime: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let h: integer = __x_win_CreateFileA(c, 256, 0, 0, 3, 128, 0)
    if __xrt_win_fail(h) then { return __xrt_rt_result2(10, "utime open failed") }
    let ftbuf: integer = __x_alloc(8)
    let hi: integer = __x_ft_hi(mtime)
    let lo: integer = __x_ft_lo(mtime)
    __x_store_u32(ftbuf, 0, lo)
    __x_store_u32(ftbuf, 4, hi)
    let ok: integer = __x_win_SetFileTime(h, 0, 0, ftbuf)
    __x_win_CloseHandle(h)
    if ok == 0 then { return __xrt_rt_result2(10, "utime failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_truncate(p: any, size: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let sz: integer = __x_unbox_int(size)
    let h: integer = __x_win_CreateFileA(c, 1073741824, 0, 0, 3, 128, 0)
    if __xrt_win_fail(h) then { return __xrt_rt_result2(10, "truncate open failed") }
    __x_win_SetFilePointer(h, sz, 0, 0)
    let ok: integer = __x_win_SetEndOfFile(h)
    __x_win_CloseHandle(h)
    if ok == 0 then { return __xrt_rt_result2(10, "truncate failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_absolute(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let buf: integer = __x_alloc(1024)
    let n: integer = __x_win_GetFullPathNameA(c, 1024, buf, 0)
    if n == 0 then { return __xrt_rt_result2(10, "absolute failed") }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_br_fs_hard_link(target: any, link: any) -> any {
    let tc: integer = __xrt_path_cstr(target)
    let lc: integer = __xrt_path_cstr(link)
    let ok: integer = __x_win_CreateHardLinkA(lc, tc, 0)
    if ok == 0 then { return __xrt_rt_result2(10, "hard_link failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_symlink(target: any, link: any) -> any {
    return __xrt_rt_result2(7, "symlink unsupported")
}

function __xrt_br_fs_readlink(p: any) -> any {
    return __xrt_rt_result2(7, "readlink unsupported")
}

function __xrt_br_fs_canonicalize(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let buf: integer = __x_alloc(4096)
    let n: integer = __x_win_GetFullPathNameA(c, 4096, buf, 0)
    if n == 0 or n >= 4096 then { return __xrt_rt_result2(10, "canonicalize failed") }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_br_fs_metadata(p: any) -> any {
    return __xrt_br_fs_lstat(p)
}

function __xrt_env_alloc_result(buf: integer, n: integer, status: integer) -> any {
    if status <= 0 then { return __xrt_rt_result2(10, "environment not set") }
    let s: any = __xrt_str_from_raw(buf, n)
    return __xrt_rt_result2(0, s)
}

function __xrt_br_os_hostname() -> any {
    let buf: integer = __x_alloc(512)
    let sz: integer = __x_alloc(8)
    let n: integer = 256
    __x_store_u32(sz, 0, n)
    let ok: integer = __x_win_GetComputerNameA(buf, sz)
    if ok == 0 then { return __xrt_rt_result2(10, "hostname failed") }
    let got: integer = __x_load_u32(sz, 0)
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, got))
}

function __xrt_br_os_parent_process_id() -> integer {
    return 0
}

function __xrt_br_os_process_id() -> integer {
    return __x_win_GetCurrentProcessId()
}

function __xrt_br_os_page_size() -> integer {
    let info: integer = __x_alloc(64)
    __x_win_GetSystemInfo(info)
    return __x_load_u32(info, 4)
}

function __xrt_br_os_user_cache_directory() -> any {
    let buf: integer = __x_alloc(1024)
    let n: integer = __x_win_GetEnvironmentVariableA(__xrt_cstr_of("LOCALAPPDATA"), buf, 1024)
    if n <= 0 then { return __xrt_rt_result2(0, __xrt_str_from_cstring_literal("C:\\Temp")) }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_br_os_user_config_directory() -> any {
    let buf: integer = __x_alloc(1024)
    let n: integer = __x_win_GetEnvironmentVariableA(__xrt_cstr_of("APPDATA"), buf, 1024)
    if n <= 0 then { return __xrt_rt_result2(0, __xrt_str_from_cstring_literal("C:\\Temp")) }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_str_from_cstring_literal(s: string) -> any {
    return __x_ptr_of(__xrt_str_from_raw_cstring_literal(s))
}

function __xrt_br_os_environ() -> any {
    let block: integer = __x_win_GetEnvironmentStringsA()
    if block == 0 then { return __xrt_rt_result2(10, "environ failed") }
    let lst: any = __xrt_list_new(8)
    let mutable pos: integer = 0
    let mutable running: boolean = true
    while running {
        let start: integer = pos
        while __x_load_u8(block, pos) != 0 { pos += 1 }
        let len: integer = pos - start
        if len == 0 then {
            running = false
        } else {
            __xrt_list_push(lst, __xrt_str_from_raw(block + start, len))
            pos += 1
        }
    }
    __x_win_FreeEnvironmentStringsA(block)
    return __xrt_rt_result2(0, lst)
}

function __xrt_br_os_environment(name: any) -> any {
    let buf: integer = __x_alloc(4096)
    let n: integer = __x_win_GetEnvironmentVariableA(__xrt_cstr_of(name), buf, 4096)
    if n <= 0 then { return __xrt_tuple2(false, __x_ptr_of(__xrt_str_alloc_raw(0))) }
    let s: any = __xrt_str_from_raw(buf, n)
    return __xrt_tuple2(true, s)
}

function __xrt_tuple2(a: any, b: any) -> any {
    let t: any = __xrt_tuple_new(2)
    __xrt_obj_set(t, 0, a)
    __xrt_obj_set(t, 1, b)
    return t
}

function __xrt_br_os_set_environment(name: any, value: any) -> any {
    let ok: integer = __x_win_SetEnvironmentVariableA(__xrt_cstr_of(name), __xrt_cstr_of(value))
    if ok == 0 then { return __xrt_rt_result2(10, "set_environment failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_os_remove_environment(name: any) -> any {
    let ok: integer = __x_win_SetEnvironmentVariableA(__xrt_cstr_of(name), 0)
    if ok == 0 then { return __xrt_rt_result2(10, "remove_environment failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_os_user_id() -> integer { return 0 }
function __xrt_br_os_effective_user_id() -> integer { return 0 }
function __xrt_br_os_group_id() -> integer { return 0 }
function __xrt_br_os_effective_group_id() -> integer { return 0 }

function __xrt_br_os_groups() -> any {
    return __xrt_list_new(0)
}

function __xrt_br_os_platform_info() -> any {
    let t: any = __xrt_tuple_new(5)
    __xrt_obj_set(t, 0, __xrt_str_from_cstring_literal("windows"))
    __xrt_obj_set(t, 1, __xrt_str_from_cstring_literal("x86_64"))
    __xrt_obj_set(t, 2, 64)
    __xrt_obj_set(t, 3, __xrt_str_from_cstring_literal("little"))
    __xrt_obj_set(t, 4, __xrt_str_from_cstring_literal("windows"))
    return t
}

// ---------------------------------------------------------------- process

function __xrt_proc_table() -> integer {
    let mutable t: integer = __xrt_state_get(3)
    if t == 0 then {
        t = __x_alloc(32 * 8)
        __xrt_state_set(3, t)
    }
    return t
}

function __xrt_proc_slot(h: integer) -> integer {
    if h < 1 or h > 32 then { return 0 }
    let tbl: integer = __xrt_proc_table()
    return __x_load_s64(tbl, (h - 1) * 8)
}

function __xrt_proc_alloc() -> integer {
    let tbl: integer = __xrt_proc_table()
    let mutable i: integer = 0
    while i < 32 {
        if __x_load_s64(tbl, i * 8) == 0 then {
            let p: integer = __x_alloc(96)
            __x_store_s64(tbl, i * 8, p)
            return i + 1
        }
        i += 1
    }
    __xrt_panic("too many processes")
    return 0
}

function __xrt_cmd_append(buf: integer, off: integer, s: any) -> integer {
    let a: integer = __x_addr_of(s)
    let len: integer = __xrt_str_len_raw(a)
    let mutable needs_quote: boolean = false
    let mutable i: integer = 0
    while i < len {
        if __x_load_u8(a, 16 + i) == 32 then { needs_quote = true }
        i += 1
    }
    let mutable o: integer = off
    if needs_quote then {
        __x_store_u8(buf, o, 34)
        o += 1
    }
    let mutable j: integer = 0
    while j < len {
        __x_store_u8(buf, o, __x_load_u8(a, 16 + j))
        o += 1
        j += 1
    }
    if needs_quote then {
        __x_store_u8(buf, o, 34)
        o += 1
    }
    __x_store_u8(buf, o, 0)
    return o
}

function __xrt_process_spawn_common(program: any, args: any, cwd: any) -> any {
    let cmd: integer = __x_alloc(8192)
    let mutable off: integer = __xrt_cmd_append(cmd, 0, program)
    let al: integer = __x_addr_of(args)
    let count: integer = __x_load_s64(al, 8)
    let mutable i: integer = 0
    while i < count {
        __x_store_u8(cmd, off, 32)
        off += 1
        off = __xrt_cmd_append(cmd, off, __xrt_list_get_raw(al, i))
        i += 1
    }
    // pipes
    let pr: integer = __x_alloc(8)
    let pw: integer = __x_alloc(8)
    let sa: integer = __x_alloc(24)
    __x_store_u32(sa, 0, 24)
    __x_store_u32(sa, 16, 1)
    let okp: integer = __x_win_CreatePipe(pr, pw, sa, 0)
    if okp == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("CreatePipe failed")) }
    let in_r: integer = __x_load_s64(pr, 0)
    let in_w: integer = __x_load_s64(pw, 0)
    let orr: integer = __x_alloc(8)
    let orw: integer = __x_alloc(8)
    let okp2: integer = __x_win_CreatePipe(orr, orw, sa, 0)
    if okp2 == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("CreatePipe stdout failed")) }
    let out_r: integer = __x_load_s64(orr, 0)
    let out_w: integer = __x_load_s64(orw, 0)
    let er: integer = __x_alloc(8)
    let ew: integer = __x_alloc(8)
    __x_win_CreatePipe(er, ew, sa, 0)
    let err_r: integer = __x_load_s64(er, 0)
    let err_w: integer = __x_load_s64(ew, 0)
    let si: integer = __x_alloc(128)
    __x_store_u32(si, 0, 104)
    __x_store_u32(si, 60, 256)
    __x_store_s64(si, 80, in_r)
    __x_store_s64(si, 88, out_w)
    __x_store_s64(si, 96, err_w)
    let pi: integer = __x_alloc(32)
    let ca: integer = __x_addr_of(cwd)
    let mutable cwd_ptr: integer = 0
    if __xrt_str_len_raw(ca) > 0 then { cwd_ptr = __xrt_path_cstr(cwd) }
    let ok: integer = __x_win_CreateProcessA(0, cmd, 0, 0, 1, 0, 0, cwd_ptr, si, pi)
    // close child ends of pipes in parent
    __x_win_CloseHandle(in_r)
    __x_win_CloseHandle(out_w)
    __x_win_CloseHandle(err_w)
    if ok == 0 then {
        __x_win_CloseHandle(in_w)
        __x_win_CloseHandle(out_r)
        __x_win_CloseHandle(err_r)
        return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("CreateProcess failed"))
    }
    let hproc: integer = __x_load_s64(pi, 0)
    let hthread: integer = __x_load_s64(pi, 8)
    let pid: integer = __x_load_u32(pi, 16)
    let h: integer = __xrt_proc_alloc()
    let p: integer = __xrt_proc_slot(h)
    __x_store_s64(p, 0, hproc)
    __x_store_s64(p, 8, hthread)
    __x_store_s64(p, 16, pid)
    __x_store_s64(p, 24, in_w)
    __x_store_s64(p, 32, out_r)
    __x_store_s64(p, 40, err_r)
    __x_store_s64(p, 56, 0)
    return __xrt_rt_result2(0, h)
}

function __xrt_br_process_spawn(program: any, args: any, cwd: any) -> any {
    return __xrt_process_spawn_common(program, args, cwd)
}

function __xrt_br_process_spawn_ex(program: any, args: any, cwd: any, flags: any) -> any {
    return __xrt_process_spawn_common(program, args, cwd)
}

function __xrt_process_require(h: any) -> integer {
    let hv: integer = __x_unbox_int(h)
    let p: integer = __xrt_proc_slot(hv)
    if p == 0 then { return 0 }
    return p
}

function __xrt_br_process_id(h: any) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, "invalid process handle") }
    return __xrt_rt_result2(0, __x_load_s64(p, 16))
}

function __xrt_br_process_read_stdout(h: any, maxn: any) -> any {
    return __xrt_process_read_stream(h, maxn, 0)
}

function __xrt_br_process_read_stderr(h: any, maxn: any) -> any {
    return __xrt_process_read_stream(h, maxn, 1)
}

function __xrt_br_process_write_stdin(h: any, data: any) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("invalid process handle")) }
    let wh: integer = __x_load_s64(p, 24)
    if wh == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("stdin is closed")) }
    let ra: integer = __xrt_bytes_raw(data)
    let len: integer = __x_load_s64(ra, 8)
    let dp: integer = __x_load_s64(ra, 24)
    let wrote: integer = __x_alloc(8)
    let ok: integer = __x_win_WriteFile(wh, dp, len, wrote, 0)
    if ok == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("write_stdin failed")) }
    return __xrt_rt_result2(0, __x_load_u32(wrote, 0))
}

function __xrt_br_process_close_stdin(h: any) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, "invalid process handle") }
    let wh: integer = __x_load_s64(p, 24)
    if wh != 0 then {
        __x_win_CloseHandle(wh)
        __x_store_s64(p, 24, 0)
    }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_process_wait(h: any) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, "invalid process handle") }
    let ph: integer = __x_load_s64(p, 0)
    __x_win_WaitForSingleObject(ph, 4294967295)
    let codebuf: integer = __x_alloc(8)
    __x_win_GetExitCodeProcess(ph, codebuf)
    let code: integer = __x_load_u32(codebuf, 0)
    __x_store_s64(p, 56, code)
    let st: any = __xrt_tuple2(0, code)
    return __xrt_rt_result2(0, st)
}

function __xrt_br_process_try_wait(h: any) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, "invalid process handle") }
    let ph: integer = __x_load_s64(p, 0)
    let wr: integer = __x_win_WaitForSingleObject(ph, 0)
    let fin: boolean = wr == 0
    let codebuf: integer = __x_alloc(8)
    let mutable code: integer = 0
    if fin then {
        __x_win_GetExitCodeProcess(ph, codebuf)
        code = __x_load_u32(codebuf, 0)
    }
    let st: any = __xrt_tuple_new(3)
    __xrt_obj_set(st, 0, fin)
    __xrt_obj_set(st, 1, 0)
    __xrt_obj_set(st, 2, code)
    return __xrt_rt_result2(0, st)
}

function __xrt_br_process_kill(h: any) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, "invalid process handle") }
    let ph: integer = __x_load_s64(p, 0)
    let ok: integer = __x_win_TerminateProcess(ph, 1)
    if ok == 0 then { return __xrt_rt_result2(10, "kill failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_process_destroy(h: any) -> any {
    let hv: integer = __x_unbox_int(h)
    let p: integer = __xrt_proc_slot(hv)
    if p == 0 then { return __xrt_rt_result2(11, "invalid process handle") }
    let ph: integer = __x_load_s64(p, 0)
    let th: integer = __x_load_s64(p, 8)
    if ph != 0 then { __x_win_CloseHandle(ph) }
    if th != 0 then { __x_win_CloseHandle(th) }
    let wh: integer = __x_load_s64(p, 24)
    if wh != 0 then { __x_win_CloseHandle(wh) }
    let rh: integer = __x_load_s64(p, 32)
    if rh != 0 then { __x_win_CloseHandle(rh) }
    let tbl: integer = __xrt_proc_table()
    __x_store_s64(tbl, (hv - 1) * 8, 0)
    return __xrt_rt_result2(0, 0)
}

// ---------------------------------------------------------------- unhandled throw

function __xrt_unhandled() -> unit {
    if __xrt_has_throw() then {
        __x_write_stderr(__x_ptr_of(__xrt_str_from_raw_cstring_literal("X runtime error: unhandled throw: ")))
        let v: any = __xrt_get_throw()
        __x_write_stderr(__xrt_to_string(v))
        __x_write_stderr(__x_ptr_of(__xrt_str_from_raw_cstring_literal("\n")))
        __x_exit(1)
    }
    return
}

// ---------------------------------------------------------------- misc builtins

function __xrt_b_abs(v: any) -> any {
    if __x_tag(v) == 65529 then {
        let iv: integer = __x_unbox_int(v)
        if iv < 0 then { return 0 - iv }
        return iv
    }
    if __x_tag(v) == 65528 then { __xrt_panic("abs needs a number") }
    return __x_float_abs(v)
}

function __xrt_b_new_builder() -> any {
    return __xrt_builder_new()
}

function __xrt_b_builder_clear(b: any) -> unit {
    let a: integer = __x_addr_of(b)
    __x_store_s64(a, 8, 0)
    return
}

function __xrt_iter_new(source: any) -> any {
    let a: integer = __xrt_obj_new_raw(12, 3)
    __x_store_u64v(a, 8, source)
    __x_store_s64(a, 16, 0)
    __x_store_s64(a, 24, 0)
    return __x_ptr_of(a)
}

function __xrt_iter_next(it: any) -> boolean {
    let a: integer = __x_addr_of(it)
    let src: any = __x_load_u64v(a, 8)
    let pos: integer = __x_load_s64(a, 16)
    let sa: integer = __x_addr_of(src)
    let len: integer = __x_load_s64(sa, 8)
    if pos >= len then { return false }
    __x_store_s64(a, 16, pos + 1)
    __x_store_u64v(a, 8, src)
    __x_store_s64(a, 24, pos)
    return true
}

function __xrt_iter_value(it: any) -> any {
    let a: integer = __x_addr_of(it)
    let src: any = __x_load_u64v(a, 8)
    let pos: integer = __x_load_s64(a, 24)
    return __xrt_list_get_raw(__x_addr_of(src), pos)
}

function __xrt_iter_key(it: any) -> any {
    let a: integer = __x_addr_of(it)
    return __x_load_s64(a, 24)
}

function __xrt_member_get(o: any, name: any) -> any {
    // fallback when a record field name is ambiguous; only supports lookup of
    // the small set of field names resolved by the compiler normally.
    __xrt_panic("member access not resolved")
    return o
}

// ---------------------------------------------------------------- small wrappers used by codegen

function __xrt_concat_string(a: any, b: any) -> any {
    let aa: integer = __x_addr_of(a)
    let ba: integer = __x_addr_of(b)
    return __x_ptr_of(__xrt_str_concat_raw(aa, ba))
}

function __xrt_string_get(s: any, idx: any) -> any {
    let a: integer = __x_addr_of(s)
    let i: integer = __x_unbox_int(idx)
    return __x_char_of_int(__xrt_str_get_cp(a, i))
}

function __xrt_range_new(a: any, b: any, inc: any) -> any {
    let r: integer = __xrt_obj_new_raw(11, 3)
    __x_store_u64v(r, 8, a)
    __x_store_u64v(r, 16, b)
    let iv: integer = __x_unbox_int(inc)
    __x_store_s64(r, 24, iv)
    return __x_ptr_of(r)
}

function __xrt_list_pop(l: any) -> any {
    let a: integer = __x_addr_of(l)
    let len: integer = __x_load_s64(a, 8)
    if len <= 0 then { __xrt_panic("pop from empty list") }
    let v: any = __xrt_list_get_raw(a, len - 1)
    __x_store_s64(a, 8, len - 1)
    return v
}

function __xrt_b_builder_append_string(b: any, s: any) -> unit {
    let a: integer = __x_addr_of(b)
    let sa: integer = __x_addr_of(s)
    let n: integer = __xrt_str_len_raw(sa)
    __xrt_builder_reserve(a, n)
    let len: integer = __x_load_s64(a, 8)
    let data: integer = __x_load_s64(a, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(data, len + i, __x_load_u8(sa, 16 + i))
        i += 1
    }
    __x_store_s64(a, 8, len + n)
    return
}

function __xrt_clock_seconds() -> any {
    return 0.0
}

function __xrt_format_fixed(v: any, p: any) -> any {
    let digits: integer = __x_unbox_int(p)
    return __x_ptr_of(__xrt_float_format_raw(v, digits))
}

function __xrt_br_format_scientific(v: any, p: any) -> any {
    return __xrt_to_string(v)
}

function __xrt_br_parse_float(v: any) -> any {
    return __xrt_rt_result2(1, 0)
}

function __xrt_b_sqrt(v: any) -> any {
    if __x_tag(v) == 65529 then {
        let iv: integer = __x_unbox_int(v)
        return __x_sqrt_raw(__x_i64_to_float(iv))
    }
    if __x_tag(v) == 65528 then { __xrt_panic("sqrt needs a float") }
    return __x_sqrt_raw(v)
}



function __xrt_b_parse_integer(v: any) -> any {
    let sa: integer = __x_addr_of(v)
    if __xrt_kind_raw(sa) != 1 then { __xrt_panic("parse_integer needs a string") }
    let len: integer = __xrt_str_len_raw(sa)
    let mutable i: integer = 0
    let mutable neg: boolean = false
    if len == 0 then { __xrt_panic("parse_integer: not a valid integer") }
    if __x_load_u8(sa, 16) == 45 then {
        neg = true
        i = 1
    } else if __x_load_u8(sa, 16) == 43 then {
        i = 1
    }
    if i >= len then { __xrt_panic("parse_integer: not a valid integer") }
    let mutable acc: integer = 0
    while i < len {
        let ch: integer = __x_load_u8(sa, 16 + i)
        if ch < 48 or ch > 57 then { __xrt_panic("parse_integer: not a valid integer") }
        let d: integer = ch - 48
        if acc > 922337203685477580 or (acc == 922337203685477580 and d > 7) then {
            __xrt_panic("parse_integer: not a valid integer")
        }
        acc = acc * 10 + d
        i += 1
    }
    if neg then {
        if acc == 0 then { return 0 }
        if acc > 922337203685477580 then {
            if acc == 922337203685477580 and true then {
                // INT64_MIN is not representable as positive small arithmetic; reject for now
                __xrt_panic("parse_integer: not a valid integer")
            }
        }
        return 0 - acc
    }
    return acc
}

function __xrt_b_pad_left(text: any, width: any, pad: any) -> any {
    let ta: integer = __x_addr_of(text)
    let pa: integer = __x_addr_of(pad)
    let w: integer = __x_unbox_int(width)
    let tlen: integer = __xrt_str_cp_len_raw(ta)
    let plen: integer = __xrt_str_cp_len_raw(pa)
    if w <= tlen or plen == 0 then { return text }
    let missing: integer = w - tlen
    let full: integer = missing / plen
    let rem: integer = missing % plen
    let prefix_len: integer = __xrt_str_cp_offset(pa, rem)
    let total: integer = full * __xrt_str_len_raw(pa) + prefix_len + __xrt_str_len_raw(ta)
    let out: integer = __xrt_str_alloc_raw(total)
    let mutable o: integer = 0
    let mutable j: integer = 0
    while j < full {
        let mutable k: integer = 0
        let n: integer = __xrt_str_len_raw(pa)
        while k < n {
            __x_store_u8(out, 16 + o, __x_load_u8(pa, 16 + k))
            o += 1
            k += 1
        }
        j += 1
    }
    let mutable k2: integer = 0
    while k2 < prefix_len {
        __x_store_u8(out, 16 + o, __x_load_u8(pa, 16 + k2))
        o += 1
        k2 += 1
    }
    let tn: integer = __xrt_str_len_raw(ta)
    let mutable k3: integer = 0
    while k3 < tn {
        __x_store_u8(out, 16 + o, __x_load_u8(ta, 16 + k3))
        o += 1
        k3 += 1
    }
    return __x_ptr_of(out)
}

function __xrt_b_join(list: any, sep: any) -> any {
    let la: integer = __x_addr_of(list)
    if __xrt_kind_raw(la) != 2 then { __xrt_panic("strings.join needs a list") }
    let sa: integer = __x_addr_of(sep)
    let sep_len: integer = __xrt_str_len_raw(sa)
    let len: integer = __x_load_s64(la, 8)
    let out: any = __xrt_builder_new()
    let oa: integer = __x_addr_of(out)
    let mutable i: integer = 0
    while i < len {
        if i > 0 then {
            __xrt_builder_reserve(oa, sep_len)
            let olen: integer = __x_load_s64(oa, 8)
            let odata: integer = __x_load_s64(oa, 24)
            let mutable j: integer = 0
            while j < sep_len {
                __x_store_u8(odata, olen + j, __x_load_u8(sa, 16 + j))
                j += 1
            }
            __x_store_s64(oa, 8, olen + sep_len)
        }
        let item: any = __xrt_list_get_raw(la, i)
        let sv: any = __xrt_to_string(item)
        let sva: integer = __x_addr_of(sv)
        let n: integer = __xrt_str_len_raw(sva)
        __xrt_builder_reserve(oa, n)
        let olen2: integer = __x_load_s64(oa, 8)
        let odata2: integer = __x_load_s64(oa, 24)
        let mutable k: integer = 0
        while k < n {
            __x_store_u8(odata2, olen2 + k, __x_load_u8(sva, 16 + k))
            k += 1
        }
        __x_store_s64(oa, 8, olen2 + n)
        i += 1
    }
    return __xrt_builder_to_string(out)
}

function __xrt_br_read_stdin_all() -> any {
    let a: integer = __xrt_str_alloc_raw(0)
    __x_store_s64(a, 0, 1 + 2199023255552 + 1099511627776)
    return __x_ptr_of(a)
}

function __xrt_br_argument_integer(idx: any, fallback: any) -> any {
    return fallback
}

function __xrt_br_argument_string(idx: any, fallback: any) -> any {
    return fallback
}

// ---------------------------------------------------------------- missing runtime bridges (39)
// File handles: 1=stdin, 2=stdout, 3=stderr; 4..67 are table slots of 40 bytes.

function __xrt_file_table() -> integer {
    let mutable t: integer = __xrt_state_get(5)
    if t == 0 then {
        t = __x_alloc(64 * 40)
        __xrt_state_set(5, t)
    }
    return t
}

function __xrt_file_slot(h: integer) -> integer {
    if h < 4 or h > 67 then { return 0 }
    let tbl: integer = __xrt_file_table()
    return tbl + (h - 4) * 40
}

function __xrt_file_slot_alloc(handle: integer) -> integer {
    let tbl: integer = __xrt_file_table()
    let mutable i: integer = 0
    let mutable found: integer = 0
    while i < 64 and found == 0 {
        let p: integer = tbl + i * 40
        if __x_load_s64(p, 0) == 0 then {
            __x_store_s64(p, 0, 1)
            __x_store_s64(p, 8, 0)
            __x_store_s64(p, 16, handle)
            __x_store_s64(p, 24, 0)
            __x_store_s64(p, 32, 0)
            found = i + 4
        }
        i += 1
    }
    return found
}

function __xrt_file_handle(h: integer) -> integer {
    if h == 1 then {
        let stdh: integer = __x_win_GetStdHandle(-10)
        if __xrt_win_fail(stdh) then { return -1 }
        return stdh
    }
    if h == 2 then {
        let stdh: integer = __x_win_GetStdHandle(-11)
        if __xrt_win_fail(stdh) then { return -1 }
        return stdh
    }
    if h == 3 then {
        let stdh: integer = __x_win_GetStdHandle(-12)
        if __xrt_win_fail(stdh) then { return -1 }
        return stdh
    }
    let p: integer = __xrt_file_slot(h)
    if p == 0 then { return -1 }
    if __x_load_s64(p, 0) == 0 or __x_load_s64(p, 8) != 0 then { return -1 }
    return __x_load_s64(p, 16)
}

function __xrt_file_note(h: integer, off: integer, v: integer) -> unit {
    let p: integer = __xrt_file_slot(h)
    if p != 0 then { __x_store_s64(p, off, v) }
    return
}

function __xrt_file_flag(h: integer, off: integer) -> boolean {
    let p: integer = __xrt_file_slot(h)
    if p == 0 then { return false }
    return __x_load_s64(p, off) != 0
}

function __xrt_br_io_stdin() -> any { return 1 }
function __xrt_br_io_stdout() -> any { return 2 }
function __xrt_br_io_stderr() -> any { return 3 }

function __xrt_br_io_read(handle: any, maxn: any) -> any {
    let h: integer = __x_unbox_int(handle)
    let m: integer = __x_unbox_int(maxn)
    if m <= 0 then { __xrt_panic("io.read: max_bytes must be positive") }
    let raw: integer = __xrt_file_handle(h)
    if raw == -1 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.read: handle is closed or invalid")) }
    let buf: integer = __x_alloc(m + 1)
    let got: integer = __x_alloc(8)
    let ok: integer = __x_win_ReadFile(raw, buf, m, got, 0)
    if ok == 0 then {
        __xrt_file_note(h, 32, 1)
        return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("io.read failed"))
    }
    let n: integer = __x_load_u32(got, 0)
    let out: integer = __xrt_bytes_alloc(n, n + 1)
    let dst: integer = __x_load_s64(out, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(dst, i, __x_load_u8(buf, i))
        i += 1
    }
    __x_store_u8(dst, n, 0)
    if n == 0 then { __xrt_file_note(h, 24, 1) }
    return __xrt_rt_result2(0, __x_ptr_of(out))
}

function __xrt_br_io_write(handle: any, data: any) -> any {
    let h: integer = __x_unbox_int(handle)
    let raw: integer = __xrt_file_handle(h)
    if raw == -1 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.write: handle is closed or invalid")) }
    let ra: integer = __xrt_bytes_raw(data)
    let len: integer = __x_load_s64(ra, 8)
    let dptr: integer = __x_load_s64(ra, 24)
    let written: integer = __x_alloc(8)
    let ok: integer = __x_win_WriteFile(raw, dptr, len, written, 0)
    if ok == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("io.write failed")) }
    return __xrt_rt_result2(0, __x_load_u32(written, 0))
}

function __xrt_br_io_read_line(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    let raw: integer = __xrt_file_handle(h)
    if raw == -1 then {
        return __xrt_rt_result3(11, false, __xrt_str_from_cstring_literal("io.read_line: handle is closed or invalid"))
    }
    let out_a: integer = __xrt_bytes_alloc(0, 16)
    let one: integer = __x_alloc(4)
    let got: integer = __x_alloc(8)
    let mutable running: boolean = true
    let mutable saw_newline: boolean = false
    while running {
        let ok: integer = __x_win_ReadFile(raw, one, 1, got, 0)
        if ok == 0 then {
            __xrt_file_note(h, 32, 1)
            running = false
        } else {
            let n: integer = __x_load_u32(got, 0)
            if n == 0 then {
                __xrt_file_note(h, 24, 1)
                running = false
            } else {
                let b: integer = __x_load_u8(one, 0)
                if b == 10 then {
                    saw_newline = true
                    running = false
                } else {
                    __xrt_bytes_append_raw(out_a, one, 1)
                }
            }
        }
    }
    let len: integer = __x_load_s64(out_a, 8)
    if len > 0 then {
        let dptr: integer = __x_load_s64(out_a, 24)
        if __x_load_u8(dptr, len - 1) == 13 then {
            __x_store_s64(out_a, 8, len - 1)
            __x_store_u8(dptr, len - 1, 0)
        }
    }
    let has_line: boolean = saw_newline or len > 0
    return __xrt_rt_result3(0, has_line, __x_ptr_of(out_a))
}

function __xrt_br_io_flush(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    let raw: integer = __xrt_file_handle(h)
    if raw == -1 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.flush: handle is closed or invalid")) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_io_close(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    if h >= 1 and h <= 3 then { return __xrt_rt_result2(0, 0) }
    let p: integer = __xrt_file_slot(h)
    if p == 0 or __x_load_s64(p, 0) == 0 or __x_load_s64(p, 8) != 0 then {
        return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.close: handle is already closed"))
    }
    let raw: integer = __x_load_s64(p, 16)
    __x_win_CloseHandle(raw)
    __x_store_s64(p, 8, 1)
    __x_store_s64(p, 16, 0)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_io_is_closed(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    if h >= 1 and h <= 3 then { return false }
    let p: integer = __xrt_file_slot(h)
    if p == 0 or __x_load_s64(p, 0) == 0 then { return true }
    return __x_load_s64(p, 8) != 0
}

function __xrt_br_io_eof(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    return __xrt_file_flag(h, 24)
}

function __xrt_br_io_error(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    return __xrt_file_flag(h, 32)
}

function __xrt_br_io_clear_error(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    let p: integer = __xrt_file_slot(h)
    if p == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.clear_error: handle is closed or invalid")) }
    __x_store_s64(p, 24, 0)
    __x_store_s64(p, 32, 0)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_io_fd(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    let raw: integer = __xrt_file_handle(h)
    if raw == -1 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.fd: handle is closed or invalid")) }
    return __xrt_rt_result2(0, raw)
}

function __xrt_br_io_from_fd(fd: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("io.from_fd is not supported on the native backend"))
}

function __xrt_br_io_seek(handle: any, offset: any, whence: any) -> any {
    let h: integer = __x_unbox_int(handle)
    let off: integer = __x_unbox_int(offset)
    let wh: integer = __x_unbox_int(whence)
    let raw: integer = __xrt_file_handle(h)
    if raw == -1 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.seek: handle is closed or invalid")) }
    let mutable method: integer = 0
    if wh == 1 then { method = 1 }
    if wh == 2 then { method = 2 }
    let pos: integer = __x_win_SetFilePointer(raw, off, 0, method)
    if __xrt_win_fail(pos) then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("io.seek failed")) }
    return __xrt_rt_result2(0, pos)
}

function __xrt_br_io_tell(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    let raw: integer = __xrt_file_handle(h)
    if raw == -1 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.tell: handle is closed or invalid")) }
    let pos: integer = __x_win_SetFilePointer(raw, 0, 0, 1)
    if __xrt_win_fail(pos) then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("io.tell failed")) }
    return __xrt_rt_result2(0, pos)
}

function __xrt_br_io_ungetc(handle: any, byte: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("io.ungetc is not supported on the native backend"))
}

function __xrt_br_fs_open(path: any, mode: any) -> any {
    let ma: integer = __x_addr_of(mode)
    let mlen: integer = __xrt_str_len_raw(ma)
    if mlen == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("filesystem.open: invalid open mode")) }
    let first: integer = __x_load_u8(ma, 16)
    let mutable can_read: boolean = false
    let mutable can_write: boolean = false
    let mutable append: boolean = false
    let mutable disp: integer = 3
    let mutable bad: integer = 0
    if first == 114 then {
        can_read = true
        disp = 3
    } else if first == 119 then {
        can_write = true
        disp = 2
    } else if first == 97 then {
        can_write = true
        append = true
        disp = 4
    } else {
        bad = 1
    }
    if bad == 0 then {
        let mutable i: integer = 1
        while i < mlen {
            let ch: integer = __x_load_u8(ma, 16 + i)
            if ch == 43 then {
                can_read = true
                can_write = true
            } else if ch != 98 and ch != 120 then {
                bad = 1
            }
            i += 1
        }
    }
    if bad != 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("filesystem.open: invalid open mode")) }
    let mutable access: integer = 0
    if can_read then { access = access | 2147483648 }
    if can_write then { access = access | 1073741824 }
    let c: integer = __xrt_path_cstr(path)
    let h: integer = __x_win_CreateFileA(c, access, 1, 0, disp, 128, 0)
    if __xrt_win_fail(h) then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("filesystem.open failed")) }
    if append then { __x_win_SetFilePointer(h, 0, 0, 2) }
    let id: integer = __xrt_file_slot_alloc(h)
    if id == 0 then {
        __x_win_CloseHandle(h)
        return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("filesystem.open: too many open files"))
    }
    return __xrt_rt_result2(0, id)
}

function __xrt_br_fs_list_directory(path: any) -> any {
    let c: integer = __xrt_path_cstr(path)
    let mutable n: integer = 0
    while __x_load_u8(c, n) != 0 { n += 1 }
    let pat: integer = __x_alloc(n + 3)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(pat, i, __x_load_u8(c, i))
        i += 1
    }
    __x_store_u8(pat, n, 47)
    __x_store_u8(pat, n + 1, 42)
    __x_store_u8(pat, n + 2, 0)
    let data: integer = __x_alloc(320)
    let h: integer = __x_win_FindFirstFileA(pat, data)
    let list: any = __xrt_list_new(8)
    if __xrt_win_fail(h) then {
        return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("list_directory failed"))
    }
    let mutable more: boolean = true
    while more {
        let attr: integer = __x_load_u32(data, 0)
        let isdir: boolean = (attr & 16) != 0
        let name_ptr: integer = data + 44
        let mutable nl: integer = 0
        while __x_load_u8(name_ptr, nl) != 0 { nl += 1 }
        let nm: any = __x_ptr_of(__xrt_str_from_raw(name_ptr, nl))
        if nm != "." and nm != ".." then {
            let t: any = __xrt_tuple_new(3)
            __xrt_obj_set(t, 0, nm)
            __xrt_obj_set(t, 1, not isdir)
            __xrt_obj_set(t, 2, isdir)
            __xrt_list_push(list, t)
        }
        if __x_win_FindNextFileA(h, data) == 0 then { more = false }
    }
    __x_win_FindClose(h)
    return __xrt_rt_result2(0, list)
}

function __xrt_br_fs_rename(old_path: any, new_path: any) -> any {
    let r: any = __xrt_br_fs_read_all(old_path)
    let st: integer = __x_unbox_int(__xrt_obj_get(r, 0))
    if st != 0 then { return r }
    let data: any = __xrt_obj_get(r, 1)
    let w: any = __xrt_br_fs_write_all(new_path, data, false)
    let st2: integer = __x_unbox_int(__xrt_obj_get(w, 0))
    if st2 != 0 then { return w }
    let a: integer = __xrt_path_cstr(old_path)
    let ok: integer = __x_win_DeleteFileA(a)
    if ok == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("filesystem.rename delete failed")) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_os_program_name() -> any {
    let buf: integer = __x_alloc(4096)
    let n: integer = __x_win_GetModuleFileNameA(0, buf, 4096)
    if n <= 0 or n >= 4096 then { return __xrt_str_from_cstring_literal("") }
    return __xrt_str_from_raw(buf, n)
}

function __xrt_br_os_arguments() -> any {
    let cmd: integer = __x_win_GetCommandLineA()
    let lst: any = __xrt_list_new(8)
    if cmd == 0 then { return lst }
    let mutable n: integer = 0
    while __x_load_u8(cmd, n) != 0 { n += 1 }
    let buf: integer = __x_alloc(n + 1)
    let mutable i: integer = 0
    let mutable argidx: integer = 0
    while i < n {
        while i < n and (__x_load_u8(cmd, i) == 32 or __x_load_u8(cmd, i) == 9) { i += 1 }
        if i < n then {
            let mutable blen: integer = 0
            let mutable inq: boolean = false
            let mutable done: boolean = false
            while i < n and not done {
                let c: integer = __x_load_u8(cmd, i)
                if c == 34 then {
                    inq = not inq
                    i += 1
                } else if not inq and (c == 32 or c == 9) then {
                    done = true
                } else {
                    __x_store_u8(buf, blen, c)
                    blen += 1
                    i += 1
                }
            }
            if argidx > 0 then {
                let s: any = __xrt_str_from_raw(buf, blen)
                __xrt_list_push(lst, s)
            }
            argidx += 1
        }
    }
    return lst
}

function __xrt_br_os_current_directory() -> any {
    let buf: integer = __x_alloc(4096)
    let dot: integer = __xrt_str_from_cstring_literal(".")
    let c: integer = __xrt_path_cstr(dot)
    let n: integer = __x_win_GetFullPathNameA(c, 4096, buf, 0)
    if n == 0 or n >= 4096 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("os.current_directory failed")) }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_br_os_change_directory(path: any) -> any {
    let c: integer = __xrt_path_cstr(path)
    let ok: integer = __x_win_SetCurrentDirectoryA(c)
    if ok == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("change_directory failed")) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_os_executable_path() -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("os.executable_path is not supported on the native backend"))
}

function __xrt_br_os_exit(code: any) -> any {
    let c: integer = __x_unbox_int(code)
    __x_exit(c)
    return 0
}

function __xrt_br_os_home_directory() -> any {
    let name1: any = __xrt_str_from_cstring_literal("USERPROFILE")
    let t1: any = __xrt_br_os_environment(name1)
    let f1: any = __xrt_obj_get(t1, 0)
    if __x_tag(f1) == 65531 and __x_payload(f1) != 0 then { return t1 }
    let name2: any = __xrt_str_from_cstring_literal("HOME")
    let t2: any = __xrt_br_os_environment(name2)
    let f2: any = __xrt_obj_get(t2, 0)
    if __x_tag(f2) == 65531 and __x_payload(f2) != 0 then { return t2 }
    return __xrt_tuple2(false, __xrt_str_from_cstring_literal(""))
}

function __xrt_process_stream_flag(which: integer) -> integer {
    return which
}

function __xrt_process_read_stream(h: any, maxn: any, which: integer) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("invalid process handle")) }
    let m: integer = __x_unbox_int(maxn)
    let mutable off: integer = 32
    if which != 0 then { off = 40 }
    let rh: integer = __x_load_s64(p, off)
    if rh == 0 then {
        let empty: integer = __xrt_bytes_alloc(0, 1)
        __x_store_u8(__x_load_s64(empty, 24), 0, 0)
        return __xrt_rt_result2(0, __x_ptr_of(empty))
    }
    let buf: integer = __x_alloc(m + 1)
    let got: integer = __x_alloc(8)
    let ok: integer = __x_win_ReadFile(rh, buf, m, got, 0)
    if ok == 0 then {
        __x_win_CloseHandle(rh)
        __x_store_s64(p, off, 0)
        let empty2: integer = __xrt_bytes_alloc(0, 1)
        __x_store_u8(__x_load_s64(empty2, 24), 0, 0)
        return __xrt_rt_result2(0, __x_ptr_of(empty2))
    }
    let n: integer = __x_load_u32(got, 0)
    if n == 0 then {
        __x_win_CloseHandle(rh)
        __x_store_s64(p, off, 0)
    }
    let out: integer = __xrt_bytes_alloc(n, n + 1)
    let dst: integer = __x_load_s64(out, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(dst, i, __x_load_u8(buf, i))
        i += 1
    }
    __x_store_u8(dst, n, 0)
    return __xrt_rt_result2(0, __x_ptr_of(out))
}

function __xrt_process_read_all(h: any, which: integer) -> any {
    let out: any = __xrt_br_bytes_new(0)
    let mutable done: boolean = false
    while not done {
        let r: any = __xrt_process_read_stream(h, 65536, which)
        let st: integer = __x_unbox_int(__xrt_obj_get(r, 0))
        if st != 0 then {
            done = true
        } else {
            let chunk: any = __xrt_obj_get(r, 1)
            let n: integer = __x_unbox_int(__xrt_br_bytes_length(chunk))
            if n == 0 then {
                done = true
            } else {
                __xrt_br_bytes_append_bytes(out, chunk)
            }
        }
    }
    return out
}

function __xrt_br_process_run(program: any, args: any, stdin: any, cwd: any) -> any {
    let sp: any = __xrt_process_spawn_common(program, args, cwd)
    let st: integer = __x_unbox_int(__xrt_obj_get(sp, 0))
    if st != 0 then { return sp }
    let h: any = __xrt_obj_get(sp, 1)
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("process.run: invalid process handle")) }
    let inh: integer = __x_load_s64(p, 24)
    if inh != 0 then {
        let ra: integer = __xrt_bytes_raw(stdin)
        let sl: integer = __x_load_s64(ra, 8)
        let dp: integer = __x_load_s64(ra, 24)
        let wr: integer = __x_alloc(8)
        if sl > 0 then { __x_win_WriteFile(inh, dp, sl, wr, 0) }
        __x_win_CloseHandle(inh)
        __x_store_s64(p, 24, 0)
    }
    let outb: any = __xrt_process_read_all(h, 0)
    let errb: any = __xrt_process_read_all(h, 1)
    let w: any = __xrt_br_process_wait(h)
    let stt: any = __xrt_obj_get(w, 1)
    let code: integer = __x_unbox_int(__xrt_obj_get(stt, 1))
    let payload: any = __xrt_tuple_new(4)
    __xrt_obj_set(payload, 0, 0)
    __xrt_obj_set(payload, 1, code)
    __xrt_obj_set(payload, 2, outb)
    __xrt_obj_set(payload, 3, errb)
    __xrt_br_process_destroy(h)
    return __xrt_rt_result2(0, payload)
}

function __xrt_br_process_shell(command: any) -> any {
    let args: any = __xrt_list_new(4)
    __xrt_list_push(args, __xrt_str_from_cstring_literal("/c"))
    __xrt_list_push(args, command)
    let sp: any = __xrt_process_spawn_common(__xrt_str_from_cstring_literal("cmd.exe"), args, __xrt_str_from_cstring_literal(""))
    let st: integer = __x_unbox_int(__xrt_obj_get(sp, 0))
    if st != 0 then { return sp }
    let h: any = __xrt_obj_get(sp, 1)
    let outb: any = __xrt_process_read_all(h, 0)
    let errb: any = __xrt_process_read_all(h, 1)
    let w: any = __xrt_br_process_wait(h)
    let stt: any = __xrt_obj_get(w, 1)
    let code: integer = __x_unbox_int(__xrt_obj_get(stt, 1))
    __xrt_br_process_destroy(h)
    return __xrt_rt_result2(0, code)
}

function __xrt_br_process_kill_tree(h: any) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("process.kill_tree: invalid process handle")) }
    let ph: integer = __x_load_s64(p, 0)
    __x_win_TerminateProcess(ph, 1)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_process_group_leader(h: any) -> any {
    let p: integer = __xrt_process_require(h)
    if p == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("process.group_leader: invalid process handle")) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_process_signal_group(h: any, sig: any) -> any {
    return __xrt_br_process_kill_tree(h)
}

function __xrt_br_process_setpgid(h: any, pgid: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("process.setpgid is not supported on the native backend"))
}

function __xrt_load_u64_int(ptr: integer, off: integer) -> integer {
    let lo: integer = __x_load_u32(ptr, off)
    let hi: integer = __x_load_u32(ptr, off + 4)
    return hi * 4294967296 + lo
}

function __xrt_br_time_monotonic_ns() -> any {
    let fb: integer = __x_alloc(8)
    let cb: integer = __x_alloc(8)
    __x_win_QueryPerformanceFrequency(fb)
    __x_win_QueryPerformanceCounter(cb)
    let freq: integer = __xrt_load_u64_int(fb, 0)
    let cnt: integer = __xrt_load_u64_int(cb, 0)
    if freq <= 0 then { return 0 }
    let sec: integer = cnt / freq
    let rem: integer = cnt % freq
    return sec * 1000000000 + (rem * 1000000000) / freq
}

function __xrt_br_time_wall_ns() -> any {
    let fb: integer = __x_alloc(8)
    __x_win_GetSystemTimeAsFileTime(fb)
    let ft: integer = __xrt_load_u64_int(fb, 0)
    if ft <= 0 then { return 0 }
    return (ft - 116444736000000000) * 100
}

function __xrt_br_time_sleep_ns(ns: any) -> any {
    let n: integer = __x_unbox_int(ns)
    if n < 0 then { __xrt_panic("time.sleep: duration must not be negative") }
    return 0
}

function __xrt_floor_div(a: integer, b: integer) -> integer {
    let q: integer = a / b
    let r: integer = a % b
    if r != 0 and ((r < 0) != (b < 0)) then { return q - 1 }
    return q
}

function __xrt_time_parts_tuple(sec: integer, offset: integer) -> any {
    let total: integer = sec + offset
    let days: integer = __xrt_floor_div(total, 86400)
    let rem: integer = total - days * 86400
    let hour: integer = rem / 3600
    let minute: integer = (rem % 3600) / 60
    let second: integer = rem % 60
    let z: integer = days + 719468
    let era: integer = __xrt_floor_div(z, 146097)
    let doe: integer = z - era * 146097
    let yoe: integer = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    let y: integer = yoe + era * 400
    let doy: integer = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp: integer = (5 * doy + 2) / 153
    let d: integer = doy - (153 * mp + 2) / 5 + 1
    let mutable m: integer = mp + 3
    if mp >= 10 then { m = mp - 9 }
    let mutable year: integer = y
    if m <= 2 then { year = y + 1 }
    let t: any = __xrt_tuple_new(7)
    __xrt_obj_set(t, 0, year)
    __xrt_obj_set(t, 1, m)
    __xrt_obj_set(t, 2, d)
    __xrt_obj_set(t, 3, hour)
    __xrt_obj_set(t, 4, minute)
    __xrt_obj_set(t, 5, second)
    __xrt_obj_set(t, 6, offset)
    return t
}

function __xrt_br_time_utc_parts(sec: any) -> any {
    let s: integer = __x_unbox_int(sec)
    return __xrt_time_parts_tuple(s, 0)
}

function __xrt_br_time_local_parts(sec: any) -> any {
    let s: integer = __x_unbox_int(sec)
    return __xrt_time_parts_tuple(s, 0)
}

function __xrt_br_thread_available_parallelism() -> any {
    let info: integer = __x_alloc(72)
    __x_win_GetSystemInfo(info)
    let n: integer = __x_load_u32(info, 32)
    if n < 1 then { return 1 }
    return n
}

// ---------------------------------------------------------------- signal bridges

function __xrt_signal_flag_index(sig: integer) -> integer {
    if sig < 0 or sig > 5 then { return 0 }
    return 16 + sig
}

function __xrt_signal_valid(sig: integer) -> boolean {
    return sig >= 0 and sig <= 5
}

function __xrt_br_signal_watch(sig: any) -> any {
    let s: integer = __x_unbox_int(sig)
    if not __xrt_signal_valid(s) then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("signal.watch: invalid signal")) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_signal_raise(sig: any) -> any {
    let s: integer = __x_unbox_int(sig)
    if not __xrt_signal_valid(s) then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("signal.raise: invalid signal")) }
    __xrt_state_set(16 + s, 1)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_signal_pending(sig: any) -> any {
    let s: integer = __x_unbox_int(sig)
    if not __xrt_signal_valid(s) then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("signal.pending: invalid signal")) }
    return __xrt_rt_result2(0, __xrt_state_get(16 + s) != 0)
}

function __xrt_br_signal_take(sig: any) -> any {
    let s: integer = __x_unbox_int(sig)
    if not __xrt_signal_valid(s) then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("signal.take: invalid signal")) }
    let v: integer = __xrt_state_get(16 + s)
    __xrt_state_set(16 + s, 0)
    return __xrt_rt_result2(0, v != 0)
}

function __xrt_br_signal_ignore(sig: any) -> any {
    let s: integer = __x_unbox_int(sig)
    if not __xrt_signal_valid(s) then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("signal.ignore: invalid signal")) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_signal_default(sig: any) -> any {
    let s: integer = __x_unbox_int(sig)
    if not __xrt_signal_valid(s) then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("signal.default: invalid signal")) }
    __xrt_state_set(16 + s, 0)
    return __xrt_rt_result2(0, 0)
}

// ---------------------------------------------------------------- FFI / memory bridges (native fallback)

function __xrt_br_mem_write(ptr: any, data: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    let ra: integer = __xrt_bytes_raw(data)
    let len: integer = __x_load_s64(ra, 8)
    let src: integer = __x_load_s64(ra, 24)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(p, i, __x_load_u8(src, i))
        i += 1
    }
    return len
}

function __xrt_br_ffi_load(path: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("ffi.load is not supported on the native backend"))
}

function __xrt_br_ffi_lookup(lib: any, name: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("ffi.lookup is not supported on the native backend"))
}

function __xrt_br_ffi_call0(addr: any) -> any { return 0 }
function __xrt_br_ffi_call4(addr: any, a1: any, a2: any, a3: any, a4: any) -> any { return 0 }
function __xrt_br_ffi_call6(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any) -> any { return 0 }

// ---------------------------------------------------------------- primitive stubs (stage1 closure)
// Boxed-any stubs for the remaining runtime primitives referenced by the
// stage1 compiler import closure.  The interpreter/JIT-only helpers are
// never executed by the bootstrap build; wrapping integer ops are exact.
function __xrt_br_bits_add_width(a0: any, a1: any, a2: any) -> any {
    return 0
}
function __xrt_br_bits_bit_ceil(a0: any) -> any {
    return 0
}
function __xrt_br_bits_bit_floor(a0: any) -> any {
    return 0
}
function __xrt_br_bits_bit_width(a0: any) -> any {
    return 0
}
function __xrt_br_bits_bit_width_width(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_bits_count_ones(a0: any) -> any {
    return 0
}
function __xrt_br_bits_count_ones_width(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_bits_div_width(a0: any, a1: any, a2: any) -> any {
    return 0
}
function __xrt_br_bits_first_leading_one(a0: any) -> any {
    return 0
}
function __xrt_br_bits_first_leading_zero(a0: any) -> any {
    return 0
}
function __xrt_br_bits_first_trailing_one(a0: any) -> any {
    return 0
}
function __xrt_br_bits_first_trailing_zero(a0: any) -> any {
    return 0
}
function __xrt_br_bits_has_single_bit(a0: any) -> any {
    return 0
}
function __xrt_br_bits_leading_ones(a0: any) -> any {
    return 0
}
function __xrt_br_bits_leading_zeros(a0: any) -> any {
    return 0
}
function __xrt_br_bits_leading_zeros_width(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_bits_mul_width(a0: any, a1: any, a2: any) -> any {
    return 0
}
function __xrt_br_bits_reverse_bits(a0: any) -> any {
    return 0
}
function __xrt_br_bits_reverse_bytes(a0: any) -> any {
    return 0
}
function __xrt_br_bits_rotate_left(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_bits_rotate_right(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_bits_sub_width(a0: any, a1: any, a2: any) -> any {
    return 0
}
function __xrt_br_bits_trailing_ones(a0: any) -> any {
    return 0
}
function __xrt_br_bits_trailing_zeros(a0: any) -> any {
    return 0
}
function __xrt_br_bits_trailing_zeros_width(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_ffi_callback(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_format_fixed(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_gc_collect() -> any {
    return 0
}
function __xrt_br_gc_pause_durations() -> any {
    return 0
}
function __xrt_br_gc_pause_ends() -> any {
    return 0
}
function __xrt_br_gc_set_memory_limit(a0: any) -> any {
    return 0
}
function __xrt_br_gc_set_percent(a0: any) -> any {
    return 0
}
function __xrt_br_gc_stats() -> any {
    return 0
}
function __xrt_br_math_acos(a0: any) -> any {
    return 0
}
function __xrt_br_math_acosh(a0: any) -> any {
    return 0
}
function __xrt_br_math_acospi(a0: any) -> any {
    return 0
}
function __xrt_br_math_add(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_asin(a0: any) -> any {
    return 0
}
function __xrt_br_math_asinh(a0: any) -> any {
    return 0
}
function __xrt_br_math_asinpi(a0: any) -> any {
    return 0
}
function __xrt_br_math_atan(a0: any) -> any {
    return 0
}
function __xrt_br_math_atan2(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_atan2pi(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_atanh(a0: any) -> any {
    return 0
}
function __xrt_br_math_atanpi(a0: any) -> any {
    return 0
}
function __xrt_br_math_canonicalize(a0: any) -> any {
    return 0
}
function __xrt_br_math_cbrt(a0: any) -> any {
    return 0
}
function __xrt_br_math_ceil(a0: any) -> any {
    return 0
}
function __xrt_br_math_compoundn(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_copysign(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_cos(a0: any) -> any {
    return 0
}
function __xrt_br_math_cosh(a0: any) -> any {
    return 0
}
function __xrt_br_math_cospi(a0: any) -> any {
    return 0
}
function __xrt_br_math_div(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_erf(a0: any) -> any {
    return 0
}
function __xrt_br_math_erfc(a0: any) -> any {
    return 0
}
function __xrt_br_math_exp(a0: any) -> any {
    return 0
}
function __xrt_br_math_exp10(a0: any) -> any {
    return 0
}
function __xrt_br_math_exp10m1(a0: any) -> any {
    return 0
}
function __xrt_br_math_exp2(a0: any) -> any {
    return 0
}
function __xrt_br_math_exp2m1(a0: any) -> any {
    return 0
}
function __xrt_br_math_expm1(a0: any) -> any {
    return 0
}
function __xrt_br_math_fdim(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_floor(a0: any) -> any {
    return 0
}
function __xrt_br_math_fma(a0: any, a1: any, a2: any) -> any {
    return 0
}
function __xrt_br_math_fmod(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_fpclassify(a0: any) -> any {
    return 0
}
function __xrt_br_math_frexp_exp(a0: any) -> any {
    return 0
}
function __xrt_br_math_frexp_frac(a0: any) -> any {
    return 0
}
function __xrt_br_math_hypot(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_ilogb(a0: any) -> any {
    return 0
}
function __xrt_br_math_inf(a0: any) -> any {
    return 0
}
function __xrt_br_math_is_finite(a0: any) -> any {
    return 0
}
function __xrt_br_math_is_infinite(a0: any) -> any {
    return 0
}
function __xrt_br_math_is_nan(a0: any) -> any {
    return 0
}
function __xrt_br_math_is_normal(a0: any) -> any {
    return 0
}
function __xrt_br_math_is_signaling(a0: any) -> any {
    return 0
}
function __xrt_br_math_ldexp(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_lgamma(a0: any) -> any {
    return 0
}
function __xrt_br_math_llogb(a0: any) -> any {
    return 0
}
function __xrt_br_math_llquantexp(a0: any) -> any {
    return 0
}
function __xrt_br_math_llrint(a0: any) -> any {
    return 0
}
function __xrt_br_math_llround(a0: any) -> any {
    return 0
}
function __xrt_br_math_log(a0: any) -> any {
    return 0
}
function __xrt_br_math_log10(a0: any) -> any {
    return 0
}
function __xrt_br_math_log10p1(a0: any) -> any {
    return 0
}
function __xrt_br_math_log1p(a0: any) -> any {
    return 0
}
function __xrt_br_math_log2(a0: any) -> any {
    return 0
}
function __xrt_br_math_log2p1(a0: any) -> any {
    return 0
}
function __xrt_br_math_logb(a0: any) -> any {
    return 0
}
function __xrt_br_math_logp1(a0: any) -> any {
    return 0
}
function __xrt_br_math_lrint(a0: any) -> any {
    return 0
}
function __xrt_br_math_lround(a0: any) -> any {
    return 0
}
function __xrt_br_math_maximum(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_maximum_mag(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_minimum(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_minimum_mag(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_modf_frac(a0: any) -> any {
    return 0
}
function __xrt_br_math_modf_int(a0: any) -> any {
    return 0
}
function __xrt_br_math_mul(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_nan() -> any {
    return 0
}
function __xrt_br_math_nearbyint(a0: any) -> any {
    return 0
}
function __xrt_br_math_nextafter(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_nextdown(a0: any) -> any {
    return 0
}
function __xrt_br_math_nexttoward(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_nextup(a0: any) -> any {
    return 0
}
function __xrt_br_math_pow(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_pown(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_powr(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_quantize(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_quantum(a0: any) -> any {
    return 0
}
function __xrt_br_math_remainder(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_remquo_quo(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_remquo_rem(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_rint(a0: any) -> any {
    return 0
}
function __xrt_br_math_rootn(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_round(a0: any) -> any {
    return 0
}
function __xrt_br_math_round_mode(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_roundeven(a0: any) -> any {
    return 0
}
function __xrt_br_math_rsqrt(a0: any) -> any {
    return 0
}
function __xrt_br_math_samequantum(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_signbit(a0: any) -> any {
    return 0
}
function __xrt_br_math_sin(a0: any) -> any {
    return 0
}
function __xrt_br_math_sinh(a0: any) -> any {
    return 0
}
function __xrt_br_math_sinpi(a0: any) -> any {
    return 0
}
function __xrt_br_math_sub(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_tan(a0: any) -> any {
    return 0
}
function __xrt_br_math_tanh(a0: any) -> any {
    return 0
}
function __xrt_br_math_tanpi(a0: any) -> any {
    return 0
}
function __xrt_br_math_tgamma(a0: any) -> any {
    return 0
}
function __xrt_br_math_totalorder(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_totalordermag(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_math_trunc(a0: any) -> any {
    return 0
}
function __xrt_br_math_wrapping_add(a0: any, a1: any) -> any {
    let ai: integer = a0 as integer
    let bi: integer = a1 as integer
    return ai + bi
}
function __xrt_br_math_wrapping_mul(a0: any, a1: any) -> any {
    let ai: integer = a0 as integer
    let bi: integer = a1 as integer
    return ai * bi
}
function __xrt_br_math_wrapping_negate(a0: any) -> any {
    let ai: integer = a0 as integer
    return 0 - ai
}
function __xrt_br_math_wrapping_sub(a0: any, a1: any) -> any {
    let ai: integer = a0 as integer
    let bi: integer = a1 as integer
    return ai - bi
}
function __xrt_br_os_dlclose(a0: any) -> any {
    return 0
}
function __xrt_br_os_dlopen(a0: any) -> any {
    return 0
}
function __xrt_br_os_dlsym(a0: any, a1: any) -> any {
    return 0
}
function __xrt_br_thread_current_id() -> any {
    return 0
}
function __xrt_br_unicode_case_fold_text(a0: any) -> any {
    return 0
}
function __xrt_br_unicode_category(a0: any) -> any {
    return 0
}
function __xrt_br_unicode_is_whitespace(a0: any) -> any {
    return 0
}
function __xrt_br_unicode_lower_text(a0: any) -> any {
    return 0
}
function __xrt_br_unicode_to_lower(a0: any) -> any {
    return 0
}
function __xrt_br_unicode_to_upper(a0: any) -> any {
    return 0
}
function __xrt_br_unicode_upper_text(a0: any) -> any {
    return 0
}
|native_runtime}
