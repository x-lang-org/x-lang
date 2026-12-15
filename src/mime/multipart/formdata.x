// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/mime/multipart/formdata.x
module multipart

import bytes
import errors
import internal.godebug
import io
import math
import net.textproto
import os
import strconv

// err_message_too_large is returned by ReadForm if the message form
// data is too large to be processed.
export let err_message_too_large = errors::new("multipart: message too large")

// Reader.read_form parses an entire multipart message whose parts have
// a Content-Disposition of "form-data".
// It stores up to maxMemory bytes + 10MB (reserved for non-file parts)
// in memory. File parts which can't be stored in memory will be stored on
// disk in temporary files.
// It returns `err_message_too_large` if all non-file parts can't be stored in
// memory.
export function (mutable r: &Reader).read_form(max_memory: int64) -> (&Form, Error) {
    return r.read_form_inner(max_memory)
}

let mutable multipartfiles = godebug::new("#multipartfiles")

let mutable multipartmaxparts = godebug::new("multipartmaxparts")

function (mutable r: &Reader).read_form_inner(mutable max_memory: int64) -> (_: &Form, mutable err: Error) {
    let mutable form = &Form { value: ({string: [string]})::new(), file: ({string: [&FileHeader]})::new() }
    let mutable file: &os::File = nil
    let mutable file_off: int64 = 0
    let mutable num_disk_files = 0
    let mutable combine_files = true
    if multipartfiles.value() == "distinct" {
        combine_files = false
    }
    let mutable max_parts = 1000
    {
        let s = multipartmaxparts.value()
        if s != "" {
            {
                let (v, err) = strconv::atoi(s)
                if err == nil and v >= 0 {
                    max_parts = v
                    multipartmaxparts.inc_non_default()
                }
            }
        }
    }
    let mutable max_headers = max_mime_headers()
    defer function() {
        if file != nil {
            {
                let cerr = file.close()
                if err == nil {
                    err = cerr
                }
            }
        }
        if combine_files and num_disk_files > 1 {
            for fhs in form.file.values() {
                for fh in fhs {
                    fh.tmpshared = true
                }
            }
        }
        if err != nil {
            form.remove_all()
            if file != nil {
                os::remove(file.name())
            }
        }
    }()
    if max_memory < 0 {
        max_memory = 0
    }
    let mutable max_file_memory_bytes = max_memory
    if max_file_memory_bytes == math::MAX_INT64 {
        max_file_memory_bytes -= 1
    }
    let mutable max_memory_bytes = max_memory + ((10 << 20) as int64)
    if max_memory_bytes <= 0 {
        max_memory_bytes = math::MAX_INT64
    }
    let mutable copy_buf: [byte] = nil
    loop {
        let (mutable p, mutable err) = r.next_part_inner(false, max_memory_bytes, max_headers)
        if err == io::eof {
            break
        }
        if err != nil {
            return (nil, err)
        }
        if max_parts <= 0 {
            return (nil, err_message_too_large)
        }
        max_parts -= 1
        let name = p.form_name()
        if name == "" {
            continue
        }
        let filename = p.file_name()
        // Multiple values for the same key (one map entry, longer slice) are cheaper
        // than the same number of values for different keys (many map entries), but
        // using a consistent per-value cost for overhead is simpler.
        const MAP_ENTRY_OVERHEAD = 200
        max_memory_bytes -= name.length() as int64
        max_memory_bytes -= MAP_ENTRY_OVERHEAD
        if max_memory_bytes < 0 {
            return (nil, err_message_too_large)
        }
        let mutable b = bytes::Buffer {}
        if filename == "" {
            let (n, err) = io::copy_n(&b, p, max_memory_bytes + 1)
            if err != nil and err != io::eof {
                return (nil, err)
            }
            max_memory_bytes -= n
            if max_memory_bytes < 0 {
                return (nil, err_message_too_large)
            }
            form.value[name] = form.value[name].appending(b.string())
            continue
        }
        // file, store in memory or on disk
        const FILE_HEADER_SIZE = 100
        max_memory_bytes -= mime_header_size(p.header)
        max_memory_bytes -= MAP_ENTRY_OVERHEAD
        max_memory_bytes -= FILE_HEADER_SIZE
        if max_memory_bytes < 0 {
            return (nil, err_message_too_large)
        }
        for (_, v) in p.header {
            max_headers -= v.length() as int64
        }
        let mutable fh = &FileHeader { filename: filename, header: p.header }
        let (n, _re_0_1) = io::copy_n(&b, p, max_file_memory_bytes + 1)
        err = _re_0_1
        if err != nil and err != io::eof {
            return (nil, err)
        }
        if n > max_file_memory_bytes {
            if file == nil {
                (file, err) = os::create_temp(r.temp_dir, "multipart-")
                if err != nil {
                    return (nil, err)
                }
            }
            num_disk_files += 1
            {
                let (_, err) = file.write(b.bytes())
                if err != nil {
                    return (nil, err)
                }
            }
            if copy_buf == nil {
                copy_buf = ([byte])::with_length(32 * 1024)
            }
            let (remaining_size, err) = io::copy_buffer(WriterOnly_formdata_1 { writer: file }, p, copy_buf)
            if err != nil {
                return (nil, err)
            }
            fh.tmpfile = file.name()
            fh.size = (b.len() as int64) + remaining_size
            fh.tmpoff = file_off
            file_off += fh.size
            if not combine_files {
                {
                    let err = file.close()
                    if err != nil {
                        return (nil, err)
                    }
                }
                file = nil
            }
        } else {
            fh.content = b.bytes()
            fh.size = fh.content.length() as int64
            max_file_memory_bytes -= n
            max_memory_bytes -= n
        }
        form.file[name] = form.file[name].appending(fh)
    }
    return (form, nil)
}

function mime_header_size(h: textproto::MIMEHeader) -> int64 {
    let mutable size: int64 = 0
    size = 400
    for (k, vs) in h {
        size += k.length() as int64
        size += 200
        for v in vs {
            size += v.length() as int64
        }
    }
    return size
}

// Form is a parsed multipart form.
// Its File parts are stored either in memory or on disk,
// and are accessible via the `&FileHeader`'s Open method.
// Its Value parts are stored as strings.
// Both are keyed by field name.
export struct Form {
    export value: {string: [string]},
    export file: {string: [&FileHeader]},
}

// Form.remove_all removes any temporary files associated with a `Form`.
export function (f: &Form).remove_all() -> Error {
    let mutable err: Error = nil
    for fhs in f.file.values() {
        for fh in fhs {
            if fh.tmpfile != "" {
                let e = os::remove(fh.tmpfile)
                if e != nil and not errors::is(e, os::err_not_exist) and err == nil {
                    err = e
                }
            }
        }
    }
    return err
}

// A FileHeader describes a file part of a multipart request.
export struct FileHeader {
    export filename: string,
    export header: textproto::MIMEHeader,
    export size: int64,
    content: [byte],
    tmpfile: string,
    tmpoff: int64,
    tmpshared: boolean,
}

// FileHeader.open opens and returns the `FileHeader`'s associated File.
export function (fh: &FileHeader).open() -> (File, Error) {
    {
        let b = fh.content
        if b != nil {
            let r = io::new_section_reader(bytes::new_reader(b), 0, b.length() as int64)
            return (SectionReadCloser { section_reader: r, closer: nil }, nil)
        }
    }
    if fh.tmpshared {
        let (f, err) = os::open(fh.tmpfile)
        if err != nil {
            return (nil, err)
        }
        let r = io::new_section_reader(f, fh.tmpoff, fh.size)
        return (SectionReadCloser { section_reader: r, closer: f }, nil)
    }
    return os::open(fh.tmpfile)
}

// File is an interface to access the file part of a multipart message.
// Its contents may be either stored in memory or on disk.
// If stored on disk, the File's underlying concrete type will be an *os.File.
export interface File extends io::Reader, io::ReaderAt, io::Seeker, io::Closer {}

struct SectionReadCloser {
    export section_reader: &io::SectionReader,
    export closer: io::Closer,
}

export function (self_recv: SectionReadCloser).outer() -> (io::ReaderAt, int64, int64) {
    return self_recv.section_reader.outer()
}

export function (self_recv: SectionReadCloser).read(p: [byte]) -> (integer, Error) {
    return self_recv.section_reader.read(p)
}

export function (self_recv: SectionReadCloser).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.section_reader.read_at(p, off)
}

export function (self_recv: SectionReadCloser).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.section_reader.seek(offset, whence)
}

export function (self_recv: SectionReadCloser).size() -> int64 {
    return self_recv.section_reader.size()
}

export function (rc: SectionReadCloser).close() -> Error {
    if rc.closer != nil {
        return rc.closer.close()
    }
    return nil
}

// os.File.ReadFrom will allocate its own copy buffer if we let io.Copy use it.
struct WriterOnly_formdata_1 {
    export writer: io::Writer,
}

export function (self_recv: WriterOnly_formdata_1).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}
