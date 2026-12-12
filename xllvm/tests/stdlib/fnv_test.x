// hash/fnv acceptance tests.
//
// The cases are Go's src/hash/fnv/fnv_test.go golden32/golden32a/golden64/
// golden64a/golden128/golden128a tables, TestGoldenMarshal (halfState),
// TestIntegrity and TestHashInterface.  Go's hash.Hash is a class here
// (fnv_Hash), so every variant is built with the matching constructor and
// checked through the same method set.
//
// Byte slices are [integer]; printed as decimal values separated by spaces.

import std.hash.fnv
import std.strconv
import std.errors

// ---- Go's golden tables -- (input, expected Sum bytes) --------------------
const gin: [string] = ["", "a", "ab", "abc"]

const g32: [[integer]] = [
    [0x81, 0x1c, 0x9d, 0xc5],
    [0x05, 0x0c, 0x5d, 0x7e],
    [0x70, 0x77, 0x2d, 0x38],
    [0x43, 0x9c, 0x2f, 0x4b]
]

const g32a: [[integer]] = [
    [0x81, 0x1c, 0x9d, 0xc5],
    [0xe4, 0x0c, 0x29, 0x2c],
    [0x4d, 0x25, 0x05, 0xca],
    [0x1a, 0x47, 0xe9, 0x0b]
]

const g64: [[integer]] = [
    [0xcb, 0xf2, 0x9c, 0xe4, 0x84, 0x22, 0x23, 0x25],
    [0xaf, 0x63, 0xbd, 0x4c, 0x86, 0x01, 0xb7, 0xbe],
    [0x08, 0x32, 0x67, 0x07, 0xb4, 0xeb, 0x37, 0xb8],
    [0xd8, 0xdc, 0xca, 0x18, 0x6b, 0xaf, 0xad, 0xcb]
]

const g64a: [[integer]] = [
    [0xcb, 0xf2, 0x9c, 0xe4, 0x84, 0x22, 0x23, 0x25],
    [0xaf, 0x63, 0xdc, 0x4c, 0x86, 0x01, 0xec, 0x8c],
    [0x08, 0x9c, 0x44, 0x07, 0xb5, 0x45, 0x98, 0x6a],
    [0xe7, 0x1f, 0xa2, 0x19, 0x05, 0x41, 0x57, 0x4b]
]

const g128: [[integer]] = [
    [0x6c, 0x62, 0x27, 0x2e, 0x07, 0xbb, 0x01, 0x42, 0x62, 0xb8, 0x21, 0x75, 0x62, 0x95, 0xc5, 0x8d],
    [0xd2, 0x28, 0xcb, 0x69, 0x10, 0x1a, 0x8c, 0xaf, 0x78, 0x91, 0x2b, 0x70, 0x4e, 0x4a, 0x14, 0x1e],
    [0x08, 0x80, 0x94, 0x5a, 0xee, 0xab, 0x1b, 0xe9, 0x5a, 0xa0, 0x73, 0x30, 0x55, 0x26, 0xc0, 0x88],
    [0xa6, 0x8b, 0xb2, 0xa4, 0x34, 0x8b, 0x58, 0x22, 0x83, 0x6d, 0xbc, 0x78, 0xc6, 0xae, 0xe7, 0x3b]
]

const g128a: [[integer]] = [
    [0x6c, 0x62, 0x27, 0x2e, 0x07, 0xbb, 0x01, 0x42, 0x62, 0xb8, 0x21, 0x75, 0x62, 0x95, 0xc5, 0x8d],
    [0xd2, 0x28, 0xcb, 0x69, 0x6f, 0x1a, 0x8c, 0xaf, 0x78, 0x91, 0x2b, 0x70, 0x4e, 0x4a, 0x89, 0x64],
    [0x08, 0x80, 0x95, 0x44, 0xbb, 0xab, 0x1b, 0xe9, 0x5a, 0xa0, 0x73, 0x30, 0x55, 0xb6, 0x9a, 0x62],
    [0xa6, 0x8d, 0x62, 0x2c, 0xec, 0x8b, 0x58, 0x22, 0x83, 0x6d, 0xbc, 0x79, 0x77, 0xaf, 0x7f, 0x3b]
]

// ---- Go's golden halfState -- hash after len(in)/2 bytes -----------------
const half32: [[integer]] = [
    [102, 110, 118, 1, 0x81, 0x1c, 0x9d, 0xc5],
    [102, 110, 118, 1, 0x81, 0x1c, 0x9d, 0xc5],
    [102, 110, 118, 1, 0x05, 0x0c, 0x5d, 0x7e],
    [102, 110, 118, 1, 0x05, 0x0c, 0x5d, 0x7e]
]

const half32a: [[integer]] = [
    [102, 110, 118, 2, 0x81, 0x1c, 0x9d, 0xc5],
    [102, 110, 118, 2, 0x81, 0x1c, 0x9d, 0xc5],
    [102, 110, 118, 2, 0xe4, 0x0c, 0x29, 0x2c],
    [102, 110, 118, 2, 0xe4, 0x0c, 0x29, 0x2c]
]

const half64: [[integer]] = [
    [102, 110, 118, 3, 0xcb, 0xf2, 0x9c, 0xe4, 0x84, 0x22, 0x23, 0x25],
    [102, 110, 118, 3, 0xcb, 0xf2, 0x9c, 0xe4, 0x84, 0x22, 0x23, 0x25],
    [102, 110, 118, 3, 0xaf, 0x63, 0xbd, 0x4c, 0x86, 0x01, 0xb7, 0xbe],
    [102, 110, 118, 3, 0xaf, 0x63, 0xbd, 0x4c, 0x86, 0x01, 0xb7, 0xbe]
]

const half64a: [[integer]] = [
    [102, 110, 118, 4, 0xcb, 0xf2, 0x9c, 0xe4, 0x84, 0x22, 0x23, 0x25],
    [102, 110, 118, 4, 0xcb, 0xf2, 0x9c, 0xe4, 0x84, 0x22, 0x23, 0x25],
    [102, 110, 118, 4, 0xaf, 0x63, 0xdc, 0x4c, 0x86, 0x01, 0xec, 0x8c],
    [102, 110, 118, 4, 0xaf, 0x63, 0xdc, 0x4c, 0x86, 0x01, 0xec, 0x8c]
]

const half128: [[integer]] = [
    [102, 110, 118, 5, 0x6c, 0x62, 0x27, 0x2e, 0x07, 0xbb, 0x01, 0x42, 0x62, 0xb8, 0x21, 0x75, 0x62, 0x95, 0xc5, 0x8d],
    [102, 110, 118, 5, 0x6c, 0x62, 0x27, 0x2e, 0x07, 0xbb, 0x01, 0x42, 0x62, 0xb8, 0x21, 0x75, 0x62, 0x95, 0xc5, 0x8d],
    [102, 110, 118, 5, 0xd2, 0x28, 0xcb, 0x69, 0x10, 0x1a, 0x8c, 0xaf, 0x78, 0x91, 0x2b, 0x70, 0x4e, 0x4a, 0x14, 0x1e],
    [102, 110, 118, 5, 0xd2, 0x28, 0xcb, 0x69, 0x10, 0x1a, 0x8c, 0xaf, 0x78, 0x91, 0x2b, 0x70, 0x4e, 0x4a, 0x14, 0x1e]
]

const half128a: [[integer]] = [
    [102, 110, 118, 6, 0x6c, 0x62, 0x27, 0x2e, 0x07, 0xbb, 0x01, 0x42, 0x62, 0xb8, 0x21, 0x75, 0x62, 0x95, 0xc5, 0x8d],
    [102, 110, 118, 6, 0x6c, 0x62, 0x27, 0x2e, 0x07, 0xbb, 0x01, 0x42, 0x62, 0xb8, 0x21, 0x75, 0x62, 0x95, 0xc5, 0x8d],
    [102, 110, 118, 6, 0xd2, 0x28, 0xcb, 0x69, 0x6f, 0x1a, 0x8c, 0xaf, 0x78, 0x91, 0x2b, 0x70, 0x4e, 0x4a, 0x89, 0x64],
    [102, 110, 118, 6, 0xd2, 0x28, 0xcb, 0x69, 0x6f, 0x1a, 0x8c, 0xaf, 0x78, 0x91, 0x2b, 0x70, 0x4e, 0x4a, 0x89, 0x64]
]

// ---- helpers --------------------------------------------------------------

function list(a: [integer]) -> string {
    let s = "[" + strconv.itoa(a.length()) + "]"
    let i = 0
    while i < a.length() {
        s = s + " " + strconv.itoa(a[i])
        i = i + 1
    }
    return s
}

function bytes_of(s: string) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < string_length(s) {
        out.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return out
}

function bytes_of_range(s: string, from: integer, to: integer) -> [integer] {
    let out: [integer] = []
    let i = from
    while i < to {
        out.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return out
}

function tail_of(a: [integer], from: integer) -> [integer] {
    let out: [integer] = []
    let i = from
    while i < a.length() {
        out.push(a[i])
        i = i + 1
    }
    return out
}

function same_bytes(a: [integer], b: [integer]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    let i = 0
    while i < a.length() {
        if a[i] != b[i] {
            return false
        }
        i = i + 1
    }
    return true
}

function error_text(e: errors_Error) -> string {
    if e == null {
        return "nil"
    }
    return e.message
}

function make(kind: integer) -> fnv_Hash {
    if kind == 0 {
        return fnv.new32()
    }
    if kind == 1 {
        return fnv.new32a()
    }
    if kind == 2 {
        return fnv.new64()
    }
    if kind == 3 {
        return fnv.new64a()
    }
    if kind == 4 {
        return fnv.new128()
    }
    return fnv.new128a()
}

function gold_of(kind: integer) -> [[integer]] {
    if kind == 0 {
        return g32
    }
    if kind == 1 {
        return g32a
    }
    if kind == 2 {
        return g64
    }
    if kind == 3 {
        return g64a
    }
    if kind == 4 {
        return g128
    }
    return g128a
}

function half_of(kind: integer) -> [[integer]] {
    if kind == 0 {
        return half32
    }
    if kind == 1 {
        return half32a
    }
    if kind == 2 {
        return half64
    }
    if kind == 3 {
        return half64a
    }
    if kind == 4 {
        return half128
    }
    return half128a
}

function kind_name(kind: integer) -> string {
    if kind == 0 {
        return "32"
    }
    if kind == 1 {
        return "32a"
    }
    if kind == 2 {
        return "64"
    }
    if kind == 3 {
        return "64a"
    }
    if kind == 4 {
        return "128"
    }
    return "128a"
}

// ---- TestGolden32 .. TestGolden128a --------------------------------------

function test_golden() {
    let kind = 0
    while kind < 6 {
        let gold = gold_of(kind)
        let h = make(kind)
        let p = 0
        while p < 4 {
            h.reset()
            let n = h.write(bytes_of(gin[p]))
            let got = h.sum([])
            if n != string_length(gin[p]) {
                println("FAIL golden " + kind_name(kind) + " #" + strconv.itoa(p) + ": wrote " + strconv.itoa(n))
            } else if !same_bytes(got, gold[p]) {
                println("FAIL golden " + kind_name(kind) + " #" + strconv.itoa(p) + ": " + list(got) + " want " + list(gold[p]))
            } else {
                println("golden " + kind_name(kind) + " #" + strconv.itoa(p) + " ok")
            }
            p = p + 1
        }
        kind = kind + 1
    }
    println("golden tables done")
}

// ---- TestGoldenMarshal ----------------------------------------------------

function test_marshal() {
    let kind = 0
    while kind < 6 {
        let half = half_of(kind)
        let p = 0
        while p < 4 {
            let h = make(kind)
            let h2 = make(kind)
            let in_bytes = bytes_of(gin[p])
            let take = in_bytes.length() / 2
            h.write(bytes_of_range(gin[p], 0, take))

            let state = h.marshal_binary()
            let prefix: [integer] = [9, 9, 9, 9]
            let append_state = tail_of(h.append_binary(prefix), 4)
            let tag = "marshal " + kind_name(kind) + " #" + strconv.itoa(p)
            if !same_bytes(state, half[p]) {
                println("FAIL " + tag + ": state " + list(state) + " want " + list(half[p]))
            } else if !same_bytes(append_state, half[p]) {
                println("FAIL " + tag + ": append state " + list(append_state))
            } else {
                println(tag + " ok")
            }

            let err = h2.unmarshal_binary(state)
            if err != null {
                println("FAIL " + tag + ": unmarshal " + error_text(err))
            } else {
                let tail = bytes_of_range(gin[p], take, in_bytes.length())
                h.write(tail)
                h2.write(tail)
                if !same_bytes(h.sum([]), h2.sum([])) {
                    println("FAIL " + tag + ": unmarshaled sum differs")
                }
            }
            p = p + 1
        }
        kind = kind + 1
    }
    println("marshal tests done")
}

// ---- TestIntegrity --------------------------------------------------------

function test_integrity() {
    let data: [integer] = [49, 50, 3, 4, 5]
    let kind = 0
    while kind < 6 {
        let tag = "integrity " + kind_name(kind)
        let h = make(kind)
        h.write(data)
        let sum = h.sum([])

        if h.size() != sum.length() {
            println("FAIL " + tag + ": size " + strconv.itoa(h.size()) + " != sum length " + strconv.itoa(sum.length()))
        } else if !same_bytes(sum, h.sum([])) {
            println("FAIL " + tag + ": second Sum differs")
        } else {
            h.reset()
            h.write(data)
            if !same_bytes(sum, h.sum([])) {
                println("FAIL " + tag + ": after Reset")
            } else {
                h.reset()
                let first: [integer] = [49, 50]
                let second: [integer] = [3, 4, 5]
                h.write(first)
                h.write(second)
                if !same_bytes(sum, h.sum([])) {
                    println("FAIL " + tag + ": partial writes")
                } else if h.size() == 4 {
                    let s32 = h.sum32()
                    let be = (sum[0] << 24) | (sum[1] << 16) | (sum[2] << 8) | sum[3]
                    if s32 != be {
                        println("FAIL " + tag + ": Sum32 " + strconv.itoa(s32) + " != " + strconv.itoa(be))
                    } else {
                        println(tag + " ok")
                    }
                } else if h.size() == 8 {
                    let s64 = h.sum64()
                    let be: integer = (sum[0] << 56) | (sum[1] << 48) | (sum[2] << 40) | (sum[3] << 32) | (sum[4] << 24) | (sum[5] << 16) | (sum[6] << 8) | sum[7]
                    if s64 != be {
                        println("FAIL " + tag + ": Sum64 differs")
                    } else {
                        println(tag + " ok")
                    }
                } else {
                    println(tag + " ok")
                }
            }
        }
        kind = kind + 1
    }
    println("integrity tests done")
}

// ---- clone and unmarshal errors ------------------------------------------

function test_clone_and_errors() {
    let h = fnv.new64a()
    h.write(bytes_of("abc"))
    let copy_hash = h.clone()
    copy_hash.write(bytes_of("d"))
    let after = h.sum([])
    let expected: [integer] = [0xe7, 0x1f, 0xa2, 0x19, 0x05, 0x41, 0x57, 0x4b]
    if same_bytes(after, expected) {
        println("clone isolates state ok")
    } else {
        println("FAIL clone mutated the original: " + list(after))
    }

    let bad_id: [integer] = [0, 1, 2, 3, 4, 5, 6, 7]
    let e1 = h.unmarshal_binary(bad_id)
    println("bad id: " + error_text(e1))
    let short: [integer] = [102, 110, 118, 4]
    let e2 = h.unmarshal_binary(short)
    println("bad size: " + error_text(e2))
    println("error cases done")
}

function main() -> integer {
    test_golden()
    test_marshal()
    test_integrity()
    test_clone_and_errors()
    0
}
