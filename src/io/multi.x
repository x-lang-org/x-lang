// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/multi.go
module io

struct EofReader {}

export function (EofReader).read(_: [byte]) -> (integer, Error) {
    return (0, eof)
}

struct MultiReader {
    readers: [Reader],
}

export function (mutable mr: &MultiReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    while mr.readers.length() > 0 {
        if mr.readers.length() == 1 {
            {
                let (r, ok) = try_as<&MultiReader>(mr.readers[0])
                if ok {
                    mr.readers = r.readers
                    continue
                }
            }
        }
        (n, err) = mr.readers[0].read(p)
        if err == eof {
            mr.readers[0] = EofReader {}
            mr.readers = mr.readers[1..]
        }
        if n > 0 or err != eof {
            if err == eof and mr.readers.length() > 0 {
                err = nil
            }
            return (n, err)
        }
    }
    return (0, eof)
}

export function (mutable mr: &MultiReader).write_to(w: Writer) -> (int64, Error) {
    return mr.write_to_with_buffer(w, ([byte])::with_length(1024 * 32))
}

function (mutable mr: &MultiReader).write_to_with_buffer(w: Writer, buf: [byte]) -> (int64, Error) {
    let mutable sum: int64 = 0
    let mutable err: Error = nil
    for (i, r) in mr.readers {
        let mutable n: int64 = 0
        {
            let (mutable sub_mr, ok) = try_as<&MultiReader>(r)
            if ok {
                (n, err) = sub_mr.write_to_with_buffer(w, buf)
            } else {
                (n, err) = copy_buffer_inner(w, r, buf)
            }
        }
        sum += n
        if err != nil {
            mr.readers = mr.readers[i..]
            return (sum, err)
        }
        mr.readers[i] = nil
    }
    mr.readers = nil
    return (sum, nil)
}

// multi_reader returns a Reader that's the logical concatenation of
// the provided input readers. They're read sequentially. Once all
// inputs have returned EOF, Read will return EOF.  If any of the readers
// return a non-nil, non-EOF error, Read will return that error.
export function multi_reader(readers: [Reader]...) -> Reader {
    let r = ([Reader])::with_length(readers.length())
    r.copy_from(readers)
    return &MultiReader { readers: r }
}

struct MultiWriter {
    writers: [Writer],
}

export function (t: &MultiWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    for w in t.writers {
        (n, err) = w.write(p)
        if err != nil {
            return (n, err)
        }
        if n != p.length() {
            err = err_short_write
            return (n, err)
        }
    }
    return (p.length(), nil)
}

export function (t: &MultiWriter).write_string(s: string) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p: [byte] = nil
    for w in t.writers {
        {
            let (sw, ok) = try_as<StringWriter>(w)
            if ok {
                (n, err) = sw.write_string(s)
            } else {
                if p == nil {
                    p = s as [byte]
                }
                (n, err) = w.write(p)
            }
        }
        if err != nil {
            return (n, err)
        }
        if n != s.length() {
            err = err_short_write
            return (n, err)
        }
    }
    return (s.length(), nil)
}

// multi_writer creates a writer that duplicates its writes to all the
// provided writers, similar to the Unix tee(1) command.
// Each write is written to each listed writer, one at a time.
// If a listed writer returns an error, that overall write operation
// stops and returns the error; it does not continue down the list.
export function multi_writer(writers: [Writer]...) -> Writer {
    let mutable all_writers = ([Writer])::with_capacity(writers.length())
    for w in writers {
        {
            let (mw, ok) = try_as<&MultiWriter>(w)
            if ok {
                all_writers = all_writers.extend(mw.writers)
            } else {
                all_writers = all_writers.appending(w)
            }
        }
    }
    return &MultiWriter { writers: all_writers }
}
