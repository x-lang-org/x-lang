module std.hash.fnv

import std.errors

// Package fnv implements FNV-1 and FNV-1a, non-cryptographic hash functions
// created by Glenn Fowler, Landon Curt Noll, and Phong Vo.
// See https://en.wikipedia.org/wiki/Fowler-Noll-Vo_hash_function.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/hash/fnv/fnv.go
// API map:
//   New32                  -> fnv.new32
//   New32a                 -> fnv.new32a
//   New64                  -> fnv.new64
//   New64a                 -> fnv.new64a
//   New128                 -> fnv.new128
//   New128a                -> fnv.new128a
//   Reset                  -> Hash.reset
//   Write                  -> Hash.write          (data: [integer]) -> integer
//   Sum                    -> Hash.sum            (in: [integer]) -> [integer]
//   Sum32                  -> Hash.sum32
//   Sum64                  -> Hash.sum64
//   Size                   -> Hash.size
//   BlockSize              -> Hash.block_size
//   AppendBinary           -> Hash.append_binary
//   MarshalBinary          -> Hash.marshal_binary
//   UnmarshalBinary        -> Hash.unmarshal_binary
//   Clone                  -> Hash.clone
//
// Deviations:
//   * Go has one unexported type per variant (sum32, sum32a, sum64, sum64a,
//     sum128, sum128a) behind hash.Hash / hash.Hash32 / hash.Hash64.  X has
//     no interfaces, so all six variants are one class, fnv_Hash, chosen by
//     the constructor; `kind` records which one.  Every method dispatches on
//     it, and the observable results (bytes, sizes, state) match Go exactly.
//   * Go's []byte is an [integer] array in X (one element per byte, 0..255).
//     Sum/AppendBinary extend the caller's array in place and return it, the
//     way append works; passing an empty array starts a fresh result.
//   * Go returns (int, error) from Write and ([]byte, error) from the marshal
//     methods; X has no tuples.  write returns the byte count, marshal_binary
//     returns the bytes, and unmarshal_binary returns an errors_Error (null on
//     success), matching std.encoding.hex's convention.
//   * Go's Sum32 returns uint32 and Sum64 returns uint64; the X signatures
//     return `integer`.  32-bit sums are always 0..2^32-1.  64-bit sums and
//     128-bit limbs with the high bit set are negative (two's complement) --
//     the unsigned bit pattern is preserved and marshal_binary/sum emit the
//     same bytes as Go.
//   * Go stores the 128-bit hash as [2]uint64 (high, low) and multiplies with
//     bits.Mul64; without uint128 the same product is formed from 32-bit limb
//     halves of the low limb (the prime is only 12 bits wide), and the result
//     is identical to Go's every step, including mod-2^64 wraparound.
//   * Go's AppendBinary/MarshalBinary magic prefixes ("fnv\x01" .. "fnv\x06")
//     are built as byte arrays because xllvm has no \x string escape.
//   * Since there is no hash.Hash, Clone returns fnv_Hash directly instead of
//     (hash.Cloner, error).

// ---- constants ------------------------------------------------------------

const fnv_offset32: integer = 2166136261
const fnv_offset64: integer = 14695981039346656037
const fnv_offset128_lower: integer = 0x62b821756295c58d
const fnv_offset128_higher: integer = 0x6c62272e07bb0142
const fnv_prime32: integer = 16777619
const fnv_prime64: integer = 1099511628211
const fnv_prime128_lower: integer = 0x13b
const fnv_prime128_shift: integer = 24
const fnv_mask32: integer = 0xFFFFFFFF
const fnv_mask64_low32: integer = 0xFFFFFFFF

// Variant kinds; the byte fnv_kind+1 is Go's magic suffix.
const fnv_kind_32: integer = 0
const fnv_kind_32a: integer = 1
const fnv_kind_64: integer = 2
const fnv_kind_64a: integer = 3
const fnv_kind_128: integer = 4
const fnv_kind_128a: integer = 5

/// Hash is the state of an FNV-1 / FNV-1a hash.  `h` is the 32- or 64-bit
/// value, or the high 64-bit limb of the 128-bit value; `lo` is the low limb
/// of the 128-bit value.
export class fnv_Hash {
    public let mutable kind: integer
    public let mutable h: integer
    public let mutable lo: integer

    public new(k: integer) {
        this.kind = k
        this.h = 0
        this.lo = 0
        this.reset()
    }

    /// Reset restores the hash to its initial state.
    public function reset() {
        if this.kind == fnv_kind_32 || this.kind == fnv_kind_32a {
            this.h = fnv_offset32
        } else if this.kind == fnv_kind_64 || this.kind == fnv_kind_64a {
            this.h = fnv_offset64
        } else {
            this.h = fnv_offset128_higher
            this.lo = fnv_offset128_lower
        }
    }

    /// Size returns the number of bytes Sum will produce.
    public function size() -> integer {
        if this.kind == fnv_kind_32 || this.kind == fnv_kind_32a {
            return 4
        }
        if this.kind == fnv_kind_64 || this.kind == fnv_kind_64a {
            return 8
        }
        return 16
    }

    /// BlockSize returns the hash's underlying block size; FNV is byte at a
    /// time, so it is always 1.
    public function block_size() -> integer {
        return 1
    }

    /// Sum32 returns the 32-bit hash value.  The result is only meaningful
    /// for the 32-bit variants, like Go's hash.Hash32.
    public function sum32() -> integer {
        return this.h & fnv_mask32
    }

    /// Sum64 returns the 64-bit hash value.  Like Go's hash.Hash64 it is only
    /// meaningful for the 64-bit variants; values with the high bit set are
    /// returned as negative integers holding the same 64-bit pattern.
    public function sum64() -> integer {
        return this.h
    }

    /// Write adds data to the running hash and returns the number of bytes
    /// consumed (always data.length()); Go's error is always nil here.
    public function write(data: [integer]) -> integer {
        let n = data.length()
        let i = 0
        if this.kind == fnv_kind_32 {
            let hh = this.h
            while i < n {
                hh = (hh * fnv_prime32) & fnv_mask32
                hh = hh ^ (data[i] & 255)
                i = i + 1
            }
            this.h = hh
        } else if this.kind == fnv_kind_32a {
            let hh = this.h
            while i < n {
                hh = hh ^ (data[i] & 255)
                hh = (hh * fnv_prime32) & fnv_mask32
                i = i + 1
            }
            this.h = hh
        } else if this.kind == fnv_kind_64 {
            let hh = this.h
            while i < n {
                hh = hh * fnv_prime64
                hh = hh ^ (data[i] & 255)
                i = i + 1
            }
            this.h = hh
        } else if this.kind == fnv_kind_64a {
            let hh = this.h
            while i < n {
                hh = hh ^ (data[i] & 255)
                hh = hh * fnv_prime64
                i = i + 1
            }
            this.h = hh
        } else if this.kind == fnv_kind_128 {
            while i < n {
                this.one128(data[i] & 255)
                i = i + 1
            }
        } else {
            while i < n {
                this.lo = this.lo ^ (data[i] & 255)
                this.one128(0)
                i = i + 1
            }
        }
        return n
    }

    /// one128 folds the 128-bit multiply over the current limbs and, when
    /// `c` is nonzero, XORs it into the low limb afterwards (FNV-1 order;
    /// callers XOR before the multiply for FNV-1a).
    function one128(c: integer) {
        let old_low = this.lo
        let old_high = this.h
        // bits.Mul64(prime128Lower, low) with the prime split into 32-bit
        // halves; the prime fits in 12 bits so the products are exact.
        let p = fnv_prime128_lower * (old_low & fnv_mask64_low32)
        let q = fnv_prime128_lower * ((old_low >> 32) & fnv_mask64_low32)
        let lo_product = p + ((q & fnv_mask64_low32) << 32)
        let hi_product = (q >> 32) + (((p >> 32) + (q & fnv_mask64_low32)) >> 32)
        // s0 += s[1]<<24 + prime128Lower*s[0], then s[1] = hi, s[0] = s0.
        let new_high = hi_product + (old_low << fnv_prime128_shift) + (fnv_prime128_lower * old_high)
        this.h = new_high
        this.lo = lo_product
        if c != 0 {
            this.lo = this.lo ^ c
        }
    }

    // fnv_append_be appends v as `width` big-endian bytes.
    function append_be(out: [integer], v: integer, width: integer) {
        let j = width - 1
        while j >= 0 {
            out.push((v >> (j * 8)) & 255)
            j = j - 1
        }
    }

    /// Sum appends the current hash to `in` and returns the extended array,
    /// laid out in big-endian byte order like Go.
    public function sum(in_bytes: [integer]) -> [integer] {
        let out = in_bytes
        if this.kind == fnv_kind_32 || this.kind == fnv_kind_32a {
            this.append_be(out, this.h & fnv_mask32, 4)
        } else if this.kind == fnv_kind_64 || this.kind == fnv_kind_64a {
            this.append_be(out, this.h, 8)
        } else {
            this.append_be(out, this.h, 8)
            this.append_be(out, this.lo, 8)
        }
        return out
    }

    // fnv_magic appends Go's four-byte state identifier for this variant.
    function append_magic(out: [integer]) {
        out.push(102)
        out.push(110)
        out.push(118)
        out.push(this.kind + 1)
    }

    /// AppendBinary appends the magic identifier and the serialized state to
    /// b and returns the extended array (Go's encoding.BinaryAppender).
    public function append_binary(b: [integer]) -> [integer] {
        let out = b
        this.append_magic(out)
        if this.kind == fnv_kind_32 || this.kind == fnv_kind_32a {
            this.append_be(out, this.h & fnv_mask32, 4)
        } else if this.kind == fnv_kind_64 || this.kind == fnv_kind_64a {
            this.append_be(out, this.h, 8)
        } else {
            this.append_be(out, this.h, 8)
            this.append_be(out, this.lo, 8)
        }
        return out
    }

    /// MarshalBinary serializes the hash state (Go's
    /// encoding.BinaryMarshaler).
    public function marshal_binary() -> [integer] {
        let empty: [integer] = []
        return this.append_binary(empty)
    }

    /// fnv_check_magic reports whether b starts with this variant's magic.
    function check_magic(b: [integer]) -> boolean {
        if b.length() < 4 {
            return false
        }
        let ok: boolean = b[0] == 102 && b[1] == 110 && b[2] == 118 && b[3] == this.kind + 1
        return ok
    }

    // fnv_be reads `width` big-endian bytes from b starting at `at`.
    function read_be(b: [integer], at: integer, width: integer) -> integer {
        let v = 0
        let j = 0
        while j < width {
            v = (v << 8) | (b[at + j] & 255)
            j = j + 1
        }
        return v
    }

    /// UnmarshalBinary restores the state from MarshalBinary's output.  It
    /// returns null on success and an errors_Error on a bad identifier or a
    /// wrong state length, with Go's exact messages.
    public function unmarshal_binary(b: [integer]) -> errors_Error {
        if !this.check_magic(b) {
            return errors_Error("hash/fnv: invalid hash state identifier")
        }
        if b.length() != this.size() + 4 {
            return errors_Error("hash/fnv: invalid hash state size")
        }
        if this.kind == fnv_kind_32 || this.kind == fnv_kind_32a {
            this.h = this.read_be(b, 4, 4)
        } else if this.kind == fnv_kind_64 || this.kind == fnv_kind_64a {
            this.h = this.read_be(b, 4, 8)
        } else {
            this.h = this.read_be(b, 4, 8)
            this.lo = this.read_be(b, 12, 8)
        }
        return null
    }

    /// Clone returns a copy of the hash (Go's hash.Cloner).
    public function clone() -> fnv_Hash {
        let cp = fnv_Hash(this.kind)
        cp.h = this.h
        cp.lo = this.lo
        return cp
    }
}

// ---- constructors ---------------------------------------------------------

/// New32 returns a new 32-bit FNV-1 hash.  Sum lays the value out in
/// big-endian byte order.
export function fnv_new32() -> fnv_Hash {
    return fnv_Hash(fnv_kind_32)
}

/// New32a returns a new 32-bit FNV-1a hash.
export function fnv_new32a() -> fnv_Hash {
    return fnv_Hash(fnv_kind_32a)
}

/// New64 returns a new 64-bit FNV-1 hash.
export function fnv_new64() -> fnv_Hash {
    return fnv_Hash(fnv_kind_64)
}

/// New64a returns a new 64-bit FNV-1a hash.
export function fnv_new64a() -> fnv_Hash {
    return fnv_Hash(fnv_kind_64a)
}

/// New128 returns a new 128-bit FNV-1 hash.
export function fnv_new128() -> fnv_Hash {
    return fnv_Hash(fnv_kind_128)
}

/// New128a returns a new 128-bit FNV-1a hash.
export function fnv_new128a() -> fnv_Hash {
    return fnv_Hash(fnv_kind_128a)
}
