// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/multipart/formdata_test.go
module multipart

import bytes
import fmt
import io
import math
import net.textproto
import os
import strings
import testing

export function test_read_form(mutable t: &testing::T) {
    let b = strings::new_reader(strings::replace_all(MESSAGE, "\n", "\r\n"))
    let mutable r = new_reader(b, BOUNDARY)
    let (mutable f, err) = r.read_form(25)
    if err != nil {
        t.common.fatal("ReadForm:", err)
    }
    defer f.remove_all()
    {
        let g = f.value["texta"][0]
        let e = TEXTA_VALUE
        if g != e {
            t.common.errorf("texta value = %q, want %q", g, e)
        }
    }
    {
        let g = f.value["textb"][0]
        let e = TEXTB_VALUE
        if g != e {
            t.common.errorf("texta value = %q, want %q", g, e)
        }
    }
    let mutable fd = test_file(t, f.file["filea"][0], "filea.txt", FILEA_CONTENTS)
    {
        let (_, ok) = try_as<&os::File>(fd)
        if ok {
            t.common.error("file is *os.File, should not be")
        }
    }
    fd.close()
    fd = test_file(t, f.file["fileb"][0], "fileb.txt", FILEB_CONTENTS)
    {
        let (_, ok) = try_as<&os::File>(fd)
        if not ok {
            t.common.errorf("file has unexpected underlying type %T", fd)
        }
    }
    fd.close()
}

export function test_read_form_with_nameless_file(mutable t: &testing::T) {
    let b = strings::new_reader(strings::replace_all(MESSAGE_WITH_FILE_WITHOUT_NAME, "\n", "\r\n"))
    let mutable r = new_reader(b, BOUNDARY)
    let (mutable f, err) = r.read_form(25)
    if err != nil {
        t.common.fatal("ReadForm:", err)
    }
    defer f.remove_all()
    {
        let g = f.value["hiddenfile"][0]
        let e = FILEB_CONTENTS
        if g != e {
            t.common.errorf("hiddenfile value = %q, want %q", g, e)
        }
    }
}

// Issue 58384: Handle ReadForm(math.MaxInt64)
export function test_read_form_wit_file_name_max_memory_overflow(mutable t: &testing::T) {
    let b = strings::new_reader(strings::replace_all(MESSAGE_WITH_FILE_NAME, "\n", "\r\n"))
    let mutable r = new_reader(b, BOUNDARY)
    let (mutable f, err) = r.read_form(math::MAX_INT64)
    if err != nil {
        t.common.fatalf("ReadForm(MaxInt64): %v", err)
    }
    defer f.remove_all()
    let fd = test_file(t, f.file["filea"][0], "filea.txt", FILEA_CONTENTS)
    {
        let (_, ok) = try_as<&os::File>(fd)
        if ok {
            t.common.error("file is *os.File, should not be")
        }
    }
    fd.close()
}

// Issue 40430: Handle ReadForm(math.MaxInt64)
export function test_read_form_max_memory_overflow(mutable t: &testing::T) {
    let b = strings::new_reader(strings::replace_all(MESSAGE_WITH_TEXT_CONTENT_TYPE, "\n", "\r\n"))
    let mutable r = new_reader(b, BOUNDARY)
    let (mutable f, err) = r.read_form(math::MAX_INT64)
    if err != nil {
        t.common.fatalf("ReadForm(MaxInt64): %v", err)
    }
    if f == nil {
        t.common.fatal("ReadForm(MaxInt64): missing form")
    }
    defer f.remove_all()
    {
        let g = f.value["texta"][0]
        let e = TEXTA_VALUE
        if g != e {
            t.common.errorf("texta value = %q, want %q", g, e)
        }
    }
}

export function test_read_form_with_text_content_type(mutable t: &testing::T) {
    let b = strings::new_reader(strings::replace_all(MESSAGE_WITH_TEXT_CONTENT_TYPE, "\n", "\r\n"))
    let mutable r = new_reader(b, BOUNDARY)
    let (mutable f, err) = r.read_form(25)
    if err != nil {
        t.common.fatal("ReadForm:", err)
    }
    defer f.remove_all()
    {
        let g = f.value["texta"][0]
        let e = TEXTA_VALUE
        if g != e {
            t.common.errorf("texta value = %q, want %q", g, e)
        }
    }
}

function test_file(mutable t: &testing::T, mutable fh: &FileHeader, efn: string, econtent: string) -> File {
    if fh.filename != efn {
        t.common.errorf("filename = %q, want %q", fh.filename, efn)
    }
    if fh.size != econtent.length() as int64 {
        t.common.errorf("size = %d, want %d", fh.size, econtent.length())
    }
    let (f, mutable err) = fh.open()
    if err != nil {
        t.common.fatal("opening file:", err)
    }
    let mutable b = &strings::Builder {}
    (_, err) = io::copy(b, f)
    if err != nil {
        t.common.fatal("copying contents:", err)
    }
    {
        let g = b.string()
        if g != econtent {
            t.common.errorf("contents = %q, want %q", g, econtent)
        }
    }
    return f
}

const FILEA_CONTENTS = "This is a test file."

const FILEB_CONTENTS = "Another test file."

const TEXTA_VALUE = "foo"

const TEXTB_VALUE = "bar"

const BOUNDARY = "MyBoundary"

const MESSAGE_WITH_FILE_WITHOUT_NAME = "\n--MyBoundary\nContent-Disposition: form-data; name=\"hiddenfile\"; filename=\"\"\nContent-Type: text/plain\n\n" + FILEB_CONTENTS + "\n--MyBoundary--\n"

const MESSAGE_WITH_FILE_NAME = "\n--MyBoundary\nContent-Disposition: form-data; name=\"filea\"; filename=\"filea.txt\"\nContent-Type: text/plain\n\n" + FILEA_CONTENTS + "\n--MyBoundary--\n"

const MESSAGE_WITH_TEXT_CONTENT_TYPE = "\n--MyBoundary\nContent-Disposition: form-data; name=\"texta\"\nContent-Type: text/plain\n\n" + TEXTA_VALUE + "\n--MyBoundary\n"

const MESSAGE = "\n--MyBoundary\nContent-Disposition: form-data; name=\"filea\"; filename=\"filea.txt\"\nContent-Type: text/plain\n\n" + FILEA_CONTENTS + "\n--MyBoundary\nContent-Disposition: form-data; name=\"fileb\"; filename=\"fileb.txt\"\nContent-Type: text/plain\n\n" + FILEB_CONTENTS + "\n--MyBoundary\nContent-Disposition: form-data; name=\"texta\"\n\n" + TEXTA_VALUE + "\n--MyBoundary\nContent-Disposition: form-data; name=\"textb\"\n\n" + TEXTB_VALUE + "\n--MyBoundary--\n"

export function test_read_form_no_read_after_eof(mutable t: &testing::T) {
    let max_memory = (32 as int64) << 20
    let boundary = "---------------------------8d345eef0d38dc9"
    let body = "\n-----------------------------8d345eef0d38dc9\nContent-Disposition: form-data; name=\"version\"\n\n171\n-----------------------------8d345eef0d38dc9--"
    let mutable mr = new_reader(&FailOnReadAfterErrorReader { t: t, r: strings::new_reader(body) }, boundary)
    let (f, err) = mr.read_form(max_memory)
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("Got: %#v", f)
}

// FailOnReadAfterErrorReader is an io.Reader wrapping r.
// It fails t if any Read is called after a failing Read.
struct FailOnReadAfterErrorReader {
    t: &testing::T,
    r: io::Reader,
    saw_err: Error,
}

export function (mutable r: &FailOnReadAfterErrorReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if r.saw_err != nil {
        r.t.common.fatalf("unexpected Read on Reader after previous read saw error %v", r.saw_err)
    }
    (n, err) = r.r.read(p)
    r.saw_err = err
    return (n, err)
}

// test_read_form_non_file_max_memory asserts that the ReadForm maxMemory limit is applied
// while processing non-file form data as well as file form data.
export function test_read_form_non_file_max_memory(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    let n = 10 << 20
    let large_text_value = strings::repeat("1", n)
    let message = "--MyBoundary\nContent-Disposition: form-data; name=\"largetext\"\n\n" + large_text_value + "\n--MyBoundary--\n"
    let test_body = strings::replace_all(message, "\n", "\r\n")
    // Try parsing the form with increasing maxMemory values.
    // Changes in how we account for non-file form data may cause the exact point
    // where we change from rejecting the form as too large to accepting it to vary,
    // but we should see both successes and failures.
    const FAIL_WHEN_MAX_MEMORY_LESS_THAN = 128
    {
        let mutable max_memory = 0 as int64
        while max_memory < FAIL_WHEN_MAX_MEMORY_LESS_THAN * 2 {
            let b = strings::new_reader(test_body)
            let mutable r = new_reader(b, BOUNDARY)
            let (mutable f, err) = r.read_form(max_memory)
            if err != nil {
                max_memory += 16
                continue
            }
            {
                let g = f.value["largetext"][0]
                if g != large_text_value {
                    t.common.errorf("largetext mismatch: got size: %v, expected size: %v", g.length(), large_text_value.length())
                }
            }
            f.remove_all()
            if max_memory < FAIL_WHEN_MAX_MEMORY_LESS_THAN {
                t.common.errorf("ReadForm(%v): no error, expect to hit memory limit when maxMemory < %v", max_memory, FAIL_WHEN_MAX_MEMORY_LESS_THAN)
            }
            return
            max_memory += 16
        }
    }
    t.common.errorf("ReadForm(x) failed for x < 1024, expect success")
}

// test_read_form_metadata_too_large verifies that we account for the size of field names,
// MIME headers, and map entry overhead while limiting the memory consumption of parsed forms.
export function test_read_form_metadata_too_large(mutable t: &testing::T) {
    for test in [struct { name: string, f: (&Writer) -> unit } { name: "large name", f: function(mutable fw: &Writer) {
        let name = strings::repeat("a", 10 << 20)
        let (w, _) = fw.create_form_field(name)
        w.write("value" as [byte])
    } }, struct { name: string, f: (&Writer) -> unit } { name: "large MIME header", f: function(mutable fw: &Writer) {
        let h = textproto::MIMEHeader::new()
        h.set("Content-Disposition", "form-data; name=\"a\"")
        h.set("X-Foo", strings::repeat("a", 10 << 20))
        let (w, _) = fw.create_part(h)
        w.write("value" as [byte])
    } }, struct { name: string, f: (&Writer) -> unit } { name: "many parts", f: function(mutable fw: &Writer) {
        {
            let mutable i = 0
            while i < 110000 {
                let (w, _) = fw.create_form_field("f")
                w.write("v" as [byte])
                i += 1
            }
        }
    } }] {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            let mutable fw = new_writer(&buf)
            test.f(fw)
            {
                let err = fw.close()
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable fr = new_reader(&buf, fw.boundary())
            let (_, err) = fr.read_form(0)
            if err != err_message_too_large {
                t.common.errorf("fr.ReadForm() = %v, want ErrMessageTooLarge", err)
            }
        })
    }
}

// test_read_form_many_files_combined tests that a multipart form containing many files only
// results in a single on-disk file.
export function test_read_form_many_files_combined(t: &testing::T) {
    const DISTINCT = false
    test_read_form_many_files(t, DISTINCT)
}

// test_read_form_many_files_distinct tests that setting GODEBUG=multipartfiles=distinct
// results in every file in a multipart form being placed in a distinct on-disk file.
export function test_read_form_many_files_distinct(mutable t: &testing::T) {
    t.setenv("GODEBUG", "multipartfiles=distinct")
    const DISTINCT = true
    test_read_form_many_files(t, DISTINCT)
}

function test_read_form_many_files(mutable t: &testing::T, distinct: boolean) {
    let mutable buf = bytes::Buffer {}
    let mutable fw = new_writer(&buf)
    const NUM_FILES = 10
    {
        let mutable i = 0
        while i < NUM_FILES {
            let name = fmt::sprint(i)
            let (w, err) = fw.create_form_file(name, name)
            if err != nil {
                t.common.fatal(err)
            }
            w.write(name as [byte])
            i += 1
        }
    }
    {
        let err = fw.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable fr = new_reader(&buf, fw.boundary())
    fr.temp_dir = t.common.temp_dir()
    let (mutable form, mutable err) = fr.read_form(0)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let mutable i = 0
        while i < NUM_FILES {
            let name = fmt::sprint(i)
            {
                let got = form.file[name].length()
                if got != 1 {
                    t.common.fatalf("form.File[%q] has %v entries, want 1", name, got)
                }
            }
            let mutable fh = form.file[name][0]
            let (file, mutable err) = fh.open()
            if err != nil {
                t.common.fatalf("form.File[%q].Open() = %v", name, err)
            }
            if distinct {
                {
                    let (_, ok) = try_as<&os::File>(file)
                    if not ok {
                        t.common.fatalf("form.File[%q].Open: %T, want *os.File", name, file)
                    }
                }
            }
            let mutable got: [byte] = nil
            (got, err) = io::read_all(file)
            file.close()
            if got as string != name or err != nil {
                t.common.fatalf("read form.File[%q]: %q, %v; want %q, nil", name, got as string, err, name)
            }
            i += 1
        }
    }
    let mutable dir: &os::File = nil
    (dir, err) = os::open(fr.temp_dir)
    if err != nil {
        t.common.fatal(err)
    }
    defer dir.close()
    let mutable names: [string] = nil
    (names, err) = dir.readdirnames(0)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable want_names = 1
    if distinct {
        want_names = NUM_FILES
    }
    if names.length() != want_names {
        t.common.fatalf("temp dir contains %v files; want 1", names.length())
    }
    {
        let err = form.remove_all()
        if err != nil {
            t.common.fatalf("form.RemoveAll() = %v", err)
        }
    }
    (names, err) = dir.readdirnames(0)
    if err != nil {
        t.common.fatal(err)
    }
    if names.length() != 0 {
        t.common.fatalf("temp dir contains %v files; want 0", names.length())
    }
}

export function test_read_form_limits(mutable t: &testing::T) {
    for test in [struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { values: 1000 }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { values: 1001, want_err: err_message_too_large }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { values: 500, files: 500 }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { values: 501, files: 500, want_err: err_message_too_large }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { files: 1000 }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { files: 1001, want_err: err_message_too_large }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { files: 1, extra_keys_per_file: 9998 }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { files: 1, extra_keys_per_file: 10000, want_err: err_message_too_large }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { godebug: "multipartmaxparts=100", values: 100 }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { godebug: "multipartmaxparts=100", values: 101, want_err: err_message_too_large }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } { godebug: "multipartmaxheaders=100", files: 2, extra_keys_per_file: 48 }, struct { values: integer, files: integer, extra_keys_per_file: integer, want_err: Error, godebug: string } {
        godebug: "multipartmaxheaders=100",
        files: 2,
        extra_keys_per_file: 50,
        want_err: err_message_too_large,
    }] {
        let mutable name = fmt::sprintf("values=%v/files=%v/extraKeysPerFile=%v", test.values, test.files, test.extra_keys_per_file)
        if test.godebug != "" {
            name += fmt::sprintf("/godebug=%v", test.godebug)
        }
        t.run(name, function(mutable t: &testing::T) {
            if test.godebug != "" {
                t.setenv("GODEBUG", test.godebug)
            }
            let mutable buf = bytes::Buffer {}
            let mutable fw = new_writer(&buf)
            {
                let mutable i = 0
                while i < test.values {
                    let (w, _) = fw.create_form_field(fmt::sprintf("field%v", i))
                    fmt::fprintf(w, "value %v", i)
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < test.files {
                    let h = textproto::MIMEHeader::new()
                    h.set("Content-Disposition", fmt::sprintf("form-data; name=\"file%v\"; filename=\"file%v\"", i, i))
                    h.set("Content-Type", "application/octet-stream")
                    {
                        let mutable j = 0
                        while j < test.extra_keys_per_file {
                            h.set(fmt::sprintf("k%v", j), "v")
                            j += 1
                        }
                    }
                    let (w, _) = fw.create_part(h)
                    fmt::fprintf(w, "value %v", i)
                    i += 1
                }
            }
            {
                let err = fw.close()
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable fr = new_reader(bytes::new_reader(buf.bytes()), fw.boundary())
            let (mutable form, err) = fr.read_form(1 << 10)
            if err == nil {
                defer form.remove_all()
            }
            if err != test.want_err {
                t.common.errorf("ReadForm = %v, want %v", err, test.want_err)
            }
        })
    }
}

export function test_read_form_endless_header_line(mutable t: &testing::T) {
    for test in [struct { name: string, prefix: string } { name: "name", prefix: "X-" }, struct { name: string, prefix: string } { name: "value", prefix: "X-Header: " }, struct { name: string, prefix: string } { name: "continuation", prefix: "X-Header: foo\r\n  " }] {
        t.run(test.name, function(mutable t: &testing::T) {
            const EOL = "\r\n"
            let mutable s = "--boundary" + EOL
            s += "Content-Disposition: form-data; name=\"a\"" + EOL
            s += "Content-Type: text/plain" + EOL
            s += test.prefix
            let fr = io::multi_reader(strings::new_reader(s), 'X' as NeverendingReader)
            let mutable r = new_reader(fr, "boundary")
            let (_, err) = r.read_form(1 << 20)
            if err != err_message_too_large {
                t.common.fatalf("ReadForm(1 << 20): %v, want ErrMessageTooLarge", err)
            }
        })
    }
}

type NeverendingReader = byte

export function (r: NeverendingReader).read(mutable p: [byte]) -> (integer, Error) {
    for i in 0..<p.length() {
        p[i] = r as byte
    }
    return (p.length(), nil)
}

export function benchmark_read_form(mutable b: &testing::B) {
    for test in [struct { name: string, form: (&Writer, integer) -> unit } { name: "fields", form: function(mutable fw: &Writer, count: integer) {
        {
            let mutable i = 0
            while i < count {
                let (w, _) = fw.create_form_field(fmt::sprintf("field%v", i))
                fmt::fprintf(w, "value %v", i)
                i += 1
            }
        }
    } }, struct { name: string, form: (&Writer, integer) -> unit } { name: "files", form: function(mutable fw: &Writer, count: integer) {
        {
            let mutable i = 0
            while i < count {
                let (w, _) = fw.create_form_file(fmt::sprintf("field%v", i), fmt::sprintf("file%v", i))
                fmt::fprintf(w, "value %v", i)
                i += 1
            }
        }
    } }] {
        b.run(test.name, function(mutable b: &testing::B) {
            for max_memory in [0, 1 << 20] {
                let mutable buf = bytes::Buffer {}
                let mutable fw = new_writer(&buf)
                test.form(fw, 10)
                {
                    let err = fw.close()
                    if err != nil {
                        b.common.fatal(err)
                    }
                }
                b.run(fmt::sprintf("maxMemory=%v", max_memory), function(mutable b: &testing::B) {
                    b.report_allocs()
                    {
                        let mutable i = 0
                        while i < b.n {
                            let mutable fr = new_reader(bytes::new_reader(buf.bytes()), fw.boundary())
                            let (mutable form, err) = fr.read_form(max_memory)
                            if err != nil {
                                b.common.fatal(err)
                            }
                            form.remove_all()
                            i += 1
                        }
                    }
                })
            }
        })
    }
}
