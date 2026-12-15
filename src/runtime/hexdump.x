// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/hexdump.x
module runtime

import internal.goarch
import unsafe

//x:linkname hexdump_words_inner runtime.hexdumpWords
// hexdump_words_inner prints a word-oriented hex dump of [p, p+len).
// If mark != nil, it will be passed to hexdumper.mark.
function hexdump_words_inner(p: uintptr, len: uintptr, mark: (uintptr, HexdumpMarker) -> unit) {
    printlock()
    let sym_mark = function(u: uintptr, hm: HexdumpMarker) {
        if mark != nil {
            mark(u, hm)
        }
        let val = *(u as unsafe::Pointer as &uintptr)
        let fn = findfunc(val)
        if fn.valid() {
            hm.start()
            print("<", funcname(fn), "+", (val - fn.entry()) as Hex, ">\n")
        }
    }
    let mutable h = Hexdumper { addr: p, mark: sym_mark }
    h.write(unsafe::slice(p as unsafe::Pointer as &byte, len))
    h.close()
    printunlock()
}

// Hexdumper is a Swiss-army knife hex dumper.
// To use, optionally set addr and wordBytes, then call write repeatedly,
// followed by close.
struct Hexdumper {
    addr: uintptr,
    addr_bytes: uint8,
    word_bytes: uint8,
    mark: (uintptr, HexdumpMarker) -> unit,
    ready: int8,
    data_buf: [byte; 16],
    data_pos: uint8,
    data_skip: uint8,
    to_pos: [byte; 16],
}

struct HexdumpMarker {
    chars: integer,
}

function (mutable h: &Hexdumper).write(mutable data: [byte]) {
    if h.ready == 0 {
        h.init()
    }
    if h.data_pos > 0 {
        let n = h.data_buf[h.data_pos..].copy_from(data)
        h.data_pos += n as uint8
        data = data[n..]
        if h.data_pos < h.data_buf.length() as uint8 {
            return
        }
        h.flush_line(h.data_buf[..])
        h.data_pos = 0
    }
    while data.length() >= h.data_buf.length() {
        h.flush_line(data[..<h.data_buf.length()])
        data = data[h.data_buf.length()..]
    }
    h.data_pos = h.data_buf[..].copy_from(data) as uint8
}

function (mutable h: &Hexdumper).close() {
    if h.data_pos > 0 {
        h.flush_line(h.data_buf[..<h.data_pos])
    }
}

function (mutable h: &Hexdumper).init() {
    const BYTES_PER_LINE = h.data_buf.length()
    if h.addr_bytes == 0 {
        h.addr_bytes = goarch::PTR_SIZE
    } else if h.addr_bytes < 0 or h.addr_bytes > goarch::PTR_SIZE {
        throw("invalid addrBytes")
    }
    if h.word_bytes == 0 {
        h.word_bytes = goarch::PTR_SIZE
    }
    let wb = h.word_bytes as integer
    if wb < 0 or wb >= BYTES_PER_LINE or wb & (wb - 1) != 0 {
        throw("invalid wordBytes")
    }
    for i in 0..<h.to_pos.length() {
        let mutable field = 0
        if goarch::BIG_ENDIAN {
            field = i
        } else {
            field = i ^ ((wb - 1) as integer)
        }
        h.to_pos[i] = (field * 2 + field / 4 + field / 8) as byte
    }
    let n_addr = h.addr & ~((BYTES_PER_LINE - 1) as uintptr as uintptr)
    h.data_pos = (h.addr - n_addr) as uint8
    h.data_skip = (h.addr - n_addr) as uint8
    h.addr = n_addr
    h.ready = 1
}

function (mutable h: &Hexdumper).flush_line(data: [byte]) {
    const BYTES_PER_LINE = h.data_buf.length()
    const MAX_ADDR_CHARS = 2 * goarch::PTR_SIZE
    const ADDR_SEP = ": "
    let data_start = ((2 * h.addr_bytes) as integer) + ADDR_SEP.length()
    // DATA_CHARS uses the same formula to toPos above. We calculate it with the
    // "last field", then add the size of the last field.
    const DATA_CHARS = (BYTES_PER_LINE - 1) * 2 + (BYTES_PER_LINE - 1) / 4 + (BYTES_PER_LINE - 1) / 8 + 2
    const ASCII_SEP = "  "
    let ascii_start = data_start + DATA_CHARS + ASCII_SEP.length()
    const ASCII_CHARS = BYTES_PER_LINE
    let nl_pos = ascii_start + ASCII_CHARS
    let mutable line_buf: [byte; MAX_ADDR_CHARS + ADDR_SEP.length() + DATA_CHARS + ASCII_SEP.length() + ASCII_CHARS + 1] = ([byte; 73])::zero()
    let clear = function() {
        for i in 0..<line_buf.length() {
            line_buf[i] = ' '
        }
    }
    clear()
    if h.ready == 1 {
        for (offset, pos) in h.to_pos {
            h.fmt_hex(line_buf[data_start + ((pos + 1) as integer)..][..<1], offset as uint64)
        }
        for offset in 0..<ASCII_CHARS {
            h.fmt_hex(line_buf[ascii_start + offset..][..<1], offset as uint64)
        }
        line_buf[nl_pos] = '\n'
        gwrite(line_buf[..<nl_pos + 1])
        clear()
        h.ready = 2
    }
    h.fmt_hex(line_buf[..<2 * h.addr_bytes], h.addr as uint64)
    line_buf[2 * h.addr_bytes..].copy_from(ADDR_SEP)
    for (offset, b) in data {
        if offset < h.data_skip as integer {
            continue
        }
        let pos = h.to_pos[offset]
        h.fmt_hex(line_buf[data_start + (pos as integer)..][..<2], b as uint64)
        line_buf[data_start + DATA_CHARS..].copy_from(ASCII_SEP)
        let mutable ascii = '.' as uint8
        if b >= ' ' and b <= '~' {
            ascii = b
        }
        line_buf[ascii_start + offset] = ascii
    }
    let end = ascii_start + data.length()
    line_buf[end] = '\n'
    let buf = line_buf[..<end + 1]
    gwrite(buf)
    if h.mark != nil {
        clear()
        {
            let mutable offset = 0
            while offset + (h.word_bytes as integer) <= data.length() {
                if offset < h.data_skip as integer {
                    offset += h.word_bytes as integer
                    continue
                }
                let addr = h.addr + (offset as uintptr)
                let caret = data_start + (min(h.to_pos[offset], h.to_pos[offset + (h.word_bytes as integer) - 1]) as integer)
                h.mark(addr, HexdumpMarker { chars: caret })
                offset += h.word_bytes as integer
            }
        }
    }
    h.addr += BYTES_PER_LINE as uintptr
    h.data_pos = 0
    h.data_skip = 0
}

// Hexdumper.fmt_hex formats v in base 16 into buf. It fills all of buf. If buf is too
// small to represent v, it the output will start with '*'.
function (h: &Hexdumper).fmt_hex(mutable buf: [byte], mutable v: uint64) {
    const DIG = "0123456789abcdef"
    let mutable i = buf.length() - 1
    while i >= 0 {
        buf[i] = DIG[v % 16]
        v /= 16
        i -= 1
    }
    if v != 0 {
        buf[0] = '*'
    }
}

function (mutable m: HexdumpMarker).start() {
    let mutable spaces: [byte; 64] = ([byte; 64])::zero()
    for i in 0..<spaces.length() {
        spaces[i] = ' '
    }
    while m.chars > spaces.length() {
        gwrite(spaces[..])
        m.chars -= spaces.length()
    }
    gwrite(spaces[..<m.chars])
    print("^ ")
}
