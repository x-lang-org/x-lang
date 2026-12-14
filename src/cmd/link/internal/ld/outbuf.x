// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf.go
module ld

import cmd.internal.sys
import cmd.link.internal.loader
import encoding.binary
import errors
import log
import os

// If fallocate is not supported on this platform, return this error. The error
// is ignored where needed, and OutBuf writes to heap memory.
let err_no_fallocate = errors::new("operation not supported")

const OUTBUF_MODE = 0o775

// OutBuf is a buffered file writer.
// It is similar to the Writer in cmd/internal/bio with a few small differences.
// First, it tracks the output architecture and uses it to provide
// endian helpers.
// Second, it provides a very cheap offset counter that doesn't require
// any system calls to read the value.
// Third, it also mmaps the output file (if available). The intended usage is:
// - Mmap the output file
// - Write the content
// - possibly apply any edits in the output buffer
// - possibly write more content to the file. These writes take place in a heap
// backed buffer that will get synced to disk.
// - Munmap the output file
// And finally, it provides a mechanism by which you can multithread the
// writing of output files. This mechanism is accomplished by copying a OutBuf,
// and using it in the thread/task.
// Parallel OutBuf is intended to be used like:
// func write(out *OutBuf) {
// var wg sync.WaitGroup
// for i := 0; i < 10; i++ {
// wg.Add(1)
// view, err := out.View(start[i])
// if err != nil {
// // handle output
// continue
// }
// go func(out *OutBuf, i int) {
// // do output
// wg.Done()
// }(view, i)
// }
// wg.Wait()
// }
export struct OutBuf {
    arch: &sys::Arch,
    off: int64,
    buf: [byte],
    heap: [byte],
    name: string,
    f: &os::File,
    encbuf: [byte; 8],
    is_view: boolean,
}

export function (mutable out: &OutBuf).open(name: string) -> Error {
    if out.f != nil {
        return errors::new("cannot open more than one file")
    }
    let (f, err) = os::open_file(name, os::O_RDWR | os::O_CREATE | os::O_TRUNC, OUTBUF_MODE)
    if err != nil {
        return err
    }
    out.off = 0
    out.name = name
    out.f = f
    return nil
}

export function new_out_buf(arch: &sys::Arch) -> &OutBuf {
    return &OutBuf { arch: arch }
}

export function (out: &OutBuf).view(start: uint64) -> &OutBuf {
    return &OutBuf { arch: out.arch, name: out.name, buf: out.buf, heap: out.heap, off: start as int64, is_view: true }
}

let view_close_error = errors::new("cannot Close OutBuf from View")

export function (mutable out: &OutBuf).close() -> Error {
    if out.is_view {
        return view_close_error
    }
    if out.is_mmapped() {
        out.copy_heap()
        out.purge_signature_cache()
        out.munmap()
    }
    if out.f == nil {
        return nil
    }
    if out.heap.length() != 0 {
        {
            let (_, err) = out.f.write(out.heap)
            if err != nil {
                return err
            }
        }
    }
    {
        let err = out.f.close()
        if err != nil {
            return err
        }
    }
    out.f = nil
    return nil
}

// OutBuf.error_close closes the output file (if any).
// It is supposed to be called only at exit on error, so it doesn't do
// any clean up or buffer flushing, just closes the file.
export function (mutable out: &OutBuf).error_close() {
    if out.is_view {
        panic(view_close_error)
    }
    if out.f == nil {
        return
    }
    out.f.close()
    out.f = nil
}

// OutBuf.is_mmapped returns true if the OutBuf is mmaped.
function (out: &OutBuf).is_mmapped() -> boolean {
    return out.buf.length() != 0
}

// OutBuf.data returns the whole written OutBuf as a byte slice.
export function (mutable out: &OutBuf).data() -> [byte] {
    if out.is_mmapped() {
        out.copy_heap()
        return out.buf
    }
    return out.heap
}

// OutBuf.copy_heap copies the heap to the mmapped section of memory, returning true if
// a copy takes place.
function (mutable out: &OutBuf).copy_heap() -> boolean {
    if not out.is_mmapped() {
        return false
    }
    if out.is_view {
        panic("can't copyHeap a view")
    }
    let buf_len = out.buf.length()
    let heap_len = out.heap.length()
    let total = (buf_len + heap_len) as uint64
    if heap_len != 0 {
        {
            let err = out.mmap(total)
            if err != nil {
                exitf("mapping output file failed: %v", err)
            }
        }
    }
    return true
}

// MAX_OUT_BUF_HEAP_LEN limits the growth of the heap area.
const MAX_OUT_BUF_HEAP_LEN = 10 << 20

// OutBuf.write_loc determines the write location if a buffer is mmaped.
// We maintain two write buffers, an mmapped section, and a heap section for
// writing. When the mmapped section is full, we switch over the heap memory
// for writing.
function (mutable out: &OutBuf).write_loc(len_to_write: int64) -> (int64, [byte]) {
    let buf_len = out.buf.length() as int64
    if out.off + len_to_write <= buf_len {
        return (out.off, out.buf)
    }
    let mutable heap_pos = out.off - buf_len
    let mutable heap_len = out.heap.length() as int64
    let mutable len_needed = heap_pos + len_to_write
    if len_needed > heap_len {
        if out.is_view {
            panic("cannot write to heap in parallel")
        }
        if heap_len > MAX_OUT_BUF_HEAP_LEN and out.copy_heap() {
            heap_pos -= heap_len
            len_needed = heap_pos + len_to_write
            heap_len = 0
        }
        out.heap = out.heap.extend(([byte])::with_length(len_needed - heap_len))
    }
    return (heap_pos, out.heap)
}

export function (mutable out: &OutBuf).seek_set(p: int64) {
    out.off = p
}

export function (out: &OutBuf).offset() -> int64 {
    return out.off
}

// OutBuf.write writes the contents of v to the buffer.
export function (mutable out: &OutBuf).write(v: [byte]) -> (integer, Error) {
    let n = v.length()
    let (pos, buf) = out.write_loc(n as int64)
    buf[pos..].copy_from(v)
    out.off += n as int64
    return (n, nil)
}

export function (mutable out: &OutBuf).write8(v: uint8) {
    let (pos, mutable buf) = out.write_loc(1)
    buf[pos] = v
    out.off += 1
}

// OutBuf.write_byte is an alias for Write8 to fulfill the io.ByteWriter interface.
export function (mutable out: &OutBuf).write_byte(v: byte) -> Error {
    out.write8(v)
    return nil
}

export function (mutable out: &OutBuf).write16(v: uint16) {
    out.arch.byte_order.put_uint16(out.encbuf[..], v)
    out.write(out.encbuf[..<2])
}

export function (mutable out: &OutBuf).write32(v: uint32) {
    out.arch.byte_order.put_uint32(out.encbuf[..], v)
    out.write(out.encbuf[..<4])
}

export function (mutable out: &OutBuf).write32b(v: uint32) {
    binary::big_endian.put_uint32(out.encbuf[..], v)
    out.write(out.encbuf[..<4])
}

export function (mutable out: &OutBuf).write64(v: uint64) {
    out.arch.byte_order.put_uint64(out.encbuf[..], v)
    out.write(out.encbuf[..<8])
}

export function (mutable out: &OutBuf).write64b(v: uint64) {
    binary::big_endian.put_uint64(out.encbuf[..], v)
    out.write(out.encbuf[..<8])
}

export function (mutable out: &OutBuf).write_string(s: string) {
    let (pos, buf) = out.write_loc(s.length() as int64)
    let n = buf[pos..].copy_from(s)
    if n != s.length() {
        log::fatalf("WriteString truncated. buffer size: %d, offset: %d, len(s)=%d", out.buf.length(), out.off, s.length())
    }
    out.off += n as int64
}

// OutBuf.write_string_n writes the first n bytes of s.
// If n is larger than s.length() then it is padded with zero bytes.
export function (mutable out: &OutBuf).write_string_n(s: string, n: integer) {
    out.write_string_pad(s, n, zeros[..])
}

// OutBuf.write_string_pad writes the first n bytes of s.
// If n is larger than s.length() then it is padded with the bytes in pad (repeated as needed).
export function (mutable out: &OutBuf).write_string_pad(s: string, mutable n: integer, pad: [byte]) {
    if s.length() >= n {
        out.write_string(s[..<n])
    } else {
        out.write_string(s)
        n -= s.length()
        while n > pad.length() {
            out.write(pad)
            n -= pad.length()
        }
        out.write(pad[..<n])
    }
}

// OutBuf.write_sym writes the content of a Symbol, and returns the output buffer
// that we just wrote, so we can apply further edit to the symbol content.
// For generator symbols, it also sets the symbol's Data to the output
// buffer.
export function (mutable out: &OutBuf).write_sym(mutable ldr: &loader::Loader, s: loader::Sym) -> [byte] {
    if not ldr.is_generated_sym(s) {
        let p = ldr.data(s)
        let n = p.length() as int64
        let (pos, buf) = out.write_loc(n)
        buf[pos..].copy_from(p)
        out.off += n
        ldr.free_data(s)
        return buf[pos..<pos + n]
    } else {
        let n = ldr.sym_size(s)
        let (pos, buf) = out.write_loc(n)
        out.off += n
        ldr.make_symbol_updater(s).set_data(buf[pos..<pos + n])
        return buf[pos..<pos + n]
    }
}
