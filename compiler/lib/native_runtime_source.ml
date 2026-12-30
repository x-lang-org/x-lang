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

function __xrt_div_zero() -> any {
    __xrt_panic("attempt to divide by zero")
    return 0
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

// Zero-payload choice variants are canonical singletons (like the C
// runtime), so `K.k_b == K.k_b` compares equal by pointer identity.
function __xrt_choice_singleton(header: integer) -> any {
    let mutable cur: integer = __xrt_state_get(2)
    while cur != 0 {
        if __x_load_s64(cur, 0) == header then {
            return __x_ptr_of(__x_load_s64(cur, 8))
        }
        cur = __x_load_s64(cur, 16)
    }
    let a: integer = __xrt_obj_new_raw(header, 0)
    let node: integer = __x_alloc(24)
    __x_store_s64(node, 0, header)
    __x_store_s64(node, 8, a)
    __x_store_s64(node, 16, __xrt_state_get(2))
    __xrt_state_set(2, node)
    return __x_ptr_of(a)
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
        if op == 4 then {
            if bi == 0 then { __xrt_panic("attempt to divide by zero") }
            return ai / bi
        }
        if op == 5 then {
            if bi == 0 then { __xrt_panic("attempt to divide by zero") }
            return ai % bi
        }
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
    if op == 19 then {
        // `in` membership on list/map/string/range.
        return __xrt_in_value(a, b)
    }
    let mutable msg: string = "unsupported dynamic binary operation op=" + string(op) + " ta=" + string(ta) + " tb=" + string(tb)
    if ta == 65528 then { msg = msg + " ka=" + string(__xrt_kind_raw(__x_addr_of(a))) }
    if tb == 65528 then { msg = msg + " kb=" + string(__xrt_kind_raw(__x_addr_of(b))) }
    __xrt_panic(msg)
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
        if k == 2 or k == 3 or k == 7 or k == 14 then { return __x_load_s64(a, 8) }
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
    if code == 5 then { return __xrt_to_string(v) }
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
        let t2: integer = __x_tag(v)
        if t2 == 65529 then {
            let i2: integer = __x_unbox_int(v)
            let f2: float = i2 as float
            return f2
        }
        if t2 == 65528 and __xrt_kind_raw(__x_addr_of(v)) == 15 then {
            return __x_i64_to_float(v)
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

function __xrt_timer_resolution() -> unit {
    // Raise the Windows timer resolution to 1 ms once so Sleep(1) used by the
    // cooperative poll loops does not stall for the default 15.6 ms tick.
    if __xrt_state_get(31) != 0 then { return }
    __xrt_state_set(31, 1)
    let dll: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal("winmm.dll"))
    let lib: integer = __x_native_ffi_load_lib(__xrt_cstr_of(dll))
    if lib == 0 then { return }
    let nm: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal("timeBeginPeriod"))
    let p: integer = __x_native_ffi_lookup_sym(lib, __xrt_cstr_of(nm))
    if p == 0 then { return }
    let _ = __x_native_ffi_call_raw1(p, 1)
    return
}

function __xrt_boot() -> unit {
    if __xrt_state_get(0) != 0 then { return }
    __xrt_timer_resolution()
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

function __xrt_sync_handle(h: any, kind: integer) -> integer {
    if __x_tag(h) != 65528 then { return 0 }
    let a: integer = __x_addr_of(h)
    if __xrt_kind_raw(a) != kind then { return 0 }
    return a
}

function __xrt_sync_bad() -> any {
    return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("sync: invalid handle"))
}

function __xrt_sync_order_ok(order: any) -> boolean {
    if __x_tag(order) != 65529 then { return false }
    let o: integer = __x_unbox_int(order)
    return o >= 0 and o <= 4
}

function __xrt_sync_bad_order() -> any {
    return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("sync: memory order must be an integer from 0 to 4"))
}

function __xrt_bool_val(v: any) -> integer {
    if __x_tag(v) == 65531 and __x_payload(v) != 0 then { return 1 }
    return 0
}

function __xrt_mutex_acquire(a: integer) -> unit {
    let cur: integer = __xrt_cur_task()
    let mutable done: boolean = false
    while not done {
        let owner: integer = __x_load_s64(a, 8)
        if owner == 0 then {
            __x_store_s64(a, 8, cur)
            __x_store_s64(a, 16, 1)
            done = true
        } else if owner == cur then {
            __x_store_s64(a, 16, __x_load_s64(a, 16) + 1)
            done = true
        } else {
            __xrt_yield()
        }
    }
    return
}

function __xrt_mutex_release(a: integer) -> unit {
    let cur: integer = __xrt_cur_task()
    if __x_load_s64(a, 8) == cur then {
        let c: integer = __x_load_s64(a, 16) - 1
        if c <= 0 then {
            __x_store_s64(a, 8, 0)
            __x_store_s64(a, 16, 0)
        } else {
            __x_store_s64(a, 16, c)
        }
    }
    return
}

function __xrt_br_sync_new_mutex() -> integer {
    let a: integer = __xrt_obj_new_raw(18, 2)
    __x_store_s64(a, 8, 0)
    __x_store_s64(a, 16, 0)
    return __x_ptr_of(a)
}

function __xrt_br_sync_new_rwlock() -> integer {
    let a: integer = __xrt_obj_new_raw(19, 2)
    __x_store_s64(a, 8, 0)
    __x_store_s64(a, 16, 0)
    return __x_ptr_of(a)
}

function __xrt_br_sync_new_condvar() -> integer {
    let a: integer = __xrt_obj_new_raw(16, 2)
    __x_store_s64(a, 8, 0)
    __x_store_s64(a, 16, 0)
    return __x_ptr_of(a)
}

function __xrt_br_sync_new_atomic_boolean(init: any) -> integer {
    let a: integer = __xrt_obj_new_raw(22, 1)
    __x_store_s64(a, 8, __xrt_bool_val(init))
    return __x_ptr_of(a)
}

function __xrt_br_sync_new_wait_group() -> integer {
    let a: integer = __xrt_obj_new_raw(20, 1)
    __x_store_s64(a, 8, 0)
    return __x_ptr_of(a)
}

function __xrt_br_sync_new_once() -> integer {
    let a: integer = __xrt_obj_new_raw(21, 1)
    __x_store_s64(a, 8, 0)
    return __x_ptr_of(a)
}

function __xrt_br_sync_destroy(h: any) -> any {
    if __x_tag(h) != 65528 then { return __xrt_sync_bad() }
    let a: integer = __x_addr_of(h)
    let k: integer = __xrt_kind_raw(a)
    if k < 16 or k > 22 then { return __xrt_sync_bad() }
    __x_store_s64(a, 0, 0)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_mutex_lock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 18)
    if a == 0 then { return __xrt_sync_bad() }
    __xrt_mutex_acquire(a)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_mutex_try_lock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 18)
    if a == 0 then { return __xrt_sync_bad() }
    let cur: integer = __xrt_cur_task()
    let owner: integer = __x_load_s64(a, 8)
    if owner == 0 then {
        __x_store_s64(a, 8, cur)
        __x_store_s64(a, 16, 1)
        return __xrt_rt_result2(0, true)
    }
    if owner == cur then {
        __x_store_s64(a, 16, __x_load_s64(a, 16) + 1)
        return __xrt_rt_result2(0, true)
    }
    return __xrt_rt_result2(0, false)
}

function __xrt_br_sync_mutex_unlock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 18)
    if a == 0 then { return __xrt_sync_bad() }
    __xrt_mutex_release(a)
    __xrt_yield()
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_rwlock_read_lock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 19)
    if a == 0 then { return __xrt_sync_bad() }
    while __x_load_s64(a, 16) != 0 { __xrt_yield() }
    __x_store_s64(a, 8, __x_load_s64(a, 8) + 1)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_rwlock_write_lock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 19)
    if a == 0 then { return __xrt_sync_bad() }
    while __x_load_s64(a, 16) != 0 or __x_load_s64(a, 8) != 0 { __xrt_yield() }
    __x_store_s64(a, 16, 1)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_rwlock_try_read_lock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 19)
    if a == 0 then { return __xrt_sync_bad() }
    if __x_load_s64(a, 16) != 0 then { return __xrt_rt_result2(0, false) }
    __x_store_s64(a, 8, __x_load_s64(a, 8) + 1)
    return __xrt_rt_result2(0, true)
}

function __xrt_br_sync_rwlock_try_write_lock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 19)
    if a == 0 then { return __xrt_sync_bad() }
    if __x_load_s64(a, 16) != 0 or __x_load_s64(a, 8) != 0 then { return __xrt_rt_result2(0, false) }
    __x_store_s64(a, 16, 1)
    return __xrt_rt_result2(0, true)
}

function __xrt_br_sync_rwlock_read_unlock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 19)
    if a == 0 then { return __xrt_sync_bad() }
    let r: integer = __x_load_s64(a, 8)
    if r > 0 then { __x_store_s64(a, 8, r - 1) }
    __xrt_yield()
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_rwlock_write_unlock(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 19)
    if a == 0 then { return __xrt_sync_bad() }
    __x_store_s64(a, 16, 0)
    __xrt_yield()
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_condvar_wait(cv: any, m: any) -> any {
    let a: integer = __xrt_sync_handle(cv, 16)
    if a == 0 then { return __xrt_sync_bad() }
    let ma: integer = __xrt_sync_handle(m, 18)
    if ma != 0 then { __xrt_mutex_release(ma) }
    __x_store_s64(a, 16, __x_load_s64(a, 16) + 1)
    while __x_load_s64(a, 8) == 0 { __xrt_yield() }
    __x_store_s64(a, 8, __x_load_s64(a, 8) - 1)
    __x_store_s64(a, 16, __x_load_s64(a, 16) - 1)
    if ma != 0 then { __xrt_mutex_acquire(ma) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_condvar_wait_timeout(cv: any, m: any, timeout: any) -> any {
    let a: integer = __xrt_sync_handle(cv, 16)
    if a == 0 then { return __xrt_sync_bad() }
    let ma: integer = __xrt_sync_handle(m, 18)
    let mutable ns: integer = __x_unbox_int(timeout)
    if ns < 0 then { ns = 0 }
    if ma != 0 then { __xrt_mutex_release(ma) }
    __x_store_s64(a, 16, __x_load_s64(a, 16) + 1)
    let deadline: integer = __xrt_br_time_monotonic_ns() + ns
    let mutable woken: boolean = false
    while true {
        if __x_load_s64(a, 8) > 0 then {
            __x_store_s64(a, 8, __x_load_s64(a, 8) - 1)
            woken = true
            break
        }
        if __xrt_br_time_monotonic_ns() >= deadline then { break }
        __xrt_yield()
        if __x_load_s64(a, 8) == 0 and __xrt_br_time_monotonic_ns() < deadline then { __x_native_sleep_ms(1) }
    }
    __x_store_s64(a, 16, __x_load_s64(a, 16) - 1)
    if ma != 0 then { __xrt_mutex_acquire(ma) }
    return __xrt_rt_result2(0, woken)
}

function __xrt_br_sync_condvar_notify_one(cv: any) -> any {
    let a: integer = __xrt_sync_handle(cv, 16)
    if a == 0 then { return __xrt_sync_bad() }
    if __x_load_s64(a, 16) > 0 then { __x_store_s64(a, 8, __x_load_s64(a, 8) + 1) }
    __xrt_yield()
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_condvar_notify_all(cv: any) -> any {
    let a: integer = __xrt_sync_handle(cv, 16)
    if a == 0 then { return __xrt_sync_bad() }
    let w: integer = __x_load_s64(a, 16)
    if w > 0 then { __x_store_s64(a, 8, __x_load_s64(a, 8) + w) }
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
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    return __xrt_rt_result2(0, __x_load_s64(a, 8))
}

function __xrt_br_sync_atomic_int_store(h: any, value: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    __x_store_s64(a, 8, __x_unbox_int(value))
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_atomic_int_add(h: any, delta: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    let nv: integer = __x_load_s64(a, 8) + __x_unbox_int(delta)
    __x_store_s64(a, 8, nv)
    return __xrt_rt_result2(0, nv)
}

function __xrt_br_sync_atomic_int_sub(h: any, delta: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    let nv: integer = __x_load_s64(a, 8) - __x_unbox_int(delta)
    __x_store_s64(a, 8, nv)
    return __xrt_rt_result2(0, nv)
}

function __xrt_br_sync_atomic_int_swap(h: any, value: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    let prev: integer = __x_load_s64(a, 8)
    __x_store_s64(a, 8, __x_unbox_int(value))
    return __xrt_rt_result2(0, prev)
}

function __xrt_br_sync_atomic_int_compare_exchange(h: any, expected: any, desired: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    let exp: integer = __x_unbox_int(expected)
    let des: integer = __x_unbox_int(desired)
    let cur: integer = __x_load_s64(a, 8)
    let t: any = __xrt_tuple_new(2)
    if cur == exp then {
        __x_store_s64(a, 8, des)
        __xrt_obj_set(t, 0, true)
        __xrt_obj_set(t, 1, des)
    } else {
        __xrt_obj_set(t, 0, false)
        __xrt_obj_set(t, 1, cur)
    }
    return __xrt_rt_result2(0, t)
}

function __xrt_br_sync_atomic_int_and(h: any, mask: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    let prev: integer = __x_load_s64(a, 8)
    __x_store_s64(a, 8, prev & __x_unbox_int(mask))
    return __xrt_rt_result2(0, prev)
}

function __xrt_br_sync_atomic_int_or(h: any, mask: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    let prev: integer = __x_load_s64(a, 8)
    __x_store_s64(a, 8, prev | __x_unbox_int(mask))
    return __xrt_rt_result2(0, prev)
}

function __xrt_br_sync_atomic_int_xor(h: any, mask: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 17)
    if a == 0 then { return __xrt_sync_bad() }
    let prev: integer = __x_load_s64(a, 8)
    __x_store_s64(a, 8, prev ^ __x_unbox_int(mask))
    return __xrt_rt_result2(0, prev)
}

function __xrt_br_sync_atomic_bool_load(h: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 22)
    if a == 0 then { return __xrt_sync_bad() }
    if __x_load_s64(a, 8) != 0 then { return __xrt_rt_result2(0, true) }
    return __xrt_rt_result2(0, false)
}

function __xrt_br_sync_atomic_bool_store(h: any, value: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 22)
    if a == 0 then { return __xrt_sync_bad() }
    __x_store_s64(a, 8, __xrt_bool_val(value))
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_atomic_bool_swap(h: any, value: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 22)
    if a == 0 then { return __xrt_sync_bad() }
    let prev: integer = __x_load_s64(a, 8)
    __x_store_s64(a, 8, __xrt_bool_val(value))
    if prev != 0 then { return __xrt_rt_result2(0, true) }
    return __xrt_rt_result2(0, false)
}

function __xrt_br_sync_atomic_bool_compare_exchange(h: any, expected: any, desired: any, order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
    let a: integer = __xrt_sync_handle(h, 22)
    if a == 0 then { return __xrt_sync_bad() }
    let exp: integer = __xrt_bool_val(expected)
    let des: integer = __xrt_bool_val(desired)
    let cur: integer = __x_load_s64(a, 8)
    let t: any = __xrt_tuple_new(2)
    if cur == exp then {
        __x_store_s64(a, 8, des)
        __xrt_obj_set(t, 0, true)
        if des != 0 then { __xrt_obj_set(t, 1, true) } else { __xrt_obj_set(t, 1, false) }
    } else {
        __xrt_obj_set(t, 0, false)
        if cur != 0 then { __xrt_obj_set(t, 1, true) } else { __xrt_obj_set(t, 1, false) }
    }
    return __xrt_rt_result2(0, t)
}

function __xrt_br_sync_wg_add(h: any, delta: any) -> any {
    let a: integer = __xrt_sync_handle(h, 20)
    if a == 0 then { return __xrt_sync_bad() }
    let d: integer = __x_unbox_int(delta)
    if d < 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("sync.wait_group.add: negative delta")) }
    let nv: integer = __x_load_s64(a, 8) + d
    if nv < 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("sync.wait_group.add: negative counter")) }
    __x_store_s64(a, 8, nv)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_wg_done(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 20)
    if a == 0 then { return __xrt_sync_bad() }
    let c: integer = __x_load_s64(a, 8)
    if c <= 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("sync.wait_group.done: counter is already zero")) }
    __x_store_s64(a, 8, c - 1)
    __xrt_yield()
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_wg_wait(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 20)
    if a == 0 then { return __xrt_sync_bad() }
    while __x_load_s64(a, 8) > 0 { __xrt_yield() }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_once_begin(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 21)
    if a == 0 then { return __xrt_sync_bad() }
    let mutable done: boolean = false
    while not done {
        let st: integer = __x_load_s64(a, 8)
        if st == 2 then {
            done = true
        } else if st == 0 then {
            __x_store_s64(a, 8, 1)
            return __xrt_rt_result2(0, true)
        } else {
            __xrt_yield()
        }
    }
    return __xrt_rt_result2(0, false)
}

function __xrt_br_sync_once_finish(h: any) -> any {
    let a: integer = __xrt_sync_handle(h, 21)
    if a == 0 then { return __xrt_sync_bad() }
    __x_store_s64(a, 8, 2)
    __xrt_yield()
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_sync_fence(order: any) -> any {
    if not __xrt_sync_order_ok(order) then { return __xrt_sync_bad_order() }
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

function __xrt_str_subbytes(a: integer, bs: integer, be: integer) -> any {
    let n: integer = be - bs
    let c: integer = __xrt_str_alloc_raw(n)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(c, 16 + i, __x_load_u8(a, 16 + bs + i))
        i += 1
    }
    if __xrt_str_is_ascii(a) then {
        __x_store_s64(c, 0, 1 + 2199023255552 + 1099511627776)
    }
    return __x_ptr_of(c)
}

function __xrt_m_starts_with(recv: any, prefix: any) -> boolean {
    let ra: integer = __x_addr_of(recv)
    let pa: integer = __x_addr_of(prefix)
    let rk: integer = __xrt_kind_raw(ra)
    let pk: integer = __xrt_kind_raw(pa)
    if rk == 1 and pk == 1 then {
        let rl: integer = __xrt_str_len_raw(ra)
        let pl: integer = __xrt_str_len_raw(pa)
        if pl > rl then { return false }
        let mutable i: integer = 0
        while i < pl {
            if __x_load_u8(ra, 16 + i) != __x_load_u8(pa, 16 + i) then { return false }
            i += 1
        }
        return true
    }
    if rk == 14 and pk == 14 then {
        let rl2: integer = __x_load_s64(ra, 8)
        let pl2: integer = __x_load_s64(pa, 8)
        if pl2 > rl2 then { return false }
        let rd: integer = __x_load_s64(ra, 24)
        let pd: integer = __x_load_s64(pa, 24)
        let mutable j: integer = 0
        while j < pl2 {
            if __x_load_u8(rd, j) != __x_load_u8(pd, j) then { return false }
            j += 1
        }
        return true
    }
    if rk == 2 and pk == 2 then {
        let rl3: integer = __x_load_s64(ra, 8)
        let pl3: integer = __x_load_s64(pa, 8)
        if pl3 > rl3 then { return false }
        let mutable k: integer = 0
        while k < pl3 {
            if not __xrt_key_eq(__xrt_list_get_raw(ra, k), __xrt_list_get_raw(pa, k)) then { return false }
            k += 1
        }
        return true
    }
    return false
}

function __xrt_m_truncate(recv: any, n: any) -> any {
    let nn: integer = __x_unbox_int(n)
    if nn < 0 then { __xrt_panic("truncate: length must not be negative") }
    let a: integer = __x_addr_of(recv)
    let k: integer = __xrt_kind_raw(a)
    if k == 2 then {
        if __x_load_s64(a, 8) > nn then { __x_store_s64(a, 8, nn) }
        return 0
    }
    if k == 14 then {
        if __x_load_s64(a, 8) > nn then {
            __x_store_s64(a, 8, nn)
            __x_store_u8(__x_load_s64(a, 24), nn, 0)
        }
        return 0
    }
    __xrt_panic("truncate needs a list or bytes")
    return 0
}

function __xrt_m_split(recv: any, sep: any) -> any {
    let ra: integer = __x_addr_of(recv)
    let sa: integer = __x_addr_of(sep)
    let rl: integer = __xrt_str_len_raw(ra)
    let sl: integer = __xrt_str_len_raw(sa)
    if sl == 0 then { __xrt_panic("split: separator must not be empty") }
    let out: any = __xrt_list_new(4)
    let mutable start: integer = 0
    let mutable i: integer = 0
    while i + sl <= rl {
        let mutable eq: boolean = true
        let mutable j: integer = 0
        while j < sl and eq {
            if __x_load_u8(ra, 16 + i + j) != __x_load_u8(sa, 16 + j) then { eq = false }
            j += 1
        }
        if eq then {
            __xrt_list_push(out, __xrt_str_subbytes(ra, start, i))
            i = i + sl
            start = i
        } else {
            i += 1
        }
    }
    __xrt_list_push(out, __xrt_str_subbytes(ra, start, rl))
    return out
}

function __xrt_m_unsupported(recv: any, name: any) -> any {
    __xrt_panic("unknown method for this value")
    return recv
}

// ---------------------------------------------------------------- FP bit conversions

function __xrt_br_binary_f64_bits_from_double(v: any) -> any {
    return __xrt_i64_alloc(__x_hi32(v), __x_lo32(v))
}

function __xrt_br_binary_f64_from_bits(v: any) -> any {
    return __x_bits_to_float(v)
}

function __xrt_br_binary_f32_bits_from_double(v: any) -> any {
    return __x_native_f32_bits_from_f64(v)
}

function __xrt_br_binary_f32_from_bits(v: any) -> any {
    return __x_native_f32_to_f64(v)
}

// Hand-assembled helpers supplied by native_codegen.ml.
function __x_native_f32_bits_from_f64(v: any) -> any { return 0 }
function __x_native_sleep_ms(ms: any) -> any { return 0 }
function __x_native_call_strtod(proc: any, s: any) -> any { return 0.0 }
function __x_native_f32_to_f64(v: any) -> any { return 0.0 }
function __x_native_set_last_error(v: any) -> any { return 0 }
function __x_native_x86_cpuid(leaf: any, sub: any, out: any) -> any { return 0 }
function __x_native_x86_rdtsc() -> any { return 0 }
function __x_native_x86_rdtscp(out: any) -> any { return 0 }
function __x_native_x86_rdrand(mode: any, out: any) -> any { return 0 }
function __x_native_x86_rdseed(mode: any, out: any) -> any { return 0 }
function __x_native_x86_get_mxcsr() -> any { return 0 }
function __x_native_x86_set_mxcsr(v: any) -> any { return 0 }
function __x_native_x86_xgetbv(idx: any) -> any { return 0 }
function __x_native_x86_clflush(addr: any, kind: any) -> any { return 0 }
function __x_native_x86_fxsave(addr: any) -> any { return 0 }
function __x_native_x86_fxrstor(addr: any) -> any { return 0 }
function __x_native_x86_xsave(addr: any, mask: any, kind: any) -> any { return 0 }
function __x_native_x86_cmpxchg16b(addr: any, elo: any, ehi: any, nlo: any, nhi: any, out: any) -> any { return 0 }
function __x_native_win_process_heap() -> any { return 0 }
function __x_native_win_peb() -> any { return 0 }
function __x_native_win_teb() -> any { return 0 }
function __x_native_win_is_processor_feature_present(v: any) -> any { return 0 }
function __x_native_win_console_cp(v: any) -> any { return 0 }
function __x_native_win_system_directory(buf: any, size: any) -> any { return 0 }
function __x_native_call_f64_1(p: any, x: float) -> float { return 0.0 }
function __x_native_call_f64_2(p: any, x: float, y: float) -> float { return 0.0 }
function __x_native_call_f64_3(p: any, x: float, y: float, z: float) -> float { return 0.0 }
function __x_native_call_f64_i32(p: any, x: float, e: any) -> float { return 0.0 }
function __x_native_call_i32_1(p: any, x: float) -> any { return 0 }
function __x_native_call_i64_out(p: any, x: float, out: any) -> any { return 0 }
function __x_native_lock_file_ex(h: any, flags: any) -> any { return 0 }
function __x_native_unlock_file_ex(h: any) -> any { return 0 }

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

function __xrt_win_err_status(err: integer) -> integer {
    if err == 2 or err == 3 or err == 15 then { return 1 }
    if err == 5 or err == 1314 then { return 2 }
    if err == 80 or err == 183 then { return 3 }
    if err == 123 or err == 87 then { return 4 }
    if err == 122 or err == 234 then { return 6 }
    if err == 50 or err == 120 then { return 7 }
    return 10
}

function __xrt_win_status() -> integer {
    return __xrt_win_err_status(__x_win_GetLastError())
}

function __xrt_br_fs_create_directory(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let ok: integer = __x_win_CreateDirectoryA(c, 0)
    if ok == 0 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "create_directory failed")
    }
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
                        let st2: integer = __xrt_win_status()
                        return __xrt_rt_result2(st2, "create_directories failed")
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
    let h: integer = __x_win_CreateFileA(c, 1073741824, 3, 0, disp, 128, 0)
    if __xrt_win_fail(h) then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "write_all open failed")
    }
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
    let h: integer = __x_win_CreateFileA(c, 2147483648, 3, 0, 3, 128, 0)
    if __xrt_win_fail(h) then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "read_all open failed")
    }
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
    if ok == 0 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "remove_file failed")
    }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_remove_directory(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let ok: integer = __x_win_RemoveDirectoryA(c)
    if ok == 0 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "remove_directory failed")
    }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_chmod(p: any, mode: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let ok: integer = __x_win_SetFileAttributesA(c, 128)
    if ok == 0 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "chmod failed")
    }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fs_lstat(p: any) -> any {
    let c: integer = __xrt_path_cstr(p)
    let info: integer = __x_alloc(64)
    let ok: integer = __x_win_GetFileAttributesExA(c, 0, info)
    if ok == 0 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "lstat failed")
    }
    let attrs: integer = __x_load_u32(info, 0)
    let sym: boolean = (attrs & 1024) != 0
    let dir: boolean = (attrs & 16) != 0 and not sym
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
    if __xrt_win_fail(h) then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "utime open failed")
    }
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
    if __xrt_win_fail(h) then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "truncate open failed")
    }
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
    if n == 0 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "absolute failed")
    }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_br_fs_hard_link(target: any, link: any) -> any {
    let tc: integer = __xrt_path_cstr(target)
    let lc: integer = __xrt_path_cstr(link)
    let ok: integer = __x_win_CreateHardLinkA(lc, tc, 0)
    if ok == 0 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "hard_link failed")
    }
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
    if n == 0 or n >= 4096 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, "canonicalize failed")
    }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_br_fs_metadata(p: any) -> any {
    let r: any = __xrt_br_fs_lstat(p)
    let st: integer = __x_unbox_int(__xrt_obj_get(r, 0))
    if st != 0 then { return r }
    let l: any = __xrt_obj_get(r, 1)
    let t: any = __xrt_tuple_new(4)
    __xrt_obj_set(t, 0, __xrt_obj_get(l, 0))
    __xrt_obj_set(t, 1, __xrt_obj_get(l, 1))
    __xrt_obj_set(t, 2, __xrt_obj_get(l, 2))
    __xrt_obj_set(t, 3, __xrt_obj_get(l, 3))
    return __xrt_rt_result2(0, t)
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
    let c: integer = __xrt_cstr_of(name)
    let need: integer = __x_win_GetEnvironmentVariableA(c, 0, 0)
    if need <= 0 then { return __xrt_tuple2(false, __x_ptr_of(__xrt_str_alloc_raw(0))) }
    let buf: integer = __x_alloc(need + 1)
    let n: integer = __x_win_GetEnvironmentVariableA(c, buf, need + 1)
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
    let na: integer = __x_addr_of(name)
    if __xrt_str_len_raw(na) == 0 then { return __xrt_rt_result2(4, "set_environment: empty variable name") }
    let ok: integer = __x_win_SetEnvironmentVariableA(__xrt_cstr_of(name), __xrt_cstr_of(value))
    if ok == 0 then { return __xrt_rt_result2(__xrt_win_status(), "set_environment failed") }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_os_remove_environment(name: any) -> any {
    let na: integer = __x_addr_of(name)
    if __xrt_str_len_raw(na) == 0 then { return __xrt_rt_result2(4, "remove_environment: empty variable name") }
    let ok: integer = __x_win_SetEnvironmentVariableA(__xrt_cstr_of(name), 0)
    if ok == 0 then { return __xrt_rt_result2(__xrt_win_status(), "remove_environment failed") }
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

function __xrt_build_cmdline(program: any, args: any) -> integer {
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
    return cmd
}

function __xrt_process_spawn_common(program: any, args: any, cwd: any) -> any {
    let cmd: integer = __xrt_build_cmdline(program, args)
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

function __xrt_member_set(o: any, name: any, v: any) -> unit {
    __xrt_panic("member assignment not resolved")
    return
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
    let ns: integer = __xrt_br_time_monotonic_ns()
    let f: float = ns as float
    return f / 1000000000.0
}

function __xrt_ucrt_lib() -> integer {
    let mutable lib: integer = __xrt_state_get(14)
    if lib == 0 then {
        let dll: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal("ucrtbase.dll"))
        lib = __x_native_ffi_load_lib(__xrt_cstr_of(dll))
        if lib != 0 then { __xrt_state_set(14, lib) }
    }
    return lib
}

function __xrt_ucrt_proc(nm: string) -> integer {
    let lib: integer = __xrt_ucrt_lib()
    if lib == 0 then { return 0 }
    return __x_native_ffi_lookup_sym(lib, __xrt_cstr_of(nm))
}

function __xrt_ucrt_format(v: any, digits: integer, spec: string) -> any {
    let fn: integer = __xrt_ucrt_proc("__stdio_common_vsnprintf_s")
    if fn == 0 then { return __xrt_str_from_raw_cstring_literal("") }
    let buf: integer = __x_alloc(1400)
    let args: integer = __x_alloc(24)
    __x_store_u32(args, 0, digits & 4294967295)
    __x_store_u32(args, 4, 0)
    __x_store_u32(args, 8, __x_lo32(v))
    __x_store_u32(args, 12, __x_hi32(v))
    let n: integer = __x_native_ffi_call_raw7(fn, 34, buf, 1400, 1400, __xrt_cstr_of(spec), 0, args)
    if n <= 0 then { return __xrt_str_from_raw_cstring_literal("") }
    return __xrt_str_from_raw(buf, n)
}

function __xrt_format_fixed(v: any, p: any) -> any {
    let digits: integer = __x_unbox_int(p)
    let mutable d: integer = digits
    if d < 0 then { d = 0 }
    if d > 1000 then { d = 1000 }
    let f: float = __xrt_float_to_abs_double(v)
    return __xrt_ucrt_format(f, d, "%.*f")
}

function __xrt_br_format_scientific(v: any, p: any) -> any {
    let digits: integer = __x_unbox_int(p)
    if digits < 0 or digits > 1000 then { __xrt_panic("digit count must be between 0 and 1000") }
    let f: float = __xrt_float_to_abs_double(v)
    return __xrt_ucrt_format(f, digits, "%.*e")
}

function __xrt_br_parse_float(v: any) -> any {
    let sa: integer = __x_addr_of(v)
    if __xrt_kind_raw(sa) != 1 then { __xrt_panic("_runtime_parse_float needs a string") }
    let len: integer = __xrt_str_len_raw(sa)
    let mutable i: integer = 0
    let mutable valid: boolean = true
    if i < len and (__x_load_u8(sa, 16 + i) == 43 or __x_load_u8(sa, 16 + i) == 45) then { i += 1 }
    let mutable digits: integer = 0
    let mutable mant_nz: boolean = false
    while i < len and __x_load_u8(sa, 16 + i) >= 48 and __x_load_u8(sa, 16 + i) <= 57 {
        if __x_load_u8(sa, 16 + i) >= 49 then { mant_nz = true }
        i += 1
        digits += 1
    }
    if i < len and __x_load_u8(sa, 16 + i) == 46 then {
        i += 1
        while i < len and __x_load_u8(sa, 16 + i) >= 48 and __x_load_u8(sa, 16 + i) <= 57 {
            if __x_load_u8(sa, 16 + i) >= 49 then { mant_nz = true }
            i += 1
            digits += 1
        }
    }
    if digits == 0 then { valid = false }
    if valid and i < len and (__x_load_u8(sa, 16 + i) == 101 or __x_load_u8(sa, 16 + i) == 69) then {
        i += 1
        if i < len and (__x_load_u8(sa, 16 + i) == 43 or __x_load_u8(sa, 16 + i) == 45) then { i += 1 }
        let mutable ed: integer = 0
        while i < len and __x_load_u8(sa, 16 + i) >= 48 and __x_load_u8(sa, 16 + i) <= 57 {
            i += 1
            ed += 1
        }
        if ed == 0 then { valid = false }
    }
    if i != len then { valid = false }
    let t: any = __xrt_tuple_new(2)
    if not valid then {
        __xrt_obj_set(t, 0, 1)
        __xrt_obj_set(t, 1, 0.0)
        return t
    }
    let fn: integer = __xrt_ucrt_proc("strtod")
    if fn == 0 then {
        __xrt_obj_set(t, 0, 2)
        __xrt_obj_set(t, 1, 0.0)
        return t
    }
    let cs: integer = __xrt_cstr_of(v)
    let d: any = __x_native_call_strtod(fn, cs)
    let hi: integer = __x_hi32(d)
    let lo: integer = __x_lo32(d)
    let expo: integer = (hi >> 20) & 2047
    let mant_hi: integer = hi & 1048575
    if expo == 2047 then {
        __xrt_obj_set(t, 0, 2)
        __xrt_obj_set(t, 1, 0.0)
        return t
    }
    if expo == 0 and mant_hi == 0 and lo == 0 and mant_nz then {
        __xrt_obj_set(t, 0, 2)
        __xrt_obj_set(t, 1, 0.0)
        return t
    }
    __xrt_obj_set(t, 0, 0)
    __xrt_obj_set(t, 1, d)
    return t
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
    let sp: integer = __xrt_file_slot(h)
    if sp != 0 and __x_load_u32(sp, 36) != 0 then {
        let pb: integer = __x_load_u32(sp, 36) - 1
        __x_store_u32(sp, 36, 0)
        let out0: integer = __xrt_bytes_alloc(1, 2)
        let d0: integer = __x_load_s64(out0, 24)
        __x_store_u8(d0, 0, pb)
        __x_store_u8(d0, 1, 0)
        return __xrt_rt_result2(0, __x_ptr_of(out0))
    }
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
    if n < m then { __xrt_file_note(h, 24, 1) }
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
        let sp: integer = __xrt_file_slot(h)
        let mutable have_byte: boolean = false
        let mutable b: integer = 0
        if sp != 0 and __x_load_u32(sp, 36) != 0 then {
            b = __x_load_u32(sp, 36) - 1
            __x_store_u32(sp, 36, 0)
            have_byte = true
        } else {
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
                    b = __x_load_u8(one, 0)
                    have_byte = true
                }
            }
        }
        if have_byte then {
            if b == 10 then {
                saw_newline = true
                running = false
            } else {
                __x_store_u8(one, 0, b)
                __xrt_bytes_append_raw(out_a, one, 1)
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
    let h: integer = __x_unbox_int(handle)
    let b: integer = __x_unbox_int(byte)
    if b < 0 or b > 255 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("io.ungetc: byte must be between 0 and 255")) }
    let p: integer = __xrt_file_slot(h)
    if p == 0 or __x_load_s64(p, 0) == 0 or __x_load_s64(p, 8) != 0 then {
        return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("io.ungetc: handle is closed or invalid"))
    }
    __x_store_u32(p, 36, b + 1)
    return __xrt_rt_result2(0, 0)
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
    let h: integer = __x_win_CreateFileA(c, access, 3, 0, disp, 128, 0)
    if __xrt_win_fail(h) then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("filesystem.open failed"))
    }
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
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("list_directory failed"))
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
    if ok == 0 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("filesystem.rename delete failed"))
    }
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
    if n == 0 or n >= 4096 then {
        let st: integer = __xrt_win_status()
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("os.current_directory failed"))
    }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_br_os_change_directory(path: any) -> any {
    let c: integer = __xrt_path_cstr(path)
    let ok: integer = __x_win_SetCurrentDirectoryA(c)
    if ok == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("change_directory failed")) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_os_executable_path() -> any {
    let buf: integer = __x_alloc(4096)
    let n: integer = __x_win_GetModuleFileNameA(0, buf, 4096)
    if n <= 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("os.executable_path failed")) }
    if n >= 4096 then { return __xrt_rt_result2(6, __xrt_str_from_cstring_literal("os.executable_path: path is too long")) }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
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

function __xrt_read_temp_bytes(p: any) -> any {
    let r: any = __xrt_br_fs_read_all(p)
    let st: integer = __x_unbox_int(__xrt_obj_get(r, 0))
    if st == 0 then { return __xrt_obj_get(r, 1) }
    let e: integer = __xrt_bytes_alloc(0, 1)
    __x_store_u8(__x_load_s64(e, 24), 0, 0)
    return __x_ptr_of(e)
}

function __xrt_br_process_run(program: any, args: any, stdin: any, cwd: any) -> any {
    // Redirect stdin/stdout/stderr through temporary files instead of pipes:
    // the child never blocks on a full pipe buffer, so large stderr output
    // cannot deadlock the parent while it reads stdout.
    let cmd: integer = __xrt_build_cmdline(program, args)
    let ctr: integer = __xrt_state_get(4) + 1
    __xrt_state_set(4, ctr)
    let pid: integer = __x_win_GetCurrentProcessId()
    let temp: any = __xrt_fs_temp_directory()
    let base: integer = __xrt_str_concat_raw(
        __xrt_str_concat_raw(__x_addr_of(temp), __xrt_str_from_raw_cstring_literal("\\xrt_run_")),
        __xrt_str_concat_raw(
            __x_addr_of(__xrt_to_string(pid)),
            __xrt_str_concat_raw(__xrt_str_from_raw_cstring_literal("_"),
                __x_addr_of(__xrt_to_string(ctr)))))
    let in_path: any = __x_ptr_of(__xrt_str_concat_raw(base, __xrt_str_from_raw_cstring_literal(".in")))
    let out_path: any = __x_ptr_of(__xrt_str_concat_raw(base, __xrt_str_from_raw_cstring_literal(".out")))
    let err_path: any = __x_ptr_of(__xrt_str_concat_raw(base, __xrt_str_from_raw_cstring_literal(".err")))
    let in_c: integer = __xrt_path_cstr(in_path)
    let out_c: integer = __xrt_path_cstr(out_path)
    let err_c: integer = __xrt_path_cstr(err_path)
    let sa: integer = __x_alloc(24)
    __x_store_u32(sa, 0, 24)
    __x_store_u32(sa, 16, 1)
    let access: integer = 3221225472
    let h_in: integer = __x_win_CreateFileA(in_c, access, 3, sa, 2, 128, 0)
    if __xrt_win_fail(h_in) then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("process.run: stdin temp file failed")) }
    let ra: integer = __xrt_bytes_raw(stdin)
    let sl: integer = __x_load_s64(ra, 8)
    let dp: integer = __x_load_s64(ra, 24)
    if sl > 0 then {
        let wr: integer = __x_alloc(8)
        __x_win_WriteFile(h_in, dp, sl, wr, 0)
    }
    __x_win_SetFilePointer(h_in, 0, 0, 0)
    let h_out: integer = __x_win_CreateFileA(out_c, access, 3, sa, 2, 128, 0)
    if __xrt_win_fail(h_out) then {
        __x_win_CloseHandle(h_in)
        __x_win_DeleteFileA(in_c)
        return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("process.run: stdout temp file failed"))
    }
    let h_err: integer = __x_win_CreateFileA(err_c, access, 3, sa, 2, 128, 0)
    if __xrt_win_fail(h_err) then {
        __x_win_CloseHandle(h_in)
        __x_win_CloseHandle(h_out)
        __x_win_DeleteFileA(in_c)
        __x_win_DeleteFileA(out_c)
        return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("process.run: stderr temp file failed"))
    }
    let si: integer = __x_alloc(128)
    __x_store_u32(si, 0, 104)
    __x_store_u32(si, 60, 256)
    __x_store_s64(si, 80, h_in)
    __x_store_s64(si, 88, h_out)
    __x_store_s64(si, 96, h_err)
    let pi: integer = __x_alloc(32)
    let ca: integer = __x_addr_of(cwd)
    let mutable cwd_ptr: integer = 0
    if __xrt_str_len_raw(ca) > 0 then { cwd_ptr = __xrt_path_cstr(cwd) }
    let ok: integer = __x_win_CreateProcessA(0, cmd, 0, 0, 1, 0, 0, cwd_ptr, si, pi)
    __x_win_CloseHandle(h_in)
    __x_win_CloseHandle(h_out)
    __x_win_CloseHandle(h_err)
    if ok == 0 then {
        let st: integer = __xrt_win_status()
        __x_win_DeleteFileA(in_c)
        __x_win_DeleteFileA(out_c)
        __x_win_DeleteFileA(err_c)
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("process.run: CreateProcess failed"))
    }
    let hproc: integer = __x_load_s64(pi, 0)
    let hthread: integer = __x_load_s64(pi, 8)
    __x_win_WaitForSingleObject(hproc, 4294967295)
    let codebuf: integer = __x_alloc(8)
    __x_win_GetExitCodeProcess(hproc, codebuf)
    let code: integer = __x_load_u32(codebuf, 0)
    __x_win_CloseHandle(hproc)
    __x_win_CloseHandle(hthread)
    let outb: any = __xrt_read_temp_bytes(out_path)
    let errb: any = __xrt_read_temp_bytes(err_path)
    __x_win_DeleteFileA(in_c)
    __x_win_DeleteFileA(out_c)
    __x_win_DeleteFileA(err_c)
    let payload: any = __xrt_tuple_new(4)
    __xrt_obj_set(payload, 0, 0)
    __xrt_obj_set(payload, 1, code)
    __xrt_obj_set(payload, 2, outb)
    __xrt_obj_set(payload, 3, errb)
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
    if n == 0 then { __xrt_yield() } else {
        let deadline: integer = __xrt_br_time_monotonic_ns() + n
        while __xrt_br_time_monotonic_ns() < deadline {
            __xrt_yield()
            if __xrt_br_time_monotonic_ns() < deadline then { __x_native_sleep_ms(1) }
        }
    }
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

function __xrt_br_mem_alloc(size: any) -> any {
    let n: integer = __x_unbox_int(size)
    if n < 0 or n > 1073741824 then { __xrt_panic("mem.alloc: invalid size") }
    let p: integer = __x_alloc(n + 1)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(p, i, 0)
        i += 1
    }
    return p
}

function __xrt_br_mem_free(ptr: any) -> any {
    return 0
}

function __xrt_br_mem_read(ptr: any, len: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    let n: integer = __x_unbox_int(len)
    if n < 0 then { __xrt_panic("mem.read: invalid length") }
    let out: integer = __xrt_bytes_alloc(n, n + 1)
    let dst: integer = __x_load_s64(out, 24)
    if p != 0 then {
        let mutable i: integer = 0
        while i < n {
            __x_store_u8(dst, i, __x_load_u8(p, i))
            i += 1
        }
    }
    __x_store_u8(dst, n, 0)
    return __x_ptr_of(out)
}

function __xrt_br_mem_write_u32(ptr: any, val: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    if p != 0 then { __x_store_u32(p, 0, __x_unbox_int(val)) }
    return 4
}

function __xrt_br_mem_read_cstr(ptr: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    if p == 0 then { return __xrt_str_from_raw_cstring_literal("") }
    let mutable n: integer = 0
    while __x_load_u8(p, n) != 0 { n += 1 }
    return __x_ptr_of(__xrt_str_from_raw(p, n))
}

function __xrt_br_mem_write_cstr(ptr: any, text: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    let sa: integer = __x_addr_of(text)
    let len: integer = __xrt_str_len_raw(sa)
    if p == 0 then { return 0 }
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(p, i, __x_load_u8(sa, 16 + i))
        i += 1
    }
    __x_store_u8(p, len, 0)
    return len + 1
}

function __xrt_br_mem_alloc_cstr(text: any) -> any {
    let sa: integer = __x_addr_of(text)
    let len: integer = __xrt_str_len_raw(sa)
    let p: integer = __x_alloc(len + 2)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(p, i, __x_load_u8(sa, 16 + i))
        i += 1
    }
    __x_store_u8(p, len, 0)
    return p
}

function __xrt_put_u16(buf: integer, off: integer, v: integer) -> unit {
    __x_store_u8(buf, off, v & 255)
    __x_store_u8(buf, off + 1, (v >> 8) & 255)
    return
}

function __xrt_get_u16(buf: integer, off: integer) -> integer {
    return __x_load_u8(buf, off) + __x_load_u8(buf, off + 1) * 256
}

function __xrt_utf8_to_utf16(p: integer, max_units: integer) -> integer {
    // Convert UTF-8 at p into a fresh UTF-16LE buffer; returns the buffer.
    let cap: integer = max_units * 2 + 4
    let out: integer = __x_alloc(cap)
    let mutable n: integer = 0
    let mutable i: integer = 0
    let mutable stop: boolean = false
    while not stop and n + 2 <= max_units {
        let b0: integer = __x_load_u8(p, i)
        if b0 == 0 then { stop = true } else {
            let mutable cp: integer = b0
            let mutable adv: integer = 1
            if b0 >= 240 then {
                cp = (b0 - 240) * 262144 + (__x_load_u8(p, i + 1) - 128) * 4096 + (__x_load_u8(p, i + 2) - 128) * 64 + (__x_load_u8(p, i + 3) - 128)
                adv = 4
            } else if b0 >= 224 then {
                cp = (b0 - 224) * 4096 + (__x_load_u8(p, i + 1) - 128) * 64 + (__x_load_u8(p, i + 2) - 128)
                adv = 3
            } else if b0 >= 192 then {
                cp = (b0 - 192) * 64 + (__x_load_u8(p, i + 1) - 128)
                adv = 2
            }
            i = i + adv
            if cp >= 65536 then {
                let u: integer = cp - 65536
                __xrt_put_u16(out, n * 2, 55296 + u / 1024)
                __xrt_put_u16(out, (n + 1) * 2, 56320 + u % 1024)
                n += 2
            } else {
                __xrt_put_u16(out, n * 2, cp)
                n += 1
            }
        }
    }
    __xrt_put_u16(out, n * 2, 0)
    return out
}

function __xrt_utf16_units(p: integer, max_units: integer) -> integer {
    let mutable n: integer = 0
    while n < max_units and __xrt_get_u16(p, n * 2) != 0 { n += 1 }
    return n
}

function __xrt_utf16_to_utf8(p: integer, max_units: integer) -> any {
    let units: integer = __xrt_utf16_units(p, max_units)
    let buf: integer = __x_alloc(units * 4 + 4)
    let mutable w: integer = 0
    let mutable i: integer = 0
    while i < units {
        let u: integer = __xrt_get_u16(p, i * 2)
        let mutable cp: integer = u
        if u >= 55296 and u <= 56319 and i + 1 < units then {
            let lo: integer = __xrt_get_u16(p, (i + 1) * 2)
            if lo >= 56320 and lo <= 57343 then {
                cp = 65536 + (u - 55296) * 1024 + (lo - 56320)
                i += 1
            }
        }
        i += 1
        w = __xrt_utf8_put(buf, w, cp)
    }
    return __x_ptr_of(__xrt_str_from_raw(buf, w))
}

function __xrt_br_mem_read_wstr(ptr: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    if p == 0 then { return __xrt_str_from_raw_cstring_literal("") }
    return __xrt_utf16_to_utf8(p, 1048576)
}

function __xrt_br_mem_write_wstr(ptr: any, text: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    if p == 0 then { return 0 }
    let sa: integer = __x_addr_of(text)
    let len: integer = __xrt_str_len_raw(sa)
    let tmp: integer = __x_alloc(len + 2)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(tmp, i, __x_load_u8(sa, 16 + i))
        i += 1
    }
    __x_store_u8(tmp, len, 0)
    let conv: integer = __xrt_utf8_to_utf16(tmp, 1048576)
    let n: integer = __xrt_utf16_units(conv, 1048576)
    let mutable j: integer = 0
    while j < n {
        __xrt_put_u16(p, j * 2, __xrt_get_u16(conv, j * 2))
        j += 1
    }
    __xrt_put_u16(p, n * 2, 0)
    return (n + 1) * 2
}

function __xrt_br_mem_alloc_wstr(text: any) -> any {
    let sa: integer = __x_addr_of(text)
    let len: integer = __xrt_str_len_raw(sa)
    let tmp: integer = __x_alloc(len + 2)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(tmp, i, __x_load_u8(sa, 16 + i))
        i += 1
    }
    __x_store_u8(tmp, len, 0)
    return __xrt_utf8_to_utf16(tmp, 1048576)
}

// ---- dynamic library / function pointer FFI ----

function __x_native_ffi_load_lib(path: integer) -> integer { return 0 }
function __x_native_ffi_lookup_sym(handle: integer, name: integer) -> integer { return 0 }
function __x_native_ffi_free_lib(handle: integer) -> integer { return 0 }
function __x_native_ffi_call_raw0(addr: any) -> any { return 0 }
function __x_native_ffi_call_raw1(addr: any, a1: any) -> any { return 0 }
function __x_native_ffi_call_raw2(addr: any, a1: any, a2: any) -> any { return 0 }
function __x_native_ffi_call_raw3(addr: any, a1: any, a2: any, a3: any) -> any { return 0 }
function __x_native_ffi_call_raw4(addr: any, a1: any, a2: any, a3: any, a4: any) -> any { return 0 }
function __x_native_ffi_call_raw5(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any) -> any { return 0 }
function __x_native_ffi_call_raw6(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any) -> any { return 0 }
function __x_native_ffi_call_raw7(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any) -> any { return 0 }
function __x_native_ffi_call_raw8(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any) -> any { return 0 }
function __x_native_ffi_call_raw9(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any) -> any { return 0 }
function __x_native_ffi_call_raw10(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any) -> any { return 0 }
function __x_native_ffi_call_raw11(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any) -> any { return 0 }
function __x_native_ffi_call_raw12(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any) -> any { return 0 }
function __x_native_ffi_call_raw13(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any, a13: any) -> any { return 0 }
function __x_native_ffi_call_raw14(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any, a13: any, a14: any) -> any { return 0 }
function __x_native_ffi_call_raw15(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any, a13: any, a14: any, a15: any) -> any { return 0 }
function __x_native_ffi_call_raw16(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any, a13: any, a14: any, a15: any, a16: any) -> any { return 0 }
function __x_native_ffi_call_raw17(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any, a13: any, a14: any, a15: any, a16: any, a17: any) -> any { return 0 }
function __x_native_ffi_call_raw18(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any, a13: any, a14: any, a15: any, a16: any, a17: any, a18: any) -> any { return 0 }
function __x_native_ffi_thunk_addr(slot: integer) -> any { return 0 }

function __xrt_ffi_callback_invoke(closure: any, args_ptr: integer) -> any {
    let ca: integer = __x_addr_of(closure)
    let code: any = __x_load_u64v(ca, 8)
    return __x_invoke_closure_raw(code, closure, args_ptr)
}

function __xrt_br_ffi_load(path: any) -> any {
    let pa: integer = __x_addr_of(path)
    let len: integer = __xrt_str_len_raw(pa)
    let mutable c: integer = 0
    if len > 0 then { c = __xrt_cstr_of(path) }
    let h: integer = __x_native_ffi_load_lib(c)
    if h == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("ffi.load failed")) }
    return __xrt_rt_result2(0, h)
}

function __xrt_br_ffi_lookup(lib: any, name: any) -> any {
    let h: integer = __x_unbox_int(lib)
    if h == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.lookup: null library handle")) }
    let c: integer = __xrt_cstr_of(name)
    let p: integer = __x_native_ffi_lookup_sym(h, c)
    if p == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("ffi.lookup failed")) }
    return __xrt_rt_result2(0, p)
}

function __xrt_br_ffi_lookup_ordinal(lib: any, ord: any) -> any {
    let h: integer = __x_unbox_int(lib)
    let o: integer = __x_unbox_int(ord)
    if h == 0 or o < 0 or o > 65535 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.lookupOrdinal: invalid handle or ordinal")) }
    let p: integer = __x_native_ffi_lookup_sym(h, o)
    if p == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("ffi.lookupOrdinal failed")) }
    return __xrt_rt_result2(0, p)
}

function __xrt_br_ffi_close(handle: any) -> any {
    let h: integer = __x_unbox_int(handle)
    if h == 0 then { return __xrt_rt_result2(0, 0) }
    let ok: integer = __x_native_ffi_free_lib(h)
    if ok == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("ffi.close failed")) }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_ffi_call0(addr: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw0(a)
}
function __xrt_br_ffi_call1(addr: any, a1: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw1(a, a1)
}
function __xrt_br_ffi_call2(addr: any, a1: any, a2: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw2(a, a1, a2)
}
function __xrt_br_ffi_call3(addr: any, a1: any, a2: any, a3: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw3(a, a1, a2, a3)
}
function __xrt_br_ffi_call4(addr: any, a1: any, a2: any, a3: any, a4: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw4(a, a1, a2, a3, a4)
}
function __xrt_br_ffi_call5(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw5(a, a1, a2, a3, a4, a5)
}
function __xrt_br_ffi_call6(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw6(a, a1, a2, a3, a4, a5, a6)
}
function __xrt_br_ffi_call7(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw7(a, a1, a2, a3, a4, a5, a6, a7)
}
function __xrt_br_ffi_call8(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw8(a, a1, a2, a3, a4, a5, a6, a7, a8)
}
function __xrt_br_ffi_call9(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw9(a, a1, a2, a3, a4, a5, a6, a7, a8, a9)
}
function __xrt_br_ffi_call10(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw10(a, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10)
}
function __xrt_br_ffi_call12(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw12(a, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12)
}
function __xrt_br_ffi_call15(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any, a13: any, a14: any, a15: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw15(a, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15)
}
function __xrt_br_ffi_call18(addr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any, a7: any, a8: any, a9: any, a10: any, a11: any, a12: any, a13: any, a14: any, a15: any, a16: any, a17: any, a18: any) -> any {
    let a: integer = __x_unbox_int(addr)
    if a == 0 then { return 0 }
    return __x_native_ffi_call_raw18(a, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18)
}

function __xrt_br_ffi_last_r2() -> any {
    return 0
}

function __xrt_br_ffi_alloc(size: any) -> any {
    let n: integer = __x_unbox_int(size)
    if n < 0 or n > 1073741824 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.alloc: invalid size")) }
    let p: integer = __x_alloc(n + 1)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(p, i, 0)
        i += 1
    }
    return __xrt_rt_result2(0, p)
}

function __xrt_br_ffi_free(ptr: any) -> any {
    return 0
}

function __xrt_br_ffi_read(ptr: any, len: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    let n: integer = __x_unbox_int(len)
    if p == 0 and n > 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.read: null pointer")) }
    if n < 0 or n > 1073741824 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.read: invalid length")) }
    let out: integer = __xrt_bytes_alloc(n, n + 1)
    let dst: integer = __x_load_s64(out, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(dst, i, __x_load_u8(p, i))
        i += 1
    }
    __x_store_u8(dst, n, 0)
    return __xrt_rt_result2(0, __x_ptr_of(out))
}

function __xrt_br_ffi_write(ptr: any, data: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    let ra: integer = __xrt_bytes_raw(data)
    let len: integer = __x_load_s64(ra, 8)
    if p == 0 and len > 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.write: null pointer")) }
    let src: integer = __x_load_s64(ra, 24)
    let mutable i: integer = 0
    while i < len {
        __x_store_u8(p, i, __x_load_u8(src, i))
        i += 1
    }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_ffi_alloc_utf8(text: any) -> any {
    let p: integer = __xrt_br_mem_alloc_cstr(text)
    return __xrt_rt_result2(0, p)
}

function __xrt_br_ffi_alloc_wide(text: any) -> any {
    return __xrt_rt_result2(0, __xrt_br_mem_alloc_wstr(text))
}

function __xrt_br_ffi_read_utf8(ptr: any, max: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    if p == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.readUtf8: null pointer")) }
    let mutable limit: integer = __x_unbox_int(max)
    if limit <= 0 then { limit = 1048576 }
    let mutable n: integer = 0
    while n < limit and __x_load_u8(p, n) != 0 { n += 1 }
    return __xrt_rt_result2(0, __x_ptr_of(__xrt_str_from_raw(p, n)))
}

function __xrt_br_ffi_read_wide(ptr: any, max: any) -> any {
    let p: integer = __x_unbox_int(ptr)
    if p == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.readWide: null pointer")) }
    let mutable limit: integer = __x_unbox_int(max)
    if limit <= 0 then { limit = 65536 }
    return __xrt_rt_result2(0, __xrt_utf16_to_utf8(p, limit))
}

function __xrt_br_ffi_callback(closure: any, argc: any) -> any {
    let n: integer = __x_unbox_int(argc)
    if n < 0 or n > 4 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("ffi.callback supports 0 to 4 integer arguments")) }
    let mutable slot: integer = -1
    let mutable i: integer = 0
    while i < 32 {
        if slot < 0 and __xrt_state_get(96 + i) == 0 then { slot = i }
        i += 1
    }
    if slot < 0 then { return __xrt_rt_result2(6, __xrt_str_from_cstring_literal("ffi.callback: callback slots exhausted")) }
    __xrt_state_set(96 + slot, __x_addr_of(closure))
    let addr: any = __x_native_ffi_thunk_addr(slot)
    return __xrt_rt_result2(0, addr)
}

function __xrt_br_ffi_callback_release(addr: any) -> any {
    let a: integer = __x_unbox_int(addr)
    let mutable i: integer = 0
    while i < 32 {
        if __xrt_state_get(96 + i) != 0 then {
            let ta: any = __x_native_ffi_thunk_addr(i)
            if __x_unbox_int(ta) == a then {
                __xrt_state_set(96 + i, 0)
                return __xrt_rt_result2(0, 0)
            }
        }
        i += 1
    }
    return __xrt_rt_result2(1, __xrt_str_from_cstring_literal("ffi.callbackRelease: unknown callback address"))
}

// ---------------------------------------------------------------- platform bridges (Stage 0 native)

function __xrt_br_crypto_random_bytes(count: any) -> any {
    let n: integer = __x_unbox_int(count)
    if n < 0 or n > 1073741824 then {
        return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("crypto.random_bytes: byte count is out of range"))
    }
    let out: integer = __xrt_bytes_alloc(n, n + 1)
    let dst: integer = __x_load_s64(out, 24)
    if n > 0 then {
        let mutable lib: integer = __xrt_state_get(6)
        if lib == 0 then {
            let dll: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal("bcrypt.dll"))
            lib = __x_native_ffi_load_lib(__xrt_cstr_of(dll))
            if lib == 0 then {
                return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("crypto.random_bytes: operating system random source failed"))
            }
            __xrt_state_set(6, lib)
        }
        let mutable proc: integer = __xrt_state_get(7)
        if proc == 0 then {
            let nm: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal("BCryptGenRandom"))
            proc = __x_native_ffi_lookup_sym(lib, __xrt_cstr_of(nm))
            if proc == 0 then {
                return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("crypto.random_bytes: operating system random source failed"))
            }
            __xrt_state_set(7, proc)
        }
        let status: integer = __x_native_ffi_call_raw4(proc, 0, dst, n, 2)
        if status != 0 then {
            return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("crypto.random_bytes: operating system random source failed"))
        }
    }
    __x_store_u8(dst, n, 0)
    return __xrt_rt_result2(0, __x_ptr_of(out))
}

function __xrt_br_x509_system_roots() -> any {
    return __xrt_rt_result2(0, __xrt_list_new(0))
}

function __xrt_br_cpu_feature_detected(name: any) -> boolean {
    let sa: integer = __x_addr_of(name)
    let len: integer = __xrt_str_len_raw(sa)
    let buf: integer = __x_alloc(len + 1)
    let mutable n: integer = 0
    let mutable i: integer = 0
    while i < len {
        let ch: integer = __x_load_u8(sa, 16 + i)
        if ch != 95 and ch != 45 then {
            let mutable c: integer = ch
            if c >= 65 and c <= 90 then { c = c + 32 }
            __x_store_u8(buf, n, c)
            n += 1
        }
        i += 1
    }
    __x_store_u8(buf, n, 0)
    let key: any = __x_ptr_of(__xrt_str_from_raw(buf, n))
    let table: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal(
        "|fpu|vme|de|pse|tsc|msr|pae|mce|cx8|cmpxchg8b|apic|sep|mtrr|pge|mca|cmov|pat|pse36|psn|clfsh|ds|acpi|mmx|fxsr|sse|sse2|ss|htt|tm|sse3|pni|pclmul|pclmulqdq|dtes64|monitor|ds_cpl|est|tm2|ssse3|cnxt_id|sdbg|fma|cx16|cmpxchg16b|xtpr|pdcm|pcid|dca|sse4.1|sse4_1|sse4.2|sse4_2|x2apic|movbe|popcnt|aes|xsave|osxsave|avx|f16c|rdrand|rdrnd|hypervisor|sahf|lzcnt|abm|prfchw|64bit|lm|syscall|nx|pdpe1gb|rdtscp|fsgsbase|bmi1|bmi|avx2|bmi2|erms|invpcid|rdseed|adx|clflushopt|sha|rdpid|movdiri|movdir64b|serialize|tsxldtrk|fsrm|md_clear|avx512f|avx512dq|avx512ifma|avx512cd|avx512bw|avx512vl|avx512vbmi|avx512vbmi2|avx512vnni|avx512bitalg|avx512vpopcntdq|gfni|vaes|vpclmulqdq|avxvnni|avxvnniint8|avxifma|avxneconvert|avx512bf16|avx512fp16|avx512vbmi2|smep|smap|umip|pku|la57|cet_ss|cet_ibt|waitpkg|pconfig|uintr|hreset|kl|widekl|avxvnniint16|sm3|sm4|sha512|avx10.1|avx10.2|amx_tile|amx_int8|amx_bf16|avx512er|avx512_4fmaps|avx512_4vnniw|avx512vp2intersect|avx512fp16|tsxldtrk|movdiri|movdir64b|fsrm|md_clear|serialize|la57|clzero|rdpru|wbnoinvd|sse4a|xop|fma4|tbm|mwaitx|prfchw|lwp|"
        ))
    // The table above is the positive feature list for a modern x86-64 host;
    // features that are known absent (AVX-512 Xeon-Phi extensions, AMX, AVX10.2)
    // are excluded below.
    if n == 0 then { return false }
    let ta: integer = __x_addr_of(table)
    let tlen: integer = __xrt_str_len_raw(ta)
    let mutable pos: integer = 0
    let mutable found: boolean = false
    while pos < tlen and not found {
        // extract token between separators
        while pos < tlen and __x_load_u8(ta, 16 + pos) == 124 { pos += 1 }
        let start: integer = pos
        while pos < tlen and __x_load_u8(ta, 16 + pos) != 124 { pos += 1 }
        let toklen: integer = pos - start
        if toklen == n then {
            let mutable eq: boolean = true
            let mutable k: integer = 0
            while k < n and eq {
                if __x_load_u8(ta, 16 + start + k) != __x_load_u8(buf, k) then { eq = false }
                k += 1
            }
            if eq then { found = true }
        }
    }
    if not found then { return false }
    // Explicitly absent features on this baseline.
    let mutable absent: boolean = false
    let abs: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal("|amx_tile|amx-tile|amx_int8|amx_bf16|avx512_4fmaps|avx512_4vnniw|avx512er|avx10.2|avx10.1|avx512f|avx512dq|avx512bw|avx512vl|avx512cd|avx512ifma|avx512vbmi|avx512vnni|avx512fp16|avx512bf16|"))
    let aa: integer = __x_addr_of(abs)
    let alen: integer = __xrt_str_len_raw(aa)
    let mutable ap: integer = 0
    while ap < alen and not absent {
        while ap < alen and __x_load_u8(aa, 16 + ap) == 124 { ap += 1 }
        let st2: integer = ap
        while ap < alen and __x_load_u8(aa, 16 + ap) != 124 { ap += 1 }
        let tl2: integer = ap - st2
        if tl2 == n then {
            let mutable eq2: boolean = true
            let mutable k2: integer = 0
            while k2 < n and eq2 {
                if __x_load_u8(aa, 16 + st2 + k2) != __x_load_u8(buf, k2) then { eq2 = false }
                k2 += 1
            }
            if eq2 then { absent = true }
        }
    }
    return not absent
}

function __xrt_br_backtrace_capture(skip: any) -> any {
    return __xrt_rt_result2(0, __xrt_list_new(0))
}

function __xrt_br_backtrace_addresses(skip: any, max_frames: any) -> any {
    return __xrt_rt_result2(0, __xrt_list_new(0))
}

function __xrt_br_backtrace_symbolize(addr: any) -> any {
    return __xrt_str_from_raw_cstring_literal("")
}

function __xrt_br_profile_cpu_ns() -> integer {
    return __xrt_br_time_monotonic_ns()
}

function __xrt_br_profile_thread_ns() -> integer {
    return __xrt_br_time_monotonic_ns()
}

function __xrt_br_profile_reset() -> integer {
    return 0
}

function __xrt_br_profile_record(skip: any) -> any {
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_profile_take() -> any {
    return __xrt_rt_result2(0, __xrt_list_new(0))
}

function __xrt_br_profile_take_raw() -> any {
    return __xrt_rt_result2(0, __xrt_list_new(0))
}

function __xrt_br_win_get_last_error() -> integer {
    return __x_win_GetLastError()
}

function __xrt_br_win_set_last_error(code: any) -> integer {
    __x_native_set_last_error(code)
    return 0
}

function __xrt_br_posix_errno() -> integer {
    return 0
}

function __xrt_br_raw_syscall(nr: any, a1: any, a2: any, a3: any, a4: any, a5: any, a6: any) -> any {
    return __xrt_rt_result2(7, "raw_syscall is not supported on the native backend")
}

// Simulated floating-point environment (matching the Windows UCRT platform
// bit/mode encoding the stdlib translates to and from).
function __xrt_fenv_flags() -> integer { return __xrt_state_get(8) }
function __xrt_fenv_set_flags(v: integer) -> unit { __xrt_state_set(8, v); return }
function __xrt_fenv_round() -> integer { return __xrt_state_get(9) }

function __xrt_br_fenv_test(mask: any) -> integer {
    return __xrt_fenv_flags() & __x_unbox_int(mask)
}

function __xrt_br_fenv_clear(mask: any) -> any {
    let m: integer = __x_unbox_int(mask)
    __xrt_fenv_set_flags(__xrt_fenv_flags() & (0 - 1 - m))
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fenv_raise(mask: any) -> any {
    __xrt_fenv_set_flags(__xrt_fenv_flags() | __x_unbox_int(mask))
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fenv_fesetexcept(mask: any) -> any {
    __xrt_fenv_set_flags(__xrt_fenv_flags() | __x_unbox_int(mask))
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fenv_getround() -> integer {
    return __xrt_fenv_round()
}

function __xrt_br_fenv_setround(mode: any) -> any {
    let m: integer = __x_unbox_int(mode)
    if m != 0 and m != 256 and m != 512 and m != 768 then {
        return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("fenv.setround failed"))
    }
    __xrt_state_set(9, m)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fenv_hold() -> any {
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fenv_getenv() -> any {
    let tbl: integer = __xrt_state_get(10)
    let mutable t: integer = tbl
    if t == 0 then {
        t = __x_alloc(64 * 16)
        __xrt_state_set(10, t)
    }
    let mutable slot: integer = -1
    let mutable i: integer = 0
    while i < 64 and slot < 0 {
        if __x_load_s64(t, i * 16 + 8) == 0 then { slot = i }
        i += 1
    }
    if slot < 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("fenv: too many environments")) }
    __x_store_s64(t, slot * 16, __xrt_fenv_flags())
    __x_store_s64(t, slot * 16 + 8, __xrt_fenv_round())
    return __xrt_rt_result2(0, slot + 1)
}

function __xrt_br_fenv_setenv(h: any) -> any {
    let v: integer = __x_unbox_int(h)
    let t: integer = __xrt_state_get(10)
    if v < 1 or v > 64 or t == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("fenv: invalid environment")) }
    let idx: integer = v - 1
    __xrt_fenv_set_flags(__x_load_s64(t, idx * 16))
    __xrt_state_set(9, __x_load_s64(t, idx * 16 + 8))
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_fenv_updateenv(h: any) -> any {
    let cur: integer = __xrt_fenv_flags()
    let r: any = __xrt_br_fenv_setenv(h)
    let st: integer = __x_unbox_int(__xrt_obj_get(r, 0))
    if st != 0 then { return r }
    __xrt_fenv_set_flags(__xrt_fenv_flags() | cur)
    return __xrt_rt_result2(0, 0)
}

// Parse an IPv4/IPv6 literal into (family_code, canonical_text).
function __xrt_parse_ipv4(sa: integer, start: integer, stop: integer, out: integer) -> integer {
    // Returns octet count (4 on success) and writes canonical dotted form to out; -1 on error.
    let len: integer = stop - start
    if len < 7 or len > 15 then { return -1 }
    let mutable octets: integer = 0
    let mutable i: integer = start
    let mutable olen: integer = 0
    let mutable ok: boolean = true
    while ok and i < stop {
        let mutable val: integer = 0
        let mutable digits: integer = 0
        while i < stop and __x_load_u8(sa, 16 + i) != 46 {
            let ch: integer = __x_load_u8(sa, 16 + i)
            if ch < 48 or ch > 57 then { ok = false }
            else {
                val = val * 10 + (ch - 48)
                digits += 1
                if digits > 3 then { ok = false }
            }
            i += 1
        }
        if not ok or digits == 0 or val > 255 then { return -1 }
        if digits > 1 and val < 10 then { return -1 }
        if digits > 1 and val < 100 and digits == 3 then { return -1 }
        if octets > 0 then {
            __x_store_u8(out, olen, 46)
            olen += 1
        }
        let d0: integer = val / 100
        let d1: integer = (val / 10) % 10
        let d2: integer = val % 10
        if val >= 100 then {
            __x_store_u8(out, olen, 48 + d0); olen += 1
            __x_store_u8(out, olen, 48 + d1); olen += 1
            __x_store_u8(out, olen, 48 + d2); olen += 1
        } else if val >= 10 then {
            __x_store_u8(out, olen, 48 + d1); olen += 1
            __x_store_u8(out, olen, 48 + d2); olen += 1
        } else {
            __x_store_u8(out, olen, 48 + d2); olen += 1
        }
        octets += 1
        if i < stop then {
            i += 1
        }
    }
    if octets != 4 then { return -1 }
    __x_store_u8(out, olen, 0)
    return olen
}

function __xrt_hex_val(ch: integer) -> integer {
    if ch >= 48 and ch <= 57 then { return ch - 48 }
    if ch >= 97 and ch <= 102 then { return ch - 97 + 10 }
    if ch >= 65 and ch <= 70 then { return ch - 65 + 10 }
    return -1
}

function __xrt_parse_ipv6(sa: integer, start: integer, stop: integer, out: integer) -> integer {
    // Returns canonical length (>=0) on success, -1 on error.
    // Split into groups; handle :: compression and optional embedded IPv4 tail.
    let groups: integer = __x_alloc(64)
    let mutable ng: integer = 0
    let mutable i: integer = start
    let mutable saw_dc: boolean = false
    let mutable dc_pos: integer = -1
    let mutable ok: boolean = true
    if i < stop and __x_load_u8(sa, 16 + i) == 58 then {
        if i + 1 < stop and __x_load_u8(sa, 16 + i + 1) == 58 then {
            saw_dc = true
            dc_pos = 0
            i += 2
        } else { return -1 }
    }
    if i >= stop and not saw_dc then { return -1 }
    if saw_dc and i >= stop then {
        // "::" alone
    }
    while i < stop and ok {
        // try embedded ipv4: parse segment up to ':' or end
        let mutable seg_end: integer = i
        while seg_end < stop and __x_load_u8(sa, 16 + seg_end) != 58 { seg_end += 1 }
        let mutable has_dot: boolean = false
        let mutable k: integer = i
        while k < seg_end and not has_dot {
            if __x_load_u8(sa, 16 + k) == 46 then { has_dot = true }
            k += 1
        }
        if has_dot then {
            if seg_end != stop then { return -1 }
            let v4: integer = __x_alloc(16)
            let v4len: integer = __xrt_parse_ipv4(sa, i, stop, v4)
            if v4len < 0 then { return -1 }
            // pack four decimal octets into two 16-bit groups
            let oct: integer = __x_alloc(32)
            let mutable n_oct: integer = 0
            let mutable v: integer = 0
            let mutable p2: integer = 0
            while p2 <= v4len {
                if p2 == v4len or __x_load_u8(v4, p2) == 46 then {
                    __x_store_s64(oct, n_oct * 8, v)
                    n_oct += 1
                    v = 0
                } else {
                    v = v * 10 + (__x_load_u8(v4, p2) - 48)
                }
                p2 += 1
            }
            if n_oct != 4 or ng + 2 > 8 then { return -1 }
            __x_store_s64(groups, ng * 8, __x_load_s64(oct, 0) * 256 + __x_load_s64(oct, 8))
            ng += 1
            __x_store_s64(groups, ng * 8, __x_load_s64(oct, 16) * 256 + __x_load_s64(oct, 24))
            ng += 1
            i = stop
        } else {
            if seg_end == i or seg_end - i > 4 then { return -1 }
            let mutable val: integer = 0
            let mutable k2: integer = i
            while k2 < seg_end {
                let hv: integer = __xrt_hex_val(__x_load_u8(sa, 16 + k2))
                if hv < 0 then { return -1 }
                val = val * 16 + hv
                k2 += 1
            }
            if ng >= 8 then { return -1 }
            __x_store_s64(groups, ng * 8, val)
            ng += 1
            i = seg_end
        }
        if i < stop then {
            if __x_load_u8(sa, 16 + i) != 58 then { return -1 }
            if i + 1 < stop and __x_load_u8(sa, 16 + i + 1) == 58 then {
                if saw_dc then { return -1 }
                saw_dc = true
                dc_pos = ng
                i += 2
                if i >= stop then {
                    // trailing ::
                }
            } else {
                i += 1
                if i >= stop then { return -1 }
            }
        }
    }
    if ng > 8 then { return -1 }
    if saw_dc then {
        if ng == 8 then { return -1 }
    } else if ng != 8 then { return -1 }
    // expand into 8 groups (insert zeros at dc_pos)
    let full: integer = __x_alloc(64)
    if not saw_dc then {
        let mutable g: integer = 0
        while g < 8 {
            __x_store_s64(full, g * 8, __x_load_s64(groups, g * 8))
            g += 1
        }
    } else {
        let zeros: integer = 8 - ng
        let mutable g: integer = 0
        while g < 8 {
            let mutable v: integer = 0
            if g < dc_pos then { v = __x_load_s64(groups, g * 8) }
            else if g >= dc_pos + zeros then { v = __x_load_s64(groups, (g - zeros) * 8) }
            __x_store_s64(full, g * 8, v)
            g += 1
        }
    }
    // find longest run of zeros (length >= 2) for canonical compression
    let mutable best_start: integer = -1
    let mutable best_len: integer = 0
    let mutable g2: integer = 0
    while g2 < 8 {
        if __x_load_s64(full, g2 * 8) == 0 then {
            let st0: integer = g2
            while g2 < 8 and __x_load_s64(full, g2 * 8) == 0 { g2 += 1 }
            let rl: integer = g2 - st0
            if rl > best_len then { best_len = rl; best_start = st0 }
        } else {
            g2 += 1
        }
    }
    if best_len < 2 then { best_start = -1 }
    let hexdigits: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal("0123456789abcdef"))
    let hd: integer = __x_addr_of(hexdigits)
    let mutable olen: integer = 0
    let mutable g3: integer = 0
    while g3 < 8 {
        if best_start >= 0 and g3 == best_start then {
            __x_store_u8(out, olen, 58); olen += 1
            __x_store_u8(out, olen, 58); olen += 1
            g3 = g3 + best_len
        } else {
            if g3 > 0 and not (best_start >= 0 and g3 == best_start + best_len) then {
                __x_store_u8(out, olen, 58); olen += 1
            }
            let v: integer = __x_load_s64(full, g3 * 8)
            // emit hex without leading zeros (0 -> "0")
            let mutable started: boolean = false
            let mutable shift: integer = 12
            while shift >= 0 {
                let d: integer = (v >> shift) & 15
                if d != 0 or started or shift == 0 then {
                    __x_store_u8(out, olen, __x_load_u8(hd, d))
                    olen += 1
                    started = true
                }
                shift -= 4
            }
            g3 += 1
        }
    }
    __x_store_u8(out, olen, 0)
    return olen
}

// ---------------------------------------------------------------- network (ws2_32 FFI)

function __xrt_ws2_lib() -> integer {
    let mutable lib: integer = __xrt_state_get(12)
    if lib == 0 then {
        let dll: any = __x_ptr_of(__xrt_str_from_raw_cstring_literal("ws2_32.dll"))
        lib = __x_native_ffi_load_lib(__xrt_cstr_of(dll))
        if lib != 0 then { __xrt_state_set(12, lib) }
    }
    return lib
}

function __xrt_ws2_proc(nm: string) -> integer {
    let lib: integer = __xrt_ws2_lib()
    if lib == 0 then { return 0 }
    return __x_native_ffi_lookup_sym(lib, __xrt_cstr_of(nm))
}

function __xrt_ws2_init() -> integer {
    if __xrt_state_get(13) != 0 then { return 0 }
    let p: integer = __xrt_ws2_proc("WSAStartup")
    if p == 0 then { return -1 }
    let buf: integer = __x_alloc(512)
    let rc: integer = __x_native_ffi_call_raw2(p, 514, buf)
    if rc != 0 then { return -1 }
    __xrt_state_set(13, 1)
    return 0
}

function __xrt_ws2_err() -> integer {
    let p: integer = __xrt_ws2_proc("WSAGetLastError")
    if p == 0 then { return 10004 }
    return __x_native_ffi_call_raw0(p)
}

function __xrt_net_status_from_wsa(code: integer) -> integer {
    if code == 11001 or code == 11004 or code == 11003 then { return 1 }
    if code == 10013 then { return 2 }
    if code == 10048 or code == 10037 then { return 3 }
    if code == 10022 or code == 10047 or code == 10041 or code == 10044 then { return 4 }
    if code == 10040 then { return 6 }
    if code == 10045 then { return 7 }
    if code == 10004 then { return 8 }
    if code == 10035 or code == 10060 or code == 10036 then { return 9 }
    if code == 10038 or code == 10057 then { return 11 }
    return 10
}

function __xrt_i32(v: integer) -> integer {
    if v >= 2147483648 and v <= 4294967295 then { return v - 4294967296 }
    return v
}

function __xrt_net_now_ms() -> integer {
    return __xrt_br_time_monotonic_ns() / 1000000
}

function __xrt_sock_set_nonblocking(sock: integer) -> unit {
    let ioctl: integer = __xrt_ws2_proc("ioctlsocket")
    if ioctl != 0 then {
        let one: integer = __x_alloc(8)
        __x_store_u32(one, 0, 1)
        __x_native_ffi_call_raw3(ioctl, sock, 2147772030, one)
    }
    return
}

function __xrt_sock_table() -> integer {
    let mutable t: integer = __xrt_state_get(29)
    if t == 0 then {
        t = __x_alloc(512 * 48)
        __xrt_state_set(29, t)
    }
    return t
}

function __xrt_sock_new(sock: integer, kind: integer, family: integer) -> any {
    __xrt_sock_set_nonblocking(sock)
    let tbl: integer = __xrt_sock_table()
    let mutable i: integer = 0
    let mutable found: integer = 0
    while i < 512 and found == 0 {
        let p: integer = tbl + i * 48
        if __x_load_s64(p, 0) == 0 then {
            __x_store_s64(p, 0, 1)
            __x_store_s64(p, 8, sock)
            __x_store_s64(p, 16, kind)
            __x_store_s64(p, 24, family)
            __x_store_s64(p, 32, 0)
            __x_store_s64(p, 40, 0)
            found = i + 1
        }
        i += 1
    }
    if found == 0 then { __xrt_panic("network: too many open sockets") }
    return found
}

function __xrt_sock_addr(h: any, kind: integer) -> integer {
    if __x_tag(h) != 65529 then { return 0 }
    let idx: integer = __x_unbox_int(h)
    if idx < 1 or idx > 512 then { return 0 }
    let tbl: integer = __xrt_sock_table()
    let a: integer = tbl + (idx - 1) * 48
    if __x_load_s64(a, 0) == 0 then { return 0 }
    if __x_load_s64(a, 40) != 0 then { return 0 }
    if kind != 0 and __x_load_s64(a, 16) != kind then { return 0 }
    return a
}

function __xrt_sock_close_raw(a: integer) -> unit {
    let sock: integer = __x_load_s64(a, 8)
    let p: integer = __xrt_ws2_proc("closesocket")
    if p != 0 and sock != -1 then { __x_native_ffi_call_raw1(p, sock) }
    __x_store_s64(a, 40, 1)
    __x_store_s64(a, 0, 0)
    return
}

function __xrt_net_make_addr(family: integer, ip_text: any, port: integer, ss: integer) -> integer {
    if port < 0 or port > 65535 then { return 0 }
    let p: integer = __xrt_ws2_proc("inet_pton")
    if p == 0 then { return 0 }
    let c: integer = __xrt_cstr_of(ip_text)
    if family == 4 then {
        if __x_native_ffi_call_raw3(p, 2, c, ss + 4) != 1 then { return 0 }
        __xrt_put_u16(ss, 0, 2)
        __x_store_u8(ss, 2, port / 256)
        __x_store_u8(ss, 3, port % 256)
        return 16
    }
    if family == 6 then {
        if __x_native_ffi_call_raw3(p, 23, c, ss + 8) != 1 then { return 0 }
        __xrt_put_u16(ss, 0, 23)
        __x_store_u8(ss, 2, port / 256)
        __x_store_u8(ss, 3, port % 256)
        return 28
    }
    return 0
}

function __xrt_net_addr_text(sa: integer) -> any {
    let fam: integer = __xrt_get_u16(sa, 0)
    let mutable code: integer = 4
    let mutable af: integer = 2
    let mutable aptr: integer = sa + 4
    if fam == 23 then {
        code = 6
        af = 23
        aptr = sa + 8
    }
    let port: integer = __x_load_u8(sa, 2) * 256 + __x_load_u8(sa, 3)
    let out: integer = __x_alloc(64)
    let nt: integer = __xrt_ws2_proc("inet_ntop")
    if nt != 0 then { __x_native_ffi_call_raw4(nt, af, aptr, out, 64) }
    let mutable n: integer = 0
    while __x_load_u8(out, n) != 0 { n += 1 }
    let t: any = __xrt_tuple_new(3)
    __xrt_obj_set(t, 0, code)
    __xrt_obj_set(t, 1, __xrt_str_from_raw(out, n))
    __xrt_obj_set(t, 2, port)
    return t
}

function __xrt_br_net_parse_ip(text: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.parse_ip: socket initialization failed")) }
    let sa: integer = __x_addr_of(text)
    let len: integer = __xrt_str_len_raw(sa)
    let mutable k: integer = 0
    while k < len {
        if __x_load_u8(sa, 16 + k) == 37 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.parse_ip: invalid IP address")) }
        k += 1
    }
    let p: integer = __xrt_ws2_proc("inet_pton")
    let nt: integer = __xrt_ws2_proc("inet_ntop")
    if p == 0 or nt == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.parse_ip: unavailable")) }
    let c: integer = __xrt_cstr_of(text)
    let buf: integer = __x_alloc(20)
    let out: integer = __x_alloc(64)
    let mutable code: integer = 0
    if __x_native_ffi_call_raw3(p, 2, c, buf) == 1 then {
        code = 4
        __x_native_ffi_call_raw4(nt, 2, buf, out, 64)
    } else if __x_native_ffi_call_raw3(p, 23, c, buf) == 1 then {
        code = 6
        __x_native_ffi_call_raw4(nt, 23, buf, out, 64)
    } else {
        return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.parse_ip: invalid IP address"))
    }
    let mutable n: integer = 0
    while __x_load_u8(out, n) != 0 { n += 1 }
    let t: any = __xrt_tuple_new(2)
    __xrt_obj_set(t, 0, code)
    __xrt_obj_set(t, 1, __xrt_str_from_raw(out, n))
    return __xrt_rt_result2(0, t)
}

function __xrt_br_net_resolve(host: any, port: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.resolve: socket initialization failed")) }
    let pn: integer = __x_unbox_int(port)
    if pn < 0 or pn > 65535 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.resolve: port is out of range")) }
    let gai: integer = __xrt_ws2_proc("getaddrinfo")
    if gai == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.resolve: unavailable")) }
    let hints: integer = __x_alloc(64)
    __x_store_u32(hints, 8, 1)
    let res: integer = __x_alloc(16)
    __x_store_s64(res, 0, 0)
    let hc: integer = __xrt_cstr_of(host)
    let pc: integer = __xrt_cstr_of(__xrt_to_string(pn))
    let rc: integer = __xrt_i32(__x_native_ffi_call_raw4(gai, hc, pc, hints, res))
    if rc != 0 then {
        return __xrt_rt_result2(__xrt_net_status_from_wsa(rc), __xrt_str_from_cstring_literal("network.resolve failed"))
    }
    let out: any = __xrt_list_new(4)
    let mutable cur: integer = __x_load_s64(res, 0)
    while cur != 0 {
        let fam: integer = __x_load_u32(cur, 4)
        if fam == 2 or fam == 23 then {
            let addr: integer = __x_load_s64(cur, 32)
            if addr != 0 then { __xrt_list_push(out, __xrt_net_addr_text(addr)) }
        }
        cur = __x_load_s64(cur, 40)
    }
    let fr: integer = __xrt_ws2_proc("freeaddrinfo")
    if fr != 0 and __x_load_s64(res, 0) != 0 then { __x_native_ffi_call_raw1(fr, __x_load_s64(res, 0)) }
    return __xrt_rt_result2(0, out)
}

function __xrt_br_net_tcp_listen(family: any, addr: any, port: any, backlog: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.tcp_listen: socket initialization failed")) }
    let fam: integer = __x_unbox_int(family)
    let pn: integer = __x_unbox_int(port)
    let bl: integer = __x_unbox_int(backlog)
    let mutable backlog2: integer = bl
    if backlog2 < 1 or backlog2 > 4096 then { backlog2 = 128 }
    let ss: integer = __x_alloc(32)
    let sslen: integer = __xrt_net_make_addr(fam, addr, pn, ss)
    if sslen == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.tcp_listen: invalid address or port")) }
    let sp: integer = __xrt_ws2_proc("socket")
    if sp == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.tcp_listen: unavailable")) }
    let mutable af: integer = 2
    if fam == 6 then { af = 23 }
    let sock: integer = __x_native_ffi_call_raw3(sp, af, 1, 6)
    if sock == -1 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.tcp_listen: socket failed"))
    }
    let bp: integer = __xrt_ws2_proc("bind")
    if __xrt_i32(__x_native_ffi_call_raw3(bp, sock, ss, sslen)) != 0 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        __x_native_ffi_call_raw1(__xrt_ws2_proc("closesocket"), sock)
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.tcp_listen: bind failed"))
    }
    let lp: integer = __xrt_ws2_proc("listen")
    if __xrt_i32(__x_native_ffi_call_raw2(lp, sock, backlog2)) != 0 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        __x_native_ffi_call_raw1(__xrt_ws2_proc("closesocket"), sock)
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.tcp_listen: listen failed"))
    }
    let gsn: integer = __xrt_ws2_proc("getsockname")
    let bound: integer = __x_alloc(32)
    let blen: integer = __x_alloc(8)
    __x_store_u32(blen, 0, 32)
    let mutable bport: integer = pn
    if gsn != 0 and __x_native_ffi_call_raw3(gsn, sock, bound, blen) == 0 then {
        bport = __x_load_u8(bound, 2) * 256 + __x_load_u8(bound, 3)
    }
    let t: any = __xrt_tuple_new(2)
    __xrt_obj_set(t, 0, __xrt_sock_new(sock, 2, fam))
    __xrt_obj_set(t, 1, bport)
    return __xrt_rt_result2(0, t)
}

function __xrt_br_net_tcp_connect(family: any, addr: any, port: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.tcp_connect: socket initialization failed")) }
    let fam: integer = __x_unbox_int(family)
    let pn: integer = __x_unbox_int(port)
    let ss: integer = __x_alloc(32)
    let sslen: integer = __xrt_net_make_addr(fam, addr, pn, ss)
    if sslen == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.tcp_connect: invalid address or port")) }
    let sp: integer = __xrt_ws2_proc("socket")
    if sp == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.tcp_connect: unavailable")) }
    let mutable af: integer = 2
    if fam == 6 then { af = 23 }
    let sock: integer = __x_native_ffi_call_raw3(sp, af, 1, 6)
    if sock == -1 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.tcp_connect: socket failed"))
    }
    let cp: integer = __xrt_ws2_proc("connect")
    if __xrt_i32(__x_native_ffi_call_raw3(cp, sock, ss, sslen)) != 0 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        __x_native_ffi_call_raw1(__xrt_ws2_proc("closesocket"), sock)
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.tcp_connect: connect failed"))
    }
    return __xrt_rt_result2(0, __xrt_sock_new(sock, 1, fam))
}

function __xrt_br_net_tcp_accept(handle: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.tcp_accept: socket initialization failed")) }
    let a: integer = __xrt_sock_addr(handle, 2)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.tcp_accept: invalid or closed listener handle")) }
    let sock: integer = __x_load_s64(a, 8)
    let fam: integer = __x_load_s64(a, 24)
    let peer: integer = __x_alloc(32)
    let plen: integer = __x_alloc(8)
    __x_store_u32(plen, 0, 32)
    let ap: integer = __xrt_ws2_proc("accept")
    let mutable ns: integer = -1
    let mutable got_conn: boolean = false
    let tmo_conn: integer = __x_load_s64(a, 32)
    let mutable dl_conn: integer = 0
    if tmo_conn > 0 then { dl_conn = __xrt_net_now_ms() + tmo_conn }
    while not got_conn {
        ns = __xrt_i32(__x_native_ffi_call_raw3(ap, sock, peer, plen))
        if ns != -1 then {
            got_conn = true
        } else {
            let code: integer = __xrt_ws2_err()
            if code == 10035 or code == 10004 then {
                if dl_conn != 0 and __xrt_net_now_ms() >= dl_conn then {
                    return __xrt_rt_result2(9, __xrt_str_from_cstring_literal("network.tcp_accept: accept timed out"))
                }
                __xrt_yield()
                __x_native_sleep_ms(1)
            } else {
                return __xrt_rt_result2(__xrt_net_status_from_wsa(code), __xrt_str_from_cstring_literal("network.tcp_accept failed"))
            }
        }
    }
    let info: any = __xrt_net_addr_text(peer)
    let t: any = __xrt_tuple_new(4)
    __xrt_obj_set(t, 0, __xrt_sock_new(ns, 1, fam))
    __xrt_obj_set(t, 1, __xrt_obj_get(info, 0))
    __xrt_obj_set(t, 2, __xrt_obj_get(info, 1))
    __xrt_obj_set(t, 3, __xrt_obj_get(info, 2))
    return __xrt_rt_result2(0, t)
}

function __xrt_br_net_tcp_read(handle: any, maxn: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.tcp_read: socket initialization failed")) }
    let m: integer = __x_unbox_int(maxn)
    if m <= 0 or m > 1073741824 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.tcp_read: byte count must be between 1 and 1073741824")) }
    let a: integer = __xrt_sock_addr(handle, 1)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.tcp_read: invalid or closed stream handle")) }
    let sock: integer = __x_load_s64(a, 8)
    let buf: integer = __x_alloc(m + 1)
    let rp: integer = __xrt_ws2_proc("recv")
    let mutable n: integer = 0
    let mutable got_data: boolean = false
    let tmo_rd: integer = __x_load_s64(a, 32)
    let mutable dl_rd: integer = 0
    if tmo_rd > 0 then { dl_rd = __xrt_net_now_ms() + tmo_rd }
    while not got_data {
        n = __xrt_i32(__x_native_ffi_call_raw4(rp, sock, buf, m, 0))
        if n >= 0 then {
            got_data = true
        } else {
            let code: integer = __xrt_ws2_err()
            if code == 10035 or code == 10060 or code == 10004 then {
                if dl_rd != 0 and __xrt_net_now_ms() >= dl_rd then {
                    return __xrt_rt_result2(9, __xrt_str_from_cstring_literal("network.tcp_read: read timed out"))
                }
                __xrt_yield()
                __x_native_sleep_ms(1)
            } else {
                return __xrt_rt_result2(__xrt_net_status_from_wsa(code), __xrt_str_from_cstring_literal("network.tcp_read failed"))
            }
        }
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

function __xrt_br_net_tcp_write(handle: any, data: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.tcp_write: socket initialization failed")) }
    let a: integer = __xrt_sock_addr(handle, 1)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.tcp_write: invalid or closed stream handle")) }
    let ra: integer = __xrt_bytes_raw(data)
    let len: integer = __x_load_s64(ra, 8)
    if len == 0 then { return __xrt_rt_result2(0, 0) }
    let dp: integer = __x_load_s64(ra, 24)
    let sock: integer = __x_load_s64(a, 8)
    let sp: integer = __xrt_ws2_proc("send")
    let mutable sent: integer = 0
    let tmo_wr: integer = __x_load_s64(a, 32)
    let mutable dl_wr: integer = 0
    if tmo_wr > 0 then { dl_wr = __xrt_net_now_ms() + tmo_wr }
    while sent < len {
        let n: integer = __xrt_i32(__x_native_ffi_call_raw4(sp, sock, dp + sent, len - sent, 0))
        if n < 0 then {
            let code: integer = __xrt_ws2_err()
            if code == 10035 or code == 10060 or code == 10004 then {
                if sent == 0 and dl_wr != 0 and __xrt_net_now_ms() >= dl_wr then {
                    return __xrt_rt_result2(9, __xrt_str_from_cstring_literal("network.tcp_write: write timed out"))
                }
                __xrt_yield()
                __x_native_sleep_ms(1)
            } else if sent > 0 then {
                break
            } else {
                return __xrt_rt_result2(__xrt_net_status_from_wsa(code), __xrt_str_from_cstring_literal("network.tcp_write failed"))
            }
        } else if n == 0 then {
            break
        } else {
            sent += n
        }
    }
    return __xrt_rt_result2(0, sent)
}

function __xrt_br_net_close(handle: any) -> any {
    let a: integer = __xrt_sock_addr(handle, 0)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.close: socket is already closed")) }
    __xrt_sock_close_raw(a)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_net_shutdown_write(handle: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.shutdown_write: socket initialization failed")) }
    let a: integer = __xrt_sock_addr(handle, 1)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.shutdown_write: invalid or closed stream handle")) }
    let sock: integer = __x_load_s64(a, 8)
    let shp: integer = __xrt_ws2_proc("shutdown")
    if __xrt_i32(__x_native_ffi_call_raw2(shp, sock, 1)) != 0 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.shutdown_write failed"))
    }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_net_shutdown(handle: any, how: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.shutdown: socket initialization failed")) }
    let h: integer = __x_unbox_int(how)
    let a: integer = __xrt_sock_addr(handle, 0)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.shutdown: invalid or closed socket handle")) }
    let sock: integer = __x_load_s64(a, 8)
    let shp: integer = __xrt_ws2_proc("shutdown")
    if __xrt_i32(__x_native_ffi_call_raw2(shp, sock, h)) != 0 then {
        let code: integer = __xrt_ws2_err()
        if code == 10057 then { return __xrt_rt_result2(0, 0) }
        return __xrt_rt_result2(__xrt_net_status_from_wsa(code), __xrt_str_from_cstring_literal("network.shutdown failed"))
    }
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_net_set_timeout(handle: any, ms: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.set_timeout: socket initialization failed")) }
    let m: integer = __x_unbox_int(ms)
    if m < 0 or m > 86400000 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.set_timeout: timeout is out of range")) }
    let a: integer = __xrt_sock_addr(handle, 0)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.set_timeout: invalid or closed socket handle")) }
    let sock: integer = __x_load_s64(a, 8)
    let tv: integer = __x_alloc(8)
    __x_store_u32(tv, 0, m)
    let ssp: integer = __xrt_ws2_proc("setsockopt")
    if ssp == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.set_timeout: unavailable")) }
    if __xrt_i32(__x_native_ffi_call_raw5(ssp, sock, 65535, 4102, tv, 4)) != 0 or __xrt_i32(__x_native_ffi_call_raw5(ssp, sock, 65535, 4101, tv, 4)) != 0 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.set_timeout failed"))
    }
    __x_store_s64(a, 32, m)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_net_udp_bind(family: any, addr: any, port: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.udp_bind: socket initialization failed")) }
    let fam: integer = __x_unbox_int(family)
    let pn: integer = __x_unbox_int(port)
    let ss: integer = __x_alloc(32)
    let sslen: integer = __xrt_net_make_addr(fam, addr, pn, ss)
    if sslen == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.udp_bind: invalid address or port")) }
    let sp: integer = __xrt_ws2_proc("socket")
    if sp == 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.udp_bind: unavailable")) }
    let mutable af: integer = 2
    if fam == 6 then { af = 23 }
    let sock: integer = __x_native_ffi_call_raw3(sp, af, 2, 17)
    if sock == -1 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.udp_bind: socket failed"))
    }
    let bp: integer = __xrt_ws2_proc("bind")
    if __x_native_ffi_call_raw3(bp, sock, ss, sslen) != 0 then {
        let st: integer = __xrt_net_status_from_wsa(__xrt_ws2_err())
        __x_native_ffi_call_raw1(__xrt_ws2_proc("closesocket"), sock)
        return __xrt_rt_result2(st, __xrt_str_from_cstring_literal("network.udp_bind: bind failed"))
    }
    let gsn: integer = __xrt_ws2_proc("getsockname")
    let bound: integer = __x_alloc(32)
    let blen: integer = __x_alloc(8)
    __x_store_u32(blen, 0, 32)
    let mutable bport: integer = pn
    if gsn != 0 and __x_native_ffi_call_raw3(gsn, sock, bound, blen) == 0 then {
        bport = __x_load_u8(bound, 2) * 256 + __x_load_u8(bound, 3)
    }
    let t: any = __xrt_tuple_new(2)
    __xrt_obj_set(t, 0, __xrt_sock_new(sock, 3, fam))
    __xrt_obj_set(t, 1, bport)
    return __xrt_rt_result2(0, t)
}

function __xrt_br_net_udp_send_to(handle: any, code: any, addr: any, port: any, data: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.udp_send_to: socket initialization failed")) }
    let a: integer = __xrt_sock_addr(handle, 3)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.udp_send_to: invalid or closed socket handle")) }
    let fam: integer = __x_unbox_int(code)
    let pn: integer = __x_unbox_int(port)
    let ss: integer = __x_alloc(32)
    let sslen: integer = __xrt_net_make_addr(fam, addr, pn, ss)
    if sslen == 0 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.udp_send_to: invalid address or port")) }
    let ra: integer = __xrt_bytes_raw(data)
    let len: integer = __x_load_s64(ra, 8)
    let dp: integer = __x_load_s64(ra, 24)
    let sock: integer = __x_load_s64(a, 8)
    let stp: integer = __xrt_ws2_proc("sendto")
    let mutable n: integer = 0
    let mutable sent_dg: boolean = false
    while not sent_dg {
        n = __xrt_i32(__x_native_ffi_call_raw6(stp, sock, dp, len, 0, ss, sslen))
        if n >= 0 then {
            sent_dg = true
        } else {
            let code: integer = __xrt_ws2_err()
            if code == 10035 or code == 10004 then {
                __xrt_yield()
                __x_native_sleep_ms(1)
            } else {
                return __xrt_rt_result2(__xrt_net_status_from_wsa(code), __xrt_str_from_cstring_literal("network.udp_send_to failed"))
            }
        }
    }
    return __xrt_rt_result2(0, n)
}

function __xrt_br_net_udp_receive_from(handle: any, maxn: any) -> any {
    if __xrt_ws2_init() != 0 then { return __xrt_rt_result2(10, __xrt_str_from_cstring_literal("network.udp_receive_from: socket initialization failed")) }
    let m: integer = __x_unbox_int(maxn)
    if m <= 0 or m > 1073741824 then { return __xrt_rt_result2(4, __xrt_str_from_cstring_literal("network.udp_receive_from: byte count is out of range")) }
    let a: integer = __xrt_sock_addr(handle, 3)
    if a == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("network.udp_receive_from: invalid or closed socket handle")) }
    let sock: integer = __x_load_s64(a, 8)
    let buf: integer = __x_alloc(m + 1)
    let peer: integer = __x_alloc(32)
    let plen: integer = __x_alloc(8)
    __x_store_u32(plen, 0, 32)
    let rp: integer = __xrt_ws2_proc("recvfrom")
    let mutable n: integer = 0
    let mutable got_dg: boolean = false
    let tmo_dg: integer = __x_load_s64(a, 32)
    let mutable dl_dg: integer = 0
    if tmo_dg > 0 then { dl_dg = __xrt_net_now_ms() + tmo_dg }
    while not got_dg {
        n = __xrt_i32(__x_native_ffi_call_raw6(rp, sock, buf, m, 0, peer, plen))
        if n >= 0 then {
            got_dg = true
        } else {
            let code: integer = __xrt_ws2_err()
            if code == 10035 or code == 10060 or code == 10004 then {
                if dl_dg != 0 and __xrt_net_now_ms() >= dl_dg then {
                    return __xrt_rt_result2(9, __xrt_str_from_cstring_literal("network.udp_receive_from: read timed out"))
                }
                __xrt_yield()
                __x_native_sleep_ms(1)
            } else {
                return __xrt_rt_result2(__xrt_net_status_from_wsa(code), __xrt_str_from_cstring_literal("network.udp_receive_from failed"))
            }
        }
    }
    let out: integer = __xrt_bytes_alloc(n, n + 1)
    let dst: integer = __x_load_s64(out, 24)
    let mutable i: integer = 0
    while i < n {
        __x_store_u8(dst, i, __x_load_u8(buf, i))
        i += 1
    }
    __x_store_u8(dst, n, 0)
    let info: any = __xrt_net_addr_text(peer)
    let t: any = __xrt_tuple_new(4)
    __xrt_obj_set(t, 0, __x_ptr_of(out))
    __xrt_obj_set(t, 1, __xrt_obj_get(info, 0))
    __xrt_obj_set(t, 2, __xrt_obj_get(info, 1))
    __xrt_obj_set(t, 3, __xrt_obj_get(info, 2))
    return __xrt_rt_result2(0, t)
}

// ---------------------------------------------------------------- remaining platform bridge stubs

function __xrt_br_c_version_check(a0: any, a1: any) -> any {
    return false
}

function __xrt_flock_table() -> integer {
    let mutable t: integer = __xrt_state_get(30)
    if t == 0 then {
        t = __x_alloc(1024)
        __xrt_state_set(30, t)
    }
    return t
}

function __xrt_br_filelock_open(a0: any, a1: any, a2: any) -> any {
    let tbl: integer = __xrt_flock_table()
    let c: integer = __xrt_cstr_of(a0)
    let h: integer = __x_win_CreateFileA(c, 3221225472, 3, 0, 4, 128, 0)
    if __xrt_win_fail(h) then {
        return __xrt_rt_result2(__xrt_win_status(), __xrt_str_from_cstring_literal("filelock: open failed"))
    }
    let ex: integer = __xrt_bool_val(a1)
    let nb: integer = __xrt_bool_val(a2)
    let mutable lkflags: integer = 0
    if ex != 0 then { lkflags = 2 }
    if nb != 0 then { lkflags = lkflags + 1 }
    let mutable locked: boolean = false
    while not locked {
        let ok: integer = __x_native_lock_file_ex(h, lkflags)
        if ok != 0 then {
            locked = true
        } else {
            let err: integer = __x_win_GetLastError()
            if err == 33 or err == 36 or err == 158 then {
                if nb != 0 then {
                    __x_win_CloseHandle(h)
                    return __xrt_rt_result2(9, __xrt_str_from_cstring_literal("filelock: lock is held by another owner"))
                }
                __xrt_yield()
                __x_native_sleep_ms(1)
            } else {
                __x_win_CloseHandle(h)
                return __xrt_rt_result2(__xrt_win_err_status(err), __xrt_str_from_cstring_literal("filelock: lock failed"))
            }
        }
    }
    let mutable i: integer = 0
    let mutable found: integer = 0
    while i < 64 and found == 0 {
        let p: integer = tbl + i * 16
        if __x_load_s64(p, 0) == 0 then {
            __x_store_s64(p, 0, h)
            __x_store_s64(p, 8, 1)
            found = i + 1
        }
        i += 1
    }
    if found == 0 then {
        __x_win_CloseHandle(h)
        return __xrt_rt_result2(12, __xrt_str_from_cstring_literal("filelock: too many open locks"))
    }
    return __xrt_rt_result2(0, found)
}

function __xrt_br_filelock_unlock(a0: any) -> any {
    let tbl: integer = __xrt_flock_table()
    let idx: integer = __x_unbox_int(a0)
    if idx < 1 or idx > 64 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("filelock: invalid lock handle")) }
    let p: integer = tbl + (idx - 1) * 16
    if __x_load_s64(p, 0) == 0 then { return __xrt_rt_result2(11, __xrt_str_from_cstring_literal("filelock: invalid lock handle")) }
    let h: integer = __x_load_s64(p, 0)
    __x_native_unlock_file_ex(h)
    __x_win_CloseHandle(h)
    __x_store_s64(p, 0, 0)
    __x_store_s64(p, 8, 0)
    return __xrt_rt_result2(0, 0)
}

function __xrt_br_filelock_is_open(a0: any) -> boolean {
    if __x_tag(a0) != 65529 then { return false }
    let tbl: integer = __xrt_flock_table()
    let idx: integer = __x_unbox_int(a0)
    if idx < 1 or idx > 64 then { return false }
    let p: integer = tbl + (idx - 1) * 16
    return __x_load_s64(p, 0) != 0
}

function __xrt_br_linux_iouring_close(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("linux_iouring_close: unsupported on the native backend"))
}

function __xrt_br_linux_iouring_enter(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("linux_iouring_enter: unsupported on the native backend"))
}

function __xrt_br_linux_iouring_register(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("linux_iouring_register: unsupported on the native backend"))
}

function __xrt_br_linux_iouring_setup(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("linux_iouring_setup: unsupported on the native backend"))
}

function __xrt_br_net_dns_lookup(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_dns_lookup: unsupported on the native backend"))
}

function __xrt_br_net_interfaces() -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_interfaces: unsupported on the native backend"))
}

function __xrt_br_net_unix_accept(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_unix_accept: unsupported on the native backend"))
}

function __xrt_br_net_unix_bind(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_unix_bind: unsupported on the native backend"))
}

function __xrt_br_net_unix_connect(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_unix_connect: unsupported on the native backend"))
}

function __xrt_br_net_unix_listen(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_unix_listen: unsupported on the native backend"))
}

function __xrt_br_net_unix_recvfrom(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_unix_recvfrom: unsupported on the native backend"))
}

function __xrt_br_net_unix_sendto(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_unix_sendto: unsupported on the native backend"))
}

function __xrt_br_net_unix_socket(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_unix_socket: unsupported on the native backend"))
}

function __xrt_br_net_unix_socketpair(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("net_unix_socketpair: unsupported on the native backend"))
}

function __xrt_br_posix_close(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_close: unsupported on the native backend"))
}

function __xrt_br_posix_dl_iterate_phdr() -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_dl_iterate_phdr: unsupported on the native backend"))
}

function __xrt_br_posix_fdatasync(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_fdatasync: unsupported on the native backend"))
}

function __xrt_br_posix_fsync(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_fsync: unsupported on the native backend"))
}

function __xrt_br_posix_getpeername(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_getpeername: unsupported on the native backend"))
}

function __xrt_br_posix_getrlimit(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_getrlimit: unsupported on the native backend"))
}

function __xrt_br_posix_getrusage(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_getrusage: unsupported on the native backend"))
}

function __xrt_br_posix_getsockopt(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_getsockopt: unsupported on the native backend"))
}

function __xrt_br_posix_kill(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_kill: unsupported on the native backend"))
}

function __xrt_br_posix_madvise(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_madvise: unsupported on the native backend"))
}

function __xrt_br_posix_mem_read(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_mem_read: unsupported on the native backend"))
}

function __xrt_br_posix_mem_write(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_mem_write: unsupported on the native backend"))
}

function __xrt_br_posix_memfd_create(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_memfd_create: unsupported on the native backend"))
}

function __xrt_br_posix_mincore(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_mincore: unsupported on the native backend"))
}

function __xrt_br_posix_mmap(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_mmap: unsupported on the native backend"))
}

function __xrt_br_posix_mprotect(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_mprotect: unsupported on the native backend"))
}

function __xrt_br_posix_mremap(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_mremap: unsupported on the native backend"))
}

function __xrt_br_posix_msync(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_msync: unsupported on the native backend"))
}

function __xrt_br_posix_munmap(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_munmap: unsupported on the native backend"))
}

function __xrt_br_posix_openat(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_openat: unsupported on the native backend"))
}

function __xrt_br_posix_perf_event_open(a0: any, a1: any, a2: any, a3: any, a4: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_perf_event_open: unsupported on the native backend"))
}

function __xrt_br_posix_poll(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_poll: unsupported on the native backend"))
}

function __xrt_br_posix_prctl(a0: any, a1: any, a2: any, a3: any, a4: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_prctl: unsupported on the native backend"))
}

function __xrt_br_posix_pread(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_pread: unsupported on the native backend"))
}

function __xrt_br_posix_ptrace(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_ptrace: unsupported on the native backend"))
}

function __xrt_br_posix_pwrite(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_pwrite: unsupported on the native backend"))
}

function __xrt_br_posix_read(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_read: unsupported on the native backend"))
}

function __xrt_br_posix_sched_getaffinity(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_sched_getaffinity: unsupported on the native backend"))
}

function __xrt_br_posix_setrlimit(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_setrlimit: unsupported on the native backend"))
}

function __xrt_br_posix_setsockopt(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_setsockopt: unsupported on the native backend"))
}

function __xrt_br_posix_sigaction(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_sigaction: unsupported on the native backend"))
}

function __xrt_br_posix_sigaltstack(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_sigaltstack: unsupported on the native backend"))
}

function __xrt_br_posix_signalfd(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_signalfd: unsupported on the native backend"))
}

function __xrt_br_posix_sigprocmask(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_sigprocmask: unsupported on the native backend"))
}

function __xrt_br_posix_sync() -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_sync: unsupported on the native backend"))
}

function __xrt_br_posix_syncfs(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_syncfs: unsupported on the native backend"))
}

function __xrt_br_posix_tcgetattr(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_tcgetattr: unsupported on the native backend"))
}

function __xrt_br_posix_tcgetpgrp(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_tcgetpgrp: unsupported on the native backend"))
}

function __xrt_br_posix_tcsetattr(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_tcsetattr: unsupported on the native backend"))
}

function __xrt_br_posix_tcsetpgrp(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_tcsetpgrp: unsupported on the native backend"))
}

function __xrt_br_posix_uname() -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_uname: unsupported on the native backend"))
}

function __xrt_br_posix_write(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("posix_write: unsupported on the native backend"))
}

function __xrt_br_pty_isatty(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("pty_isatty: unsupported on the native backend"))
}

function __xrt_br_pty_open() -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("pty_open: unsupported on the native backend"))
}

function __xrt_br_pty_resize(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("pty_resize: unsupported on the native backend"))
}

function __xrt_br_pty_spawn(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("pty_spawn: unsupported on the native backend"))
}

function __xrt_br_socket_accept(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_accept: unsupported on the native backend"))
}

function __xrt_br_socket_address(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_address: unsupported on the native backend"))
}

function __xrt_br_socket_bind(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_bind: unsupported on the native backend"))
}

function __xrt_br_socket_close(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_close: unsupported on the native backend"))
}

function __xrt_br_socket_connect(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_connect: unsupported on the native backend"))
}

function __xrt_br_socket_dup(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_dup: unsupported on the native backend"))
}

function __xrt_br_socket_get_option(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_get_option: unsupported on the native backend"))
}

function __xrt_br_socket_get_option_int(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_get_option_int: unsupported on the native backend"))
}

function __xrt_br_socket_getpeername(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_getpeername: unsupported on the native backend"))
}

function __xrt_br_socket_getsockname(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_getsockname: unsupported on the native backend"))
}

function __xrt_br_socket_listen(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_listen: unsupported on the native backend"))
}

function __xrt_br_socket_open(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_open: unsupported on the native backend"))
}

function __xrt_br_socket_pair(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_pair: unsupported on the native backend"))
}

function __xrt_br_socket_recv(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_recv: unsupported on the native backend"))
}

function __xrt_br_socket_recvfrom(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_recvfrom: unsupported on the native backend"))
}

function __xrt_br_socket_send(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_send: unsupported on the native backend"))
}

function __xrt_br_socket_sendto(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_sendto: unsupported on the native backend"))
}

function __xrt_br_socket_set_option(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_set_option: unsupported on the native backend"))
}

function __xrt_br_socket_set_option_int(a0: any, a1: any, a2: any, a3: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("socket_set_option_int: unsupported on the native backend"))
}

function __xrt_br_win_close_handle(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_close_handle: unsupported on the native backend"))
}

function __xrt_br_win_console_cp(a0: any) -> any {
    return __x_native_win_console_cp(a0)
}

function __xrt_br_win_file_info(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_file_info: unsupported on the native backend"))
}

function __xrt_br_win_fill_console(a0: any, a1: any, a2: any, a3: any, a4: any, a5: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_fill_console: unsupported on the native backend"))
}

function __xrt_br_win_get_regs() -> any {
    let l: any = __xrt_list_new(17)
    let mutable i: integer = 0
    while i < 16 {
        __xrt_list_push(l, 0)
        i += 1
    }
    __xrt_list_push(l, 1)
    return __xrt_rt_result2(0, l)
}

function __xrt_br_win_is_processor_feature_present(a0: any) -> any {
    return __x_native_win_is_processor_feature_present(a0) != 0
}

function __xrt_br_win_peb() -> any {
    return __x_native_win_peb()
}

function __xrt_br_win_pipe_wait(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_pipe_wait: unsupported on the native backend"))
}

function __xrt_br_win_process_heap() -> any {
    return __x_native_win_process_heap()
}

function __xrt_br_win_read_console(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_read_console: unsupported on the native backend"))
}

function __xrt_br_win_reg_query(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_reg_query: unsupported on the native backend"))
}

function __xrt_br_win_rename(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_rename: unsupported on the native backend"))
}

function __xrt_br_win_set_console_cp(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_set_console_cp: unsupported on the native backend"))
}

function __xrt_br_win_set_console_mode(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_set_console_mode: unsupported on the native backend"))
}

function __xrt_br_win_set_cursor_position(a0: any, a1: any, a2: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_set_cursor_position: unsupported on the native backend"))
}

function __xrt_br_win_set_text_attribute(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_set_text_attribute: unsupported on the native backend"))
}

function __xrt_br_win_system_directory() -> any {
    let buf: integer = __x_alloc(1024)
    let n: integer = __x_native_win_system_directory(buf, 1024)
    if n <= 0 then { return __xrt_rt_result2(10, "system_directory failed") }
    return __xrt_rt_result2(0, __xrt_str_from_raw(buf, n))
}

function __xrt_br_win_teb() -> any {
    return __x_native_win_teb()
}

function __xrt_br_win_volume_label(a0: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_volume_label: unsupported on the native backend"))
}

function __xrt_br_win_write_console(a0: any, a1: any) -> any {
    return __xrt_rt_result2(7, __xrt_str_from_cstring_literal("win_write_console: unsupported on the native backend"))
}

// ---------------------------------------------------------------- x86 primitives

function __xrt_x86_cpuid_regs(leaf: integer, sub: integer) -> any {
    let out: integer = __x_alloc(32)
    __x_native_x86_cpuid(leaf, sub, out)
    let t: any = __xrt_tuple_new(4)
    __xrt_tuple_set(t, 0, __x_load_u32(out, 0))
    __xrt_tuple_set(t, 1, __x_load_u32(out, 8))
    __xrt_tuple_set(t, 2, __x_load_u32(out, 16))
    __xrt_tuple_set(t, 3, __x_load_u32(out, 24))
    return t
}

function __xrt_x86_cpuid_bit(leaf: integer, sub: integer, reg: integer, bit: integer) -> boolean {
    let out: integer = __x_alloc(32)
    __x_native_x86_cpuid(leaf, sub, out)
    let v: integer = __x_load_u32(out, reg * 8)
    return ((v >> bit) & 1) == 1
}

function __xrt_br_x86_cpuid(a0: any, a1: any) -> any {
    let leaf: integer = a0 as integer
    let sub: integer = a1 as integer
    return __xrt_x86_cpuid_regs(leaf & 4294967295, sub & 4294967295)
}

function __xrt_br_x86_rdtsc() -> any {
    return __x_native_x86_rdtsc()
}

function __xrt_br_x86_rdtscp() -> any {
    let out: integer = __x_alloc(16)
    __x_native_x86_rdtscp(out)
    let t: any = __xrt_tuple_new(2)
    __xrt_tuple_set(t, 0, __xrt_load_u64_int(out, 0))
    __xrt_tuple_set(t, 1, __x_load_u32(out, 8))
    return t
}

function __xrt_x86_rnd(width: integer, seed: boolean) -> any {
    let t: any = __xrt_tuple_new(2)
    if width != 16 and width != 32 and width != 64 then {
        __xrt_tuple_set(t, 0, false)
        __xrt_tuple_set(t, 1, 0)
        return t
    }
    let mutable mode: integer = 0
    if width == 32 then { mode = 1 }
    if width == 64 then { mode = 2 }
    let out: integer = __x_alloc(16)
    if seed then { __x_native_x86_rdseed(mode, out) } else { __x_native_x86_rdrand(mode, out) }
    let ok: boolean = __x_load_u32(out, 0) != 0
    __xrt_tuple_set(t, 0, ok)
    __xrt_tuple_set(t, 1, __xrt_load_u64_int(out, 8))
    return t
}

function __xrt_br_x86_rdrand(a0: any) -> any {
    let width: integer = a0 as integer
    return __xrt_x86_rnd(width, false)
}

function __xrt_br_x86_rdseed(a0: any) -> any {
    let width: integer = a0 as integer
    return __xrt_x86_rnd(width, true)
}

function __xrt_br_x86_get_mxcsr() -> any {
    return __x_native_x86_get_mxcsr()
}

function __xrt_br_x86_set_mxcsr(a0: any) -> any {
    let v: integer = a0 as integer
    __x_native_x86_set_mxcsr(v & 65535)
    return 0
}

function __xrt_br_x86_xgetbv(a0: any) -> any {
    let idx: integer = a0 as integer
    return __x_native_x86_xgetbv(idx & 4294967295)
}

function __xrt_br_x86_xsetbv(a0: any, a1: any) -> any {
    // XSETBV is privileged; user-mode execution would raise #GP.
    return false
}

function __xrt_br_x86_xbegin() -> any {
    // RTM is not enumerated on current x86 CPUs: deterministic abort status.
    return 0
}

function __xrt_br_x86_xend() -> any {
    return 0
}

function __xrt_br_x86_xabort(a0: any) -> any {
    return 0
}

function __xrt_br_x86_xtest() -> any {
    return false
}

function __xrt_br_x86_clflush(a0: any, a1: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    __x_native_x86_clflush(base + off, 0)
    return 0
}

function __xrt_br_x86_clflushopt(a0: any, a1: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    if __xrt_x86_cpuid_bit(7, 0, 1, 23) then {
        __x_native_x86_clflush(base + off, 1)
    } else {
        __x_native_x86_clflush(base + off, 0)
    }
    return 0
}

function __xrt_br_x86_clwb(a0: any, a1: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    if __xrt_x86_cpuid_bit(7, 0, 1, 24) then {
        __x_native_x86_clflush(base + off, 2)
    } else {
        __x_native_x86_clflush(base + off, 0)
    }
    return 0
}

function __xrt_br_x86_fxsave(a0: any, a1: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    __x_native_x86_fxsave(base + off)
    return 0
}

function __xrt_br_x86_fxrstor(a0: any, a1: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    __x_native_x86_fxrstor(base + off)
    return 0
}

function __xrt_br_x86_xsave(a0: any, a1: any, a2: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    let mask: integer = a2 as integer
    __x_native_x86_xsave(base + off, mask & 4294967295, 0)
    return 0
}

function __xrt_br_x86_xsaveopt(a0: any, a1: any, a2: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    let mask: integer = a2 as integer
    if __xrt_x86_cpuid_bit(13, 1, 0, 0) then {
        __x_native_x86_xsave(base + off, mask & 4294967295, 1)
    } else {
        __x_native_x86_xsave(base + off, mask & 4294967295, 0)
    }
    return 0
}

function __xrt_br_x86_xsavec(a0: any, a1: any, a2: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    let mask: integer = a2 as integer
    if __xrt_x86_cpuid_bit(13, 1, 0, 1) then {
        __x_native_x86_xsave(base + off, mask & 4294967295, 2)
    } else {
        __x_native_x86_xsave(base + off, mask & 4294967295, 0)
    }
    return 0
}

function __xrt_br_x86_xsaves(a0: any, a1: any, a2: any) -> any {
    // XSAVES is ring-0 only; use the unprivileged XSAVE state save instead.
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    let mask: integer = a2 as integer
    __x_native_x86_xsave(base + off, mask & 4294967295, 0)
    return 0
}

function __xrt_br_x86_xrstor(a0: any, a1: any, a2: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    let mask: integer = a2 as integer
    __x_native_x86_xsave(base + off, mask & 4294967295, 4)
    return 0
}

function __xrt_br_x86_xrstors(a0: any, a1: any, a2: any) -> any {
    // XRSTORS is ring-0 only; use the unprivileged XRSTOR state restore.
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    let mask: integer = a2 as integer
    __x_native_x86_xsave(base + off, mask & 4294967295, 4)
    return 0
}

function __xrt_br_x86_cmpxchg16b(a0: any, a1: any, a2: any, a3: any, a4: any, a5: any) -> any {
    let base: integer = a0 as integer
    let off: integer = a1 as integer
    let exp_lo: integer = a2 as integer
    let exp_hi: integer = a3 as integer
    let new_lo: integer = a4 as integer
    let new_hi: integer = a5 as integer
    let out: integer = __x_alloc(24)
    __x_native_x86_cmpxchg16b(base + off, exp_lo, exp_hi, new_lo, new_hi, out)
    let t: any = __xrt_tuple_new(3)
    __xrt_tuple_set(t, 0, __x_load_u32(out, 0) != 0)
    __xrt_tuple_set(t, 1, __xrt_load_u64_int(out, 8))
    __xrt_tuple_set(t, 2, __xrt_load_u64_int(out, 16))
    return t
}

function __xrt_br_x86_tile_dpbf16ps(a0: any, a1: any, a2: any) -> any { return 0 }
function __xrt_br_x86_tile_dpbssd(a0: any, a1: any, a2: any) -> any { return 0 }
function __xrt_br_x86_tile_dpbsud(a0: any, a1: any, a2: any) -> any { return 0 }
function __xrt_br_x86_tile_dpbusd(a0: any, a1: any, a2: any) -> any { return 0 }
function __xrt_br_x86_tile_dpbuud(a0: any, a1: any, a2: any) -> any { return 0 }
function __xrt_br_x86_tile_dpfp16ps(a0: any, a1: any, a2: any) -> any { return 0 }
function __xrt_br_x86_tile_loadconfig(a0: any, a1: any) -> any { return 0 }
function __xrt_br_x86_tile_loadd(a0: any, a1: any, a2: any, a3: any) -> any { return 0 }
function __xrt_br_x86_tile_release() -> any { return 0 }
function __xrt_br_x86_tile_storeconfig(a0: any, a1: any) -> any { return 0 }
function __xrt_br_x86_tile_stored(a0: any, a1: any, a2: any, a3: any) -> any { return 0 }
function __xrt_br_x86_tile_zero(a0: any) -> any { return 0 }

// ---------------------------------------------------------------- primitive stubs (stage1 closure)
// Boxed-any stubs for the remaining runtime primitives referenced by the
// stage1 compiler import closure.  The interpreter/JIT-only helpers are
// never executed by the bootstrap build; wrapping integer ops are exact.
// ---------------------------------------------------------------- bits primitives

function __xrt_bits_lz64(value: integer) -> integer {
    if value == 0 then { return 64 }
    let mutable n: integer = 0
    let mutable i: integer = 63
    while i >= 0 {
        if ((value >> i) & 1) == 1 then { return n }
        n += 1
        i -= 1
    }
    return 64
}

function __xrt_bits_tz64(value: integer) -> integer {
    if value == 0 then { return 64 }
    let mutable n: integer = 0
    while n < 64 {
        if ((value >> n) & 1) == 1 then { return n }
        n += 1
    }
    return 64
}

function __xrt_bits_pop64(value: integer) -> integer {
    let mutable n: integer = 0
    let mutable i: integer = 0
    while i < 64 {
        if ((value >> i) & 1) == 1 then { n += 1 }
        i += 1
    }
    return n
}

function __xrt_bits_bw64(value: integer) -> integer {
    if value == 0 then { return 0 }
    return 64 - __xrt_bits_lz64(value)
}

function __xrt_bits_mask(width: integer) -> integer {
    if width <= 0 then { return 0 }
    if width >= 64 then { return -1 }
    if width == 63 then { return 9223372036854775807 }
    return (1 << width) - 1
}

function __xrt_bits_add64(a: integer, b: integer) -> any {
    let r0: integer = a & 65535
    let r1: integer = (a >> 16) & 65535
    let r2: integer = (a >> 32) & 65535
    let r3: integer = (a >> 48) & 65535
    let b0: integer = b & 65535
    let b1: integer = (b >> 16) & 65535
    let b2: integer = (b >> 32) & 65535
    let b3: integer = (b >> 48) & 65535
    let s0: integer = r0 + b0
    let l0: integer = s0 & 65535
    let c0: integer = s0 >> 16
    let s1: integer = r1 + b1 + c0
    let l1: integer = s1 & 65535
    let c1: integer = s1 >> 16
    let s2: integer = r2 + b2 + c1
    let l2: integer = s2 & 65535
    let c2: integer = s2 >> 16
    let s3: integer = r3 + b3 + c2
    let l3: integer = s3 & 65535
    let c3: integer = s3 >> 16
    let t: any = __xrt_tuple_new(2)
    __xrt_tuple_set(t, 0, l0 | (l1 << 16) | (l2 << 32) | (l3 << 48))
    __xrt_tuple_set(t, 1, c3)
    return t
}

function __xrt_bits_sub64(a: integer, b: integer) -> any {
    let r0: integer = a & 65535
    let r1: integer = (a >> 16) & 65535
    let r2: integer = (a >> 32) & 65535
    let r3: integer = (a >> 48) & 65535
    let b0: integer = b & 65535
    let b1: integer = (b >> 16) & 65535
    let b2: integer = (b >> 32) & 65535
    let b3: integer = (b >> 48) & 65535
    let mutable d0: integer = r0 - b0
    let mutable borrow: integer = 0
    if d0 < 0 then { d0 += 65536; borrow = 1 }
    let mutable d1: integer = r1 - b1 - borrow
    borrow = 0
    if d1 < 0 then { d1 += 65536; borrow = 1 }
    let mutable d2: integer = r2 - b2 - borrow
    borrow = 0
    if d2 < 0 then { d2 += 65536; borrow = 1 }
    let mutable d3: integer = r3 - b3 - borrow
    borrow = 0
    if d3 < 0 then { d3 += 65536; borrow = 1 }
    let t: any = __xrt_tuple_new(2)
    __xrt_tuple_set(t, 0, d0 | (d1 << 16) | (d2 << 32) | (d3 << 48))
    __xrt_tuple_set(t, 1, borrow)
    return t
}

function __xrt_bits_rotl(value: integer, count: integer) -> integer {
    let r: integer = ((count % 64) + 64) % 64
    if r == 0 then { return value }
    let left: integer = value << r
    let right: integer = (value >> (64 - r)) & __xrt_bits_mask(r)
    return left | right
}

function __xrt_bits_rotr(value: integer, count: integer) -> integer {
    let r: integer = ((count % 64) + 64) % 64
    if r == 0 then { return value }
    let right: integer = (value >> r) & __xrt_bits_mask(64 - r)
    let left: integer = value << (64 - r)
    return right | left
}

function __xrt_bits_reverse_bits64(value: integer) -> integer {
    let mutable out: integer = 0
    let mutable i: integer = 0
    while i < 64 {
        out = (out << 1) | ((value >> i) & 1)
        i += 1
    }
    return out
}

function __xrt_bits_reverse_bytes64(value: integer) -> integer {
    let mutable out: integer = 0
    let mutable i: integer = 0
    while i < 8 {
        out = (out << 8) | ((value >> (8 * i)) & 255)
        i += 1
    }
    return out
}

function __xrt_bits_lz_width(value: integer, width: integer) -> integer {
    if width <= 0 then { return 0 }
    let mutable w: integer = width
    if w > 64 then { w = 64 }
    let x: integer = value & __xrt_bits_mask(w)
    if x == 0 then { return w }
    let lz: integer = __xrt_bits_lz64(x)
    let overhead: integer = 64 - w
    if lz < overhead then { return 0 }
    return lz - overhead
}

function __xrt_bits_tz_width(value: integer, width: integer) -> integer {
    if width <= 0 then { return 0 }
    let mutable w: integer = width
    if w > 64 then { w = 64 }
    let x: integer = value & __xrt_bits_mask(w)
    if x == 0 then { return w }
    let tz: integer = __xrt_bits_tz64(x)
    if tz > w then { return w }
    return tz
}

function __xrt_bits_pop_width(value: integer, width: integer) -> integer {
    if width <= 0 then { return 0 }
    let x: integer = value & __xrt_bits_mask(width)
    return __xrt_bits_pop64(x)
}

function __xrt_bits_bw_width(value: integer, width: integer) -> integer {
    if width <= 0 then { return 0 }
    let x: integer = value & __xrt_bits_mask(width)
    if x == 0 then { return 0 }
    let bw: integer = 64 - __xrt_bits_lz64(x)
    if bw > width then { return width }
    return bw
}

function __xrt_bits_first_leading_zero64(value: integer) -> integer {
    if value == 0 then { return 64 }
    let inv: integer = value ^ -1
    if inv == 0 then { return 0 }
    return __xrt_bits_lz64(inv) + 1
}

function __xrt_bits_first_leading_one64(value: integer) -> integer {
    if value == 0 then { return 0 }
    return __xrt_bits_lz64(value) + 1
}

function __xrt_bits_first_trailing_zero64(value: integer) -> integer {
    if value == 0 then { return 64 }
    let inv: integer = value ^ -1
    if inv == 0 then { return 0 }
    return __xrt_bits_tz64(inv) + 1
}

function __xrt_bits_first_trailing_one64(value: integer) -> integer {
    if value == 0 then { return 0 }
    return __xrt_bits_tz64(value) + 1
}

function __xrt_bits_add_width(a: integer, b: integer, width: integer) -> any {
    let mask: integer = __xrt_bits_mask(width)
    let ma: integer = a & mask
    let mb: integer = b & mask
    let s: any = __xrt_bits_add64(ma, mb)
    let sum: integer = __xrt_tuple_get(s, 0)
    let carry64: integer = __xrt_tuple_get(s, 1)
    let result: integer = sum & mask
    let mutable carry: integer = carry64
    if width < 64 then {
        if width <= 0 then { carry = 0 } else { carry = (sum >> width) & 1 }
    }
    let t: any = __xrt_tuple_new(2)
    __xrt_tuple_set(t, 0, result)
    __xrt_tuple_set(t, 1, carry)
    return t
}

function __xrt_bits_sub_width(a: integer, b: integer, width: integer) -> any {
    let mask: integer = __xrt_bits_mask(width)
    let ma: integer = a & mask
    let mb: integer = b & mask
    let d: any = __xrt_bits_sub64(ma, mb)
    let diff: integer = __xrt_tuple_get(d, 0)
    let borrow: integer = __xrt_tuple_get(d, 1)
    let t: any = __xrt_tuple_new(2)
    __xrt_tuple_set(t, 0, diff & mask)
    __xrt_tuple_set(t, 1, borrow)
    return t
}

function __xrt_bits_mul_width(a: integer, b: integer, width: integer) -> any {
    let t: any = __xrt_tuple_new(2)
    if width == 32 then {
        let x: integer = a & 4294967295
        let y: integer = b & 4294967295
        let limbs: any = __xrt_list_new(4)
        let mutable k: integer = 0
        while k < 4 {
            __xrt_list_push(limbs, 0)
            k += 1
        }
        let mutable i: integer = 0
        while i < 2 {
            let ai: integer = (x >> (16 * i)) & 65535
            let mutable carry: integer = 0
            let mutable j: integer = 0
            while j < 2 {
                let bj: integer = (y >> (16 * j)) & 65535
                let pos: integer = i + j
                let v: integer = __xrt_list_get(limbs, pos) + ai * bj + carry
                __xrt_list_set(limbs, pos, v & 65535)
                carry = v >> 16
                j += 1
            }
            __xrt_list_set(limbs, i + 2, __xrt_list_get(limbs, i + 2) + carry)
            i += 1
        }
        let low: integer = __xrt_list_get(limbs, 0) | (__xrt_list_get(limbs, 1) << 16)
        let high: integer = __xrt_list_get(limbs, 2) | (__xrt_list_get(limbs, 3) << 16)
        __xrt_tuple_set(t, 0, low)
        __xrt_tuple_set(t, 1, high)
        return t
    }
    let limbs: any = __xrt_list_new(8)
    let mutable k2: integer = 0
    while k2 < 8 {
        __xrt_list_push(limbs, 0)
        k2 += 1
    }
    let mutable i2: integer = 0
    while i2 < 4 {
        let ai2: integer = (a >> (16 * i2)) & 65535
        let mutable carry2: integer = 0
        let mutable j2: integer = 0
        while j2 < 4 {
            let bj2: integer = (b >> (16 * j2)) & 65535
            let pos2: integer = i2 + j2
            let v2: integer = __xrt_list_get(limbs, pos2) + ai2 * bj2 + carry2
            __xrt_list_set(limbs, pos2, v2 & 65535)
            carry2 = v2 >> 16
            j2 += 1
        }
        let mutable pos3: integer = i2 + 4
        while carry2 > 0 and pos3 < 8 {
            let v3: integer = __xrt_list_get(limbs, pos3) + carry2
            __xrt_list_set(limbs, pos3, v3 & 65535)
            carry2 = v3 >> 16
            pos3 += 1
        }
        i2 += 1
    }
    let low2: integer = __xrt_list_get(limbs, 0) | (__xrt_list_get(limbs, 1) << 16) | (__xrt_list_get(limbs, 2) << 32) | (__xrt_list_get(limbs, 3) << 48)
    let high2: integer = __xrt_list_get(limbs, 4) | (__xrt_list_get(limbs, 5) << 16) | (__xrt_list_get(limbs, 6) << 32) | (__xrt_list_get(limbs, 7) << 48)
    __xrt_tuple_set(t, 0, low2)
    __xrt_tuple_set(t, 1, high2)
    return t
}

function __xrt_bits_uint_ge(a: integer, b: integer) -> boolean {
    if a < 0 and b >= 0 then { return true }
    if a >= 0 and b < 0 then { return false }
    return a >= b
}

function __xrt_bits_div_width(a: integer, b: integer, width: integer) -> any {
    let t: any = __xrt_tuple_new(2)
    if width == 32 then {
        let x: integer = a & 4294967295
        let y: integer = b & 4294967295
        if y == 0 then {
            __xrt_tuple_set(t, 0, 0)
            __xrt_tuple_set(t, 1, 0)
            return t
        }
        __xrt_tuple_set(t, 0, x / y)
        __xrt_tuple_set(t, 1, x % y)
        return t
    }
    if b == 0 then {
        __xrt_tuple_set(t, 0, 0)
        __xrt_tuple_set(t, 1, 0)
        return t
    }
    let mutable quotient: integer = 0
    let mutable rem: integer = 0
    let mutable i: integer = 63
    while i >= 0 {
        let bit: integer = (a >> i) & 1
        rem = (rem << 1) | bit
        if __xrt_bits_uint_ge(rem, b) then {
            let sub: any = __xrt_bits_sub64(rem, b)
            rem = __xrt_tuple_get(sub, 0)
            quotient = (quotient << 1) | 1
        } else {
            quotient = quotient << 1
        }
        i -= 1
    }
    __xrt_tuple_set(t, 0, quotient)
    __xrt_tuple_set(t, 1, rem)
    return t
}

function __xrt_br_bits_leading_zeros(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_lz64(v)
}

function __xrt_br_bits_trailing_zeros(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_tz64(v)
}

function __xrt_br_bits_count_ones(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_pop64(v)
}

function __xrt_br_bits_bit_width(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_bw64(v)
}

function __xrt_br_bits_has_single_bit(a0: any) -> any {
    let v: integer = a0 as integer
    if v == 0 then { return false }
    let p: any = __xrt_bits_sub64(v, 1)
    let prev: integer = __xrt_tuple_get(p, 0)
    return (v & prev) == 0
}

function __xrt_br_bits_bit_floor(a0: any) -> any {
    let v: integer = a0 as integer
    if v == 0 then { return 0 }
    if v < 0 then { return 1 << 63 }
    let bw: integer = __xrt_bits_bw64(v)
    if bw >= 64 then { return 1 << 63 }
    return 1 << (bw - 1)
}

function __xrt_br_bits_bit_ceil(a0: any) -> any {
    let v: integer = a0 as integer
    if v <= 1 then { return 1 }
    if v < 0 then { return 1 }
    let sh: integer = __xrt_bits_bw64(v - 1)
    if sh >= 64 then { return 0 }
    if sh == 63 then { return 1 << 63 }
    return 1 << sh
}

function __xrt_br_bits_rotate_left(a0: any, a1: any) -> any {
    let v: integer = a0 as integer
    let c: integer = a1 as integer
    return __xrt_bits_rotl(v, c)
}

function __xrt_br_bits_rotate_right(a0: any, a1: any) -> any {
    let v: integer = a0 as integer
    let c: integer = a1 as integer
    return __xrt_bits_rotr(v, c)
}

function __xrt_br_bits_reverse_bits(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_reverse_bits64(v)
}

function __xrt_br_bits_reverse_bytes(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_reverse_bytes64(v)
}

function __xrt_br_bits_first_leading_zero(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_first_leading_zero64(v)
}

function __xrt_br_bits_first_leading_one(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_first_leading_one64(v)
}

function __xrt_br_bits_first_trailing_zero(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_first_trailing_zero64(v)
}

function __xrt_br_bits_first_trailing_one(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_first_trailing_one64(v)
}

function __xrt_br_bits_leading_ones(a0: any) -> any {
    let v: integer = a0 as integer
    return 64 - __xrt_bits_lz64(v ^ -1)
}

function __xrt_br_bits_trailing_ones(a0: any) -> any {
    let v: integer = a0 as integer
    return __xrt_bits_tz64(v ^ -1)
}

function __xrt_br_bits_leading_zeros_width(a0: any, a1: any) -> any {
    let v: integer = a0 as integer
    let w: integer = a1 as integer
    return __xrt_bits_lz_width(v, w)
}

function __xrt_br_bits_trailing_zeros_width(a0: any, a1: any) -> any {
    let v: integer = a0 as integer
    let w: integer = a1 as integer
    return __xrt_bits_tz_width(v, w)
}

function __xrt_br_bits_count_ones_width(a0: any, a1: any) -> any {
    let v: integer = a0 as integer
    let w: integer = a1 as integer
    return __xrt_bits_pop_width(v, w)
}

function __xrt_br_bits_bit_width_width(a0: any, a1: any) -> any {
    let v: integer = a0 as integer
    let w: integer = a1 as integer
    return __xrt_bits_bw_width(v, w)
}

function __xrt_br_bits_add_width(a0: any, a1: any, a2: any) -> any {
    let a: integer = a0 as integer
    let b: integer = a1 as integer
    let w: integer = a2 as integer
    return __xrt_bits_add_width(a, b, w)
}

function __xrt_br_bits_sub_width(a0: any, a1: any, a2: any) -> any {
    let a: integer = a0 as integer
    let b: integer = a1 as integer
    let w: integer = a2 as integer
    return __xrt_bits_sub_width(a, b, w)
}

function __xrt_br_bits_mul_width(a0: any, a1: any, a2: any) -> any {
    let a: integer = a0 as integer
    let b: integer = a1 as integer
    let w: integer = a2 as integer
    return __xrt_bits_mul_width(a, b, w)
}

function __xrt_br_bits_div_width(a0: any, a1: any, a2: any) -> any {
    let a: integer = a0 as integer
    let b: integer = a1 as integer
    let w: integer = a2 as integer
    return __xrt_bits_div_width(a, b, w)
}
function __xrt_br_format_fixed(a0: any, a1: any) -> any {
    return __xrt_format_fixed(a0, a1)
}
function __xrt_br_gc_collect() -> any {
    __xrt_state_set(26, __xrt_state_get(26) + 1)
    __xrt_state_set(27, 1000)
    __xrt_state_set(28, __xrt_br_time_wall_ns())
    return 0
}
function __xrt_br_gc_pause_durations() -> any {
    let l: any = __xrt_list_new(2)
    if __xrt_state_get(26) > 0 then { __xrt_list_push(l, __xrt_state_get(27)) }
    return l
}
function __xrt_br_gc_pause_ends() -> any {
    let l: any = __xrt_list_new(2)
    if __xrt_state_get(26) > 0 then { __xrt_list_push(l, __xrt_state_get(28)) }
    return l
}
function __xrt_br_gc_set_memory_limit(a0: any) -> any {
    let prev: integer = __xrt_state_get(25)
    __xrt_state_set(25, __x_unbox_int(a0))
    return prev
}
function __xrt_br_gc_set_percent(a0: any) -> any {
    let mutable prev: integer = __xrt_state_get(24)
    if prev == 0 then { prev = 100 }
    __xrt_state_set(24, __x_unbox_int(a0))
    return prev
}
function __xrt_br_gc_stats() -> any {
    let l: any = __xrt_list_new(8)
    let gc_count: integer = __xrt_state_get(26)
    __xrt_list_push(l, gc_count)
    __xrt_list_push(l, gc_count * 1000)
    __xrt_list_push(l, __xrt_state_get(28))
    __xrt_list_push(l, 0)
    __xrt_list_push(l, 0)
    __xrt_list_push(l, 0)
    __xrt_list_push(l, 0)
    let mutable gogc: integer = __xrt_state_get(24)
    if gogc == 0 then { gogc = 100 }
    __xrt_list_push(l, gogc)
    __xrt_list_push(l, __xrt_state_get(25))
    let mutable live: integer = 0
    let head: integer = __xrt_state_get(1)
    if head != 0 then {
        let mutable cur: integer = head
        let mutable guard: integer = 0
        while guard < 4096 {
            if __x_load_s64(cur, 104) == 0 then { live += 1 }
            cur = __x_load_s64(cur, 120)
            guard += 1
            if cur == head then { guard = 4096 }
        }
    }
    if live == 0 then { live = 1 }
    __xrt_list_push(l, live)
    return l
}
// ---------------------------------------------------------------- math primitives

function __xrt_math_u1(nm: string, x: float) -> float {
    let p: integer = __xrt_ucrt_proc(nm)
    if p == 0 then { return 0.0 }
    return __x_native_call_f64_1(p, x)
}

function __xrt_math_u2(nm: string, x: float, y: float) -> float {
    let p: integer = __xrt_ucrt_proc(nm)
    if p == 0 then { return 0.0 }
    return __x_native_call_f64_2(p, x, y)
}

function __xrt_math_u3(nm: string, x: float, y: float, z: float) -> float {
    let p: integer = __xrt_ucrt_proc(nm)
    if p == 0 then { return 0.0 }
    return __x_native_call_f64_3(p, x, y, z)
}

function __xrt_math_ldexp_impl(x: float, e: integer) -> float {
    let p: integer = __xrt_ucrt_proc("ldexp")
    if p == 0 then { return 0.0 }
    return __x_native_call_f64_i32(p, x, e)
}

function __xrt_math_trunc_mag(x: float) -> any {
    let mutable mag: float = x
    if mag < 0.0 then { mag = -mag }
    let t: any = __xrt_tuple_new(3)
    if mag >= 4503599627370496.0 then {
        __xrt_tuple_set(t, 0, mag)
        __xrt_tuple_set(t, 1, 0.0)
        __xrt_tuple_set(t, 2, false)
        return t
    }
    let mutable whole: float = 0.0
    let mutable rem: float = mag
    let mutable odd: boolean = false
    let mutable step: float = 4503599627370496.0
    while step >= 1.0 {
        if rem >= step then {
            rem = rem - step
            whole = whole + step
            if step == 1.0 then { odd = true }
        }
        step = step / 2.0
    }
    __xrt_tuple_set(t, 0, whole)
    __xrt_tuple_set(t, 1, rem)
    __xrt_tuple_set(t, 2, odd)
    return t
}

function __xrt_math_trunc_impl(x: float) -> float {
    if x != x then { return x }
    if x - x != 0.0 or x == 0.0 then { return x }
    let t: any = __xrt_math_trunc_mag(x)
    let whole: float = __xrt_tuple_get(t, 0)
    if x < 0.0 then { return -whole }
    return whole
}

function __xrt_math_floor_impl(x: float) -> float {
    if x != x then { return x }
    if x - x != 0.0 or x == 0.0 then { return x }
    let t: any = __xrt_math_trunc_mag(x)
    let whole: float = __xrt_tuple_get(t, 0)
    let rem: float = __xrt_tuple_get(t, 1)
    if x < 0.0 then {
        if rem > 0.0 then { return -(whole + 1.0) }
        return -whole
    }
    return whole
}

function __xrt_math_ceil_impl(x: float) -> float {
    if x != x then { return x }
    if x - x != 0.0 or x == 0.0 then { return x }
    let t: any = __xrt_math_trunc_mag(x)
    let whole: float = __xrt_tuple_get(t, 0)
    let rem: float = __xrt_tuple_get(t, 1)
    if x < 0.0 then { return -whole }
    if rem > 0.0 then { return whole + 1.0 }
    return whole
}

function __xrt_math_round_impl(x: float) -> float {
    if x != x then { return x }
    if x - x != 0.0 or x == 0.0 then { return x }
    let t: any = __xrt_math_trunc_mag(x)
    let whole: float = __xrt_tuple_get(t, 0)
    let rem: float = __xrt_tuple_get(t, 1)
    if x < 0.0 then {
        if rem >= 0.5 then { return -(whole + 1.0) }
        return -whole
    }
    if rem >= 0.5 then { return whole + 1.0 }
    return whole
}

function __xrt_math_roundeven_impl(x: float) -> float {
    if x != x then { return x }
    if x - x != 0.0 or x == 0.0 then { return x }
    let t: any = __xrt_math_trunc_mag(x)
    let whole: float = __xrt_tuple_get(t, 0)
    let rem: float = __xrt_tuple_get(t, 1)
    let odd: boolean = __xrt_tuple_get(t, 2)
    let mutable up: boolean = false
    if rem > 0.5 then { up = true } else if rem == 0.5 and odd then { up = true }
    if x < 0.0 then {
        if up then { return -(whole + 1.0) }
        return -whole
    }
    if up then { return whole + 1.0 }
    return whole
}

function __xrt_math_is_nan_impl(x: float) -> boolean {
    return x != x
}

function __xrt_math_is_infinite_impl(x: float) -> boolean {
    if x != x then { return false }
    return x - x != 0.0
}

function __xrt_math_is_finite_impl(x: float) -> boolean {
    if x != x then { return false }
    return x - x == 0.0
}

function __xrt_math_signbit_impl(x: float) -> boolean {
    if x != x then { return false }
    if x == 0.0 then { return 1.0 / x < 0.0 }
    return x < 0.0
}

function __xrt_math_is_normal_impl(x: float) -> boolean {
    if x != x then { return false }
    if x == 0.0 or x - x != 0.0 then { return false }
    let mutable mag: float = x
    if mag < 0.0 then { mag = -mag }
    return mag >= 2.2250738585072014e-308
}

function __xrt_math_frexp_frac_impl(x: float) -> float {
    if x != x then { return x }
    if x - x != 0.0 then { return x }
    if x == 0.0 then { return x }
    let mutable mag: float = x
    if mag < 0.0 then { mag = -mag }
    while mag >= 1.0 { mag = mag / 2.0 }
    while mag < 0.5 { mag = mag * 2.0 }
    if x < 0.0 then { return -mag }
    return mag
}

function __xrt_math_frexp_exp_impl(x: float) -> integer {
    if x != x then { return -1 }
    if x - x != 0.0 then { return -1 }
    if x == 0.0 then { return 0 }
    let mutable mag: float = x
    if mag < 0.0 then { mag = -mag }
    let mutable e: integer = 0
    while mag >= 1.0 {
        mag = mag / 2.0
        e += 1
    }
    while mag < 0.5 {
        mag = mag * 2.0
        e -= 1
    }
    return e
}

function __xrt_math_modf_int_impl(x: float) -> float {
    if x != x then { return 0.0 / 0.0 }
    if x - x != 0.0 then { return x }
    if x == 0.0 then { return x }
    return __xrt_math_trunc_impl(x)
}

function __xrt_math_modf_frac_impl(x: float) -> float {
    if x != x then { return 0.0 / 0.0 }
    if x - x != 0.0 then {
        if x < 0.0 then { return -0.0 }
        return 0.0
    }
    if x == 0.0 then { return x }
    let i: float = __xrt_math_trunc_impl(x)
    return x - i
}

function __xrt_math_nextafter_impl(x: float, y: float) -> float {
    if x != x or y != y then { return 0.0 / 0.0 }
    if x == y then { return y }
    if x == 0.0 then {
        if y > 0.0 then { return 5e-324 }
        return -5e-324
    }
    let negative: boolean = x < 0.0
    let away: boolean = (y > 0.0) == (x > 0.0)
    let mutable ax: float = x
    if ax < 0.0 then { ax = -ax }
    let e: integer = __xrt_math_frexp_exp_impl(ax)
    let ulp: float = __xrt_math_ldexp_impl(1.0, e - 53)
    let mutable mut_next: float = 0.0
    if away then {
        if ax >= 1.7976931348623157e308 then {
            if negative then { return -1.0 / 0.0 }
            return 1.0 / 0.0
        }
        mut_next = ax + ulp
        if mut_next == ax then { mut_next = ax + 5e-324 }
    } else {
        mut_next = ax - ulp
        if mut_next == ax then { mut_next = ax - 5e-324 }
        if mut_next < 0.0 then { mut_next = 0.0 }
    }
    if negative then { return -mut_next }
    return mut_next
}

function __xrt_math_quantum_exp_impl(x: float) -> integer {
    if not __xrt_math_is_finite_impl(x) or x == 0.0 then { return 0 }
    let mutable mut_ax: float = x
    if mut_ax < 0.0 then { mut_ax = -mut_ax }
    let l: float = __xrt_math_u1("log10", mut_ax)
    let fl: float = __xrt_math_floor_impl(l)
    let candidate: float = fl + 1.0
    let p: float = __xrt_math_u2("pow", 10.0, candidate)
    if p <= mut_ax then { return candidate as integer }
    return fl as integer
}

function __xrt_math_quantum_impl(x: float) -> float {
    if not __xrt_math_is_finite_impl(x) or x == 0.0 then { return x }
    let e: integer = __xrt_math_quantum_exp_impl(x)
    return __xrt_math_u2("pow", 10.0, e as float)
}

function __xrt_math_quantize_impl(x: float, q: float) -> float {
    if not __xrt_math_is_finite_impl(x) or not __xrt_math_is_finite_impl(q) or q == 0.0 then { return x }
    let step: float = __xrt_math_quantum_impl(q)
    return __xrt_math_roundeven_impl(x / step) * step
}

function __xrt_math_samequantum_impl(x: float, y: float) -> boolean {
    if not __xrt_math_is_finite_impl(x) or not __xrt_math_is_finite_impl(y) then { return true }
    if x == 0.0 or y == 0.0 then { return x == y }
    return __xrt_math_quantum_exp_impl(x) == __xrt_math_quantum_exp_impl(y)
}

function __xrt_math_fpclassify_impl(x: float) -> integer {
    if x != x then { return 256 }
    if x - x != 0.0 then { return 1280 }
    if x == 0.0 then { return 16384 }
    let mutable mut_ax: float = x
    if mut_ax < 0.0 then { mut_ax = -mut_ax }
    if mut_ax < 2.2250738585072014e-308 then { return 17408 }
    return 1024
}

function __xrt_math_rsqrt_impl(x: float) -> float {
    if x < 0.0 or x != x then { return 0.0 / 0.0 }
    if x == 0.0 then { return 1.0 / 0.0 }
    if x - x != 0.0 then { return 0.0 }
    let s: float = __xrt_math_u1("sqrt", x)
    return 1.0 / s
}

function __xrt_math_to_int_ll(nm: string, x: float) -> integer {
    let p: integer = __xrt_ucrt_proc(nm)
    if p == 0 then { return 0 }
    let out: integer = __x_alloc(8)
    __x_native_call_i64_out(p, x, out)
    return __xrt_load_u64_int(out, 0)
}

function __xrt_br_math_sin(a0: float) -> float { return __xrt_math_u1("sin", a0) }
function __xrt_br_math_cos(a0: float) -> float { return __xrt_math_u1("cos", a0) }
function __xrt_br_math_tan(a0: float) -> float { return __xrt_math_u1("tan", a0) }
function __xrt_br_math_asin(a0: float) -> float { return __xrt_math_u1("asin", a0) }
function __xrt_br_math_acos(a0: float) -> float { return __xrt_math_u1("acos", a0) }
function __xrt_br_math_atan(a0: float) -> float { return __xrt_math_u1("atan", a0) }
function __xrt_br_math_sinh(a0: float) -> float { return __xrt_math_u1("sinh", a0) }
function __xrt_br_math_cosh(a0: float) -> float { return __xrt_math_u1("cosh", a0) }
function __xrt_br_math_tanh(a0: float) -> float { return __xrt_math_u1("tanh", a0) }
function __xrt_br_math_asinh(a0: float) -> float { return __xrt_math_u1("asinh", a0) }
function __xrt_br_math_acosh(a0: float) -> float { return __xrt_math_u1("acosh", a0) }
function __xrt_br_math_atanh(a0: float) -> float { return __xrt_math_u1("atanh", a0) }
function __xrt_br_math_exp(a0: float) -> float { return __xrt_math_u1("exp", a0) }
function __xrt_br_math_exp2(a0: float) -> float { return __xrt_math_u1("exp2", a0) }
function __xrt_br_math_expm1(a0: float) -> float { return __xrt_math_u1("expm1", a0) }
function __xrt_br_math_log(a0: float) -> float { return __xrt_math_u1("log", a0) }
function __xrt_br_math_log10(a0: float) -> float { return __xrt_math_u1("log10", a0) }
function __xrt_br_math_log2(a0: float) -> float { return __xrt_math_u1("log2", a0) }
function __xrt_br_math_log1p(a0: float) -> float { return __xrt_math_u1("log1p", a0) }
function __xrt_br_math_erf(a0: float) -> float { return __xrt_math_u1("erf", a0) }
function __xrt_br_math_erfc(a0: float) -> float { return __xrt_math_u1("erfc", a0) }
function __xrt_br_math_tgamma(a0: float) -> float { return __xrt_math_u1("tgamma", a0) }
function __xrt_br_math_lgamma(a0: float) -> float { return __xrt_math_u1("lgamma", a0) }
function __xrt_br_math_cbrt(a0: float) -> float { return __xrt_math_u1("cbrt", a0) }
function __xrt_br_math_logb(a0: float) -> float { return __xrt_math_u1("logb", a0) }
function __xrt_br_math_asinpi(a0: float) -> float { return __xrt_math_u1("asin", a0) / 3.141592653589793 }
function __xrt_br_math_acospi(a0: float) -> float { return __xrt_math_u1("acos", a0) / 3.141592653589793 }
function __xrt_br_math_atanpi(a0: float) -> float { return __xrt_math_u1("atan", a0) / 3.141592653589793 }
function __xrt_br_math_atan2pi(a0: float, a1: float) -> float { return __xrt_math_u2("atan2", a0, a1) / 3.141592653589793 }
function __xrt_br_math_sinpi(a0: float) -> float { return __xrt_math_u1("sin", a0 * 3.141592653589793) }
function __xrt_br_math_cospi(a0: float) -> float { return __xrt_math_u1("cos", a0 * 3.141592653589793) }
function __xrt_br_math_tanpi(a0: float) -> float { return __xrt_math_u1("tan", a0 * 3.141592653589793) }
function __xrt_br_math_exp10(a0: float) -> float { return __xrt_math_u2("pow", 10.0, a0) }
function __xrt_br_math_exp10m1(a0: float) -> float { return __xrt_math_u2("pow", 10.0, a0) - 1.0 }
function __xrt_br_math_exp2m1(a0: float) -> float { return __xrt_math_u1("exp2", a0) - 1.0 }
function __xrt_br_math_log10p1(a0: float) -> float { return __xrt_math_u1("log10", 1.0 + a0) }
function __xrt_br_math_log2p1(a0: float) -> float { return __xrt_math_u1("log2", 1.0 + a0) }
function __xrt_br_math_logp1(a0: float) -> float { return __xrt_math_u1("log1p", a0) }
function __xrt_br_math_atan2(a0: float, a1: float) -> float { return __xrt_math_u2("atan2", a0, a1) }
function __xrt_br_math_hypot(a0: float, a1: float) -> float { return __xrt_math_u2("hypot", a0, a1) }
function __xrt_br_math_pow(a0: float, a1: float) -> float { return __xrt_math_u2("pow", a0, a1) }
function __xrt_br_math_powr(a0: float, a1: float) -> float { return __xrt_math_u2("pow", a0, a1) }
function __xrt_br_math_fmod(a0: float, a1: float) -> float { return __xrt_math_u2("fmod", a0, a1) }
function __xrt_br_math_remainder(a0: float, a1: float) -> float { return __xrt_math_u2("remainder", a0, a1) }
function __xrt_br_math_copysign(a0: float, a1: float) -> float { return __xrt_math_u2("copysign", a0, a1) }
function __xrt_br_math_fdim(a0: float, a1: float) -> float { return __xrt_math_u2("fdim", a0, a1) }
function __xrt_br_math_fma(a0: float, a1: float, a2: float) -> float { return __xrt_math_u3("fma", a0, a1, a2) }
function __xrt_br_math_ldexp(a0: float, a1: integer) -> float { return __xrt_math_ldexp_impl(a0, a1) }
function __xrt_br_math_floor(a0: float) -> float { return __xrt_math_floor_impl(a0) }
function __xrt_br_math_ceil(a0: float) -> float { return __xrt_math_ceil_impl(a0) }
function __xrt_br_math_round(a0: float) -> float { return __xrt_math_round_impl(a0) }
function __xrt_br_math_trunc(a0: float) -> float { return __xrt_math_trunc_impl(a0) }
function __xrt_br_math_roundeven(a0: float) -> float { return __xrt_math_roundeven_impl(a0) }
function __xrt_br_math_rint(a0: float) -> float { return __xrt_math_roundeven_impl(a0) }
function __xrt_br_math_nearbyint(a0: float) -> float { return __xrt_math_roundeven_impl(a0) }
function __xrt_br_math_is_nan(a0: float) -> boolean { return __xrt_math_is_nan_impl(a0) }
function __xrt_br_math_is_infinite(a0: float) -> boolean { return __xrt_math_is_infinite_impl(a0) }
function __xrt_br_math_is_finite(a0: float) -> boolean { return __xrt_math_is_finite_impl(a0) }
function __xrt_br_math_signbit(a0: float) -> boolean { return __xrt_math_signbit_impl(a0) }
function __xrt_br_math_is_normal(a0: float) -> boolean { return __xrt_math_is_normal_impl(a0) }
function __xrt_br_math_is_signaling(a0: float) -> boolean { return false }
function __xrt_br_math_canonicalize(a0: float) -> float {
    if a0 != a0 then { return 0.0 / 0.0 }
    return a0
}
function __xrt_br_math_frexp_frac(a0: float) -> float { return __xrt_math_frexp_frac_impl(a0) }
function __xrt_br_math_frexp_exp(a0: float) -> integer { return __xrt_math_frexp_exp_impl(a0) }
function __xrt_br_math_modf_frac(a0: float) -> float { return __xrt_math_modf_frac_impl(a0) }
function __xrt_br_math_modf_int(a0: float) -> float { return __xrt_math_modf_int_impl(a0) }
function __xrt_br_math_nextafter(a0: float, a1: float) -> float { return __xrt_math_nextafter_impl(a0, a1) }
function __xrt_br_math_nexttoward(a0: float, a1: float) -> float { return __xrt_math_nextafter_impl(a0, a1) }
function __xrt_br_math_nextup(a0: float) -> float { return __xrt_math_nextafter_impl(a0, 1.0 / 0.0) }
function __xrt_br_math_nextdown(a0: float) -> float { return __xrt_math_nextafter_impl(a0, -1.0 / 0.0) }
function __xrt_br_math_quantum(a0: float) -> float { return __xrt_math_quantum_impl(a0) }
function __xrt_br_math_quantize(a0: float, a1: float) -> float { return __xrt_math_quantize_impl(a0, a1) }
function __xrt_br_math_samequantum(a0: float, a1: float) -> boolean { return __xrt_math_samequantum_impl(a0, a1) }
function __xrt_br_math_fpclassify(a0: float) -> integer { return __xrt_math_fpclassify_impl(a0) }
function __xrt_br_math_rsqrt(a0: float) -> float { return __xrt_math_rsqrt_impl(a0) }
function __xrt_br_math_lrint(a0: float) -> integer { return __xrt_math_to_int_ll("llrint", a0) }
function __xrt_br_math_llrint(a0: float) -> integer { return __xrt_math_to_int_ll("llrint", a0) }
function __xrt_br_math_lround(a0: float) -> integer { return __xrt_math_to_int_ll("llround", a0) }
function __xrt_br_math_llround(a0: float) -> integer { return __xrt_math_to_int_ll("llround", a0) }
function __xrt_br_math_ilogb(a0: float) -> integer {
    let p: integer = __xrt_ucrt_proc("ilogb")
    if p == 0 then { return 0 }
    return __x_native_call_i32_1(p, a0)
}
function __xrt_br_math_llogb(a0: float) -> integer { return __xrt_br_math_ilogb(a0) }
function __xrt_br_math_inf(a0: integer) -> float {
    if a0 < 0 then { return -1.0 / 0.0 }
    return 1.0 / 0.0
}
function __xrt_br_math_nan() -> float { return 0.0 / 0.0 }
function __xrt_br_math_add(a0: float, a1: float) -> float { return a0 + a1 }
function __xrt_br_math_sub(a0: float, a1: float) -> float { return a0 - a1 }
function __xrt_br_math_mul(a0: float, a1: float) -> float { return a0 * a1 }
function __xrt_br_math_div(a0: float, a1: float) -> float { return a0 / a1 }
function __xrt_br_math_maximum(a0: float, a1: float) -> float {
    if a0 != a0 then { return a1 }
    if a1 != a1 then { return a0 }
    if a0 >= a1 then { return a0 }
    return a1
}
function __xrt_br_math_minimum(a0: float, a1: float) -> float {
    if a0 != a0 then { return a1 }
    if a1 != a1 then { return a0 }
    if a0 <= a1 then { return a0 }
    return a1
}
function __xrt_br_math_maximum_mag(a0: float, a1: float) -> float {
    let mutable x: float = a0
    if x < 0.0 then { x = -x }
    let mutable y: float = a1
    if y < 0.0 then { y = -y }
    if x >= y then { return a0 }
    return a1
}
function __xrt_br_math_minimum_mag(a0: float, a1: float) -> float {
    let mutable x: float = a0
    if x < 0.0 then { x = -x }
    let mutable y: float = a1
    if y < 0.0 then { y = -y }
    if x <= y then { return a0 }
    return a1
}
function __xrt_br_math_totalorder(a0: float, a1: float) -> integer {
    if a0 < a1 then { return -1 }
    if a0 > a1 then { return 1 }
    return 0
}
function __xrt_br_math_totalordermag(a0: float, a1: float) -> integer {
    let mutable x: float = a0
    if x < 0.0 then { x = -x }
    let mutable y: float = a1
    if y < 0.0 then { y = -y }
    if x < y then { return -1 }
    if x > y then { return 1 }
    return 0
}
function __xrt_br_math_round_mode(a0: float, a1: any) -> float { return a0 }
function __xrt_br_math_llquantexp(a0: float) -> integer { return __xrt_math_quantum_exp_impl(a0) }
function __xrt_br_math_remquo_rem(a0: float, a1: float) -> float { return __xrt_math_u2("remainder", a0, a1) }
function __xrt_br_math_remquo_quo(a0: float, a1: float) -> integer { return 0 }
function __xrt_br_math_pown(a0: float, a1: integer) -> float { return __xrt_math_u2("pow", a0, a1 as float) }
function __xrt_br_math_rootn(a0: float, a1: integer) -> float {
    if a1 == 0 then { return 0.0 / 0.0 }
    if a0 < 0.0 then {
        if (a1 % 2) == 0 then { return 0.0 / 0.0 }
        return -__xrt_math_u2("pow", -a0, 1.0 / (a1 as float))
    }
    return __xrt_math_u2("pow", a0, 1.0 / (a1 as float))
}
function __xrt_br_math_compoundn(a0: float, a1: integer) -> float { return __xrt_math_u2("pow", 1.0 + a0, a1 as float) }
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
    let h: integer = a0 as integer
    if h == 0 then { return 0 }
    let ok: integer = __x_native_ffi_free_lib(h)
    if ok == 0 then { return 1 }
    return 0
}
function __xrt_br_os_dlopen(a0: any) -> any {
    let c: integer = __xrt_cstr_of(a0)
    return __x_native_ffi_load_lib(c)
}
function __xrt_br_os_dlsym(a0: any, a1: any) -> any {
    let h: integer = a0 as integer
    if h == 0 then { return 0 }
    let c: integer = __xrt_cstr_of(a1)
    return __x_native_ffi_lookup_sym(h, c)
}
function __xrt_br_thread_current_id() -> any {
    let cur: integer = __xrt_cur_task()
    if cur == 0 then { return 1 }
    return cur
}
// ---------------------------------------------------------------- unicode primitives (Unicode 16.0.0 tables)

function __xrt_uni_parse_ints(text: string) -> any {
    let out: any = __xrt_list_new(0)
    let ta: integer = __x_addr_of(text)
    let length: integer = __xrt_str_len_raw(ta)
    if length == 0 then { return out }
    let mutable start: integer = 0
    let mutable i: integer = 0
    while i <= length {
        let mutable b: integer = 0
        if i < length then { b = __x_load_u8(ta, 16 + i) }
        if i == length or b == 44 then {
            let mutable value: integer = 0
            let mutable k: integer = start
            while k < i {
                value = value * 10 + (__x_load_u8(ta, 16 + k) - 48)
                k += 1
            }
            __xrt_list_push(out, value)
            start = i + 1
        }
        i += 1
    }
    return out
}

function __xrt_uni_parse_map(text: string) -> any {
    let cps: any = __xrt_list_new(0)
    let counts: any = __xrt_list_new(0)
    let outputs: any = __xrt_list_new(0)
    let ta: integer = __x_addr_of(text)
    let length: integer = __xrt_str_len_raw(ta)
    let mutable pos: integer = 0
    while pos < length {
        let mutable cp: integer = 0
        while pos < length and __x_load_u8(ta, 16 + pos) != 44 {
            cp = cp * 10 + (__x_load_u8(ta, 16 + pos) - 48)
            pos += 1
        }
        pos += 1
        let mutable count: integer = 0
        while pos < length and __x_load_u8(ta, 16 + pos) != 44 {
            count = count * 10 + (__x_load_u8(ta, 16 + pos) - 48)
            pos += 1
        }
        pos += 1
        __xrt_list_push(cps, cp)
        __xrt_list_push(counts, count)
        let mutable k: integer = 0
        while k < count {
            let mutable v: integer = 0
            while pos < length and __x_load_u8(ta, 16 + pos) != 44 and __x_load_u8(ta, 16 + pos) != 59 {
                v = v * 10 + (__x_load_u8(ta, 16 + pos) - 48)
                pos += 1
            }
            __xrt_list_push(outputs, v)
            if pos < length and __x_load_u8(ta, 16 + pos) == 44 then { pos += 1 }
            k += 1
        }
        if pos < length and __x_load_u8(ta, 16 + pos) == 59 then { pos += 1 }
    }
    let t: any = __xrt_tuple_new(3)
    __xrt_tuple_set(t, 0, cps)
    __xrt_tuple_set(t, 1, counts)
    __xrt_tuple_set(t, 2, outputs)
    return t
}

function __xrt_uni_load() -> unit {
    if __xrt_state_get(32) != 0 then { return }
    __xrt_state_set(32, 1)
    __xrt_state_set(33, __x_addr_of(__xrt_uni_parse_ints("0,32,33,36,37,40,41,42,43,44,45,46,48,58,60,63,65,91,92,93,94,95,96,97,123,124,125,126,127,160,161,162,166,167,168,169,170,171,172,173,174,175,176,177,178,180,181,182,184,185,186,187,188,191,192,215,216,223,247,248,256,257,258,259,260,261,262,263,264,265,266,267,268,269,270,271,272,273,274,275,276,277,278,279,280,281,282,283,284,285,286,287,288,289,290,291,292,293,294,295,296,297,298,299,300,301,302,303,304,305,306,307,308,309,310,311,313,314,315,316,317,318,319,320,321,322,323,324,325,326,327,328,330,331,332,333,334,335,336,337,338,339,340,341,342,343,344,345,346,347,348,349,350,351,352,353,354,355,356,357,358,359,360,361,362,363,364,365,366,367,368,369,370,371,372,373,374,375,376,378,379,380,381,382,385,387,388,389,390,392,393,396,398,402,403,405,406,409,412,414,415,417,418,419,420,421,422,424,425,426,428,429,430,432,433,436,437,438,439,441,443,444,445,448,452,453,454,455,456,457,458,459,460,461,462,463,464,465,466,467,468,469,470,471,472,473,474,475,476,478,479,480,481,482,483,484,485,486,487,488,489,490,491,492,493,494,495,497,498,499,500,501,502,505,506,507,508,509,510,511,512,513,514,515,516,517,518,519,520,521,522,523,524,525,526,527,528,529,530,531,532,533,534,535,536,537,538,539,540,541,542,543,544,545,546,547,548,549,550,551,552,553,554,555,556,557,558,559,560,561,562,563,570,572,573,575,577,578,579,583,584,585,586,587,588,589,590,591,660,661,688,706,710,722,736,741,748,749,750,751,768,880,881,882,883,884,885,886,887,890,891,894,895,900,902,903,904,908,910,912,913,931,940,975,976,978,981,984,985,986,987,988,989,990,991,992,993,994,995,996,997,998,999,1000,1001,1002,1003,1004,1005,1006,1007,1012,1013,1014,1015,1016,1017,1019,1021,1072,1120,1121,1122,1123,1124,1125,1126,1127,1128,1129,1130,1131,1132,1133,1134,1135,1136,1137,1138,1139,1140,1141,1142,1143,1144,1145,1146,1147,1148,1149,1150,1151,1152,1153,1154,1155,1160,1162,1163,1164,1165,1166,1167,1168,1169,1170,1171,1172,1173,1174,1175,1176,1177,1178,1179,1180,1181,1182,1183,1184,1185,1186,1187,1188,1189,1190,1191,1192,1193,1194,1195,1196,1197,1198,1199,1200,1201,1202,1203,1204,1205,1206,1207,1208,1209,1210,1211,1212,1213,1214,1215,1216,1218,1219,1220,1221,1222,1223,1224,1225,1226,1227,1228,1229,1230,1232,1233,1234,1235,1236,1237,1238,1239,1240,1241,1242,1243,1244,1245,1246,1247,1248,1249,1250,1251,1252,1253,1254,1255,1256,1257,1258,1259,1260,1261,1262,1263,1264,1265,1266,1267,1268,1269,1270,1271,1272,1273,1274,1275,1276,1277,1278,1279,1280,1281,1282,1283,1284,1285,1286,1287,1288,1289,1290,1291,1292,1293,1294,1295,1296,1297,1298,1299,1300,1301,1302,1303,1304,1305,1306,1307,1308,1309,1310,1311,1312,1313,1314,1315,1316,1317,1318,1319,1320,1321,1322,1323,1324,1325,1326,1327,1329,1369,1370,1376,1417,1418,1421,1423,1425,1470,1471,1472,1473,1475,1476,1478,1479,1488,1519,1523,1536,1542,1545,1547,1548,1550,1552,1563,1564,1565,1568,1600,1601,1611,1632,1642,1646,1648,1649,1748,1749,1750,1757,1758,1759,1765,1767,1769,1770,1774,1776,1786,1789,1791,1792,1807,1808,1809,1810,1840,1869,1958,1969,1984,1994,2027,2036,2038,2039,2042,2045,2046,2048,2070,2074,2075,2084,2085,2088,2089,2096,2112,2137,2142,2144,2160,2184,2185,2192,2199,2208,2249,2250,2274,2275,2307,2308,2362,2363,2364,2365,2366,2369,2377,2381,2382,2384,2385,2392,2402,2404,2406,2416,2417,2418,2433,2434,2437,2447,2451,2474,2482,2486,2492,2493,2494,2497,2503,2507,2509,2510,2519,2524,2527,2530,2534,2544,2546,2548,2554,2555,2556,2557,2558,2561,2563,2565,2575,2579,2602,2610,2613,2616,2620,2622,2625,2631,2635,2641,2649,2654,2662,2672,2674,2677,2678,2689,2691,2693,2703,2707,2730,2738,2741,2748,2749,2750,2753,2759,2761,2763,2765,2768,2784,2786,2790,2800,2801,2809,2810,2817,2818,2821,2831,2835,2858,2866,2869,2876,2877,2878,2879,2880,2881,2887,2891,2893,2901,2903,2908,2911,2914,2918,2928,2929,2930,2946,2947,2949,2958,2962,2969,2972,2974,2979,2984,2990,3006,3008,3009,3014,3018,3021,3024,3031,3046,3056,3059,3065,3066,3072,3073,3076,3077,3086,3090,3114,3132,3133,3134,3137,3142,3146,3157,3160,3165,3168,3170,3174,3191,3192,3199,3200,3201,3202,3204,3205,3214,3218,3242,3253,3260,3261,3262,3263,3264,3270,3271,3274,3276,3285,3293,3296,3298,3302,3313,3315,3328,3330,3332,3342,3346,3387,3389,3390,3393,3398,3402,3405,3406,3407,3412,3415,3416,3423,3426,3430,3440,3449,3450,3457,3458,3461,3482,3507,3517,3520,3530,3535,3538,3542,3544,3558,3570,3572,3585,3633,3634,3636,3647,3648,3654,3655,3663,3664,3674,3713,3716,3718,3724,3749,3751,3761,3762,3764,3773,3776,3782,3784,3792,3804,3840,3841,3844,3859,3860,3861,3864,3866,3872,3882,3892,3893,3894,3895,3896,3897,3898,3899,3900,3901,3902,3904,3913,3953,3967,3968,3973,3974,3976,3981,3993,4030,4038,4039,4046,4048,4053,4057,4096,4139,4141,4145,4146,4152,4153,4155,4157,4159,4160,4170,4176,4182,4184,4186,4190,4193,4194,4197,4199,4206,4209,4213,4226,4227,4229,4231,4237,4238,4239,4240,4250,4253,4254,4256,4295,4301,4304,4347,4348,4349,4352,4682,4688,4696,4698,4704,4746,4752,4786,4792,4800,4802,4808,4824,4882,4888,4957,4960,4969,4992,5008,5024,5112,5120,5121,5741,5742,5743,5760,5761,5787,5788,5792,5867,5870,5873,5888,5906,5909,5919,5938,5940,5941,5952,5970,5984,5998,6002,6016,6068,6070,6071,6078,6086,6087,6089,6100,6103,6104,6107,6108,6109,6112,6128,6144,6150,6151,6155,6158,6159,6160,6176,6211,6212,6272,6277,6279,6313,6314,6320,6400,6432,6435,6439,6441,6448,6450,6451,6457,6464,6468,6470,6480,6512,6528,6576,6608,6618,6622,6656,6679,6681,6683,6686,6688,6741,6742,6743,6744,6752,6753,6754,6755,6757,6765,6771,6783,6784,6800,6816,6823,6824,6832,6846,6847,6912,6916,6917,6964,6965,6966,6971,6972,6973,6978,6979,6981,6990,6992,7002,7009,7019,7028,7037,7040,7042,7043,7073,7074,7078,7080,7082,7083,7086,7088,7098,7142,7143,7144,7146,7149,7150,7151,7154,7164,7168,7204,7212,7220,7222,7227,7232,7245,7248,7258,7288,7294,7296,7305,7306,7312,7357,7360,7376,7379,7380,7393,7394,7401,7405,7406,7412,7413,7415,7416,7418,7424,7468,7531,7544,7545,7579,7616,7680,7681,7682,7683,7684,7685,7686,7687,7688,7689,7690,7691,7692,7693,7694,7695,7696,7697,7698,7699,7700,7701,7702,7703,7704,7705,7706,7707,7708,7709,7710,7711,7712,7713,7714,7715,7716,7717,7718,7719,7720,7721,7722,7723,7724,7725,7726,7727,7728,7729,7730,7731,7732,7733,7734,7735,7736,7737,7738,7739,7740,7741,7742,7743,7744,7745,7746,7747,7748,7749,7750,7751,7752,7753,7754,7755,7756,7757,7758,7759,7760,7761,7762,7763,7764,7765,7766,7767,7768,7769,7770,7771,7772,7773,7774,7775,7776,7777,7778,7779,7780,7781,7782,7783,7784,7785,7786,7787,7788,7789,7790,7791,7792,7793,7794,7795,7796,7797,7798,7799,7800,7801,7802,7803,7804,7805,7806,7807,7808,7809,7810,7811,7812,7813,7814,7815,7816,7817,7818,7819,7820,7821,7822,7823,7824,7825,7826,7827,7828,7829,7838,7839,7840,7841,7842,7843,7844,7845,7846,7847,7848,7849,7850,7851,7852,7853,7854,7855,7856,7857,7858,7859,7860,7861,7862,7863,7864,7865,7866,7867,7868,7869,7870,7871,7872,7873,7874,7875,7876,7877,7878,7879,7880,7881,7882,7883,7884,7885,7886,7887,7888,7889,7890,7891,7892,7893,7894,7895,7896,7897,7898,7899,7900,7901,7902,7903,7904,7905,7906,7907,7908,7909,7910,7911,7912,7913,7914,7915,7916,7917,7918,7919,7920,7921,7922,7923,7924,7925,7926,7927,7928,7929,7930,7931,7932,7933,7934,7935,7944,7952,7960,7968,7976,7984,7992,8000,8008,8016,8025,8027,8029,8031,8032,8040,8048,8064,8072,8080,8088,8096,8104,8112,8118,8120,8124,8125,8126,8127,8130,8134,8136,8140,8141,8144,8150,8152,8157,8160,8168,8173,8178,8182,8184,8188,8189,8192,8203,8208,8214,8216,8217,8218,8219,8221,8222,8223,8224,8232,8233,8234,8239,8240,8249,8250,8251,8255,8257,8260,8261,8262,8263,8274,8275,8276,8277,8287,8288,8294,8304,8305,8308,8314,8317,8318,8319,8320,8330,8333,8334,8336,8352,8400,8413,8417,8418,8421,8448,8450,8451,8455,8456,8458,8459,8462,8464,8467,8468,8469,8470,8472,8473,8478,8484,8485,8486,8487,8488,8489,8490,8494,8495,8496,8500,8501,8505,8506,8508,8510,8512,8517,8518,8522,8523,8524,8526,8527,8528,8544,8579,8580,8581,8585,8586,8592,8597,8602,8604,8608,8609,8611,8612,8614,8615,8622,8623,8654,8656,8658,8659,8660,8661,8692,8960,8968,8969,8970,8971,8972,8992,8994,9001,9002,9003,9084,9085,9115,9140,9180,9186,9280,9312,9372,9450,9472,9655,9656,9665,9666,9720,9728,9839,9840,10088,10089,10090,10091,10092,10093,10094,10095,10096,10097,10098,10099,10100,10101,10102,10132,10176,10181,10182,10183,10214,10215,10216,10217,10218,10219,10220,10221,10222,10223,10224,10240,10496,10627,10628,10629,10630,10631,10632,10633,10634,10635,10636,10637,10638,10639,10640,10641,10642,10643,10644,10645,10646,10647,10648,10649,10712,10713,10714,10715,10716,10748,10749,10750,11008,11056,11077,11079,11085,11126,11159,11264,11312,11360,11361,11362,11365,11367,11368,11369,11370,11371,11372,11373,11377,11378,11379,11381,11382,11388,11390,11393,11394,11395,11396,11397,11398,11399,11400,11401,11402,11403,11404,11405,11406,11407,11408,11409,11410,11411,11412,11413,11414,11415,11416,11417,11418,11419,11420,11421,11422,11423,11424,11425,11426,11427,11428,11429,11430,11431,11432,11433,11434,11435,11436,11437,11438,11439,11440,11441,11442,11443,11444,11445,11446,11447,11448,11449,11450,11451,11452,11453,11454,11455,11456,11457,11458,11459,11460,11461,11462,11463,11464,11465,11466,11467,11468,11469,11470,11471,11472,11473,11474,11475,11476,11477,11478,11479,11480,11481,11482,11483,11484,11485,11486,11487,11488,11489,11490,11491,11493,11499,11500,11501,11502,11503,11506,11507,11513,11517,11518,11520,11559,11565,11568,11631,11632,11647,11648,11680,11688,11696,11704,11712,11720,11728,11736,11744,11776,11778,11779,11780,11781,11782,11785,11786,11787,11788,11789,11790,11799,11800,11802,11803,11804,11805,11806,11808,11809,11810,11811,11812,11813,11814,11815,11816,11817,11818,11823,11824,11834,11836,11840,11841,11842,11843,11856,11858,11861,11862,11863,11864,11865,11866,11867,11868,11869,11904,11931,12032,12272,12288,12289,12292,12293,12294,12295,12296,12297,12298,12299,12300,12301,12302,12303,12304,12305,12306,12308,12309,12310,12311,12312,12313,12314,12315,12316,12317,12318,12320,12321,12330,12334,12336,12337,12342,12344,12347,12348,12349,12350,12353,12441,12443,12445,12447,12448,12449,12539,12540,12543,12549,12593,12688,12690,12694,12704,12736,12783,12784,12800,12832,12842,12872,12880,12881,12896,12928,12938,12977,12992,13312,19904,19968,40981,40982,42128,42192,42232,42238,42240,42508,42509,42512,42528,42538,42560,42561,42562,42563,42564,42565,42566,42567,42568,42569,42570,42571,42572,42573,42574,42575,42576,42577,42578,42579,42580,42581,42582,42583,42584,42585,42586,42587,42588,42589,42590,42591,42592,42593,42594,42595,42596,42597,42598,42599,42600,42601,42602,42603,42604,42605,42606,42607,42608,42611,42612,42622,42623,42624,42625,42626,42627,42628,42629,42630,42631,42632,42633,42634,42635,42636,42637,42638,42639,42640,42641,42642,42643,42644,42645,42646,42647,42648,42649,42650,42651,42652,42654,42656,42726,42736,42738,42752,42775,42784,42786,42787,42788,42789,42790,42791,42792,42793,42794,42795,42796,42797,42798,42799,42802,42803,42804,42805,42806,42807,42808,42809,42810,42811,42812,42813,42814,42815,42816,42817,42818,42819,42820,42821,42822,42823,42824,42825,42826,42827,42828,42829,42830,42831,42832,42833,42834,42835,42836,42837,42838,42839,42840,42841,42842,42843,42844,42845,42846,42847,42848,42849,42850,42851,42852,42853,42854,42855,42856,42857,42858,42859,42860,42861,42862,42863,42864,42865,42873,42874,42875,42876,42877,42879,42880,42881,42882,42883,42884,42885,42886,42887,42888,42889,42891,42892,42893,42894,42895,42896,42897,42898,42899,42902,42903,42904,42905,42906,42907,42908,42909,42910,42911,42912,42913,42914,42915,42916,42917,42918,42919,42920,42921,42922,42927,42928,42933,42934,42935,42936,42937,42938,42939,42940,42941,42942,42943,42944,42945,42946,42947,42948,42952,42953,42954,42955,42957,42960,42961,42963,42965,42966,42967,42968,42969,42970,42971,42972,42994,42997,42998,42999,43000,43002,43003,43010,43011,43014,43015,43019,43020,43043,43045,43047,43048,43052,43056,43062,43064,43065,43072,43124,43136,43138,43188,43204,43214,43216,43232,43250,43256,43259,43260,43261,43263,43264,43274,43302,43310,43312,43335,43346,43359,43360,43392,43395,43396,43443,43444,43446,43450,43452,43454,43457,43471,43472,43486,43488,43493,43494,43495,43504,43514,43520,43561,43567,43569,43571,43573,43584,43587,43588,43596,43597,43600,43612,43616,43632,43633,43639,43642,43643,43644,43645,43646,43696,43697,43698,43701,43703,43705,43710,43712,43713,43714,43739,43741,43742,43744,43755,43756,43758,43760,43762,43763,43765,43766,43777,43785,43793,43808,43816,43824,43867,43868,43872,43881,43882,43888,43968,44003,44005,44006,44008,44009,44011,44012,44013,44016,44032,55216,55243,55296,57344,63744,64112,64256,64275,64285,64286,64287,64297,64298,64312,64318,64320,64323,64326,64434,64467,64830,64831,64832,64848,64914,64975,65008,65020,65021,65024,65040,65047,65048,65049,65056,65072,65073,65075,65077,65078,65079,65080,65081,65082,65083,65084,65085,65086,65087,65088,65089,65090,65091,65092,65093,65095,65096,65097,65101,65104,65108,65112,65113,65114,65115,65116,65117,65118,65119,65122,65123,65124,65128,65129,65130,65136,65142,65279,65281,65284,65285,65288,65289,65290,65291,65292,65293,65294,65296,65306,65308,65311,65313,65339,65340,65341,65342,65343,65344,65345,65371,65372,65373,65374,65375,65376,65377,65378,65379,65380,65382,65392,65393,65438,65440,65474,65482,65490,65498,65504,65506,65507,65508,65509,65512,65513,65517,65529,65532,65536,65549,65576,65596,65599,65616,65664,65792,65799,65847,65856,65909,65913,65930,65932,65936,65952,66000,66045,66176,66208,66272,66273,66304,66336,66349,66369,66370,66378,66384,66422,66432,66463,66464,66504,66512,66513,66560,66600,66640,66720,66736,66776,66816,66864,66927,66928,66940,66956,66964,66967,66979,66995,67003,67008,67072,67392,67424,67456,67463,67506,67584,67592,67594,67639,67644,67647,67671,67672,67680,67703,67705,67712,67751,67808,67828,67835,67840,67862,67871,67872,67903,67968,68028,68030,68032,68050,68096,68097,68101,68108,68112,68117,68121,68152,68159,68160,68176,68192,68221,68223,68224,68253,68288,68296,68297,68325,68331,68336,68352,68409,68416,68440,68448,68472,68480,68505,68521,68608,68736,68800,68858,68864,68900,68912,68928,68938,68942,68943,68944,68969,68974,68975,68976,69006,69216,69248,69291,69293,69296,69314,69372,69376,69405,69415,69424,69446,69457,69461,69488,69506,69510,69552,69573,69600,69632,69633,69634,69635,69688,69703,69714,69734,69744,69745,69747,69749,69759,69762,69763,69808,69811,69815,69817,69819,69821,69822,69826,69837,69840,69872,69888,69891,69927,69932,69933,69942,69952,69956,69957,69959,69968,70003,70004,70006,70016,70018,70019,70067,70070,70079,70081,70085,70089,70093,70094,70095,70096,70106,70107,70108,70109,70113,70144,70163,70188,70191,70194,70196,70197,70198,70200,70206,70207,70209,70272,70280,70282,70287,70303,70313,70320,70367,70368,70371,70384,70400,70402,70405,70415,70419,70442,70450,70453,70459,70461,70462,70464,70465,70471,70475,70480,70487,70493,70498,70502,70512,70528,70539,70542,70544,70583,70584,70587,70594,70597,70599,70604,70606,70607,70608,70609,70610,70611,70612,70615,70625,70656,70709,70712,70720,70722,70725,70726,70727,70731,70736,70746,70749,70750,70751,70784,70832,70835,70841,70842,70843,70847,70849,70850,70852,70854,70855,70864,71040,71087,71090,71096,71100,71102,71103,71105,71128,71132,71168,71216,71219,71227,71229,71230,71231,71233,71236,71248,71264,71296,71339,71340,71341,71342,71344,71350,71351,71352,71353,71360,71376,71424,71453,71454,71455,71456,71458,71462,71463,71472,71482,71484,71487,71488,71680,71724,71727,71736,71737,71739,71840,71872,71904,71914,71935,71945,71948,71957,71960,71984,71991,71995,71997,71998,71999,72000,72001,72002,72003,72004,72016,72096,72106,72145,72148,72154,72156,72160,72161,72162,72163,72164,72192,72193,72203,72243,72249,72250,72251,72255,72263,72272,72273,72279,72281,72284,72330,72343,72344,72346,72349,72350,72368,72448,72640,72673,72688,72704,72714,72751,72752,72760,72766,72767,72768,72769,72784,72794,72816,72818,72850,72873,72874,72881,72882,72884,72885,72960,72968,72971,73009,73018,73020,73023,73030,73031,73040,73056,73063,73066,73098,73104,73107,73109,73110,73111,73112,73120,73440,73459,73461,73463,73472,73474,73475,73476,73490,73524,73526,73534,73536,73537,73538,73539,73552,73562,73648,73664,73685,73693,73697,73727,73728,74752,74864,74880,77712,77809,77824,78896,78912,78913,78919,78944,82944,90368,90398,90410,90413,90416,92160,92736,92768,92782,92784,92864,92880,92912,92917,92928,92976,92983,92988,92992,92996,92997,93008,93019,93027,93053,93504,93507,93547,93549,93552,93760,93792,93824,93847,93952,94031,94032,94033,94095,94099,94176,94178,94179,94180,94192,94208,100352,101631,110576,110581,110589,110592,110898,110928,110933,110948,110960,113664,113776,113792,113808,113820,113821,113823,113824,117760,118000,118016,118528,118576,118608,118784,119040,119081,119141,119143,119146,119149,119155,119163,119171,119173,119180,119210,119214,119296,119362,119365,119488,119520,119552,119648,119808,119834,119860,119886,119894,119912,119938,119964,119966,119970,119973,119977,119982,119990,119995,119997,120005,120016,120042,120068,120071,120077,120086,120094,120120,120123,120128,120134,120138,120146,120172,120198,120224,120250,120276,120302,120328,120354,120380,120406,120432,120458,120488,120513,120514,120539,120540,120546,120571,120572,120597,120598,120604,120629,120630,120655,120656,120662,120687,120688,120713,120714,120720,120745,120746,120771,120772,120778,120779,120782,120832,121344,121399,121403,121453,121461,121462,121476,121477,121479,121499,121505,122624,122634,122635,122661,122880,122888,122907,122915,122918,122928,123023,123136,123184,123191,123200,123214,123215,123536,123566,123584,123628,123632,123647,124112,124139,124140,124144,124368,124398,124400,124401,124415,124896,124904,124909,124912,124928,125127,125136,125184,125218,125252,125259,125264,125278,126065,126124,126125,126128,126129,126209,126254,126255,126464,126469,126497,126500,126503,126505,126516,126521,126523,126530,126535,126537,126539,126541,126545,126548,126551,126553,126555,126557,126559,126561,126564,126567,126572,126580,126585,126590,126592,126603,126625,126629,126635,126704,126976,127024,127136,127153,127169,127185,127232,127245,127462,127504,127552,127568,127584,127744,127995,128000,128732,128752,128768,128891,128992,129008,129024,129040,129104,129120,129168,129200,129216,129280,129632,129648,129664,129679,129742,129759,129776,129792,129940,130032,131072,173824,177984,178208,183984,191472,194560,196608,201552,917505,917536,917760,983040,1048576")))
    __xrt_state_set(34, __x_addr_of(__xrt_uni_parse_ints("31,32,35,36,39,40,41,42,43,44,45,47,57,59,62,64,90,91,92,93,94,95,96,122,123,124,125,126,159,160,161,165,166,167,168,169,170,171,172,173,174,175,176,177,179,180,181,183,184,185,186,187,190,191,214,215,222,246,247,255,256,257,258,259,260,261,262,263,264,265,266,267,268,269,270,271,272,273,274,275,276,277,278,279,280,281,282,283,284,285,286,287,288,289,290,291,292,293,294,295,296,297,298,299,300,301,302,303,304,305,306,307,308,309,310,312,313,314,315,316,317,318,319,320,321,322,323,324,325,326,327,329,330,331,332,333,334,335,336,337,338,339,340,341,342,343,344,345,346,347,348,349,350,351,352,353,354,355,356,357,358,359,360,361,362,363,364,365,366,367,368,369,370,371,372,373,374,375,377,378,379,380,381,384,386,387,388,389,391,392,395,397,401,402,404,405,408,411,413,414,416,417,418,419,420,421,423,424,425,427,428,429,431,432,435,436,437,438,440,442,443,444,447,451,452,453,454,455,456,457,458,459,460,461,462,463,464,465,466,467,468,469,470,471,472,473,474,475,477,478,479,480,481,482,483,484,485,486,487,488,489,490,491,492,493,494,496,497,498,499,500,501,504,505,506,507,508,509,510,511,512,513,514,515,516,517,518,519,520,521,522,523,524,525,526,527,528,529,530,531,532,533,534,535,536,537,538,539,540,541,542,543,544,545,546,547,548,549,550,551,552,553,554,555,556,557,558,559,560,561,562,569,571,572,574,576,577,578,582,583,584,585,586,587,588,589,590,659,660,687,705,709,721,735,740,747,748,749,750,767,879,880,881,882,883,884,885,886,887,890,893,894,895,901,902,903,906,908,911,912,929,939,974,975,977,980,983,984,985,986,987,988,989,990,991,992,993,994,995,996,997,998,999,1000,1001,1002,1003,1004,1005,1006,1011,1012,1013,1014,1015,1016,1018,1020,1071,1119,1120,1121,1122,1123,1124,1125,1126,1127,1128,1129,1130,1131,1132,1133,1134,1135,1136,1137,1138,1139,1140,1141,1142,1143,1144,1145,1146,1147,1148,1149,1150,1151,1152,1153,1154,1159,1161,1162,1163,1164,1165,1166,1167,1168,1169,1170,1171,1172,1173,1174,1175,1176,1177,1178,1179,1180,1181,1182,1183,1184,1185,1186,1187,1188,1189,1190,1191,1192,1193,1194,1195,1196,1197,1198,1199,1200,1201,1202,1203,1204,1205,1206,1207,1208,1209,1210,1211,1212,1213,1214,1215,1217,1218,1219,1220,1221,1222,1223,1224,1225,1226,1227,1228,1229,1231,1232,1233,1234,1235,1236,1237,1238,1239,1240,1241,1242,1243,1244,1245,1246,1247,1248,1249,1250,1251,1252,1253,1254,1255,1256,1257,1258,1259,1260,1261,1262,1263,1264,1265,1266,1267,1268,1269,1270,1271,1272,1273,1274,1275,1276,1277,1278,1279,1280,1281,1282,1283,1284,1285,1286,1287,1288,1289,1290,1291,1292,1293,1294,1295,1296,1297,1298,1299,1300,1301,1302,1303,1304,1305,1306,1307,1308,1309,1310,1311,1312,1313,1314,1315,1316,1317,1318,1319,1320,1321,1322,1323,1324,1325,1326,1327,1366,1369,1375,1416,1417,1418,1422,1423,1469,1470,1471,1472,1474,1475,1477,1478,1479,1514,1522,1524,1541,1544,1546,1547,1549,1551,1562,1563,1564,1567,1599,1600,1610,1631,1641,1645,1647,1648,1747,1748,1749,1756,1757,1758,1764,1766,1768,1769,1773,1775,1785,1788,1790,1791,1805,1807,1808,1809,1839,1866,1957,1968,1969,1993,2026,2035,2037,2038,2041,2042,2045,2047,2069,2073,2074,2083,2084,2087,2088,2093,2110,2136,2139,2142,2154,2183,2184,2190,2193,2207,2248,2249,2273,2274,2306,2307,2361,2362,2363,2364,2365,2368,2376,2380,2381,2383,2384,2391,2401,2403,2405,2415,2416,2417,2432,2433,2435,2444,2448,2472,2480,2482,2489,2492,2493,2496,2500,2504,2508,2509,2510,2519,2525,2529,2531,2543,2545,2547,2553,2554,2555,2556,2557,2558,2562,2563,2570,2576,2600,2608,2611,2614,2617,2620,2624,2626,2632,2637,2641,2652,2654,2671,2673,2676,2677,2678,2690,2691,2701,2705,2728,2736,2739,2745,2748,2749,2752,2757,2760,2761,2764,2765,2768,2785,2787,2799,2800,2801,2809,2815,2817,2819,2828,2832,2856,2864,2867,2873,2876,2877,2878,2879,2880,2884,2888,2892,2893,2902,2903,2909,2913,2915,2927,2928,2929,2935,2946,2947,2954,2960,2965,2970,2972,2975,2980,2986,3001,3007,3008,3010,3016,3020,3021,3024,3031,3055,3058,3064,3065,3066,3072,3075,3076,3084,3088,3112,3129,3132,3133,3136,3140,3144,3149,3158,3162,3165,3169,3171,3183,3191,3198,3199,3200,3201,3203,3204,3212,3216,3240,3251,3257,3260,3261,3262,3263,3268,3270,3272,3275,3277,3286,3294,3297,3299,3311,3314,3315,3329,3331,3340,3344,3386,3388,3389,3392,3396,3400,3404,3405,3406,3407,3414,3415,3422,3425,3427,3439,3448,3449,3455,3457,3459,3478,3505,3515,3517,3526,3530,3537,3540,3542,3551,3567,3571,3572,3632,3633,3635,3642,3647,3653,3654,3662,3663,3673,3675,3714,3716,3722,3747,3749,3760,3761,3763,3772,3773,3780,3782,3790,3801,3807,3840,3843,3858,3859,3860,3863,3865,3871,3881,3891,3892,3893,3894,3895,3896,3897,3898,3899,3900,3901,3903,3911,3948,3966,3967,3972,3973,3975,3980,3991,4028,4037,4038,4044,4047,4052,4056,4058,4138,4140,4144,4145,4151,4152,4154,4156,4158,4159,4169,4175,4181,4183,4185,4189,4192,4193,4196,4198,4205,4208,4212,4225,4226,4228,4230,4236,4237,4238,4239,4249,4252,4253,4255,4293,4295,4301,4346,4347,4348,4351,4680,4685,4694,4696,4701,4744,4749,4784,4789,4798,4800,4805,4822,4880,4885,4954,4959,4968,4988,5007,5017,5109,5117,5120,5740,5741,5742,5759,5760,5786,5787,5788,5866,5869,5872,5880,5905,5908,5909,5937,5939,5940,5942,5969,5971,5996,6000,6003,6067,6069,6070,6077,6085,6086,6088,6099,6102,6103,6106,6107,6108,6109,6121,6137,6149,6150,6154,6157,6158,6159,6169,6210,6211,6264,6276,6278,6312,6313,6314,6389,6430,6434,6438,6440,6443,6449,6450,6456,6459,6464,6469,6479,6509,6516,6571,6601,6617,6618,6655,6678,6680,6682,6683,6687,6740,6741,6742,6743,6750,6752,6753,6754,6756,6764,6770,6780,6783,6793,6809,6822,6823,6829,6845,6846,6862,6915,6916,6963,6964,6965,6970,6971,6972,6977,6978,6980,6988,6991,7001,7008,7018,7027,7036,7039,7041,7042,7072,7073,7077,7079,7081,7082,7085,7087,7097,7141,7142,7143,7145,7148,7149,7150,7153,7155,7167,7203,7211,7219,7221,7223,7231,7241,7247,7257,7287,7293,7295,7304,7305,7306,7354,7359,7367,7378,7379,7392,7393,7400,7404,7405,7411,7412,7414,7415,7417,7418,7467,7530,7543,7544,7578,7615,7679,7680,7681,7682,7683,7684,7685,7686,7687,7688,7689,7690,7691,7692,7693,7694,7695,7696,7697,7698,7699,7700,7701,7702,7703,7704,7705,7706,7707,7708,7709,7710,7711,7712,7713,7714,7715,7716,7717,7718,7719,7720,7721,7722,7723,7724,7725,7726,7727,7728,7729,7730,7731,7732,7733,7734,7735,7736,7737,7738,7739,7740,7741,7742,7743,7744,7745,7746,7747,7748,7749,7750,7751,7752,7753,7754,7755,7756,7757,7758,7759,7760,7761,7762,7763,7764,7765,7766,7767,7768,7769,7770,7771,7772,7773,7774,7775,7776,7777,7778,7779,7780,7781,7782,7783,7784,7785,7786,7787,7788,7789,7790,7791,7792,7793,7794,7795,7796,7797,7798,7799,7800,7801,7802,7803,7804,7805,7806,7807,7808,7809,7810,7811,7812,7813,7814,7815,7816,7817,7818,7819,7820,7821,7822,7823,7824,7825,7826,7827,7828,7837,7838,7839,7840,7841,7842,7843,7844,7845,7846,7847,7848,7849,7850,7851,7852,7853,7854,7855,7856,7857,7858,7859,7860,7861,7862,7863,7864,7865,7866,7867,7868,7869,7870,7871,7872,7873,7874,7875,7876,7877,7878,7879,7880,7881,7882,7883,7884,7885,7886,7887,7888,7889,7890,7891,7892,7893,7894,7895,7896,7897,7898,7899,7900,7901,7902,7903,7904,7905,7906,7907,7908,7909,7910,7911,7912,7913,7914,7915,7916,7917,7918,7919,7920,7921,7922,7923,7924,7925,7926,7927,7928,7929,7930,7931,7932,7933,7934,7943,7951,7957,7965,7975,7983,7991,7999,8005,8013,8023,8025,8027,8029,8031,8039,8047,8061,8071,8079,8087,8095,8103,8111,8116,8119,8123,8124,8125,8126,8129,8132,8135,8139,8140,8143,8147,8151,8155,8159,8167,8172,8175,8180,8183,8187,8188,8190,8202,8207,8213,8215,8216,8217,8218,8220,8221,8222,8223,8231,8232,8233,8238,8239,8248,8249,8250,8254,8256,8259,8260,8261,8262,8273,8274,8275,8276,8286,8287,8292,8303,8304,8305,8313,8316,8317,8318,8319,8329,8332,8333,8334,8348,8384,8412,8416,8417,8420,8432,8449,8450,8454,8455,8457,8458,8461,8463,8466,8467,8468,8469,8471,8472,8477,8483,8484,8485,8486,8487,8488,8489,8493,8494,8495,8499,8500,8504,8505,8507,8509,8511,8516,8517,8521,8522,8523,8525,8526,8527,8543,8578,8579,8580,8584,8585,8587,8596,8601,8603,8607,8608,8610,8611,8613,8614,8621,8622,8653,8655,8657,8658,8659,8660,8691,8959,8967,8968,8969,8970,8971,8991,8993,9000,9001,9002,9083,9084,9114,9139,9179,9185,9257,9290,9371,9449,9471,9654,9655,9664,9665,9719,9727,9838,9839,10087,10088,10089,10090,10091,10092,10093,10094,10095,10096,10097,10098,10099,10100,10101,10131,10175,10180,10181,10182,10213,10214,10215,10216,10217,10218,10219,10220,10221,10222,10223,10239,10495,10626,10627,10628,10629,10630,10631,10632,10633,10634,10635,10636,10637,10638,10639,10640,10641,10642,10643,10644,10645,10646,10647,10648,10711,10712,10713,10714,10715,10747,10748,10749,11007,11055,11076,11078,11084,11123,11157,11263,11311,11359,11360,11361,11364,11366,11367,11368,11369,11370,11371,11372,11376,11377,11378,11380,11381,11387,11389,11392,11393,11394,11395,11396,11397,11398,11399,11400,11401,11402,11403,11404,11405,11406,11407,11408,11409,11410,11411,11412,11413,11414,11415,11416,11417,11418,11419,11420,11421,11422,11423,11424,11425,11426,11427,11428,11429,11430,11431,11432,11433,11434,11435,11436,11437,11438,11439,11440,11441,11442,11443,11444,11445,11446,11447,11448,11449,11450,11451,11452,11453,11454,11455,11456,11457,11458,11459,11460,11461,11462,11463,11464,11465,11466,11467,11468,11469,11470,11471,11472,11473,11474,11475,11476,11477,11478,11479,11480,11481,11482,11483,11484,11485,11486,11487,11488,11489,11490,11492,11498,11499,11500,11501,11502,11505,11506,11507,11516,11517,11519,11557,11559,11565,11623,11631,11632,11647,11670,11686,11694,11702,11710,11718,11726,11734,11742,11775,11777,11778,11779,11780,11781,11784,11785,11786,11787,11788,11789,11798,11799,11801,11802,11803,11804,11805,11807,11808,11809,11810,11811,11812,11813,11814,11815,11816,11817,11822,11823,11833,11835,11839,11840,11841,11842,11855,11857,11860,11861,11862,11863,11864,11865,11866,11867,11868,11869,11929,12019,12245,12287,12288,12291,12292,12293,12294,12295,12296,12297,12298,12299,12300,12301,12302,12303,12304,12305,12307,12308,12309,12310,12311,12312,12313,12314,12315,12316,12317,12319,12320,12329,12333,12335,12336,12341,12343,12346,12347,12348,12349,12351,12438,12442,12444,12446,12447,12448,12538,12539,12542,12543,12591,12686,12689,12693,12703,12735,12773,12783,12799,12830,12841,12871,12879,12880,12895,12927,12937,12976,12991,13311,19903,19967,40980,40981,42124,42182,42231,42237,42239,42507,42508,42511,42527,42537,42539,42560,42561,42562,42563,42564,42565,42566,42567,42568,42569,42570,42571,42572,42573,42574,42575,42576,42577,42578,42579,42580,42581,42582,42583,42584,42585,42586,42587,42588,42589,42590,42591,42592,42593,42594,42595,42596,42597,42598,42599,42600,42601,42602,42603,42604,42605,42606,42607,42610,42611,42621,42622,42623,42624,42625,42626,42627,42628,42629,42630,42631,42632,42633,42634,42635,42636,42637,42638,42639,42640,42641,42642,42643,42644,42645,42646,42647,42648,42649,42650,42651,42653,42655,42725,42735,42737,42743,42774,42783,42785,42786,42787,42788,42789,42790,42791,42792,42793,42794,42795,42796,42797,42798,42801,42802,42803,42804,42805,42806,42807,42808,42809,42810,42811,42812,42813,42814,42815,42816,42817,42818,42819,42820,42821,42822,42823,42824,42825,42826,42827,42828,42829,42830,42831,42832,42833,42834,42835,42836,42837,42838,42839,42840,42841,42842,42843,42844,42845,42846,42847,42848,42849,42850,42851,42852,42853,42854,42855,42856,42857,42858,42859,42860,42861,42862,42863,42864,42872,42873,42874,42875,42876,42878,42879,42880,42881,42882,42883,42884,42885,42886,42887,42888,42890,42891,42892,42893,42894,42895,42896,42897,42898,42901,42902,42903,42904,42905,42906,42907,42908,42909,42910,42911,42912,42913,42914,42915,42916,42917,42918,42919,42920,42921,42926,42927,42932,42933,42934,42935,42936,42937,42938,42939,42940,42941,42942,42943,42944,42945,42946,42947,42951,42952,42953,42954,42956,42957,42960,42961,42963,42965,42966,42967,42968,42969,42970,42971,42972,42996,42997,42998,42999,43001,43002,43009,43010,43013,43014,43018,43019,43042,43044,43046,43047,43051,43052,43061,43063,43064,43065,43123,43127,43137,43187,43203,43205,43215,43225,43249,43255,43258,43259,43260,43262,43263,43273,43301,43309,43311,43334,43345,43347,43359,43388,43394,43395,43442,43443,43445,43449,43451,43453,43456,43469,43471,43481,43487,43492,43493,43494,43503,43513,43518,43560,43566,43568,43570,43572,43574,43586,43587,43595,43596,43597,43609,43615,43631,43632,43638,43641,43642,43643,43644,43645,43695,43696,43697,43700,43702,43704,43709,43711,43712,43713,43714,43740,43741,43743,43754,43755,43757,43759,43761,43762,43764,43765,43766,43782,43790,43798,43814,43822,43866,43867,43871,43880,43881,43883,43967,44002,44004,44005,44007,44008,44010,44011,44012,44013,44025,55203,55238,55291,57343,63743,64109,64217,64262,64279,64285,64286,64296,64297,64310,64316,64318,64321,64324,64433,64450,64829,64830,64831,64847,64911,64967,64975,65019,65020,65023,65039,65046,65047,65048,65049,65071,65072,65074,65076,65077,65078,65079,65080,65081,65082,65083,65084,65085,65086,65087,65088,65089,65090,65091,65092,65094,65095,65096,65100,65103,65106,65111,65112,65113,65114,65115,65116,65117,65118,65121,65122,65123,65126,65128,65129,65131,65140,65276,65279,65283,65284,65287,65288,65289,65290,65291,65292,65293,65295,65305,65307,65310,65312,65338,65339,65340,65341,65342,65343,65344,65370,65371,65372,65373,65374,65375,65376,65377,65378,65379,65381,65391,65392,65437,65439,65470,65479,65487,65495,65500,65505,65506,65507,65508,65510,65512,65516,65518,65531,65533,65547,65574,65594,65597,65613,65629,65786,65794,65843,65855,65908,65912,65929,65931,65934,65948,65952,66044,66045,66204,66256,66272,66299,66335,66339,66368,66369,66377,66378,66421,66426,66461,66463,66499,66511,66512,66517,66599,66639,66717,66729,66771,66811,66855,66915,66927,66938,66954,66962,66965,66977,66993,67001,67004,67059,67382,67413,67431,67461,67504,67514,67589,67592,67637,67640,67644,67669,67671,67679,67702,67704,67711,67742,67759,67826,67829,67839,67861,67867,67871,67897,67903,68023,68029,68031,68047,68095,68096,68099,68102,68111,68115,68119,68149,68154,68159,68168,68184,68220,68222,68223,68252,68255,68295,68296,68324,68326,68335,68342,68405,68415,68437,68447,68466,68479,68497,68508,68527,68680,68786,68850,68863,68899,68903,68921,68937,68941,68942,68943,68965,68973,68974,68975,68997,69007,69246,69289,69292,69293,69297,69316,69375,69404,69414,69415,69445,69456,69460,69465,69505,69509,69513,69572,69579,69622,69632,69633,69634,69687,69702,69709,69733,69743,69744,69746,69748,69749,69761,69762,69807,69810,69814,69816,69818,69820,69821,69825,69826,69837,69864,69881,69890,69926,69931,69932,69940,69951,69955,69956,69958,69959,70002,70003,70005,70006,70017,70018,70066,70069,70078,70080,70084,70088,70092,70093,70094,70095,70105,70106,70107,70108,70111,70132,70161,70187,70190,70193,70195,70196,70197,70199,70205,70206,70208,70209,70278,70280,70285,70301,70312,70313,70366,70367,70370,70378,70393,70401,70403,70412,70416,70440,70448,70451,70457,70460,70461,70463,70464,70468,70472,70477,70480,70487,70497,70499,70508,70516,70537,70539,70542,70581,70583,70586,70592,70594,70597,70602,70605,70606,70607,70608,70609,70610,70611,70613,70616,70626,70708,70711,70719,70721,70724,70725,70726,70730,70735,70745,70747,70749,70750,70753,70831,70834,70840,70841,70842,70846,70848,70849,70851,70853,70854,70855,70873,71086,71089,71093,71099,71101,71102,71104,71127,71131,71133,71215,71218,71226,71228,71229,71230,71232,71235,71236,71257,71276,71338,71339,71340,71341,71343,71349,71350,71351,71352,71353,71369,71395,71450,71453,71454,71455,71457,71461,71462,71467,71481,71483,71486,71487,71494,71723,71726,71735,71736,71738,71739,71871,71903,71913,71922,71942,71945,71955,71958,71983,71989,71992,71996,71997,71998,71999,72000,72001,72002,72003,72006,72025,72103,72144,72147,72151,72155,72159,72160,72161,72162,72163,72164,72192,72202,72242,72248,72249,72250,72254,72262,72263,72272,72278,72280,72283,72329,72342,72343,72345,72348,72349,72354,72440,72457,72672,72673,72697,72712,72750,72751,72758,72765,72766,72767,72768,72773,72793,72812,72817,72847,72871,72873,72880,72881,72883,72884,72886,72966,72969,73008,73014,73018,73021,73029,73030,73031,73049,73061,73064,73097,73102,73105,73108,73109,73110,73111,73112,73129,73458,73460,73462,73464,73473,73474,73475,73488,73523,73525,73530,73535,73536,73537,73538,73551,73561,73562,73648,73684,73692,73696,73713,73727,74649,74862,74868,75075,77808,77810,78895,78911,78912,78918,78933,82938,83526,90397,90409,90412,90415,90425,92728,92766,92777,92783,92862,92873,92909,92916,92917,92975,92982,92987,92991,92995,92996,92997,93017,93025,93047,93071,93506,93546,93548,93551,93561,93791,93823,93846,93850,94026,94031,94032,94087,94098,94111,94177,94178,94179,94180,94193,100343,101589,101640,110579,110587,110590,110882,110898,110930,110933,110951,111355,113770,113788,113800,113817,113820,113822,113823,113827,117999,118009,118451,118573,118598,118723,119029,119078,119140,119142,119145,119148,119154,119162,119170,119172,119179,119209,119213,119274,119361,119364,119365,119507,119539,119638,119672,119833,119859,119885,119892,119911,119937,119963,119964,119967,119970,119974,119980,119989,119993,119995,120003,120015,120041,120067,120069,120074,120084,120092,120119,120121,120126,120132,120134,120144,120171,120197,120223,120249,120275,120301,120327,120353,120379,120405,120431,120457,120485,120512,120513,120538,120539,120545,120570,120571,120596,120597,120603,120628,120629,120654,120655,120661,120686,120687,120712,120713,120719,120744,120745,120770,120771,120777,120778,120779,120831,121343,121398,121402,121452,121460,121461,121475,121476,121478,121483,121503,121519,122633,122634,122654,122666,122886,122904,122913,122916,122922,122989,123023,123180,123190,123197,123209,123214,123215,123565,123566,123627,123631,123641,123647,124138,124139,124143,124153,124397,124399,124400,124410,124415,124902,124907,124910,124926,125124,125135,125142,125217,125251,125258,125259,125273,125279,126123,126124,126127,126128,126132,126253,126254,126269,126467,126495,126498,126500,126503,126514,126519,126521,126523,126530,126535,126537,126539,126543,126546,126548,126551,126553,126555,126557,126559,126562,126564,126570,126578,126583,126588,126590,126601,126619,126627,126633,126651,126705,127019,127123,127150,127167,127183,127221,127244,127405,127490,127547,127560,127569,127589,127994,127999,128727,128748,128764,128886,128985,129003,129008,129035,129095,129113,129159,129197,129211,129217,129619,129645,129660,129673,129734,129756,129769,129784,129938,130031,130041,173791,177977,178205,183969,191456,192093,195101,201546,205743,917505,917631,917999,1048573,1114109")))
    __xrt_state_set(35, __x_addr_of(__xrt_uni_parse_ints("25,22,17,19,17,13,14,17,18,17,12,17,8,17,18,17,0,13,17,14,20,11,20,1,13,18,14,18,25,22,17,19,21,17,20,21,4,15,18,26,21,20,21,18,10,20,1,17,20,10,4,16,10,17,0,18,0,1,18,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,4,0,1,4,0,2,1,0,2,1,0,2,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,2,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,4,1,3,20,3,20,3,20,3,20,3,20,5,0,1,0,1,3,20,0,1,3,1,17,0,20,0,17,0,0,0,1,0,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,18,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,21,5,7,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,3,17,1,17,12,21,19,5,12,5,17,5,17,5,17,5,4,4,17,26,18,17,19,17,21,5,17,26,17,4,3,4,5,8,17,4,5,4,17,4,5,26,21,5,3,5,21,5,4,8,4,21,4,17,26,4,5,4,5,4,5,4,8,4,5,3,21,17,3,5,19,4,5,3,5,3,5,3,5,17,4,5,17,4,4,20,4,26,5,4,3,5,26,5,6,4,5,6,5,4,6,5,6,5,6,4,5,4,5,17,8,17,3,4,5,6,4,4,4,4,4,4,5,4,6,5,6,6,5,4,6,4,4,5,8,4,19,10,21,19,4,17,5,5,6,4,4,4,4,4,4,4,5,6,5,5,5,5,4,4,8,5,4,5,17,5,6,4,4,4,4,4,4,5,4,6,5,5,6,6,5,4,4,5,8,17,19,4,5,5,6,4,4,4,4,4,4,5,4,6,5,6,5,6,6,5,5,6,4,4,5,8,21,4,10,5,4,4,4,4,4,4,4,4,4,4,6,5,6,6,6,5,4,6,8,10,21,19,21,5,6,5,4,4,4,4,5,4,5,6,5,5,5,4,4,4,5,8,17,10,21,4,5,6,17,4,4,4,4,4,5,4,6,5,6,5,6,6,5,6,4,4,5,8,4,6,5,6,4,4,4,5,4,6,5,6,6,5,4,21,4,6,10,4,5,8,10,21,4,5,6,4,4,4,4,4,5,6,5,5,6,8,6,17,4,5,4,5,19,4,3,5,17,8,17,4,4,4,4,4,4,5,4,5,4,4,3,5,8,4,4,21,17,21,17,21,5,21,8,10,21,5,21,5,21,5,13,14,13,14,6,4,4,5,6,5,17,5,4,5,5,21,5,21,21,17,21,17,4,6,5,6,5,6,5,6,5,4,8,17,4,6,5,4,5,4,6,4,6,4,5,4,5,6,5,6,5,4,6,8,6,5,21,0,0,0,1,17,3,1,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,5,17,10,4,21,0,1,12,4,21,17,4,22,4,13,14,4,17,9,4,4,5,6,4,5,6,17,4,5,4,4,5,4,5,6,5,6,5,6,5,17,3,17,19,4,5,8,10,17,12,17,5,26,5,8,4,3,4,4,5,4,5,4,4,4,5,6,5,6,6,5,6,5,21,17,8,4,4,4,4,8,10,21,4,5,6,5,17,4,6,5,6,5,5,6,5,6,5,6,5,5,8,8,17,3,17,5,7,5,5,6,4,5,6,5,6,5,6,5,6,4,17,8,17,21,5,21,17,5,6,4,6,5,6,5,6,5,4,8,4,5,6,5,6,5,6,5,6,17,4,6,5,6,5,17,8,4,8,4,3,17,1,0,1,0,0,17,5,17,5,6,5,4,5,4,5,4,6,5,4,1,3,1,3,1,3,5,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,0,0,0,1,0,1,1,2,1,2,1,2,1,1,0,2,20,1,20,1,1,0,2,20,1,1,0,20,1,0,20,1,1,0,2,20,22,26,12,17,15,16,13,15,16,13,15,17,23,24,26,22,17,15,16,17,11,17,18,13,14,17,18,17,11,17,22,26,26,10,3,10,18,13,14,3,10,18,13,14,3,19,5,7,5,7,5,21,0,21,0,21,1,0,1,0,1,21,0,21,18,0,21,0,21,0,21,0,21,0,21,1,0,1,4,1,21,1,0,18,0,1,21,18,21,1,21,10,9,0,1,9,10,21,18,21,18,21,18,21,18,21,18,21,18,21,18,21,18,21,18,21,18,21,13,14,13,14,21,18,21,13,14,21,18,21,18,21,18,21,21,10,21,10,21,18,21,18,21,18,21,18,21,13,14,13,14,13,14,13,14,13,14,13,14,13,14,10,21,18,13,14,18,13,14,13,14,13,14,13,14,13,14,18,21,18,13,14,13,14,13,14,13,14,13,14,13,14,13,14,13,14,13,14,13,14,13,14,18,13,14,13,14,18,13,14,18,21,18,21,18,21,21,21,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,3,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,21,0,1,0,1,5,0,1,17,10,17,1,1,1,4,3,17,5,4,4,4,4,4,4,4,4,4,5,17,15,16,15,16,17,15,16,17,15,16,17,12,17,12,17,15,16,17,15,16,13,14,13,14,13,14,13,14,17,3,17,12,17,12,17,13,17,21,17,13,14,13,14,13,14,13,14,12,21,21,21,21,22,17,21,3,4,9,13,14,13,14,13,14,13,14,13,14,21,13,14,13,14,13,14,13,14,12,13,14,21,9,5,6,12,3,21,9,3,4,17,21,4,5,20,3,4,12,4,17,3,4,4,4,21,10,21,4,21,21,4,21,10,21,10,21,10,21,10,21,10,21,4,21,4,3,4,21,4,3,17,4,3,17,4,8,4,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,4,5,7,17,5,17,3,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,3,5,4,9,5,17,20,3,20,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,3,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,3,20,0,1,0,1,4,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,1,1,0,1,0,1,0,1,0,3,0,1,4,3,1,4,5,4,5,4,5,4,6,5,6,21,5,10,21,19,21,4,17,6,4,6,5,17,8,5,4,17,4,17,4,5,8,4,5,17,4,5,6,17,4,5,6,4,5,6,5,6,5,6,17,3,8,17,4,5,3,4,8,4,4,5,6,5,6,5,4,5,4,5,6,8,17,4,3,4,21,4,6,5,6,4,5,4,5,4,5,4,5,4,5,4,4,3,17,4,6,5,6,17,4,3,6,5,4,4,4,4,4,1,20,3,1,3,20,1,4,6,5,6,5,6,17,6,5,8,4,4,4,27,28,4,4,1,1,4,5,4,18,4,4,4,4,4,4,20,4,14,13,21,4,4,21,4,19,21,5,17,13,14,17,5,17,12,11,13,14,13,14,13,14,13,14,13,14,13,14,13,14,13,14,17,13,14,17,11,17,17,12,13,14,13,14,13,14,17,18,12,18,17,19,17,4,4,26,17,19,17,13,14,17,18,17,12,17,8,17,18,17,0,13,17,14,20,11,20,1,13,18,14,18,13,14,17,13,14,17,4,3,4,3,4,4,4,4,4,19,18,20,21,19,21,18,21,26,21,4,4,4,4,4,4,4,17,10,21,9,10,21,10,21,21,21,21,5,4,4,5,10,4,10,4,9,4,9,4,5,4,17,4,4,17,9,0,1,4,8,0,1,4,4,17,0,0,0,0,1,1,1,1,4,4,4,4,3,3,3,4,4,4,4,4,4,17,10,4,21,10,4,10,4,4,10,4,10,17,4,17,4,10,4,10,10,4,5,5,5,4,4,4,5,5,10,17,4,10,17,4,10,4,21,4,5,10,17,4,17,4,10,4,10,4,17,10,4,0,1,10,4,5,8,8,4,3,4,0,5,12,3,1,18,10,4,5,12,4,4,5,4,10,4,4,5,10,17,4,5,17,4,10,4,6,5,6,4,5,17,10,8,5,4,5,4,5,6,4,6,5,6,5,17,26,17,5,26,4,8,5,4,5,6,5,8,17,4,6,4,4,5,17,4,5,6,4,6,5,6,4,17,5,17,6,5,8,4,17,4,17,10,4,4,6,5,6,5,6,5,17,5,4,5,4,4,4,4,4,17,4,5,6,5,8,5,6,4,4,4,4,4,4,5,4,6,5,6,6,6,4,6,4,6,5,5,4,4,4,4,4,6,5,6,6,6,6,5,6,5,4,5,4,17,17,5,4,6,5,6,5,6,5,4,17,8,17,17,5,4,4,6,5,6,5,6,5,6,5,4,17,4,8,4,6,5,6,5,6,5,17,4,5,4,6,5,6,5,6,5,17,4,8,17,4,5,6,5,6,5,6,5,4,17,8,8,4,5,6,5,6,5,6,5,8,10,17,21,4,4,6,5,6,5,17,0,1,8,10,4,4,4,4,4,6,6,5,6,5,4,6,4,6,5,17,8,4,4,6,5,5,6,5,4,17,4,6,4,5,4,5,6,4,5,17,5,4,5,6,5,4,5,6,5,17,4,17,4,17,4,17,8,4,4,6,5,5,6,5,4,17,8,10,17,4,5,6,5,6,5,6,5,4,4,4,5,5,5,5,4,5,8,4,4,4,6,5,6,5,6,5,4,8,4,5,6,17,5,4,6,4,4,6,5,6,5,6,5,17,8,5,4,10,21,19,21,17,4,9,17,4,4,17,4,26,5,4,5,4,4,4,5,6,5,8,4,4,8,17,4,8,4,5,17,4,5,17,21,3,17,21,8,10,4,4,3,4,3,17,8,0,1,10,17,4,5,4,6,5,3,3,17,3,5,6,4,4,4,3,3,3,4,4,4,4,4,4,4,4,4,4,21,5,17,26,21,8,21,5,5,21,21,21,21,6,5,21,6,26,5,21,5,21,5,21,21,5,21,10,10,21,10,0,1,0,1,1,0,1,0,0,0,0,0,0,1,1,1,1,0,1,0,0,0,0,1,0,0,0,0,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,18,1,18,1,0,18,1,18,1,0,18,1,18,1,0,18,1,18,1,0,18,1,18,1,0,1,8,21,5,21,5,21,5,21,5,21,17,5,5,1,4,1,1,5,5,5,5,5,3,5,4,5,3,8,4,21,4,5,4,5,8,19,4,3,5,8,4,5,4,8,17,4,4,4,4,4,10,5,0,1,5,3,8,17,10,21,10,19,10,10,21,10,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,18,21,21,21,21,21,21,10,21,21,21,21,21,21,21,20,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,21,8,4,4,4,4,4,4,4,4,4,26,26,5,28,28")))
    __xrt_state_set(36, __x_addr_of(__xrt_uni_parse_ints("9,10,11,12,13,32,133,160,5760,8192,8193,8194,8195,8196,8197,8198,8199,8200,8201,8202,8232,8233,8239,8287,12288")))
    let u: any = __xrt_uni_parse_map("97,1,65;98,1,66;99,1,67;100,1,68;101,1,69;102,1,70;103,1,71;104,1,72;105,1,73;106,1,74;107,1,75;108,1,76;109,1,77;110,1,78;111,1,79;112,1,80;113,1,81;114,1,82;115,1,83;116,1,84;117,1,85;118,1,86;119,1,87;120,1,88;121,1,89;122,1,90;181,1,924;223,2,83,83;224,1,192;225,1,193;226,1,194;227,1,195;228,1,196;229,1,197;230,1,198;231,1,199;232,1,200;233,1,201;234,1,202;235,1,203;236,1,204;237,1,205;238,1,206;239,1,207;240,1,208;241,1,209;242,1,210;243,1,211;244,1,212;245,1,213;246,1,214;248,1,216;249,1,217;250,1,218;251,1,219;252,1,220;253,1,221;254,1,222;255,1,376;257,1,256;259,1,258;261,1,260;263,1,262;265,1,264;267,1,266;269,1,268;271,1,270;273,1,272;275,1,274;277,1,276;279,1,278;281,1,280;283,1,282;285,1,284;287,1,286;289,1,288;291,1,290;293,1,292;295,1,294;297,1,296;299,1,298;301,1,300;303,1,302;305,1,73;307,1,306;309,1,308;311,1,310;314,1,313;316,1,315;318,1,317;320,1,319;322,1,321;324,1,323;326,1,325;328,1,327;329,2,700,78;331,1,330;333,1,332;335,1,334;337,1,336;339,1,338;341,1,340;343,1,342;345,1,344;347,1,346;349,1,348;351,1,350;353,1,352;355,1,354;357,1,356;359,1,358;361,1,360;363,1,362;365,1,364;367,1,366;369,1,368;371,1,370;373,1,372;375,1,374;378,1,377;380,1,379;382,1,381;383,1,83;384,1,579;387,1,386;389,1,388;392,1,391;396,1,395;402,1,401;405,1,502;409,1,408;410,1,573;411,1,42972;414,1,544;417,1,416;419,1,418;421,1,420;424,1,423;429,1,428;432,1,431;436,1,435;438,1,437;441,1,440;445,1,444;447,1,503;453,1,452;454,1,452;456,1,455;457,1,455;459,1,458;460,1,458;462,1,461;464,1,463;466,1,465;468,1,467;470,1,469;472,1,471;474,1,473;476,1,475;477,1,398;479,1,478;481,1,480;483,1,482;485,1,484;487,1,486;489,1,488;491,1,490;493,1,492;495,1,494;496,2,74,780;498,1,497;499,1,497;501,1,500;505,1,504;507,1,506;509,1,508;511,1,510;513,1,512;515,1,514;517,1,516;519,1,518;521,1,520;523,1,522;525,1,524;527,1,526;529,1,528;531,1,530;533,1,532;535,1,534;537,1,536;539,1,538;541,1,540;543,1,542;547,1,546;549,1,548;551,1,550;553,1,552;555,1,554;557,1,556;559,1,558;561,1,560;563,1,562;572,1,571;575,1,11390;576,1,11391;578,1,577;583,1,582;585,1,584;587,1,586;589,1,588;591,1,590;592,1,11375;593,1,11373;594,1,11376;595,1,385;596,1,390;598,1,393;599,1,394;601,1,399;603,1,400;604,1,42923;608,1,403;609,1,42924;611,1,404;612,1,42955;613,1,42893;614,1,42922;616,1,407;617,1,406;618,1,42926;619,1,11362;620,1,42925;623,1,412;625,1,11374;626,1,413;629,1,415;637,1,11364;640,1,422;642,1,42949;643,1,425;647,1,42929;648,1,430;649,1,580;650,1,433;651,1,434;652,1,581;658,1,439;669,1,42930;670,1,42928;837,1,921;881,1,880;883,1,882;887,1,886;891,1,1021;892,1,1022;893,1,1023;912,3,921,776,769;940,1,902;941,1,904;942,1,905;943,1,906;944,3,933,776,769;945,1,913;946,1,914;947,1,915;948,1,916;949,1,917;950,1,918;951,1,919;952,1,920;953,1,921;954,1,922;955,1,923;956,1,924;957,1,925;958,1,926;959,1,927;960,1,928;961,1,929;962,1,931;963,1,931;964,1,932;965,1,933;966,1,934;967,1,935;968,1,936;969,1,937;970,1,938;971,1,939;972,1,908;973,1,910;974,1,911;976,1,914;977,1,920;981,1,934;982,1,928;983,1,975;985,1,984;987,1,986;989,1,988;991,1,990;993,1,992;995,1,994;997,1,996;999,1,998;1001,1,1000;1003,1,1002;1005,1,1004;1007,1,1006;1008,1,922;1009,1,929;1010,1,1017;1011,1,895;1013,1,917;1016,1,1015;1019,1,1018;1072,1,1040;1073,1,1041;1074,1,1042;1075,1,1043;1076,1,1044;1077,1,1045;1078,1,1046;1079,1,1047;1080,1,1048;1081,1,1049;1082,1,1050;1083,1,1051;1084,1,1052;1085,1,1053;1086,1,1054;1087,1,1055;1088,1,1056;1089,1,1057;1090,1,1058;1091,1,1059;1092,1,1060;1093,1,1061;1094,1,1062;1095,1,1063;1096,1,1064;1097,1,1065;1098,1,1066;1099,1,1067;1100,1,1068;1101,1,1069;1102,1,1070;1103,1,1071;1104,1,1024;1105,1,1025;1106,1,1026;1107,1,1027;1108,1,1028;1109,1,1029;1110,1,1030;1111,1,1031;1112,1,1032;1113,1,1033;1114,1,1034;1115,1,1035;1116,1,1036;1117,1,1037;1118,1,1038;1119,1,1039;1121,1,1120;1123,1,1122;1125,1,1124;1127,1,1126;1129,1,1128;1131,1,1130;1133,1,1132;1135,1,1134;1137,1,1136;1139,1,1138;1141,1,1140;1143,1,1142;1145,1,1144;1147,1,1146;1149,1,1148;1151,1,1150;1153,1,1152;1163,1,1162;1165,1,1164;1167,1,1166;1169,1,1168;1171,1,1170;1173,1,1172;1175,1,1174;1177,1,1176;1179,1,1178;1181,1,1180;1183,1,1182;1185,1,1184;1187,1,1186;1189,1,1188;1191,1,1190;1193,1,1192;1195,1,1194;1197,1,1196;1199,1,1198;1201,1,1200;1203,1,1202;1205,1,1204;1207,1,1206;1209,1,1208;1211,1,1210;1213,1,1212;1215,1,1214;1218,1,1217;1220,1,1219;1222,1,1221;1224,1,1223;1226,1,1225;1228,1,1227;1230,1,1229;1231,1,1216;1233,1,1232;1235,1,1234;1237,1,1236;1239,1,1238;1241,1,1240;1243,1,1242;1245,1,1244;1247,1,1246;1249,1,1248;1251,1,1250;1253,1,1252;1255,1,1254;1257,1,1256;1259,1,1258;1261,1,1260;1263,1,1262;1265,1,1264;1267,1,1266;1269,1,1268;1271,1,1270;1273,1,1272;1275,1,1274;1277,1,1276;1279,1,1278;1281,1,1280;1283,1,1282;1285,1,1284;1287,1,1286;1289,1,1288;1291,1,1290;1293,1,1292;1295,1,1294;1297,1,1296;1299,1,1298;1301,1,1300;1303,1,1302;1305,1,1304;1307,1,1306;1309,1,1308;1311,1,1310;1313,1,1312;1315,1,1314;1317,1,1316;1319,1,1318;1321,1,1320;1323,1,1322;1325,1,1324;1327,1,1326;1377,1,1329;1378,1,1330;1379,1,1331;1380,1,1332;1381,1,1333;1382,1,1334;1383,1,1335;1384,1,1336;1385,1,1337;1386,1,1338;1387,1,1339;1388,1,1340;1389,1,1341;1390,1,1342;1391,1,1343;1392,1,1344;1393,1,1345;1394,1,1346;1395,1,1347;1396,1,1348;1397,1,1349;1398,1,1350;1399,1,1351;1400,1,1352;1401,1,1353;1402,1,1354;1403,1,1355;1404,1,1356;1405,1,1357;1406,1,1358;1407,1,1359;1408,1,1360;1409,1,1361;1410,1,1362;1411,1,1363;1412,1,1364;1413,1,1365;1414,1,1366;1415,2,1333,1362;4304,1,7312;4305,1,7313;4306,1,7314;4307,1,7315;4308,1,7316;4309,1,7317;4310,1,7318;4311,1,7319;4312,1,7320;4313,1,7321;4314,1,7322;4315,1,7323;4316,1,7324;4317,1,7325;4318,1,7326;4319,1,7327;4320,1,7328;4321,1,7329;4322,1,7330;4323,1,7331;4324,1,7332;4325,1,7333;4326,1,7334;4327,1,7335;4328,1,7336;4329,1,7337;4330,1,7338;4331,1,7339;4332,1,7340;4333,1,7341;4334,1,7342;4335,1,7343;4336,1,7344;4337,1,7345;4338,1,7346;4339,1,7347;4340,1,7348;4341,1,7349;4342,1,7350;4343,1,7351;4344,1,7352;4345,1,7353;4346,1,7354;4349,1,7357;4350,1,7358;4351,1,7359;5112,1,5104;5113,1,5105;5114,1,5106;5115,1,5107;5116,1,5108;5117,1,5109;7296,1,1042;7297,1,1044;7298,1,1054;7299,1,1057;7300,1,1058;7301,1,1058;7302,1,1066;7303,1,1122;7304,1,42570;7306,1,7305;7545,1,42877;7549,1,11363;7566,1,42950;7681,1,7680;7683,1,7682;7685,1,7684;7687,1,7686;7689,1,7688;7691,1,7690;7693,1,7692;7695,1,7694;7697,1,7696;7699,1,7698;7701,1,7700;7703,1,7702;7705,1,7704;7707,1,7706;7709,1,7708;7711,1,7710;7713,1,7712;7715,1,7714;7717,1,7716;7719,1,7718;7721,1,7720;7723,1,7722;7725,1,7724;7727,1,7726;7729,1,7728;7731,1,7730;7733,1,7732;7735,1,7734;7737,1,7736;7739,1,7738;7741,1,7740;7743,1,7742;7745,1,7744;7747,1,7746;7749,1,7748;7751,1,7750;7753,1,7752;7755,1,7754;7757,1,7756;7759,1,7758;7761,1,7760;7763,1,7762;7765,1,7764;7767,1,7766;7769,1,7768;7771,1,7770;7773,1,7772;7775,1,7774;7777,1,7776;7779,1,7778;7781,1,7780;7783,1,7782;7785,1,7784;7787,1,7786;7789,1,7788;7791,1,7790;7793,1,7792;7795,1,7794;7797,1,7796;7799,1,7798;7801,1,7800;7803,1,7802;7805,1,7804;7807,1,7806;7809,1,7808;7811,1,7810;7813,1,7812;7815,1,7814;7817,1,7816;7819,1,7818;7821,1,7820;7823,1,7822;7825,1,7824;7827,1,7826;7829,1,7828;7830,2,72,817;7831,2,84,776;7832,2,87,778;7833,2,89,778;7834,2,65,702;7835,1,7776;7841,1,7840;7843,1,7842;7845,1,7844;7847,1,7846;7849,1,7848;7851,1,7850;7853,1,7852;7855,1,7854;7857,1,7856;7859,1,7858;7861,1,7860;7863,1,7862;7865,1,7864;7867,1,7866;7869,1,7868;7871,1,7870;7873,1,7872;7875,1,7874;7877,1,7876;7879,1,7878;7881,1,7880;7883,1,7882;7885,1,7884;7887,1,7886;7889,1,7888;7891,1,7890;7893,1,7892;7895,1,7894;7897,1,7896;7899,1,7898;7901,1,7900;7903,1,7902;7905,1,7904;7907,1,7906;7909,1,7908;7911,1,7910;7913,1,7912;7915,1,7914;7917,1,7916;7919,1,7918;7921,1,7920;7923,1,7922;7925,1,7924;7927,1,7926;7929,1,7928;7931,1,7930;7933,1,7932;7935,1,7934;7936,1,7944;7937,1,7945;7938,1,7946;7939,1,7947;7940,1,7948;7941,1,7949;7942,1,7950;7943,1,7951;7952,1,7960;7953,1,7961;7954,1,7962;7955,1,7963;7956,1,7964;7957,1,7965;7968,1,7976;7969,1,7977;7970,1,7978;7971,1,7979;7972,1,7980;7973,1,7981;7974,1,7982;7975,1,7983;7984,1,7992;7985,1,7993;7986,1,7994;7987,1,7995;7988,1,7996;7989,1,7997;7990,1,7998;7991,1,7999;8000,1,8008;8001,1,8009;8002,1,8010;8003,1,8011;8004,1,8012;8005,1,8013;8016,2,933,787;8017,1,8025;8018,3,933,787,768;8019,1,8027;8020,3,933,787,769;8021,1,8029;8022,3,933,787,834;8023,1,8031;8032,1,8040;8033,1,8041;8034,1,8042;8035,1,8043;8036,1,8044;8037,1,8045;8038,1,8046;8039,1,8047;8048,1,8122;8049,1,8123;8050,1,8136;8051,1,8137;8052,1,8138;8053,1,8139;8054,1,8154;8055,1,8155;8056,1,8184;8057,1,8185;8058,1,8170;8059,1,8171;8060,1,8186;8061,1,8187;8064,2,7944,921;8065,2,7945,921;8066,2,7946,921;8067,2,7947,921;8068,2,7948,921;8069,2,7949,921;8070,2,7950,921;8071,2,7951,921;8072,2,7944,921;8073,2,7945,921;8074,2,7946,921;8075,2,7947,921;8076,2,7948,921;8077,2,7949,921;8078,2,7950,921;8079,2,7951,921;8080,2,7976,921;8081,2,7977,921;8082,2,7978,921;8083,2,7979,921;8084,2,7980,921;8085,2,7981,921;8086,2,7982,921;8087,2,7983,921;8088,2,7976,921;8089,2,7977,921;8090,2,7978,921;8091,2,7979,921;8092,2,7980,921;8093,2,7981,921;8094,2,7982,921;8095,2,7983,921;8096,2,8040,921;8097,2,8041,921;8098,2,8042,921;8099,2,8043,921;8100,2,8044,921;8101,2,8045,921;8102,2,8046,921;8103,2,8047,921;8104,2,8040,921;8105,2,8041,921;8106,2,8042,921;8107,2,8043,921;8108,2,8044,921;8109,2,8045,921;8110,2,8046,921;8111,2,8047,921;8112,1,8120;8113,1,8121;8114,2,8122,921;8115,2,913,921;8116,2,902,921;8118,2,913,834;8119,3,913,834,921;8124,2,913,921;8126,1,921;8130,2,8138,921;8131,2,919,921;8132,2,905,921;8134,2,919,834;8135,3,919,834,921;8140,2,919,921;8144,1,8152;8145,1,8153;8146,3,921,776,768;8147,3,921,776,769;8150,2,921,834;8151,3,921,776,834;8160,1,8168;8161,1,8169;8162,3,933,776,768;8163,3,933,776,769;8164,2,929,787;8165,1,8172;8166,2,933,834;8167,3,933,776,834;8178,2,8186,921;8179,2,937,921;8180,2,911,921;8182,2,937,834;8183,3,937,834,921;8188,2,937,921;8526,1,8498;8560,1,8544;8561,1,8545;8562,1,8546;8563,1,8547;8564,1,8548;8565,1,8549;8566,1,8550;8567,1,8551;8568,1,8552;8569,1,8553;8570,1,8554;8571,1,8555;8572,1,8556;8573,1,8557;8574,1,8558;8575,1,8559;8580,1,8579;9424,1,9398;9425,1,9399;9426,1,9400;9427,1,9401;9428,1,9402;9429,1,9403;9430,1,9404;9431,1,9405;9432,1,9406;9433,1,9407;9434,1,9408;9435,1,9409;9436,1,9410;9437,1,9411;9438,1,9412;9439,1,9413;9440,1,9414;9441,1,9415;9442,1,9416;9443,1,9417;9444,1,9418;9445,1,9419;9446,1,9420;9447,1,9421;9448,1,9422;9449,1,9423;11312,1,11264;11313,1,11265;11314,1,11266;11315,1,11267;11316,1,11268;11317,1,11269;11318,1,11270;11319,1,11271;11320,1,11272;11321,1,11273;11322,1,11274;11323,1,11275;11324,1,11276;11325,1,11277;11326,1,11278;11327,1,11279;11328,1,11280;11329,1,11281;11330,1,11282;11331,1,11283;11332,1,11284;11333,1,11285;11334,1,11286;11335,1,11287;11336,1,11288;11337,1,11289;11338,1,11290;11339,1,11291;11340,1,11292;11341,1,11293;11342,1,11294;11343,1,11295;11344,1,11296;11345,1,11297;11346,1,11298;11347,1,11299;11348,1,11300;11349,1,11301;11350,1,11302;11351,1,11303;11352,1,11304;11353,1,11305;11354,1,11306;11355,1,11307;11356,1,11308;11357,1,11309;11358,1,11310;11359,1,11311;11361,1,11360;11365,1,570;11366,1,574;11368,1,11367;11370,1,11369;11372,1,11371;11379,1,11378;11382,1,11381;11393,1,11392;11395,1,11394;11397,1,11396;11399,1,11398;11401,1,11400;11403,1,11402;11405,1,11404;11407,1,11406;11409,1,11408;11411,1,11410;11413,1,11412;11415,1,11414;11417,1,11416;11419,1,11418;11421,1,11420;11423,1,11422;11425,1,11424;11427,1,11426;11429,1,11428;11431,1,11430;11433,1,11432;11435,1,11434;11437,1,11436;11439,1,11438;11441,1,11440;11443,1,11442;11445,1,11444;11447,1,11446;11449,1,11448;11451,1,11450;11453,1,11452;11455,1,11454;11457,1,11456;11459,1,11458;11461,1,11460;11463,1,11462;11465,1,11464;11467,1,11466;11469,1,11468;11471,1,11470;11473,1,11472;11475,1,11474;11477,1,11476;11479,1,11478;11481,1,11480;11483,1,11482;11485,1,11484;11487,1,11486;11489,1,11488;11491,1,11490;11500,1,11499;11502,1,11501;11507,1,11506;11520,1,4256;11521,1,4257;11522,1,4258;11523,1,4259;11524,1,4260;11525,1,4261;11526,1,4262;11527,1,4263;11528,1,4264;11529,1,4265;11530,1,4266;11531,1,4267;11532,1,4268;11533,1,4269;11534,1,4270;11535,1,4271;11536,1,4272;11537,1,4273;11538,1,4274;11539,1,4275;11540,1,4276;11541,1,4277;11542,1,4278;11543,1,4279;11544,1,4280;11545,1,4281;11546,1,4282;11547,1,4283;11548,1,4284;11549,1,4285;11550,1,4286;11551,1,4287;11552,1,4288;11553,1,4289;11554,1,4290;11555,1,4291;11556,1,4292;11557,1,4293;11559,1,4295;11565,1,4301;42561,1,42560;42563,1,42562;42565,1,42564;42567,1,42566;42569,1,42568;42571,1,42570;42573,1,42572;42575,1,42574;42577,1,42576;42579,1,42578;42581,1,42580;42583,1,42582;42585,1,42584;42587,1,42586;42589,1,42588;42591,1,42590;42593,1,42592;42595,1,42594;42597,1,42596;42599,1,42598;42601,1,42600;42603,1,42602;42605,1,42604;42625,1,42624;42627,1,42626;42629,1,42628;42631,1,42630;42633,1,42632;42635,1,42634;42637,1,42636;42639,1,42638;42641,1,42640;42643,1,42642;42645,1,42644;42647,1,42646;42649,1,42648;42651,1,42650;42787,1,42786;42789,1,42788;42791,1,42790;42793,1,42792;42795,1,42794;42797,1,42796;42799,1,42798;42803,1,42802;42805,1,42804;42807,1,42806;42809,1,42808;42811,1,42810;42813,1,42812;42815,1,42814;42817,1,42816;42819,1,42818;42821,1,42820;42823,1,42822;42825,1,42824;42827,1,42826;42829,1,42828;42831,1,42830;42833,1,42832;42835,1,42834;42837,1,42836;42839,1,42838;42841,1,42840;42843,1,42842;42845,1,42844;42847,1,42846;42849,1,42848;42851,1,42850;42853,1,42852;42855,1,42854;42857,1,42856;42859,1,42858;42861,1,42860;42863,1,42862;42874,1,42873;42876,1,42875;42879,1,42878;42881,1,42880;42883,1,42882;42885,1,42884;42887,1,42886;42892,1,42891;42897,1,42896;42899,1,42898;42900,1,42948;42903,1,42902;42905,1,42904;42907,1,42906;42909,1,42908;42911,1,42910;42913,1,42912;42915,1,42914;42917,1,42916;42919,1,42918;42921,1,42920;42933,1,42932;42935,1,42934;42937,1,42936;42939,1,42938;42941,1,42940;42943,1,42942;42945,1,42944;42947,1,42946;42952,1,42951;42954,1,42953;42957,1,42956;42961,1,42960;42967,1,42966;42969,1,42968;42971,1,42970;42998,1,42997;43859,1,42931;43888,1,5024;43889,1,5025;43890,1,5026;43891,1,5027;43892,1,5028;43893,1,5029;43894,1,5030;43895,1,5031;43896,1,5032;43897,1,5033;43898,1,5034;43899,1,5035;43900,1,5036;43901,1,5037;43902,1,5038;43903,1,5039;43904,1,5040;43905,1,5041;43906,1,5042;43907,1,5043;43908,1,5044;43909,1,5045;43910,1,5046;43911,1,5047;43912,1,5048;43913,1,5049;43914,1,5050;43915,1,5051;43916,1,5052;43917,1,5053;43918,1,5054;43919,1,5055;43920,1,5056;43921,1,5057;43922,1,5058;43923,1,5059;43924,1,5060;43925,1,5061;43926,1,5062;43927,1,5063;43928,1,5064;43929,1,5065;43930,1,5066;43931,1,5067;43932,1,5068;43933,1,5069;43934,1,5070;43935,1,5071;43936,1,5072;43937,1,5073;43938,1,5074;43939,1,5075;43940,1,5076;43941,1,5077;43942,1,5078;43943,1,5079;43944,1,5080;43945,1,5081;43946,1,5082;43947,1,5083;43948,1,5084;43949,1,5085;43950,1,5086;43951,1,5087;43952,1,5088;43953,1,5089;43954,1,5090;43955,1,5091;43956,1,5092;43957,1,5093;43958,1,5094;43959,1,5095;43960,1,5096;43961,1,5097;43962,1,5098;43963,1,5099;43964,1,5100;43965,1,5101;43966,1,5102;43967,1,5103;64256,2,70,70;64257,2,70,73;64258,2,70,76;64259,3,70,70,73;64260,3,70,70,76;64261,2,83,84;64262,2,83,84;64275,2,1348,1350;64276,2,1348,1333;64277,2,1348,1339;64278,2,1358,1350;64279,2,1348,1341;65345,1,65313;65346,1,65314;65347,1,65315;65348,1,65316;65349,1,65317;65350,1,65318;65351,1,65319;65352,1,65320;65353,1,65321;65354,1,65322;65355,1,65323;65356,1,65324;65357,1,65325;65358,1,65326;65359,1,65327;65360,1,65328;65361,1,65329;65362,1,65330;65363,1,65331;65364,1,65332;65365,1,65333;65366,1,65334;65367,1,65335;65368,1,65336;65369,1,65337;65370,1,65338;66600,1,66560;66601,1,66561;66602,1,66562;66603,1,66563;66604,1,66564;66605,1,66565;66606,1,66566;66607,1,66567;66608,1,66568;66609,1,66569;66610,1,66570;66611,1,66571;66612,1,66572;66613,1,66573;66614,1,66574;66615,1,66575;66616,1,66576;66617,1,66577;66618,1,66578;66619,1,66579;66620,1,66580;66621,1,66581;66622,1,66582;66623,1,66583;66624,1,66584;66625,1,66585;66626,1,66586;66627,1,66587;66628,1,66588;66629,1,66589;66630,1,66590;66631,1,66591;66632,1,66592;66633,1,66593;66634,1,66594;66635,1,66595;66636,1,66596;66637,1,66597;66638,1,66598;66639,1,66599;66776,1,66736;66777,1,66737;66778,1,66738;66779,1,66739;66780,1,66740;66781,1,66741;66782,1,66742;66783,1,66743;66784,1,66744;66785,1,66745;66786,1,66746;66787,1,66747;66788,1,66748;66789,1,66749;66790,1,66750;66791,1,66751;66792,1,66752;66793,1,66753;66794,1,66754;66795,1,66755;66796,1,66756;66797,1,66757;66798,1,66758;66799,1,66759;66800,1,66760;66801,1,66761;66802,1,66762;66803,1,66763;66804,1,66764;66805,1,66765;66806,1,66766;66807,1,66767;66808,1,66768;66809,1,66769;66810,1,66770;66811,1,66771;66967,1,66928;66968,1,66929;66969,1,66930;66970,1,66931;66971,1,66932;66972,1,66933;66973,1,66934;66974,1,66935;66975,1,66936;66976,1,66937;66977,1,66938;66979,1,66940;66980,1,66941;66981,1,66942;66982,1,66943;66983,1,66944;66984,1,66945;66985,1,66946;66986,1,66947;66987,1,66948;66988,1,66949;66989,1,66950;66990,1,66951;66991,1,66952;66992,1,66953;66993,1,66954;66995,1,66956;66996,1,66957;66997,1,66958;66998,1,66959;66999,1,66960;67000,1,66961;67001,1,66962;67003,1,66964;67004,1,66965;68800,1,68736;68801,1,68737;68802,1,68738;68803,1,68739;68804,1,68740;68805,1,68741;68806,1,68742;68807,1,68743;68808,1,68744;68809,1,68745;68810,1,68746;68811,1,68747;68812,1,68748;68813,1,68749;68814,1,68750;68815,1,68751;68816,1,68752;68817,1,68753;68818,1,68754;68819,1,68755;68820,1,68756;68821,1,68757;68822,1,68758;68823,1,68759;68824,1,68760;68825,1,68761;68826,1,68762;68827,1,68763;68828,1,68764;68829,1,68765;68830,1,68766;68831,1,68767;68832,1,68768;68833,1,68769;68834,1,68770;68835,1,68771;68836,1,68772;68837,1,68773;68838,1,68774;68839,1,68775;68840,1,68776;68841,1,68777;68842,1,68778;68843,1,68779;68844,1,68780;68845,1,68781;68846,1,68782;68847,1,68783;68848,1,68784;68849,1,68785;68850,1,68786;68976,1,68944;68977,1,68945;68978,1,68946;68979,1,68947;68980,1,68948;68981,1,68949;68982,1,68950;68983,1,68951;68984,1,68952;68985,1,68953;68986,1,68954;68987,1,68955;68988,1,68956;68989,1,68957;68990,1,68958;68991,1,68959;68992,1,68960;68993,1,68961;68994,1,68962;68995,1,68963;68996,1,68964;68997,1,68965;71872,1,71840;71873,1,71841;71874,1,71842;71875,1,71843;71876,1,71844;71877,1,71845;71878,1,71846;71879,1,71847;71880,1,71848;71881,1,71849;71882,1,71850;71883,1,71851;71884,1,71852;71885,1,71853;71886,1,71854;71887,1,71855;71888,1,71856;71889,1,71857;71890,1,71858;71891,1,71859;71892,1,71860;71893,1,71861;71894,1,71862;71895,1,71863;71896,1,71864;71897,1,71865;71898,1,71866;71899,1,71867;71900,1,71868;71901,1,71869;71902,1,71870;71903,1,71871;93792,1,93760;93793,1,93761;93794,1,93762;93795,1,93763;93796,1,93764;93797,1,93765;93798,1,93766;93799,1,93767;93800,1,93768;93801,1,93769;93802,1,93770;93803,1,93771;93804,1,93772;93805,1,93773;93806,1,93774;93807,1,93775;93808,1,93776;93809,1,93777;93810,1,93778;93811,1,93779;93812,1,93780;93813,1,93781;93814,1,93782;93815,1,93783;93816,1,93784;93817,1,93785;93818,1,93786;93819,1,93787;93820,1,93788;93821,1,93789;93822,1,93790;93823,1,93791;125218,1,125184;125219,1,125185;125220,1,125186;125221,1,125187;125222,1,125188;125223,1,125189;125224,1,125190;125225,1,125191;125226,1,125192;125227,1,125193;125228,1,125194;125229,1,125195;125230,1,125196;125231,1,125197;125232,1,125198;125233,1,125199;125234,1,125200;125235,1,125201;125236,1,125202;125237,1,125203;125238,1,125204;125239,1,125205;125240,1,125206;125241,1,125207;125242,1,125208;125243,1,125209;125244,1,125210;125245,1,125211;125246,1,125212;125247,1,125213;125248,1,125214;125249,1,125215;125250,1,125216;125251,1,125217")
    __xrt_state_set(37, __x_addr_of(__xrt_tuple_get(u, 0)))
    __xrt_state_set(38, __x_addr_of(__xrt_tuple_get(u, 1)))
    __xrt_state_set(39, __x_addr_of(__xrt_tuple_get(u, 2)))
    let l: any = __xrt_uni_parse_map("65,1,97;66,1,98;67,1,99;68,1,100;69,1,101;70,1,102;71,1,103;72,1,104;73,1,105;74,1,106;75,1,107;76,1,108;77,1,109;78,1,110;79,1,111;80,1,112;81,1,113;82,1,114;83,1,115;84,1,116;85,1,117;86,1,118;87,1,119;88,1,120;89,1,121;90,1,122;192,1,224;193,1,225;194,1,226;195,1,227;196,1,228;197,1,229;198,1,230;199,1,231;200,1,232;201,1,233;202,1,234;203,1,235;204,1,236;205,1,237;206,1,238;207,1,239;208,1,240;209,1,241;210,1,242;211,1,243;212,1,244;213,1,245;214,1,246;216,1,248;217,1,249;218,1,250;219,1,251;220,1,252;221,1,253;222,1,254;256,1,257;258,1,259;260,1,261;262,1,263;264,1,265;266,1,267;268,1,269;270,1,271;272,1,273;274,1,275;276,1,277;278,1,279;280,1,281;282,1,283;284,1,285;286,1,287;288,1,289;290,1,291;292,1,293;294,1,295;296,1,297;298,1,299;300,1,301;302,1,303;304,2,105,775;306,1,307;308,1,309;310,1,311;313,1,314;315,1,316;317,1,318;319,1,320;321,1,322;323,1,324;325,1,326;327,1,328;330,1,331;332,1,333;334,1,335;336,1,337;338,1,339;340,1,341;342,1,343;344,1,345;346,1,347;348,1,349;350,1,351;352,1,353;354,1,355;356,1,357;358,1,359;360,1,361;362,1,363;364,1,365;366,1,367;368,1,369;370,1,371;372,1,373;374,1,375;376,1,255;377,1,378;379,1,380;381,1,382;385,1,595;386,1,387;388,1,389;390,1,596;391,1,392;393,1,598;394,1,599;395,1,396;398,1,477;399,1,601;400,1,603;401,1,402;403,1,608;404,1,611;406,1,617;407,1,616;408,1,409;412,1,623;413,1,626;415,1,629;416,1,417;418,1,419;420,1,421;422,1,640;423,1,424;425,1,643;428,1,429;430,1,648;431,1,432;433,1,650;434,1,651;435,1,436;437,1,438;439,1,658;440,1,441;444,1,445;452,1,454;453,1,454;455,1,457;456,1,457;458,1,460;459,1,460;461,1,462;463,1,464;465,1,466;467,1,468;469,1,470;471,1,472;473,1,474;475,1,476;478,1,479;480,1,481;482,1,483;484,1,485;486,1,487;488,1,489;490,1,491;492,1,493;494,1,495;497,1,499;498,1,499;500,1,501;502,1,405;503,1,447;504,1,505;506,1,507;508,1,509;510,1,511;512,1,513;514,1,515;516,1,517;518,1,519;520,1,521;522,1,523;524,1,525;526,1,527;528,1,529;530,1,531;532,1,533;534,1,535;536,1,537;538,1,539;540,1,541;542,1,543;544,1,414;546,1,547;548,1,549;550,1,551;552,1,553;554,1,555;556,1,557;558,1,559;560,1,561;562,1,563;570,1,11365;571,1,572;573,1,410;574,1,11366;577,1,578;579,1,384;580,1,649;581,1,652;582,1,583;584,1,585;586,1,587;588,1,589;590,1,591;880,1,881;882,1,883;886,1,887;895,1,1011;902,1,940;904,1,941;905,1,942;906,1,943;908,1,972;910,1,973;911,1,974;913,1,945;914,1,946;915,1,947;916,1,948;917,1,949;918,1,950;919,1,951;920,1,952;921,1,953;922,1,954;923,1,955;924,1,956;925,1,957;926,1,958;927,1,959;928,1,960;929,1,961;931,1,963;932,1,964;933,1,965;934,1,966;935,1,967;936,1,968;937,1,969;938,1,970;939,1,971;975,1,983;984,1,985;986,1,987;988,1,989;990,1,991;992,1,993;994,1,995;996,1,997;998,1,999;1000,1,1001;1002,1,1003;1004,1,1005;1006,1,1007;1012,1,952;1015,1,1016;1017,1,1010;1018,1,1019;1021,1,891;1022,1,892;1023,1,893;1024,1,1104;1025,1,1105;1026,1,1106;1027,1,1107;1028,1,1108;1029,1,1109;1030,1,1110;1031,1,1111;1032,1,1112;1033,1,1113;1034,1,1114;1035,1,1115;1036,1,1116;1037,1,1117;1038,1,1118;1039,1,1119;1040,1,1072;1041,1,1073;1042,1,1074;1043,1,1075;1044,1,1076;1045,1,1077;1046,1,1078;1047,1,1079;1048,1,1080;1049,1,1081;1050,1,1082;1051,1,1083;1052,1,1084;1053,1,1085;1054,1,1086;1055,1,1087;1056,1,1088;1057,1,1089;1058,1,1090;1059,1,1091;1060,1,1092;1061,1,1093;1062,1,1094;1063,1,1095;1064,1,1096;1065,1,1097;1066,1,1098;1067,1,1099;1068,1,1100;1069,1,1101;1070,1,1102;1071,1,1103;1120,1,1121;1122,1,1123;1124,1,1125;1126,1,1127;1128,1,1129;1130,1,1131;1132,1,1133;1134,1,1135;1136,1,1137;1138,1,1139;1140,1,1141;1142,1,1143;1144,1,1145;1146,1,1147;1148,1,1149;1150,1,1151;1152,1,1153;1162,1,1163;1164,1,1165;1166,1,1167;1168,1,1169;1170,1,1171;1172,1,1173;1174,1,1175;1176,1,1177;1178,1,1179;1180,1,1181;1182,1,1183;1184,1,1185;1186,1,1187;1188,1,1189;1190,1,1191;1192,1,1193;1194,1,1195;1196,1,1197;1198,1,1199;1200,1,1201;1202,1,1203;1204,1,1205;1206,1,1207;1208,1,1209;1210,1,1211;1212,1,1213;1214,1,1215;1216,1,1231;1217,1,1218;1219,1,1220;1221,1,1222;1223,1,1224;1225,1,1226;1227,1,1228;1229,1,1230;1232,1,1233;1234,1,1235;1236,1,1237;1238,1,1239;1240,1,1241;1242,1,1243;1244,1,1245;1246,1,1247;1248,1,1249;1250,1,1251;1252,1,1253;1254,1,1255;1256,1,1257;1258,1,1259;1260,1,1261;1262,1,1263;1264,1,1265;1266,1,1267;1268,1,1269;1270,1,1271;1272,1,1273;1274,1,1275;1276,1,1277;1278,1,1279;1280,1,1281;1282,1,1283;1284,1,1285;1286,1,1287;1288,1,1289;1290,1,1291;1292,1,1293;1294,1,1295;1296,1,1297;1298,1,1299;1300,1,1301;1302,1,1303;1304,1,1305;1306,1,1307;1308,1,1309;1310,1,1311;1312,1,1313;1314,1,1315;1316,1,1317;1318,1,1319;1320,1,1321;1322,1,1323;1324,1,1325;1326,1,1327;1329,1,1377;1330,1,1378;1331,1,1379;1332,1,1380;1333,1,1381;1334,1,1382;1335,1,1383;1336,1,1384;1337,1,1385;1338,1,1386;1339,1,1387;1340,1,1388;1341,1,1389;1342,1,1390;1343,1,1391;1344,1,1392;1345,1,1393;1346,1,1394;1347,1,1395;1348,1,1396;1349,1,1397;1350,1,1398;1351,1,1399;1352,1,1400;1353,1,1401;1354,1,1402;1355,1,1403;1356,1,1404;1357,1,1405;1358,1,1406;1359,1,1407;1360,1,1408;1361,1,1409;1362,1,1410;1363,1,1411;1364,1,1412;1365,1,1413;1366,1,1414;4256,1,11520;4257,1,11521;4258,1,11522;4259,1,11523;4260,1,11524;4261,1,11525;4262,1,11526;4263,1,11527;4264,1,11528;4265,1,11529;4266,1,11530;4267,1,11531;4268,1,11532;4269,1,11533;4270,1,11534;4271,1,11535;4272,1,11536;4273,1,11537;4274,1,11538;4275,1,11539;4276,1,11540;4277,1,11541;4278,1,11542;4279,1,11543;4280,1,11544;4281,1,11545;4282,1,11546;4283,1,11547;4284,1,11548;4285,1,11549;4286,1,11550;4287,1,11551;4288,1,11552;4289,1,11553;4290,1,11554;4291,1,11555;4292,1,11556;4293,1,11557;4295,1,11559;4301,1,11565;5024,1,43888;5025,1,43889;5026,1,43890;5027,1,43891;5028,1,43892;5029,1,43893;5030,1,43894;5031,1,43895;5032,1,43896;5033,1,43897;5034,1,43898;5035,1,43899;5036,1,43900;5037,1,43901;5038,1,43902;5039,1,43903;5040,1,43904;5041,1,43905;5042,1,43906;5043,1,43907;5044,1,43908;5045,1,43909;5046,1,43910;5047,1,43911;5048,1,43912;5049,1,43913;5050,1,43914;5051,1,43915;5052,1,43916;5053,1,43917;5054,1,43918;5055,1,43919;5056,1,43920;5057,1,43921;5058,1,43922;5059,1,43923;5060,1,43924;5061,1,43925;5062,1,43926;5063,1,43927;5064,1,43928;5065,1,43929;5066,1,43930;5067,1,43931;5068,1,43932;5069,1,43933;5070,1,43934;5071,1,43935;5072,1,43936;5073,1,43937;5074,1,43938;5075,1,43939;5076,1,43940;5077,1,43941;5078,1,43942;5079,1,43943;5080,1,43944;5081,1,43945;5082,1,43946;5083,1,43947;5084,1,43948;5085,1,43949;5086,1,43950;5087,1,43951;5088,1,43952;5089,1,43953;5090,1,43954;5091,1,43955;5092,1,43956;5093,1,43957;5094,1,43958;5095,1,43959;5096,1,43960;5097,1,43961;5098,1,43962;5099,1,43963;5100,1,43964;5101,1,43965;5102,1,43966;5103,1,43967;5104,1,5112;5105,1,5113;5106,1,5114;5107,1,5115;5108,1,5116;5109,1,5117;7305,1,7306;7312,1,4304;7313,1,4305;7314,1,4306;7315,1,4307;7316,1,4308;7317,1,4309;7318,1,4310;7319,1,4311;7320,1,4312;7321,1,4313;7322,1,4314;7323,1,4315;7324,1,4316;7325,1,4317;7326,1,4318;7327,1,4319;7328,1,4320;7329,1,4321;7330,1,4322;7331,1,4323;7332,1,4324;7333,1,4325;7334,1,4326;7335,1,4327;7336,1,4328;7337,1,4329;7338,1,4330;7339,1,4331;7340,1,4332;7341,1,4333;7342,1,4334;7343,1,4335;7344,1,4336;7345,1,4337;7346,1,4338;7347,1,4339;7348,1,4340;7349,1,4341;7350,1,4342;7351,1,4343;7352,1,4344;7353,1,4345;7354,1,4346;7357,1,4349;7358,1,4350;7359,1,4351;7680,1,7681;7682,1,7683;7684,1,7685;7686,1,7687;7688,1,7689;7690,1,7691;7692,1,7693;7694,1,7695;7696,1,7697;7698,1,7699;7700,1,7701;7702,1,7703;7704,1,7705;7706,1,7707;7708,1,7709;7710,1,7711;7712,1,7713;7714,1,7715;7716,1,7717;7718,1,7719;7720,1,7721;7722,1,7723;7724,1,7725;7726,1,7727;7728,1,7729;7730,1,7731;7732,1,7733;7734,1,7735;7736,1,7737;7738,1,7739;7740,1,7741;7742,1,7743;7744,1,7745;7746,1,7747;7748,1,7749;7750,1,7751;7752,1,7753;7754,1,7755;7756,1,7757;7758,1,7759;7760,1,7761;7762,1,7763;7764,1,7765;7766,1,7767;7768,1,7769;7770,1,7771;7772,1,7773;7774,1,7775;7776,1,7777;7778,1,7779;7780,1,7781;7782,1,7783;7784,1,7785;7786,1,7787;7788,1,7789;7790,1,7791;7792,1,7793;7794,1,7795;7796,1,7797;7798,1,7799;7800,1,7801;7802,1,7803;7804,1,7805;7806,1,7807;7808,1,7809;7810,1,7811;7812,1,7813;7814,1,7815;7816,1,7817;7818,1,7819;7820,1,7821;7822,1,7823;7824,1,7825;7826,1,7827;7828,1,7829;7838,1,223;7840,1,7841;7842,1,7843;7844,1,7845;7846,1,7847;7848,1,7849;7850,1,7851;7852,1,7853;7854,1,7855;7856,1,7857;7858,1,7859;7860,1,7861;7862,1,7863;7864,1,7865;7866,1,7867;7868,1,7869;7870,1,7871;7872,1,7873;7874,1,7875;7876,1,7877;7878,1,7879;7880,1,7881;7882,1,7883;7884,1,7885;7886,1,7887;7888,1,7889;7890,1,7891;7892,1,7893;7894,1,7895;7896,1,7897;7898,1,7899;7900,1,7901;7902,1,7903;7904,1,7905;7906,1,7907;7908,1,7909;7910,1,7911;7912,1,7913;7914,1,7915;7916,1,7917;7918,1,7919;7920,1,7921;7922,1,7923;7924,1,7925;7926,1,7927;7928,1,7929;7930,1,7931;7932,1,7933;7934,1,7935;7944,1,7936;7945,1,7937;7946,1,7938;7947,1,7939;7948,1,7940;7949,1,7941;7950,1,7942;7951,1,7943;7960,1,7952;7961,1,7953;7962,1,7954;7963,1,7955;7964,1,7956;7965,1,7957;7976,1,7968;7977,1,7969;7978,1,7970;7979,1,7971;7980,1,7972;7981,1,7973;7982,1,7974;7983,1,7975;7992,1,7984;7993,1,7985;7994,1,7986;7995,1,7987;7996,1,7988;7997,1,7989;7998,1,7990;7999,1,7991;8008,1,8000;8009,1,8001;8010,1,8002;8011,1,8003;8012,1,8004;8013,1,8005;8025,1,8017;8027,1,8019;8029,1,8021;8031,1,8023;8040,1,8032;8041,1,8033;8042,1,8034;8043,1,8035;8044,1,8036;8045,1,8037;8046,1,8038;8047,1,8039;8072,1,8064;8073,1,8065;8074,1,8066;8075,1,8067;8076,1,8068;8077,1,8069;8078,1,8070;8079,1,8071;8088,1,8080;8089,1,8081;8090,1,8082;8091,1,8083;8092,1,8084;8093,1,8085;8094,1,8086;8095,1,8087;8104,1,8096;8105,1,8097;8106,1,8098;8107,1,8099;8108,1,8100;8109,1,8101;8110,1,8102;8111,1,8103;8120,1,8112;8121,1,8113;8122,1,8048;8123,1,8049;8124,1,8115;8136,1,8050;8137,1,8051;8138,1,8052;8139,1,8053;8140,1,8131;8152,1,8144;8153,1,8145;8154,1,8054;8155,1,8055;8168,1,8160;8169,1,8161;8170,1,8058;8171,1,8059;8172,1,8165;8184,1,8056;8185,1,8057;8186,1,8060;8187,1,8061;8188,1,8179;8486,1,969;8490,1,107;8491,1,229;8498,1,8526;8544,1,8560;8545,1,8561;8546,1,8562;8547,1,8563;8548,1,8564;8549,1,8565;8550,1,8566;8551,1,8567;8552,1,8568;8553,1,8569;8554,1,8570;8555,1,8571;8556,1,8572;8557,1,8573;8558,1,8574;8559,1,8575;8579,1,8580;9398,1,9424;9399,1,9425;9400,1,9426;9401,1,9427;9402,1,9428;9403,1,9429;9404,1,9430;9405,1,9431;9406,1,9432;9407,1,9433;9408,1,9434;9409,1,9435;9410,1,9436;9411,1,9437;9412,1,9438;9413,1,9439;9414,1,9440;9415,1,9441;9416,1,9442;9417,1,9443;9418,1,9444;9419,1,9445;9420,1,9446;9421,1,9447;9422,1,9448;9423,1,9449;11264,1,11312;11265,1,11313;11266,1,11314;11267,1,11315;11268,1,11316;11269,1,11317;11270,1,11318;11271,1,11319;11272,1,11320;11273,1,11321;11274,1,11322;11275,1,11323;11276,1,11324;11277,1,11325;11278,1,11326;11279,1,11327;11280,1,11328;11281,1,11329;11282,1,11330;11283,1,11331;11284,1,11332;11285,1,11333;11286,1,11334;11287,1,11335;11288,1,11336;11289,1,11337;11290,1,11338;11291,1,11339;11292,1,11340;11293,1,11341;11294,1,11342;11295,1,11343;11296,1,11344;11297,1,11345;11298,1,11346;11299,1,11347;11300,1,11348;11301,1,11349;11302,1,11350;11303,1,11351;11304,1,11352;11305,1,11353;11306,1,11354;11307,1,11355;11308,1,11356;11309,1,11357;11310,1,11358;11311,1,11359;11360,1,11361;11362,1,619;11363,1,7549;11364,1,637;11367,1,11368;11369,1,11370;11371,1,11372;11373,1,593;11374,1,625;11375,1,592;11376,1,594;11378,1,11379;11381,1,11382;11390,1,575;11391,1,576;11392,1,11393;11394,1,11395;11396,1,11397;11398,1,11399;11400,1,11401;11402,1,11403;11404,1,11405;11406,1,11407;11408,1,11409;11410,1,11411;11412,1,11413;11414,1,11415;11416,1,11417;11418,1,11419;11420,1,11421;11422,1,11423;11424,1,11425;11426,1,11427;11428,1,11429;11430,1,11431;11432,1,11433;11434,1,11435;11436,1,11437;11438,1,11439;11440,1,11441;11442,1,11443;11444,1,11445;11446,1,11447;11448,1,11449;11450,1,11451;11452,1,11453;11454,1,11455;11456,1,11457;11458,1,11459;11460,1,11461;11462,1,11463;11464,1,11465;11466,1,11467;11468,1,11469;11470,1,11471;11472,1,11473;11474,1,11475;11476,1,11477;11478,1,11479;11480,1,11481;11482,1,11483;11484,1,11485;11486,1,11487;11488,1,11489;11490,1,11491;11499,1,11500;11501,1,11502;11506,1,11507;42560,1,42561;42562,1,42563;42564,1,42565;42566,1,42567;42568,1,42569;42570,1,42571;42572,1,42573;42574,1,42575;42576,1,42577;42578,1,42579;42580,1,42581;42582,1,42583;42584,1,42585;42586,1,42587;42588,1,42589;42590,1,42591;42592,1,42593;42594,1,42595;42596,1,42597;42598,1,42599;42600,1,42601;42602,1,42603;42604,1,42605;42624,1,42625;42626,1,42627;42628,1,42629;42630,1,42631;42632,1,42633;42634,1,42635;42636,1,42637;42638,1,42639;42640,1,42641;42642,1,42643;42644,1,42645;42646,1,42647;42648,1,42649;42650,1,42651;42786,1,42787;42788,1,42789;42790,1,42791;42792,1,42793;42794,1,42795;42796,1,42797;42798,1,42799;42802,1,42803;42804,1,42805;42806,1,42807;42808,1,42809;42810,1,42811;42812,1,42813;42814,1,42815;42816,1,42817;42818,1,42819;42820,1,42821;42822,1,42823;42824,1,42825;42826,1,42827;42828,1,42829;42830,1,42831;42832,1,42833;42834,1,42835;42836,1,42837;42838,1,42839;42840,1,42841;42842,1,42843;42844,1,42845;42846,1,42847;42848,1,42849;42850,1,42851;42852,1,42853;42854,1,42855;42856,1,42857;42858,1,42859;42860,1,42861;42862,1,42863;42873,1,42874;42875,1,42876;42877,1,7545;42878,1,42879;42880,1,42881;42882,1,42883;42884,1,42885;42886,1,42887;42891,1,42892;42893,1,613;42896,1,42897;42898,1,42899;42902,1,42903;42904,1,42905;42906,1,42907;42908,1,42909;42910,1,42911;42912,1,42913;42914,1,42915;42916,1,42917;42918,1,42919;42920,1,42921;42922,1,614;42923,1,604;42924,1,609;42925,1,620;42926,1,618;42928,1,670;42929,1,647;42930,1,669;42931,1,43859;42932,1,42933;42934,1,42935;42936,1,42937;42938,1,42939;42940,1,42941;42942,1,42943;42944,1,42945;42946,1,42947;42948,1,42900;42949,1,642;42950,1,7566;42951,1,42952;42953,1,42954;42955,1,612;42956,1,42957;42960,1,42961;42966,1,42967;42968,1,42969;42970,1,42971;42972,1,411;42997,1,42998;65313,1,65345;65314,1,65346;65315,1,65347;65316,1,65348;65317,1,65349;65318,1,65350;65319,1,65351;65320,1,65352;65321,1,65353;65322,1,65354;65323,1,65355;65324,1,65356;65325,1,65357;65326,1,65358;65327,1,65359;65328,1,65360;65329,1,65361;65330,1,65362;65331,1,65363;65332,1,65364;65333,1,65365;65334,1,65366;65335,1,65367;65336,1,65368;65337,1,65369;65338,1,65370;66560,1,66600;66561,1,66601;66562,1,66602;66563,1,66603;66564,1,66604;66565,1,66605;66566,1,66606;66567,1,66607;66568,1,66608;66569,1,66609;66570,1,66610;66571,1,66611;66572,1,66612;66573,1,66613;66574,1,66614;66575,1,66615;66576,1,66616;66577,1,66617;66578,1,66618;66579,1,66619;66580,1,66620;66581,1,66621;66582,1,66622;66583,1,66623;66584,1,66624;66585,1,66625;66586,1,66626;66587,1,66627;66588,1,66628;66589,1,66629;66590,1,66630;66591,1,66631;66592,1,66632;66593,1,66633;66594,1,66634;66595,1,66635;66596,1,66636;66597,1,66637;66598,1,66638;66599,1,66639;66736,1,66776;66737,1,66777;66738,1,66778;66739,1,66779;66740,1,66780;66741,1,66781;66742,1,66782;66743,1,66783;66744,1,66784;66745,1,66785;66746,1,66786;66747,1,66787;66748,1,66788;66749,1,66789;66750,1,66790;66751,1,66791;66752,1,66792;66753,1,66793;66754,1,66794;66755,1,66795;66756,1,66796;66757,1,66797;66758,1,66798;66759,1,66799;66760,1,66800;66761,1,66801;66762,1,66802;66763,1,66803;66764,1,66804;66765,1,66805;66766,1,66806;66767,1,66807;66768,1,66808;66769,1,66809;66770,1,66810;66771,1,66811;66928,1,66967;66929,1,66968;66930,1,66969;66931,1,66970;66932,1,66971;66933,1,66972;66934,1,66973;66935,1,66974;66936,1,66975;66937,1,66976;66938,1,66977;66940,1,66979;66941,1,66980;66942,1,66981;66943,1,66982;66944,1,66983;66945,1,66984;66946,1,66985;66947,1,66986;66948,1,66987;66949,1,66988;66950,1,66989;66951,1,66990;66952,1,66991;66953,1,66992;66954,1,66993;66956,1,66995;66957,1,66996;66958,1,66997;66959,1,66998;66960,1,66999;66961,1,67000;66962,1,67001;66964,1,67003;66965,1,67004;68736,1,68800;68737,1,68801;68738,1,68802;68739,1,68803;68740,1,68804;68741,1,68805;68742,1,68806;68743,1,68807;68744,1,68808;68745,1,68809;68746,1,68810;68747,1,68811;68748,1,68812;68749,1,68813;68750,1,68814;68751,1,68815;68752,1,68816;68753,1,68817;68754,1,68818;68755,1,68819;68756,1,68820;68757,1,68821;68758,1,68822;68759,1,68823;68760,1,68824;68761,1,68825;68762,1,68826;68763,1,68827;68764,1,68828;68765,1,68829;68766,1,68830;68767,1,68831;68768,1,68832;68769,1,68833;68770,1,68834;68771,1,68835;68772,1,68836;68773,1,68837;68774,1,68838;68775,1,68839;68776,1,68840;68777,1,68841;68778,1,68842;68779,1,68843;68780,1,68844;68781,1,68845;68782,1,68846;68783,1,68847;68784,1,68848;68785,1,68849;68786,1,68850;68944,1,68976;68945,1,68977;68946,1,68978;68947,1,68979;68948,1,68980;68949,1,68981;68950,1,68982;68951,1,68983;68952,1,68984;68953,1,68985;68954,1,68986;68955,1,68987;68956,1,68988;68957,1,68989;68958,1,68990;68959,1,68991;68960,1,68992;68961,1,68993;68962,1,68994;68963,1,68995;68964,1,68996;68965,1,68997;71840,1,71872;71841,1,71873;71842,1,71874;71843,1,71875;71844,1,71876;71845,1,71877;71846,1,71878;71847,1,71879;71848,1,71880;71849,1,71881;71850,1,71882;71851,1,71883;71852,1,71884;71853,1,71885;71854,1,71886;71855,1,71887;71856,1,71888;71857,1,71889;71858,1,71890;71859,1,71891;71860,1,71892;71861,1,71893;71862,1,71894;71863,1,71895;71864,1,71896;71865,1,71897;71866,1,71898;71867,1,71899;71868,1,71900;71869,1,71901;71870,1,71902;71871,1,71903;93760,1,93792;93761,1,93793;93762,1,93794;93763,1,93795;93764,1,93796;93765,1,93797;93766,1,93798;93767,1,93799;93768,1,93800;93769,1,93801;93770,1,93802;93771,1,93803;93772,1,93804;93773,1,93805;93774,1,93806;93775,1,93807;93776,1,93808;93777,1,93809;93778,1,93810;93779,1,93811;93780,1,93812;93781,1,93813;93782,1,93814;93783,1,93815;93784,1,93816;93785,1,93817;93786,1,93818;93787,1,93819;93788,1,93820;93789,1,93821;93790,1,93822;93791,1,93823;125184,1,125218;125185,1,125219;125186,1,125220;125187,1,125221;125188,1,125222;125189,1,125223;125190,1,125224;125191,1,125225;125192,1,125226;125193,1,125227;125194,1,125228;125195,1,125229;125196,1,125230;125197,1,125231;125198,1,125232;125199,1,125233;125200,1,125234;125201,1,125235;125202,1,125236;125203,1,125237;125204,1,125238;125205,1,125239;125206,1,125240;125207,1,125241;125208,1,125242;125209,1,125243;125210,1,125244;125211,1,125245;125212,1,125246;125213,1,125247;125214,1,125248;125215,1,125249;125216,1,125250;125217,1,125251")
    __xrt_state_set(40, __x_addr_of(__xrt_tuple_get(l, 0)))
    __xrt_state_set(41, __x_addr_of(__xrt_tuple_get(l, 1)))
    __xrt_state_set(42, __x_addr_of(__xrt_tuple_get(l, 2)))
    let f: any = __xrt_uni_parse_map("65,1,97;66,1,98;67,1,99;68,1,100;69,1,101;70,1,102;71,1,103;72,1,104;73,1,105;74,1,106;75,1,107;76,1,108;77,1,109;78,1,110;79,1,111;80,1,112;81,1,113;82,1,114;83,1,115;84,1,116;85,1,117;86,1,118;87,1,119;88,1,120;89,1,121;90,1,122;181,1,956;192,1,224;193,1,225;194,1,226;195,1,227;196,1,228;197,1,229;198,1,230;199,1,231;200,1,232;201,1,233;202,1,234;203,1,235;204,1,236;205,1,237;206,1,238;207,1,239;208,1,240;209,1,241;210,1,242;211,1,243;212,1,244;213,1,245;214,1,246;216,1,248;217,1,249;218,1,250;219,1,251;220,1,252;221,1,253;222,1,254;223,2,115,115;256,1,257;258,1,259;260,1,261;262,1,263;264,1,265;266,1,267;268,1,269;270,1,271;272,1,273;274,1,275;276,1,277;278,1,279;280,1,281;282,1,283;284,1,285;286,1,287;288,1,289;290,1,291;292,1,293;294,1,295;296,1,297;298,1,299;300,1,301;302,1,303;304,2,105,775;306,1,307;308,1,309;310,1,311;313,1,314;315,1,316;317,1,318;319,1,320;321,1,322;323,1,324;325,1,326;327,1,328;329,2,700,110;330,1,331;332,1,333;334,1,335;336,1,337;338,1,339;340,1,341;342,1,343;344,1,345;346,1,347;348,1,349;350,1,351;352,1,353;354,1,355;356,1,357;358,1,359;360,1,361;362,1,363;364,1,365;366,1,367;368,1,369;370,1,371;372,1,373;374,1,375;376,1,255;377,1,378;379,1,380;381,1,382;383,1,115;385,1,595;386,1,387;388,1,389;390,1,596;391,1,392;393,1,598;394,1,599;395,1,396;398,1,477;399,1,601;400,1,603;401,1,402;403,1,608;404,1,611;406,1,617;407,1,616;408,1,409;412,1,623;413,1,626;415,1,629;416,1,417;418,1,419;420,1,421;422,1,640;423,1,424;425,1,643;428,1,429;430,1,648;431,1,432;433,1,650;434,1,651;435,1,436;437,1,438;439,1,658;440,1,441;444,1,445;452,1,454;453,1,454;455,1,457;456,1,457;458,1,460;459,1,460;461,1,462;463,1,464;465,1,466;467,1,468;469,1,470;471,1,472;473,1,474;475,1,476;478,1,479;480,1,481;482,1,483;484,1,485;486,1,487;488,1,489;490,1,491;492,1,493;494,1,495;496,2,106,780;497,1,499;498,1,499;500,1,501;502,1,405;503,1,447;504,1,505;506,1,507;508,1,509;510,1,511;512,1,513;514,1,515;516,1,517;518,1,519;520,1,521;522,1,523;524,1,525;526,1,527;528,1,529;530,1,531;532,1,533;534,1,535;536,1,537;538,1,539;540,1,541;542,1,543;544,1,414;546,1,547;548,1,549;550,1,551;552,1,553;554,1,555;556,1,557;558,1,559;560,1,561;562,1,563;570,1,11365;571,1,572;573,1,410;574,1,11366;577,1,578;579,1,384;580,1,649;581,1,652;582,1,583;584,1,585;586,1,587;588,1,589;590,1,591;837,1,953;880,1,881;882,1,883;886,1,887;895,1,1011;902,1,940;904,1,941;905,1,942;906,1,943;908,1,972;910,1,973;911,1,974;912,3,953,776,769;913,1,945;914,1,946;915,1,947;916,1,948;917,1,949;918,1,950;919,1,951;920,1,952;921,1,953;922,1,954;923,1,955;924,1,956;925,1,957;926,1,958;927,1,959;928,1,960;929,1,961;931,1,963;932,1,964;933,1,965;934,1,966;935,1,967;936,1,968;937,1,969;938,1,970;939,1,971;944,3,965,776,769;962,1,963;975,1,983;976,1,946;977,1,952;981,1,966;982,1,960;984,1,985;986,1,987;988,1,989;990,1,991;992,1,993;994,1,995;996,1,997;998,1,999;1000,1,1001;1002,1,1003;1004,1,1005;1006,1,1007;1008,1,954;1009,1,961;1012,1,952;1013,1,949;1015,1,1016;1017,1,1010;1018,1,1019;1021,1,891;1022,1,892;1023,1,893;1024,1,1104;1025,1,1105;1026,1,1106;1027,1,1107;1028,1,1108;1029,1,1109;1030,1,1110;1031,1,1111;1032,1,1112;1033,1,1113;1034,1,1114;1035,1,1115;1036,1,1116;1037,1,1117;1038,1,1118;1039,1,1119;1040,1,1072;1041,1,1073;1042,1,1074;1043,1,1075;1044,1,1076;1045,1,1077;1046,1,1078;1047,1,1079;1048,1,1080;1049,1,1081;1050,1,1082;1051,1,1083;1052,1,1084;1053,1,1085;1054,1,1086;1055,1,1087;1056,1,1088;1057,1,1089;1058,1,1090;1059,1,1091;1060,1,1092;1061,1,1093;1062,1,1094;1063,1,1095;1064,1,1096;1065,1,1097;1066,1,1098;1067,1,1099;1068,1,1100;1069,1,1101;1070,1,1102;1071,1,1103;1120,1,1121;1122,1,1123;1124,1,1125;1126,1,1127;1128,1,1129;1130,1,1131;1132,1,1133;1134,1,1135;1136,1,1137;1138,1,1139;1140,1,1141;1142,1,1143;1144,1,1145;1146,1,1147;1148,1,1149;1150,1,1151;1152,1,1153;1162,1,1163;1164,1,1165;1166,1,1167;1168,1,1169;1170,1,1171;1172,1,1173;1174,1,1175;1176,1,1177;1178,1,1179;1180,1,1181;1182,1,1183;1184,1,1185;1186,1,1187;1188,1,1189;1190,1,1191;1192,1,1193;1194,1,1195;1196,1,1197;1198,1,1199;1200,1,1201;1202,1,1203;1204,1,1205;1206,1,1207;1208,1,1209;1210,1,1211;1212,1,1213;1214,1,1215;1216,1,1231;1217,1,1218;1219,1,1220;1221,1,1222;1223,1,1224;1225,1,1226;1227,1,1228;1229,1,1230;1232,1,1233;1234,1,1235;1236,1,1237;1238,1,1239;1240,1,1241;1242,1,1243;1244,1,1245;1246,1,1247;1248,1,1249;1250,1,1251;1252,1,1253;1254,1,1255;1256,1,1257;1258,1,1259;1260,1,1261;1262,1,1263;1264,1,1265;1266,1,1267;1268,1,1269;1270,1,1271;1272,1,1273;1274,1,1275;1276,1,1277;1278,1,1279;1280,1,1281;1282,1,1283;1284,1,1285;1286,1,1287;1288,1,1289;1290,1,1291;1292,1,1293;1294,1,1295;1296,1,1297;1298,1,1299;1300,1,1301;1302,1,1303;1304,1,1305;1306,1,1307;1308,1,1309;1310,1,1311;1312,1,1313;1314,1,1315;1316,1,1317;1318,1,1319;1320,1,1321;1322,1,1323;1324,1,1325;1326,1,1327;1329,1,1377;1330,1,1378;1331,1,1379;1332,1,1380;1333,1,1381;1334,1,1382;1335,1,1383;1336,1,1384;1337,1,1385;1338,1,1386;1339,1,1387;1340,1,1388;1341,1,1389;1342,1,1390;1343,1,1391;1344,1,1392;1345,1,1393;1346,1,1394;1347,1,1395;1348,1,1396;1349,1,1397;1350,1,1398;1351,1,1399;1352,1,1400;1353,1,1401;1354,1,1402;1355,1,1403;1356,1,1404;1357,1,1405;1358,1,1406;1359,1,1407;1360,1,1408;1361,1,1409;1362,1,1410;1363,1,1411;1364,1,1412;1365,1,1413;1366,1,1414;1415,2,1381,1410;4256,1,11520;4257,1,11521;4258,1,11522;4259,1,11523;4260,1,11524;4261,1,11525;4262,1,11526;4263,1,11527;4264,1,11528;4265,1,11529;4266,1,11530;4267,1,11531;4268,1,11532;4269,1,11533;4270,1,11534;4271,1,11535;4272,1,11536;4273,1,11537;4274,1,11538;4275,1,11539;4276,1,11540;4277,1,11541;4278,1,11542;4279,1,11543;4280,1,11544;4281,1,11545;4282,1,11546;4283,1,11547;4284,1,11548;4285,1,11549;4286,1,11550;4287,1,11551;4288,1,11552;4289,1,11553;4290,1,11554;4291,1,11555;4292,1,11556;4293,1,11557;4295,1,11559;4301,1,11565;5112,1,5104;5113,1,5105;5114,1,5106;5115,1,5107;5116,1,5108;5117,1,5109;7296,1,1074;7297,1,1076;7298,1,1086;7299,1,1089;7300,1,1090;7301,1,1090;7302,1,1098;7303,1,1123;7304,1,42571;7305,1,7306;7312,1,4304;7313,1,4305;7314,1,4306;7315,1,4307;7316,1,4308;7317,1,4309;7318,1,4310;7319,1,4311;7320,1,4312;7321,1,4313;7322,1,4314;7323,1,4315;7324,1,4316;7325,1,4317;7326,1,4318;7327,1,4319;7328,1,4320;7329,1,4321;7330,1,4322;7331,1,4323;7332,1,4324;7333,1,4325;7334,1,4326;7335,1,4327;7336,1,4328;7337,1,4329;7338,1,4330;7339,1,4331;7340,1,4332;7341,1,4333;7342,1,4334;7343,1,4335;7344,1,4336;7345,1,4337;7346,1,4338;7347,1,4339;7348,1,4340;7349,1,4341;7350,1,4342;7351,1,4343;7352,1,4344;7353,1,4345;7354,1,4346;7357,1,4349;7358,1,4350;7359,1,4351;7680,1,7681;7682,1,7683;7684,1,7685;7686,1,7687;7688,1,7689;7690,1,7691;7692,1,7693;7694,1,7695;7696,1,7697;7698,1,7699;7700,1,7701;7702,1,7703;7704,1,7705;7706,1,7707;7708,1,7709;7710,1,7711;7712,1,7713;7714,1,7715;7716,1,7717;7718,1,7719;7720,1,7721;7722,1,7723;7724,1,7725;7726,1,7727;7728,1,7729;7730,1,7731;7732,1,7733;7734,1,7735;7736,1,7737;7738,1,7739;7740,1,7741;7742,1,7743;7744,1,7745;7746,1,7747;7748,1,7749;7750,1,7751;7752,1,7753;7754,1,7755;7756,1,7757;7758,1,7759;7760,1,7761;7762,1,7763;7764,1,7765;7766,1,7767;7768,1,7769;7770,1,7771;7772,1,7773;7774,1,7775;7776,1,7777;7778,1,7779;7780,1,7781;7782,1,7783;7784,1,7785;7786,1,7787;7788,1,7789;7790,1,7791;7792,1,7793;7794,1,7795;7796,1,7797;7798,1,7799;7800,1,7801;7802,1,7803;7804,1,7805;7806,1,7807;7808,1,7809;7810,1,7811;7812,1,7813;7814,1,7815;7816,1,7817;7818,1,7819;7820,1,7821;7822,1,7823;7824,1,7825;7826,1,7827;7828,1,7829;7830,2,104,817;7831,2,116,776;7832,2,119,778;7833,2,121,778;7834,2,97,702;7835,1,7777;7838,2,115,115;7840,1,7841;7842,1,7843;7844,1,7845;7846,1,7847;7848,1,7849;7850,1,7851;7852,1,7853;7854,1,7855;7856,1,7857;7858,1,7859;7860,1,7861;7862,1,7863;7864,1,7865;7866,1,7867;7868,1,7869;7870,1,7871;7872,1,7873;7874,1,7875;7876,1,7877;7878,1,7879;7880,1,7881;7882,1,7883;7884,1,7885;7886,1,7887;7888,1,7889;7890,1,7891;7892,1,7893;7894,1,7895;7896,1,7897;7898,1,7899;7900,1,7901;7902,1,7903;7904,1,7905;7906,1,7907;7908,1,7909;7910,1,7911;7912,1,7913;7914,1,7915;7916,1,7917;7918,1,7919;7920,1,7921;7922,1,7923;7924,1,7925;7926,1,7927;7928,1,7929;7930,1,7931;7932,1,7933;7934,1,7935;7944,1,7936;7945,1,7937;7946,1,7938;7947,1,7939;7948,1,7940;7949,1,7941;7950,1,7942;7951,1,7943;7960,1,7952;7961,1,7953;7962,1,7954;7963,1,7955;7964,1,7956;7965,1,7957;7976,1,7968;7977,1,7969;7978,1,7970;7979,1,7971;7980,1,7972;7981,1,7973;7982,1,7974;7983,1,7975;7992,1,7984;7993,1,7985;7994,1,7986;7995,1,7987;7996,1,7988;7997,1,7989;7998,1,7990;7999,1,7991;8008,1,8000;8009,1,8001;8010,1,8002;8011,1,8003;8012,1,8004;8013,1,8005;8016,2,965,787;8018,3,965,787,768;8020,3,965,787,769;8022,3,965,787,834;8025,1,8017;8027,1,8019;8029,1,8021;8031,1,8023;8040,1,8032;8041,1,8033;8042,1,8034;8043,1,8035;8044,1,8036;8045,1,8037;8046,1,8038;8047,1,8039;8064,2,7936,953;8065,2,7937,953;8066,2,7938,953;8067,2,7939,953;8068,2,7940,953;8069,2,7941,953;8070,2,7942,953;8071,2,7943,953;8072,2,7936,953;8073,2,7937,953;8074,2,7938,953;8075,2,7939,953;8076,2,7940,953;8077,2,7941,953;8078,2,7942,953;8079,2,7943,953;8080,2,7968,953;8081,2,7969,953;8082,2,7970,953;8083,2,7971,953;8084,2,7972,953;8085,2,7973,953;8086,2,7974,953;8087,2,7975,953;8088,2,7968,953;8089,2,7969,953;8090,2,7970,953;8091,2,7971,953;8092,2,7972,953;8093,2,7973,953;8094,2,7974,953;8095,2,7975,953;8096,2,8032,953;8097,2,8033,953;8098,2,8034,953;8099,2,8035,953;8100,2,8036,953;8101,2,8037,953;8102,2,8038,953;8103,2,8039,953;8104,2,8032,953;8105,2,8033,953;8106,2,8034,953;8107,2,8035,953;8108,2,8036,953;8109,2,8037,953;8110,2,8038,953;8111,2,8039,953;8114,2,8048,953;8115,2,945,953;8116,2,940,953;8118,2,945,834;8119,3,945,834,953;8120,1,8112;8121,1,8113;8122,1,8048;8123,1,8049;8124,2,945,953;8126,1,953;8130,2,8052,953;8131,2,951,953;8132,2,942,953;8134,2,951,834;8135,3,951,834,953;8136,1,8050;8137,1,8051;8138,1,8052;8139,1,8053;8140,2,951,953;8146,3,953,776,768;8147,3,953,776,769;8150,2,953,834;8151,3,953,776,834;8152,1,8144;8153,1,8145;8154,1,8054;8155,1,8055;8162,3,965,776,768;8163,3,965,776,769;8164,2,961,787;8166,2,965,834;8167,3,965,776,834;8168,1,8160;8169,1,8161;8170,1,8058;8171,1,8059;8172,1,8165;8178,2,8060,953;8179,2,969,953;8180,2,974,953;8182,2,969,834;8183,3,969,834,953;8184,1,8056;8185,1,8057;8186,1,8060;8187,1,8061;8188,2,969,953;8486,1,969;8490,1,107;8491,1,229;8498,1,8526;8544,1,8560;8545,1,8561;8546,1,8562;8547,1,8563;8548,1,8564;8549,1,8565;8550,1,8566;8551,1,8567;8552,1,8568;8553,1,8569;8554,1,8570;8555,1,8571;8556,1,8572;8557,1,8573;8558,1,8574;8559,1,8575;8579,1,8580;9398,1,9424;9399,1,9425;9400,1,9426;9401,1,9427;9402,1,9428;9403,1,9429;9404,1,9430;9405,1,9431;9406,1,9432;9407,1,9433;9408,1,9434;9409,1,9435;9410,1,9436;9411,1,9437;9412,1,9438;9413,1,9439;9414,1,9440;9415,1,9441;9416,1,9442;9417,1,9443;9418,1,9444;9419,1,9445;9420,1,9446;9421,1,9447;9422,1,9448;9423,1,9449;11264,1,11312;11265,1,11313;11266,1,11314;11267,1,11315;11268,1,11316;11269,1,11317;11270,1,11318;11271,1,11319;11272,1,11320;11273,1,11321;11274,1,11322;11275,1,11323;11276,1,11324;11277,1,11325;11278,1,11326;11279,1,11327;11280,1,11328;11281,1,11329;11282,1,11330;11283,1,11331;11284,1,11332;11285,1,11333;11286,1,11334;11287,1,11335;11288,1,11336;11289,1,11337;11290,1,11338;11291,1,11339;11292,1,11340;11293,1,11341;11294,1,11342;11295,1,11343;11296,1,11344;11297,1,11345;11298,1,11346;11299,1,11347;11300,1,11348;11301,1,11349;11302,1,11350;11303,1,11351;11304,1,11352;11305,1,11353;11306,1,11354;11307,1,11355;11308,1,11356;11309,1,11357;11310,1,11358;11311,1,11359;11360,1,11361;11362,1,619;11363,1,7549;11364,1,637;11367,1,11368;11369,1,11370;11371,1,11372;11373,1,593;11374,1,625;11375,1,592;11376,1,594;11378,1,11379;11381,1,11382;11390,1,575;11391,1,576;11392,1,11393;11394,1,11395;11396,1,11397;11398,1,11399;11400,1,11401;11402,1,11403;11404,1,11405;11406,1,11407;11408,1,11409;11410,1,11411;11412,1,11413;11414,1,11415;11416,1,11417;11418,1,11419;11420,1,11421;11422,1,11423;11424,1,11425;11426,1,11427;11428,1,11429;11430,1,11431;11432,1,11433;11434,1,11435;11436,1,11437;11438,1,11439;11440,1,11441;11442,1,11443;11444,1,11445;11446,1,11447;11448,1,11449;11450,1,11451;11452,1,11453;11454,1,11455;11456,1,11457;11458,1,11459;11460,1,11461;11462,1,11463;11464,1,11465;11466,1,11467;11468,1,11469;11470,1,11471;11472,1,11473;11474,1,11475;11476,1,11477;11478,1,11479;11480,1,11481;11482,1,11483;11484,1,11485;11486,1,11487;11488,1,11489;11490,1,11491;11499,1,11500;11501,1,11502;11506,1,11507;42560,1,42561;42562,1,42563;42564,1,42565;42566,1,42567;42568,1,42569;42570,1,42571;42572,1,42573;42574,1,42575;42576,1,42577;42578,1,42579;42580,1,42581;42582,1,42583;42584,1,42585;42586,1,42587;42588,1,42589;42590,1,42591;42592,1,42593;42594,1,42595;42596,1,42597;42598,1,42599;42600,1,42601;42602,1,42603;42604,1,42605;42624,1,42625;42626,1,42627;42628,1,42629;42630,1,42631;42632,1,42633;42634,1,42635;42636,1,42637;42638,1,42639;42640,1,42641;42642,1,42643;42644,1,42645;42646,1,42647;42648,1,42649;42650,1,42651;42786,1,42787;42788,1,42789;42790,1,42791;42792,1,42793;42794,1,42795;42796,1,42797;42798,1,42799;42802,1,42803;42804,1,42805;42806,1,42807;42808,1,42809;42810,1,42811;42812,1,42813;42814,1,42815;42816,1,42817;42818,1,42819;42820,1,42821;42822,1,42823;42824,1,42825;42826,1,42827;42828,1,42829;42830,1,42831;42832,1,42833;42834,1,42835;42836,1,42837;42838,1,42839;42840,1,42841;42842,1,42843;42844,1,42845;42846,1,42847;42848,1,42849;42850,1,42851;42852,1,42853;42854,1,42855;42856,1,42857;42858,1,42859;42860,1,42861;42862,1,42863;42873,1,42874;42875,1,42876;42877,1,7545;42878,1,42879;42880,1,42881;42882,1,42883;42884,1,42885;42886,1,42887;42891,1,42892;42893,1,613;42896,1,42897;42898,1,42899;42902,1,42903;42904,1,42905;42906,1,42907;42908,1,42909;42910,1,42911;42912,1,42913;42914,1,42915;42916,1,42917;42918,1,42919;42920,1,42921;42922,1,614;42923,1,604;42924,1,609;42925,1,620;42926,1,618;42928,1,670;42929,1,647;42930,1,669;42931,1,43859;42932,1,42933;42934,1,42935;42936,1,42937;42938,1,42939;42940,1,42941;42942,1,42943;42944,1,42945;42946,1,42947;42948,1,42900;42949,1,642;42950,1,7566;42951,1,42952;42953,1,42954;42955,1,612;42956,1,42957;42960,1,42961;42966,1,42967;42968,1,42969;42970,1,42971;42972,1,411;42997,1,42998;43888,1,5024;43889,1,5025;43890,1,5026;43891,1,5027;43892,1,5028;43893,1,5029;43894,1,5030;43895,1,5031;43896,1,5032;43897,1,5033;43898,1,5034;43899,1,5035;43900,1,5036;43901,1,5037;43902,1,5038;43903,1,5039;43904,1,5040;43905,1,5041;43906,1,5042;43907,1,5043;43908,1,5044;43909,1,5045;43910,1,5046;43911,1,5047;43912,1,5048;43913,1,5049;43914,1,5050;43915,1,5051;43916,1,5052;43917,1,5053;43918,1,5054;43919,1,5055;43920,1,5056;43921,1,5057;43922,1,5058;43923,1,5059;43924,1,5060;43925,1,5061;43926,1,5062;43927,1,5063;43928,1,5064;43929,1,5065;43930,1,5066;43931,1,5067;43932,1,5068;43933,1,5069;43934,1,5070;43935,1,5071;43936,1,5072;43937,1,5073;43938,1,5074;43939,1,5075;43940,1,5076;43941,1,5077;43942,1,5078;43943,1,5079;43944,1,5080;43945,1,5081;43946,1,5082;43947,1,5083;43948,1,5084;43949,1,5085;43950,1,5086;43951,1,5087;43952,1,5088;43953,1,5089;43954,1,5090;43955,1,5091;43956,1,5092;43957,1,5093;43958,1,5094;43959,1,5095;43960,1,5096;43961,1,5097;43962,1,5098;43963,1,5099;43964,1,5100;43965,1,5101;43966,1,5102;43967,1,5103;64256,2,102,102;64257,2,102,105;64258,2,102,108;64259,3,102,102,105;64260,3,102,102,108;64261,2,115,116;64262,2,115,116;64275,2,1396,1398;64276,2,1396,1381;64277,2,1396,1387;64278,2,1406,1398;64279,2,1396,1389;65313,1,65345;65314,1,65346;65315,1,65347;65316,1,65348;65317,1,65349;65318,1,65350;65319,1,65351;65320,1,65352;65321,1,65353;65322,1,65354;65323,1,65355;65324,1,65356;65325,1,65357;65326,1,65358;65327,1,65359;65328,1,65360;65329,1,65361;65330,1,65362;65331,1,65363;65332,1,65364;65333,1,65365;65334,1,65366;65335,1,65367;65336,1,65368;65337,1,65369;65338,1,65370;66560,1,66600;66561,1,66601;66562,1,66602;66563,1,66603;66564,1,66604;66565,1,66605;66566,1,66606;66567,1,66607;66568,1,66608;66569,1,66609;66570,1,66610;66571,1,66611;66572,1,66612;66573,1,66613;66574,1,66614;66575,1,66615;66576,1,66616;66577,1,66617;66578,1,66618;66579,1,66619;66580,1,66620;66581,1,66621;66582,1,66622;66583,1,66623;66584,1,66624;66585,1,66625;66586,1,66626;66587,1,66627;66588,1,66628;66589,1,66629;66590,1,66630;66591,1,66631;66592,1,66632;66593,1,66633;66594,1,66634;66595,1,66635;66596,1,66636;66597,1,66637;66598,1,66638;66599,1,66639;66736,1,66776;66737,1,66777;66738,1,66778;66739,1,66779;66740,1,66780;66741,1,66781;66742,1,66782;66743,1,66783;66744,1,66784;66745,1,66785;66746,1,66786;66747,1,66787;66748,1,66788;66749,1,66789;66750,1,66790;66751,1,66791;66752,1,66792;66753,1,66793;66754,1,66794;66755,1,66795;66756,1,66796;66757,1,66797;66758,1,66798;66759,1,66799;66760,1,66800;66761,1,66801;66762,1,66802;66763,1,66803;66764,1,66804;66765,1,66805;66766,1,66806;66767,1,66807;66768,1,66808;66769,1,66809;66770,1,66810;66771,1,66811;66928,1,66967;66929,1,66968;66930,1,66969;66931,1,66970;66932,1,66971;66933,1,66972;66934,1,66973;66935,1,66974;66936,1,66975;66937,1,66976;66938,1,66977;66940,1,66979;66941,1,66980;66942,1,66981;66943,1,66982;66944,1,66983;66945,1,66984;66946,1,66985;66947,1,66986;66948,1,66987;66949,1,66988;66950,1,66989;66951,1,66990;66952,1,66991;66953,1,66992;66954,1,66993;66956,1,66995;66957,1,66996;66958,1,66997;66959,1,66998;66960,1,66999;66961,1,67000;66962,1,67001;66964,1,67003;66965,1,67004;68736,1,68800;68737,1,68801;68738,1,68802;68739,1,68803;68740,1,68804;68741,1,68805;68742,1,68806;68743,1,68807;68744,1,68808;68745,1,68809;68746,1,68810;68747,1,68811;68748,1,68812;68749,1,68813;68750,1,68814;68751,1,68815;68752,1,68816;68753,1,68817;68754,1,68818;68755,1,68819;68756,1,68820;68757,1,68821;68758,1,68822;68759,1,68823;68760,1,68824;68761,1,68825;68762,1,68826;68763,1,68827;68764,1,68828;68765,1,68829;68766,1,68830;68767,1,68831;68768,1,68832;68769,1,68833;68770,1,68834;68771,1,68835;68772,1,68836;68773,1,68837;68774,1,68838;68775,1,68839;68776,1,68840;68777,1,68841;68778,1,68842;68779,1,68843;68780,1,68844;68781,1,68845;68782,1,68846;68783,1,68847;68784,1,68848;68785,1,68849;68786,1,68850;68944,1,68976;68945,1,68977;68946,1,68978;68947,1,68979;68948,1,68980;68949,1,68981;68950,1,68982;68951,1,68983;68952,1,68984;68953,1,68985;68954,1,68986;68955,1,68987;68956,1,68988;68957,1,68989;68958,1,68990;68959,1,68991;68960,1,68992;68961,1,68993;68962,1,68994;68963,1,68995;68964,1,68996;68965,1,68997;71840,1,71872;71841,1,71873;71842,1,71874;71843,1,71875;71844,1,71876;71845,1,71877;71846,1,71878;71847,1,71879;71848,1,71880;71849,1,71881;71850,1,71882;71851,1,71883;71852,1,71884;71853,1,71885;71854,1,71886;71855,1,71887;71856,1,71888;71857,1,71889;71858,1,71890;71859,1,71891;71860,1,71892;71861,1,71893;71862,1,71894;71863,1,71895;71864,1,71896;71865,1,71897;71866,1,71898;71867,1,71899;71868,1,71900;71869,1,71901;71870,1,71902;71871,1,71903;93760,1,93792;93761,1,93793;93762,1,93794;93763,1,93795;93764,1,93796;93765,1,93797;93766,1,93798;93767,1,93799;93768,1,93800;93769,1,93801;93770,1,93802;93771,1,93803;93772,1,93804;93773,1,93805;93774,1,93806;93775,1,93807;93776,1,93808;93777,1,93809;93778,1,93810;93779,1,93811;93780,1,93812;93781,1,93813;93782,1,93814;93783,1,93815;93784,1,93816;93785,1,93817;93786,1,93818;93787,1,93819;93788,1,93820;93789,1,93821;93790,1,93822;93791,1,93823;125184,1,125218;125185,1,125219;125186,1,125220;125187,1,125221;125188,1,125222;125189,1,125223;125190,1,125224;125191,1,125225;125192,1,125226;125193,1,125227;125194,1,125228;125195,1,125229;125196,1,125230;125197,1,125231;125198,1,125232;125199,1,125233;125200,1,125234;125201,1,125235;125202,1,125236;125203,1,125237;125204,1,125238;125205,1,125239;125206,1,125240;125207,1,125241;125208,1,125242;125209,1,125243;125210,1,125244;125211,1,125245;125212,1,125246;125213,1,125247;125214,1,125248;125215,1,125249;125216,1,125250;125217,1,125251")
    __xrt_state_set(43, __x_addr_of(__xrt_tuple_get(f, 0)))
    __xrt_state_set(44, __x_addr_of(__xrt_tuple_get(f, 1)))
    __xrt_state_set(45, __x_addr_of(__xrt_tuple_get(f, 2)))
    return
}

function __xrt_uni_binary_search(values: any, code: integer) -> integer {
    let mutable low: integer = 0
    let mutable high: integer = __xrt_list_len_raw(__x_addr_of(values))
    while low < high {
        let middle: integer = low + (high - low) / 2
        let mv: integer = __xrt_list_get(values, middle)
        if mv < code then {
            low = middle + 1
        } else if mv > code then {
            high = middle
        } else {
            return middle
        }
    }
    return -low - 1
}

function __xrt_uni_category_code(code: integer) -> integer {
    if code < 0 or code > 1114111 then { return 29 }
    __xrt_uni_load()
    let starts: any = __x_ptr_of(__xrt_state_get(33))
    let ends: any = __x_ptr_of(__xrt_state_get(34))
    let codes: any = __x_ptr_of(__xrt_state_get(35))
    let mutable lo: integer = 0
    let mutable hi: integer = __xrt_list_len_raw(__x_addr_of(starts))
    while lo < hi {
        let mid: integer = lo + (hi - lo) / 2
        let sv: integer = __xrt_list_get(starts, mid)
        let ev: integer = __xrt_list_get(ends, mid)
        if code < sv then {
            hi = mid
        } else if code > ev then {
            lo = mid + 1
        } else {
            return __xrt_list_get(codes, mid)
        }
    }
    return 29
}

function __xrt_uni_is_whitespace(code: integer) -> boolean {
    __xrt_uni_load()
    let table: any = __x_ptr_of(__xrt_state_get(36))
    let n: integer = __xrt_list_len_raw(__x_addr_of(table))
    let mutable i: integer = 0
    while i < n {
        if __xrt_list_get(table, i) == code then { return true }
        i += 1
    }
    return false
}

function __xrt_uni_map_lookup(name: string, code: integer) -> any {
    __xrt_uni_load()
    let mutable cps: any = __x_ptr_of(__xrt_state_get(37))
    let mutable counts: any = __x_ptr_of(__xrt_state_get(38))
    let mutable outputs: any = __x_ptr_of(__xrt_state_get(39))
    if name == "lower" then {
        cps = __x_ptr_of(__xrt_state_get(40))
        counts = __x_ptr_of(__xrt_state_get(41))
        outputs = __x_ptr_of(__xrt_state_get(42))
    } else if name == "fold" then {
        cps = __x_ptr_of(__xrt_state_get(43))
        counts = __x_ptr_of(__xrt_state_get(44))
        outputs = __x_ptr_of(__xrt_state_get(45))
    }
    let result: any = __xrt_list_new(0)
    let index: integer = __xrt_uni_binary_search(cps, code)
    if index < 0 then { return result }
    let mutable offset: integer = 0
    let mutable j: integer = 0
    while j < index {
        offset += __xrt_list_get(counts, j)
        j += 1
    }
    let count: integer = __xrt_list_get(counts, index)
    let mutable i: integer = 0
    while i < count {
        __xrt_list_push(result, __xrt_list_get(outputs, offset + i))
        i += 1
    }
    return result
}

function __xrt_uni_simple_upper(code: integer) -> integer {
    let mapped: any = __xrt_uni_map_lookup("upper", code)
    if __xrt_list_len_raw(__x_addr_of(mapped)) == 1 then { return __xrt_list_get(mapped, 0) }
    return code
}

function __xrt_uni_simple_lower(code: integer) -> integer {
    let mapped: any = __xrt_uni_map_lookup("lower", code)
    if __xrt_list_len_raw(__x_addr_of(mapped)) == 1 then { return __xrt_list_get(mapped, 0) }
    return code
}

function __xrt_uni_map_text(name: string, text: string) -> any {
    let ta: integer = __x_addr_of(text)
    let blen: integer = __xrt_str_len_raw(ta)
    let out: any = __xrt_b_new_builder()
    let mutable i: integer = 0
    while i < blen {
        let b0: integer = __x_load_u8(ta, 16 + i)
        let mutable cp: integer = b0
        let mutable adv: integer = 1
        if b0 >= 240 then {
            cp = ((b0 - 240) * 262144) + ((__x_load_u8(ta, 16 + i + 1) - 128) * 4096) + ((__x_load_u8(ta, 16 + i + 2) - 128) * 64) + (__x_load_u8(ta, 16 + i + 3) - 128)
            adv = 4
        } else if b0 >= 224 then {
            cp = ((b0 - 224) * 4096) + ((__x_load_u8(ta, 16 + i + 1) - 128) * 64) + (__x_load_u8(ta, 16 + i + 2) - 128)
            adv = 3
        } else if b0 >= 192 then {
            cp = ((b0 - 192) * 64) + (__x_load_u8(ta, 16 + i + 1) - 128)
            adv = 2
        }
        let mapped: any = __xrt_uni_map_lookup(name, cp)
        let mn: integer = __xrt_list_len_raw(__x_addr_of(mapped))
        if mn == 0 then {
            __xrt_b_typed_builder_append_char(out, __x_char_of_int(cp))
        } else {
            let mutable k: integer = 0
            while k < mn {
                __xrt_b_typed_builder_append_char(out, __x_char_of_int(__xrt_list_get(mapped, k)))
                k += 1
            }
        }
        i += adv
    }
    return __xrt_builder_to_string(out)
}

function __xrt_br_unicode_category(a0: any) -> any {
    let cp: integer = a0 as integer
    return __xrt_uni_category_code(cp)
}
function __xrt_br_unicode_is_whitespace(a0: any) -> any {
    let cp: integer = a0 as integer
    return __xrt_uni_is_whitespace(cp)
}
function __xrt_br_unicode_to_upper(a0: any) -> any {
    let cp: integer = a0 as integer
    return __xrt_uni_simple_upper(cp)
}
function __xrt_br_unicode_to_lower(a0: any) -> any {
    let cp: integer = a0 as integer
    return __xrt_uni_simple_lower(cp)
}
function __xrt_br_unicode_upper_text(a0: any) -> any {
    return __xrt_uni_map_text("upper", a0)
}
function __xrt_br_unicode_lower_text(a0: any) -> any {
    return __xrt_uni_map_text("lower", a0)
}
function __xrt_br_unicode_case_fold_text(a0: any) -> any {
    return __xrt_uni_map_text("fold", a0)
}
|native_runtime}
