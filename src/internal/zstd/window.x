// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/window.go
module zstd

// Window stores up to size bytes of data.
// It is implemented as a circular buffer:
// sequential save calls append to the data slice until
// its length reaches configured size and after that,
// save calls overwrite previously saved data at off
// and update off such that it always points at
// the byte stored before others.
struct Window {
    size: integer,
    data: [byte],
    off: integer,
}

// Window.reset clears stored data and configures window size.
function (mutable w: &Window).reset(size: integer) {
    let mutable b = w.data[..<0]
    if b.capacity() < size {
        b = ([byte])::with_capacity(size)
    }
    w.data = b
    w.off = 0
    w.size = size
}

// Window.len returns the number of stored bytes.
function (w: &Window).len() -> uint32 {
    return w.data.length() as uint32
}

// Window.save stores up to size last bytes from the buf.
function (mutable w: &Window).save(buf: [byte]) {
    if w.size == 0 {
        return
    }
    if buf.length() == 0 {
        return
    }
    if buf.length() >= w.size {
        let from = buf.length() - w.size
        w.data = w.data[..<0].extend(buf[from..])
        w.off = 0
        return
    }
    let free = w.size - w.data.length()
    if free == 0 {
        let n = w.data[w.off..].copy_from(buf)
        if n == buf.length() {
            w.off += n
        } else {
            w.off = w.data.copy_from(buf[n..])
        }
    } else {
        if free >= buf.length() {
            w.data = w.data.extend(buf)
        } else {
            w.data = w.data.extend(buf[..<free])
            w.off = w.data.copy_from(buf[free..])
        }
    }
}

// Window.append_to appends stored bytes between from and to indices to the buf.
// Index from must be less or equal to index to and to must be less or equal to w.len().
function (w: &Window).append_to(mutable buf: [byte], mutable from: uint32, mutable to: uint32) -> [byte] {
    let data_len = w.data.length() as uint32
    from += w.off as uint32
    to += w.off as uint32
    let mutable wrap = false
    if from > data_len {
        from -= data_len
        wrap = not wrap
    }
    if to > data_len {
        to -= data_len
        wrap = not wrap
    }
    if wrap {
        buf = buf.extend(w.data[from..])
        return buf.extend(w.data[..<to])
    } else {
        return buf.extend(w.data[from..<to])
    }
}
