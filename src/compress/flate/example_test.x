// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/example_test.go
module flate_test

import bytes
import compress.flate
import fmt
import io
import log
import os
import strings
import sync

// In performance critical applications, Reset can be used to discard the
// current compressor or decompressor state and reinitialize them quickly
// by taking advantage of previously allocated memory.
export function example_reset() {
    let proverbs = ["Don't communicate by sharing memory, share memory by communicating.\n", "Concurrency is not parallelism.\n", "The bigger the interface, the weaker the abstraction.\n", "Documentation is for users.\n"]
    let mutable r = strings::Reader {}
    let mutable b = bytes::Buffer {}
    let buf = ([byte])::with_length(32 << 10)
    let (mutable zw, err) = flate::new_writer(nil, flate::DEFAULT_COMPRESSION)
    if err != nil {
        log::fatal(err)
    }
    let zr = flate::new_reader(nil)
    for s in proverbs {
        r.reset(s)
        b.reset()
        zw.reset(&b)
        {
            let (_, err) = io::copy_buffer(zw, &r, buf)
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let err = zw.close()
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let err = (assert_as<flate::Resetter>(zr)).reset(&b, nil)
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let (_, err) = io::copy_buffer(os::stdout, zr, buf)
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let err = zr.close()
            if err != nil {
                log::fatal(err)
            }
        }
    }
}

// A preset dictionary can be used to improve the compression ratio.
// The downside to using a dictionary is that the compressor and decompressor
// must agree in advance what dictionary to use.
export function example_dictionary() {
    // The dictionary is a string of bytes. When compressing some input data,
    // the compressor will attempt to substitute substrings with matches found
    // in the dictionary. As such, the dictionary should only contain substrings
    // that are expected to be found in the actual data stream.
    const DICT = "<?xml version=\"1.0\"?>" + "<book>" + "<data>" + "<meta name=\"" + "\" content=\""
    // The data to compress should (but is not required to) contain frequent
    // substrings that match those in the dictionary.
    const DATA = "<?xml version=\"1.0\"?>\n<book>\n\t<meta name=\"title\" content=\"The Go Programming Language\"/>\n\t<meta name=\"authors\" content=\"Alan Donovan and Brian Kernighan\"/>\n\t<meta name=\"published\" content=\"2015-10-26\"/>\n\t<meta name=\"isbn\" content=\"978-0134190440\"/>\n\t<data>...</data>\n</book>\n"
    let mutable b = bytes::Buffer {}
    let (mutable zw, err) = flate::new_writer_dict(&b, flate::DEFAULT_COMPRESSION, DICT as [byte])
    if err != nil {
        log::fatal(err)
    }
    {
        let (_, err) = io::copy(zw, strings::new_reader(DATA))
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = zw.close()
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::println("Decompressed output using the dictionary:")
    let mutable zr = flate::new_reader_dict(bytes::new_reader(b.bytes()), DICT as [byte])
    {
        let (_, err) = io::copy(os::stdout, zr)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = zr.close()
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::println()
    fmt::println("Substrings matched by the dictionary are marked with #:")
    let mutable hash_dict = DICT as [byte]
    for i in 0..<hash_dict.length() {
        hash_dict[i] = '#'
    }
    zr = flate::new_reader_dict(&b, hash_dict)
    {
        let (_, err) = io::copy(os::stdout, zr)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = zr.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

// DEFLATE is suitable for transmitting compressed data across the network.
export function example_synchronization() {
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    let (rp, wp) = io::pipe()
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let (mutable zw, err) = flate::new_writer(wp, flate::BEST_SPEED)
        if err != nil {
            log::fatal(err)
        }
        let mutable b = ([byte])::with_length(256)
        for m in strings::fields_seq("A long time ago in a galaxy far, far away...") {
            b[0] = b[1..].copy_from(m) as uint8
            {
                let (_, err) = zw.write(b[..<1 + m.length()])
                if err != nil {
                    log::fatal(err)
                }
            }
            {
                let err = zw.flush()
                if err != nil {
                    log::fatal(err)
                }
            }
        }
        {
            let err = zw.close()
            if err != nil {
                log::fatal(err)
            }
        }
    }() }
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let zr = flate::new_reader(rp)
        let b = ([byte])::with_length(256)
        loop {
            {
                let (_, err) = io::read_full(zr, b[..<1])
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    log::fatal(err)
                }
            }
            let n = b[0] as integer
            {
                let (_, err) = io::read_full(zr, b[..<n])
                if err != nil {
                    log::fatal(err)
                }
            }
            fmt::printf("Received %d bytes: %s\n", n, b[..<n])
        }
        fmt::println()
        {
            let err = zr.close()
            if err != nil {
                log::fatal(err)
            }
        }
    }() }
}
