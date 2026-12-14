// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/register.go
module zip

import compress.flate
import errors
import io
import sync

// A Compressor returns a new compressing writer, writing to w.
// The WriteCloser's Close method must be used to flush pending data to w.
// The Compressor itself must be safe to invoke from multiple tasks
// simultaneously, but each returned writer will be used only by
// one task at a time.
export type Compressor = (io::Writer) -> (io::WriteCloser, Error)

// A Decompressor returns a new decompressing reader, reading from r.
// The `io::ReadCloser`'s Close method must be used to release associated resources.
// The Decompressor itself must be safe to invoke from multiple tasks
// simultaneously, but each returned reader will be used only by
// one task at a time.
export type Decompressor = (io::Reader) -> io::ReadCloser

let mutable flate_writer_pool = sync::Pool {}

function new_flate_writer(w: io::Writer) -> io::WriteCloser {
    let (mutable fw, ok) = try_as<&flate::Writer>(flate_writer_pool.get())
    if ok {
        fw.reset(w)
    } else {
        (fw, _) = flate::new_writer(w, 5)
    }
    return &PooledFlateWriter { fw: fw }
}

struct PooledFlateWriter {
    mu: sync::Mutex,
    fw: &flate::Writer,
}

export function (mutable w: &PooledFlateWriter).write(p: [byte]) -> (integer, Error) {
    w.mu.lock()
    defer w.mu.unlock()
    if w.fw == nil {
        return (0, errors::new("Write after Close"))
    }
    return w.fw.write(p)
}

export function (mutable w: &PooledFlateWriter).close() -> Error {
    w.mu.lock()
    defer w.mu.unlock()
    let mutable err: Error = nil
    if w.fw != nil {
        err = w.fw.close()
        flate_writer_pool.put(w.fw)
        w.fw = nil
    }
    return err
}

let mutable flate_reader_pool = sync::Pool {}

function new_flate_reader(r: io::Reader) -> io::ReadCloser {
    let (mutable fr, ok) = try_as<io::ReadCloser>(flate_reader_pool.get())
    if ok {
        (assert_as<flate::Resetter>(fr)).reset(r, nil)
    } else {
        fr = flate::new_reader(r)
    }
    return &PooledFlateReader { fr: fr }
}

struct PooledFlateReader {
    mu: sync::Mutex,
    fr: io::ReadCloser,
}

export function (mutable r: &PooledFlateReader).read(p: [byte]) -> (integer, Error) {
    r.mu.lock()
    defer r.mu.unlock()
    if r.fr == nil {
        return (0, errors::new("Read after Close"))
    }
    return r.fr.read(p)
}

export function (mutable r: &PooledFlateReader).close() -> Error {
    r.mu.lock()
    defer r.mu.unlock()
    let mutable err: Error = nil
    if r.fr != nil {
        err = r.fr.close()
        flate_reader_pool.put(r.fr)
        r.fr = nil
    }
    return err
}

let mutable compressors = sync::Map {}

let mutable decompressors = sync::Map {}

function init() {
    compressors.store(STORE, function(w: io::Writer) -> (io::WriteCloser, Error) {
        return (&NopCloser { writer: w }, nil)
    } as Compressor)
    compressors.store(DEFLATE, function(w: io::Writer) -> (io::WriteCloser, Error) {
        return (new_flate_writer(w), nil)
    } as Compressor)
    decompressors.store(STORE, io::nop_closer as Decompressor)
    decompressors.store(DEFLATE, new_flate_reader as Decompressor)
}

// register_decompressor allows custom decompressors for a specified method ID.
// The common methods `STORE` and `DEFLATE` are built in.
export function register_decompressor(method: uint16, dcomp: Decompressor) {
    {
        let (_, dup) = decompressors.load_or_store(method, dcomp)
        if dup {
            panic("decompressor already registered")
        }
    }
}

// register_compressor registers custom compressors for a specified method ID.
// The common methods `STORE` and `DEFLATE` are built in.
export function register_compressor(method: uint16, comp: Compressor) {
    {
        let (_, dup) = compressors.load_or_store(method, comp)
        if dup {
            panic("compressor already registered")
        }
    }
}

function compressor(method: uint16) -> Compressor {
    let (ci, ok) = compressors.load(method)
    if not ok {
        return nil
    }
    return assert_as<Compressor>(ci)
}

function decompressor(method: uint16) -> Decompressor {
    let (di, ok) = decompressors.load(method)
    if not ok {
        return nil
    }
    return assert_as<Decompressor>(di)
}
