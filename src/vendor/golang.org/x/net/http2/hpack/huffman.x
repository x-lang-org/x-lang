// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/http2/hpack/huffman.go
module hpack

import bytes
import errors
import io
import sync

let mutable buf_pool = sync::Pool { new: function() -> any {
    return &bytes::Buffer {}
} }

// huffman_decode decodes the string in v and writes the expanded
// result to w, returning the number of bytes written to w and the
// Write call's return value. At most one Write call is made.
export function huffman_decode(w: io::Writer, v: [byte]) -> (integer, Error) {
    let mutable buf = assert_as<&bytes::Buffer>(buf_pool.get())
    buf.reset()
    defer buf_pool.put(buf)
    {
        let err = huffman_decode_inner(buf, 0, v)
        if err != nil {
            return (0, err)
        }
    }
    return w.write(buf.bytes())
}

// huffman_decode_to_string decodes the string in v.
export function huffman_decode_to_string(v: [byte]) -> (string, Error) {
    let mutable buf = assert_as<&bytes::Buffer>(buf_pool.get())
    buf.reset()
    defer buf_pool.put(buf)
    {
        let err = huffman_decode_inner(buf, 0, v)
        if err != nil {
            return ("", err)
        }
    }
    return (buf.string(), nil)
}

// err_invalid_huffman is returned for errors found decoding
// Huffman-encoded strings.
export let err_invalid_huffman = errors::new("hpack: invalid Huffman-encoded data")

// huffman_decode_inner decodes v to buf.
// If maxLen is greater than 0, attempts to write more to buf than
// maxLen bytes will return ErrStringLength.
function huffman_decode_inner(mutable buf: &bytes::Buffer, max_len: integer, v: [byte]) -> Error {
    let root_huffman_node = get_root_huffman_node()
    let mutable n = root_huffman_node
    let mutable cur = 0 as uint
    let mutable cbits = 0 as uint8
    let mutable sbits = 0 as uint8
    for b in v {
        cur = (cur << 8) | (b as uint)
        cbits += 8
        sbits += 8
        while cbits >= 8 {
            let idx = (cur >> (cbits - 8)) as byte
            n = n.children[idx]
            if n == nil {
                return err_invalid_huffman
            }
            if n.children == nil {
                if max_len != 0 and buf.len() == max_len {
                    return err_string_length
                }
                buf.write_byte(n.sym)
                cbits -= n.code_len
                n = root_huffman_node
                sbits = cbits
            } else {
                cbits -= 8
            }
        }
    }
    while cbits > 0 {
        n = n.children[(cur << (8 - cbits)) as byte]
        if n == nil {
            return err_invalid_huffman
        }
        if n.children != nil or n.code_len > cbits {
            break
        }
        if max_len != 0 and buf.len() == max_len {
            return err_string_length
        }
        buf.write_byte(n.sym)
        cbits -= n.code_len
        n = root_huffman_node
        sbits = cbits
    }
    if sbits > 7 {
        return err_invalid_huffman
    }
    {
        let mask = ((1 << cbits) - 1) as uint
        if cur & mask != mask {
            return err_invalid_huffman
        }
    }
    return nil
}

// Incomparable is a zero-width, non-comparable type. Adding it to a struct
// makes that struct also non-comparable, and generally doesn't add
// any size (as long as it's first).
type Incomparable = [() -> unit; 0]

struct Node {
    _incomparable: Incomparable,
    children: &[&Node; 256],
    code_len: uint8,
    sym: byte,
}

function new_internal_node() -> &Node {
    return &Node { children: &([&Node; 256])::zero() }
}

let mutable build_root_once = sync::Once {}

let mutable lazy_root_huffman_node: &Node = nil

function get_root_huffman_node() -> &Node {
    build_root_once.do(build_root_huffman_node)
    return lazy_root_huffman_node
}

function build_root_huffman_node() {
    if huffman_codes.length() != 256 {
        panic("unexpected size")
    }
    lazy_root_huffman_node = new_internal_node()
    let mutable leaves = &([Node; 256])::zero()
    for (sym, code) in huffman_codes {
        let mutable code_len = huffman_code_len[sym]
        let mutable cur = lazy_root_huffman_node
        while code_len > 8 {
            code_len -= 8
            let i = (code >> code_len) as uint8
            if cur.children[i] == nil {
                cur.children[i] = new_internal_node()
            }
            cur = cur.children[i]
        }
        let shift = 8 - code_len
        let start = (code << shift) as uint8 as integer
        let end = (1 << shift) as integer
        leaves[sym].sym = sym as byte
        leaves[sym].code_len = code_len
        {
            let mutable i = start
            while i < start + end {
                cur.children[i] = &leaves[sym]
                i += 1
            }
        }
    }
}

// append_huffman_string appends s, as encoded in Huffman codes, to dst
// and returns the extended buffer.
export function append_huffman_string(mutable dst: [byte], s: string) -> [byte] {
    let mutable x: uint64 = 0
    let mutable n: uint = 0
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            n += huffman_code_len[c] as uint
            x <<= huffman_code_len[c] % 64
            x |= huffman_codes[c] as uint64
            if n >= 32 {
                n %= 32
                let y = (x >> n) as uint32
                dst = dst.appending_all([(y >> 24) as byte, (y >> 16) as byte, (y >> 8) as byte, y as byte])
            }
            i += 1
        }
    }
    {
        let over = n % 8
        if over > 0 {
            const EOS_CODE = 0x3fffffff
            const EOS_N_BITS = 30
            const EOS_PAD_BYTE = EOS_CODE >> (EOS_N_BITS - 8)
            let pad = 8 - over
            x = (x << pad) | (EOS_PAD_BYTE >> over)
            n += pad
        }
    }
    when n / 8 is {
        0 => {
            return dst
        }
        1 => {
            return dst.appending(x as byte)
        }
        2 => {
            let y = x as uint16
            return dst.appending_all([(y >> 8) as byte, y as byte])
        }
        3 => {
            let y = (x >> 8) as uint16
            return dst.appending_all([(y >> 8) as byte, y as byte, x as byte])
        }
    }
    let y = x as uint32
    return dst.appending_all([(y >> 24) as byte, (y >> 16) as byte, (y >> 8) as byte, y as byte])
}

// huffman_encode_length returns the number of bytes required to encode
// s in Huffman codes. The result is round up to byte boundary.
export function huffman_encode_length(s: string) -> uint64 {
    let mutable n = 0 as uint64
    {
        let mutable i = 0
        while i < s.length() {
            n += huffman_code_len[s[i]] as uint64
            i += 1
        }
    }
    return (n + 7) / 8
}
