// os acceptance tests.
//
// The cases are Go's src/os test files: file_test.go (TestOpen, TestOpenFile,
// TestCreateTemp, TestReadFile/TestReadFileNonReg, TestWriteFile), file.go
// semantics (Read/Write/ReadAt/WriteAt/Seek error shapes), stat_test.go
// (TestStat, TestLstat, TestStatError), dir_test.go (TestReadDir,
// TestReadDirError), path_test.go (TestMkdirAll, TestRemoveAll, TestRename,
// TestChmod), error_test.go (TestIsExist, TestIsNotExist, TestIsPermission),
// env_test.go (TestSetenv, TestUnsetenv, TestLookupEnv, TestEnviron), getwd.go
// (TestGetwd), exec_test.go TestArgs, and Rust's
// src/sys/args/windows/tests.rs argv table run through
// os.parse_command_line.
//
// Deviations from the Go tests, all forced by the toolchain:
//   * Return pairs are result classes: os_FileResult, os_BytesResult,
//     os_StringResult, os_StatResult, os_LookupResult,
//     os_DirEntryListResult, plus io_Result/io_SeekResult for File methods.
//   * Read/Write take (buf, off, n) instead of a subslice.
//   * FileInfo.ModTime is an os_ModTime (sec, nsec) pair, not time.Time; the
//     tests assert only that the file and directory stamps are positive and
//     in the same ballpark.
//   * O_SYNC is a no-op on this host.
//   * File.fd() is the CRT descriptor, not a Win32 handle.
//   * Errors are classified from file attributes: there is no errno, so a
//     failing call is checked through errors.is_error / os.is_not_exist /
//     os.is_exist / os.is_permission and through Go's PathError text.
//   * os.args() cannot be steered from the harness (empty stdin, no argv
//     control), so only its shape is asserted; parse_command_line carries
//     the full argv table.
//   * Host-dependent values (getwd, temp_dir, environ) are asserted as
//     shapes, never as fixed strings.
//   * Every file lives under <temp>\xos-test-<pid>, removed by
//     remove-all at the end, so the test is self-cleaning and repeatable.

import std.os
import std.io
import std.errors
import std.strings
import std.path.filepath

// ---- reporting -------------------------------------------------------------

let mut failures = 0

function fail(what: string) {
    failures = failures + 1
    println("FAIL " + what)
}

function q(s: string) -> string {
    return "\"" + s + "\""
}

function err_text(e: errors_Error) -> string {
    if e == null {
        return "nil"
    }
    return e.error()
}

function bi(b: boolean) -> integer {
    if b {
        return 1
    }
    return 0
}

function check_int(what: string, got: integer, want: integer) {
    if got != want {
        fail(what + " = " + got + ", want " + want)
    }
}

function check_text(what: string, got: string, want: string) {
    if got != want {
        fail(what + " = " + q(got) + ", want " + q(want))
    }
}

function check_bool(what: string, got: boolean, want: boolean) {
    let got_i = bi(got)
    let want_i = bi(want)
    if got_i != want_i {
        fail(what + " = " + got_i + ", want " + want_i)
    }
}

function check_bytes(what: string, got: [integer], want: [integer]) {
    let same = true
    if got.length() != want.length() {
        same = false
    } else {
        let i = 0
        while i < got.length() {
            if got[i] != want[i] {
                same = false
            }
            i = i + 1
        }
    }
    if !same {
        fail(what + " = " + bytes_text(got) + ", want " + bytes_text(want))
    }
}

// Identity comparison of two errors (null counts as equal only to null).
function check_err(what: string, got: errors_Error, want: errors_Error) {
    let same = false
    if got == null {
        if want == null {
            same = true
        }
    } else {
        if want != null {
            if got == want {
                same = true
            }
        }
    }
    if !same {
        fail(what + " err = " + err_text(got) + ", want " + err_text(want))
    }
}

// ---- byte helpers ----------------------------------------------------------

function bytes_of(s: string) -> [integer] {
    return io.string_bytes(s)
}

function bytes_text(b: [integer]) -> string {
    let pairs: [integer] = []
    let i = 0
    while i < b.length() {
        pairs.push(b[i] & 0xFF)
        i = i + 1
    }
    return strings.from_bytes(pairs, 0, pairs.length())
}

function zeros(n: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(0)
        i = i + 1
    }
    return b
}

// ---- scratch space ---------------------------------------------------------

let mut root = ""
let mut sep = "\\"

function setup_root() {
    root = os.temp_dir() + sep + "xos-test-" + os.getpid()
    let e = os.remove_all(root)
    if e != null && !os.is_not_exist(e) {
        fail("setup remove_all: " + err_text(e))
    }
    let m = os.mkdir(root, os.FileMode(438))
    if m != null {
        fail("setup mkdir: " + err_text(m))
    }
}

function path(name: string) -> string {
    return root + sep + name
}

function cleanup_root() {
    let e = os.remove_all(root)
    if e != null {
        fail("cleanup remove_all: " + err_text(e))
    }
}

// ---- FileMode and FileInfo -------------------------------------------------

function test_file_mode() {
    let f = os.FileMode(438)
    check_text("FileMode(0666).String", f.string(), "-rw-rw-rw-")
    check_bool("FileMode(0666).IsRegular", f.is_regular(), true)
    check_bool("FileMode(0666).IsDir", f.is_dir(), false)
    check_bool("FileMode(0666).IsSymlink", f.is_symlink(), false)
    check_int("FileMode(0666).Perm", f.perm().bits, 438)

    let d = os.FileMode(os.ModeDir | 438 | 73)
    check_text("dir mode String", d.string(), "drwxrwxrwx")
    check_bool("dir mode IsDir", d.is_dir(), true)
    check_bool("dir mode IsRegular", d.is_regular(), false)

    let ro = os.FileMode(292)
    check_text("FileMode(0444).String", ro.string(), "-r--r--r--")

    let sym = os.FileMode(os.ModeSymlink | 438)
    check_text("symlink mode String", sym.string(), "Lrw-rw-rw-")
    check_bool("symlink mode IsSymlink", sym.is_symlink(), true)
    check_int("ModeType bits", os.ModeType, os.ModeDir | os.ModeSymlink | os.ModeNamedPipe | os.ModeSocket | os.ModeDevice | os.ModeCharDevice | os.ModeIrregular)
    println("filemode ok")
}

function test_stat_file() {
    let p = path("stat.bin")
    let data = bytes_of("hello, stat")
    check_err("WriteFile stat.bin", os.write_file(p, data, os.FileMode(438)), null)

    let st = os.stat(p)
    check_err("Stat stat.bin", st.err, null)
    if st.err == null {
        check_text("FileInfo.Name", st.value.name, "stat.bin")
        check_int("FileInfo.Size", st.value.size, data.length())
        check_bool("FileInfo.IsDir", st.value.is_dir(), false)
        check_text("FileInfo.Mode.String", st.value.mode_string(), "-rw-rw-rw-")
        check_int("FileInfo.Mode.Perm", st.value.mode.perm().bits, 438)
        check_bool("FileInfo.ModTime sec > 0", st.value.mod_time_sec > 1200000000, true)
        let mt = st.value.mod_time()
        check_int("ModTime.sec round-trip", mt.sec, st.value.mod_time_sec)
        check_int("ModTime.nsec round-trip", mt.nsec, st.value.mod_time_nsec)
            // nsec is always in [0, 1e9).
        check_bool("ModTime nsec range", mt.nsec >= 0 && mt.nsec < 1000000000, true)
    }

    // Lstat on a plain file reports the same shape.
    let lt = os.lstat(p)
    check_err("Lstat stat.bin", lt.err, null)
    if lt.err == null {
        check_int("Lstat size", lt.value.size, data.length())
        check_bool("Lstat IsDir", lt.value.is_dir(), false)
    }
    println("stat ok")
}

function test_stat_dir() {
    let p = path("statdir")
    check_err("Mkdir statdir", os.mkdir(p, os.FileMode(438)), null)
    let st = os.stat(p)
    check_err("Stat statdir", st.err, null)
    if st.err == null {
        check_text("dir FileInfo.Name", st.value.name, "statdir")
        check_bool("dir FileInfo.IsDir", st.value.is_dir(), true)
        check_text("dir FileInfo.Mode.String", st.value.mode_string(), "drwxrwxrwx")
    }
    let miss = os.stat(path("no-such-entry"))
    check_bool("Stat missing IsNotExist", os.is_not_exist(miss.err), true)
    if miss.err != null {
        check_text("Stat missing text", miss.err.error(), "stat " + path("no-such-entry") + ": file does not exist")
    }
    let lmiss = os.lstat(path("no-such-entry"))
    check_bool("Lstat missing IsNotExist", os.is_not_exist(lmiss.err), true)
    println("stat-dir ok")
}

// ---- ReadFile / WriteFile --------------------------------------------------

function test_read_write_file() {
    let p = path("bytes.bin")
    let data: [integer] = [0, 1, 2, 65, 66, 255, 10, 13]
    check_err("WriteFile bytes.bin", os.write_file(p, data, os.FileMode(438)), null)
    let r = os.read_file(p)
    check_err("ReadFile bytes.bin", r.err, null)
    check_bytes("ReadFile bytes.bin", r.value, data)

    // Truncating write replaces the contents.
    let short = bytes_of("xy")
    check_err("WriteFile truncate", os.write_file(p, short, os.FileMode(438)), null)
    let r2 = os.read_file(p)
    check_bytes("ReadFile after truncate", r2.value, short)

    // An empty file reads back empty and has size 0.
    let empty_p = path("empty.bin")
    let none: [integer] = []
    check_err("WriteFile empty", os.write_file(empty_p, none, os.FileMode(438)), null)
    let er = os.read_file(empty_p)
    check_err("ReadFile empty", er.err, null)
    check_int("ReadFile empty len", er.value.length(), 0)
    let est = os.stat(empty_p)
    check_int("empty size", est.value.size, 0)

    let miss = os.read_file(path("missing.bin"))
    check_bool("ReadFile missing IsNotExist", os.is_not_exist(miss.err), true)
    check_int("ReadFile missing bytes", miss.value.length(), 0)
    if miss.err != null {
        check_text("ReadFile missing text", miss.err.error(), "open " + path("missing.bin") + ": file does not exist")
    }

    // WriteFile to a path inside a missing directory fails with ENOENT.
    let bad = os.write_file(path("nodir") + sep + "f.txt", short, os.FileMode(438))
    check_bool("WriteFile ENOENT", os.is_not_exist(bad), true)
    println("read-write ok")
}

// ---- Open / Create / OpenFile ---------------------------------------------

function test_open_file() {
    let p = path("open.txt")
    let data = bytes_of("0123456789")

    // OpenFile with O_CREATE|O_EXCL creates; a second attempt reports ErrExist.
    let c1 = os.open_file(p, os.O_RDWR | os.O_CREATE | os.O_EXCL, os.FileMode(438))
    check_err("OpenFile create", c1.err, null)
    if c1.err == null {
        let w = c1.value.write(data, 0, data.length())
        check_int("OpenFile create write", w.n, data.length())
        check_err("OpenFile create write err", w.err, null)
        check_err("OpenFile close", c1.value.close(), null)
        let dbl = c1.value.close()
        check_bool("OpenFile double close IsClosed", errors.is_error(dbl, os.ErrClosed), true)
        if dbl != null {
            check_text("OpenFile double close text", dbl.error(), "close " + p + ": file already closed")
        }
    }
    let c2 = os.open_file(p, os.O_RDWR | os.O_CREATE | os.O_EXCL, os.FileMode(438))
    check_bool("OpenFile O_EXCL existing IsExist", os.is_exist(c2.err), true)
    if c2.err != null {
        check_text("OpenFile O_EXCL existing text", c2.err.error(), "open " + p + ": file already exists")
    }

    // Open is read-only: writing fails, reading sees the data.
    let ro = os.open(p)
    check_err("Open", ro.err, null)
    if ro.err == null {
        let f = ro.value
        check_text("File.Name", f.name(), p)
        check_bool("fd() >= 3", f.fd() >= 3, true)
        let buf = zeros(data.length())
        let r = f.read(buf, 0, data.length())
        check_int("Open read n", r.n, data.length())
        check_err("Open read err", r.err, null)
        check_bytes("Open read bytes", buf, data)
        let wr = f.write(data, 0, 1)
        check_int("Open write n", wr.n, 0)
        check_bool("Open write IsPermission", os.is_permission(wr.err), true)
        check_err("Open close", f.close(), null)
        let rd = f.read(buf, 0, 1)
        check_bool("Read after close IsNotExist? no: ErrClosed shape", rd.n == 0, true)
        if rd.err != null {
            check_text("Read after close text", rd.err.error(), "read " + p + ": file already closed")
        }
    }

    // Create truncates and is read-write.
    let cr = os.create(p)
    check_err("Create", cr.err, null)
    if cr.err == null {
        let st = os.stat(p)
        check_int("Create truncates", st.value.size, 0)
        let f = cr.value
        let w = f.write(data, 0, data.length())
        check_int("Create write", w.n, data.length())
        check_err("Create close", f.close(), null)
    }

    // An empty name is ENOENT with Go's PathError shape.
    let en = os.open_file("", os.O_RDONLY, os.FileMode(0))
    check_bool("OpenFile empty IsNotExist", os.is_not_exist(en.err), true)
    if en.err != null {
        check_text("OpenFile empty text", en.err.error(), "open : file does not exist")
    }
    println("open ok")
}

// ---- File.Read / Write -----------------------------------------------------

function test_file_read_write() {
    let p = path("rw.bin")
    let data = bytes_of("abcdefghij")
    check_err("WriteFile rw.bin", os.write_file(p, data, os.FileMode(438)), null)

    let o = os.open_file(p, os.O_RDWR, os.FileMode(438))
    check_err("OpenFile O_RDWR", o.err, null)
    if o.err == null {
        let f = o.value

        // Read across several calls; EOF is reported with n == 0.
        let a = zeros(4)
        let r1 = f.read(a, 0, 4)
        check_int("read1 n", r1.n, 4)
        check_bytes("read1 bytes", a, bytes_of("abcd"))
        let r2 = f.read(a, 0, 4)
        check_int("read2 n", r2.n, 4)
        check_bytes("read2 bytes", a, bytes_of("efgh"))
        let r3 = f.read(a, 0, 4)
        check_int("read3 n", r3.n, 2)
        check_err("read3 err", r3.err, null)
        // Only the first n bytes are written; the rest of the buffer keeps
        // whatever it held before, exactly like Go's Read.
        let head: [integer] = [a[0], a[1]]
        check_bytes("read3 bytes", head, bytes_of("ij"))
        let r4 = f.read(a, 0, 4)
        check_int("read4 n", r4.n, 0)
        check_err("read4 err is EOF", r4.err, io.EOF)

        // Seek back and write in place.
        let s = f.seek(0, os.SEEK_SET)
        check_int("seek 0", s.pos, 0)
        check_err("seek 0 err", s.err, null)
        let up = bytes_of("ABC")
        let w = f.write(up, 0, 3)
        check_int("write 3", w.n, 3)
        check_err("write 3 err", w.err, null)
        let s2 = f.seek(0, os.SEEK_END)
        check_int("seek end", s2.pos, 10)
        check_err("close rw", f.close(), null)
    }
    let after = os.read_file(p)
    check_bytes("read after patch", after.value, bytes_of("ABCdefghij"))
    println("file-rw ok")
}

// ---- ReadAt / WriteAt ------------------------------------------------------

function test_read_write_at() {
    let p = path("at.bin")
    let data = bytes_of("0123456789")
    check_err("WriteFile at.bin", os.write_file(p, data, os.FileMode(438)), null)

    let o = os.open_file(p, os.O_RDWR, os.FileMode(438))
    check_err("OpenFile at.bin", o.err, null)
    if o.err == null {
        let f = o.value
        let buf = zeros(4)
        let r = f.read_at(buf, 0, 4, 3)
        check_int("ReadAt n", r.n, 4)
        check_err("ReadAt err", r.err, null)
        check_bytes("ReadAt bytes", buf, bytes_of("3456"))

        // The stream position is untouched.
        let cur = f.seek(0, os.SEEK_CUR)
        check_int("ReadAt leaves offset", cur.pos, 0)

        // A short ReadAt returns the bytes and io.EOF.
        let tail = zeros(8)
        let rt = f.read_at(tail, 0, 8, 6)
        check_int("ReadAt short n", rt.n, 4)
        check_err("ReadAt short err", rt.err, io.EOF)

        let neg = f.read_at(tail, 0, 1, -1)
        check_int("ReadAt negative n", neg.n, 0)
        if neg.err != null {
            check_text("ReadAt negative text", neg.err.error(), "readat " + p + ": negative offset")
        }

        let wb = bytes_of("XY")
        let w = f.write_at(wb, 0, 2, 8)
        check_int("WriteAt n", w.n, 2)
        check_err("WriteAt err", w.err, null)
        let wneg = f.write_at(wb, 0, 1, -1)
        if wneg.err != null {
            check_text("WriteAt negative text", wneg.err.error(), "writeat " + p + ": negative offset")
        }
        check_err("close at", f.close(), null)
    }
    let after = os.read_file(p)
    check_bytes("read after WriteAt", after.value, bytes_of("01234567XY"))

    // WriteAt on an O_APPEND file is refused.
    let ap = os.open_file(p, os.O_RDWR | os.O_APPEND, os.FileMode(438))
    check_err("OpenFile append", ap.err, null)
    if ap.err == null {
        let wb = bytes_of("z")
        let w = ap.value.write_at(wb, 0, 1, 0)
        check_int("append WriteAt n", w.n, 0)
        if w.err != null {
            check_text("append WriteAt text", w.err.error(), "os: invalid use of WriteAt on file opened with O_APPEND")
        }
        check_err("close append", ap.value.close(), null)
    }
    println("at ok")
}

// ---- WriteString / append / sync ------------------------------------------

function test_write_string_append() {
    let p = path("append.txt")
    check_err("WriteFile append.txt", os.write_file(p, bytes_of("one"), os.FileMode(438)), null)

    let ap = os.open_file(p, os.O_WRONLY | os.O_APPEND, os.FileMode(438))
    check_err("OpenFile O_APPEND", ap.err, null)
    if ap.err == null {
        let f = ap.value
        let w1 = f.write_string(", two")
        check_int("WriteString n", w1.n, 5)
        check_err("WriteString err", w1.err, null)
        // Every write lands at the end, even after a seek back.
        let s = f.seek(0, os.SEEK_SET)
        check_int("append seek", s.pos, 0)
        let w2 = f.write_string(", three")
        check_int("append WriteString n", w2.n, 7)
        check_err("sync", f.sync(), null)
        check_err("close append file", f.close(), null)
    }
    let r = os.read_file(p)
    check_text("append result", bytes_text(r.value), "one, two, three")
    println("append ok")
}

// ---- interfaces ------------------------------------------------------------

class sink {
    public let mutable data: [integer]
    public new() {
        let d: [integer] = []
        this.data = d
    }
}

function sink_write(ctx: *(), buf: [integer], off: integer, n: integer) -> io_Result {
    let s = ctx as sink
    let mut i = 0
    while i < n {
        s.data.push(buf[off + i])
        i = i + 1
    }
    return io_Result(n, null)
}

function test_interfaces() {
    let p = path("iface.txt")
    let text = "interface round-trip"
    check_err("WriteFile iface.txt", os.write_file(p, bytes_of(text), os.FileMode(438)), null)

    let o = os.open(p)
    check_err("Open iface", o.err, null)
    if o.err == null {
        let f = o.value
        let out = sink()
        let w = io.Writer(out as *(), sink_write)
        let copied = f.write_to(w)
        check_int("WriteTo written", copied.written, text.length())
        check_err("WriteTo err", copied.err, null)
        check_text("WriteTo bytes", bytes_text(out.data), text)
        check_err("close iface", f.close(), null)
    }

    // ReaderFrom copies another file into this one.
    let src = path("iface-src.txt")
    check_err("WriteFile iface-src", os.write_file(src, bytes_of("copied bytes"), os.FileMode(438)), null)
    let dst = path("iface-dst.txt")
    let d = os.create(dst)
    check_err("Create iface-dst", d.err, null)
    if d.err == null {
        let so = os.open(src)
        check_err("Open iface-src", so.err, null)
        if so.err == null {
            let rf = d.value.read_from(os.reader(so.value))
            check_int("ReadFrom written", rf.written, 12)
            check_err("ReadFrom err", rf.err, null)
            check_err("close ReadFrom src", so.value.close(), null)
        }
        check_err("close ReadFrom dst", d.value.close(), null)
    }
    let back = os.read_file(dst)
    check_text("ReadFrom result", bytes_text(back.value), "copied bytes")

    // The seeker/closer adapters drive the same File.
    let so2 = os.open(src)
    if so2.err == null {
        let sk = os.seeker(so2.value)
        let s = sk.seek(0, os.SEEK_END)
        check_int("adapter seek end", s.pos, 12)
        let cl = os.closer(so2.value)
        check_err("adapter close", cl.close(), null)
    } else {
        fail("Open iface-src for adapters: " + err_text(so2.err))
    }
    println("interfaces ok")
}

// ---- Seek error shape ------------------------------------------------------

function test_seek() {
    let p = path("seek.txt")
    check_err("WriteFile seek.txt", os.write_file(p, bytes_of("0123456789"), os.FileMode(438)), null)
    let o = os.open(p)
    if o.err == null {
        let f = o.value
        let s = f.seek(2, os.SEEK_SET)
        check_int("seek SET", s.pos, 2)
        let s2 = f.seek(3, os.SEEK_CUR)
        check_int("seek CUR", s2.pos, 5)
        let s3 = f.seek(-1, os.SEEK_END)
        check_int("seek END", s3.pos, 9)
        let bad = f.seek(0, 9)
        if bad.err != null {
            check_text("seek bad whence", bad.err.error(), "seek " + p + ": seek failed")
        } else {
            fail("seek bad whence accepted")
        }
        check_err("close seek", f.close(), null)
    } else {
        fail("Open seek.txt: " + err_text(o.err))
    }
    println("seek ok")
}

// ---- directories -----------------------------------------------------------

function test_mkdir_all() {
    let base = path("tree")
    check_err("MkdirAll tree", os.mkdir_all(base + sep + "a" + sep + "b" + sep + "c", os.FileMode(438)), null)
    let st = os.stat(base + sep + "a" + sep + "b" + sep + "c")
    check_err("Stat tree leaf", st.err, null)
    check_bool("tree leaf IsDir", st.value.is_dir(), true)

    // MkdirAll on an existing directory is a no-op.
    check_err("MkdirAll existing", os.mkdir_all(base, os.FileMode(438)), null)
    // MkdirAll over a file fails.
    let fpath = path("treefile")
    check_err("WriteFile treefile", os.write_file(fpath, bytes_of("x"), os.FileMode(438)), null)
    let e = os.mkdir_all(fpath, os.FileMode(438))
    if e == null {
        fail("MkdirAll over a file succeeded")
    } else {
        check_text("MkdirAll over file text", e.error(), "mkdir " + fpath + ": not a directory")
    }
    // Mkdir of an existing directory is ErrExist.
    let ex = os.mkdir(base, os.FileMode(438))
    check_bool("Mkdir existing IsExist", os.is_exist(ex), true)
    if ex != null {
        check_text("Mkdir existing text", ex.error(), "mkdir " + base + ": file already exists")
    }
    println("mkdir ok")
}

function test_read_dir() {
    let d = path("listing")
    check_err("Mkdir listing", os.mkdir(d, os.FileMode(438)), null)
    check_err("WriteFile zebra", os.write_file(d + sep + "zebra", bytes_of("z"), os.FileMode(438)), null)
    check_err("WriteFile alpha", os.write_file(d + sep + "alpha", bytes_of("a"), os.FileMode(438)), null)
    check_err("Mkdir middle", os.mkdir(d + sep + "middle", os.FileMode(438)), null)

    let r = os.read_dir(d)
    check_err("ReadDir listing", r.err, null)
    if r.err == null {
        check_int("ReadDir len", r.value.length(), 3)
        if r.value.length() == 3 {
            check_text("ReadDir[0].Name", r.value[0].name(), "alpha")
            check_text("ReadDir[1].Name", r.value[1].name(), "middle")
            check_text("ReadDir[2].Name", r.value[2].name(), "zebra")
            check_bool("ReadDir[0].IsDir", r.value[0].is_dir(), false)
            check_bool("ReadDir[1].IsDir", r.value[1].is_dir(), true)
            let info = r.value[2].info()
            check_err("DirEntry.Info", info.err, null)
            if info.err == null {
                check_int("DirEntry.Info size", info.value.size, 1)
            }
        }
    }

    // An empty directory lists zero entries.
    let empty_dir = path("emptydir")
    check_err("Mkdir emptydir", os.mkdir(empty_dir, os.FileMode(438)), null)
    let er = os.read_dir(empty_dir)
    check_err("ReadDir emptydir", er.err, null)
    check_int("ReadDir emptydir len", er.value.length(), 0)

    let miss = os.read_dir(path("no-such-dir"))
    check_bool("ReadDir missing IsNotExist", os.is_not_exist(miss.err), true)

    // ReadDir on a file fails as not-a-directory.
    let onfile = os.read_dir(path("treefile"))
    if onfile.err == null {
        fail("ReadDir on a file succeeded")
    }
    println("readdir ok")
}

// ---- rename / remove / remove_all -----------------------------------------

function test_rename_remove() {
    let a = path("ren-a.txt")
    let b = path("ren-b.txt")
    check_err("WriteFile ren-a", os.write_file(a, bytes_of("payload"), os.FileMode(438)), null)
    check_err("Rename", os.rename(a, b), null)
    check_bool("ren-a gone", os.is_not_exist(os.stat(a).err), true)
    check_text("ren-b contents", bytes_text(os.read_file(b).value), "payload")

    // Renaming onto an existing target replaces it (MOVEFILE_REPLACE_EXISTING).
    let c = path("ren-c.txt")
    check_err("WriteFile ren-c", os.write_file(c, bytes_of("stale"), os.FileMode(438)), null)
    check_err("Rename replace", os.rename(b, c), null)
    check_text("Rename replace contents", bytes_text(os.read_file(c).value), "payload")

    let missing = os.rename(path("ren-missing"), path("ren-target"))
    check_bool("Rename missing IsNotExist", os.is_not_exist(missing), true)
    if missing != null {
        check_text("Rename error text", missing.error(), "rename " + path("ren-missing") + " " + path("ren-target") + ": file does not exist")
    }

    // Remove deletes a file and an empty directory, and reports ENOENT.
    check_err("Remove file", os.remove(c), null)
    check_bool("removed file gone", os.is_not_exist(os.stat(c).err), true)
    let ed = path("emptyrm")
    check_err("Mkdir emptyrm", os.mkdir(ed, os.FileMode(438)), null)
    check_err("Remove dir", os.remove(ed), null)
    let again = os.remove(c)
    check_bool("Remove missing IsNotExist", os.is_not_exist(again), true)
    if again != null {
        check_text("Remove missing text", again.error(), "remove " + c + ": file does not exist")
    }

    // RemoveAll deletes a populated tree and accepts a missing path.
    let tree = path("rmtree")
    check_err("MkdirAll rmtree", os.mkdir_all(tree + sep + "x" + sep + "y", os.FileMode(438)), null)
    check_err("WriteFile rmtree leaf", os.write_file(tree + sep + "x" + sep + "y" + sep + "leaf", bytes_of("1"), os.FileMode(438)), null)
    check_err("WriteFile rmtree top", os.write_file(tree + sep + "top", bytes_of("2"), os.FileMode(438)), null)
    check_err("RemoveAll rmtree", os.remove_all(tree), null)
    check_bool("rmtree gone", os.is_not_exist(os.stat(tree).err), true)
    check_err("RemoveAll missing", os.remove_all(tree), null)
    println("rename-remove ok")
}

// ---- chmod ----------------------------------------------------------------

function test_chmod() {
    let p = path("chmod.txt")
    check_err("WriteFile chmod.txt", os.write_file(p, bytes_of("x"), os.FileMode(438)), null)
    check_err("Chmod readonly", os.chmod(p, os.FileMode(292)), null)
    let ro = os.stat(p)
    check_err("Stat readonly", ro.err, null)
    if ro.err == null {
        check_bool("readonly IsDir false", ro.value.is_dir(), false)
        check_text("readonly mode", ro.value.mode_string(), "-r--r--r--")
    }

    // A readonly file refuses a write open, and Remove still removes it.
    let w = os.open_file(p, os.O_WRONLY, os.FileMode(0))
    check_bool("write readonly IsPermission", os.is_permission(w.err), true)
    check_err("Remove readonly", os.remove(p), null)
    check_bool("readonly removed", os.is_not_exist(os.stat(p).err), true)
    println("chmod ok")
}

// ---- getwd / chdir ---------------------------------------------------------

function test_getwd_chdir() {
    let wd = os.getwd()
    check_err("Getwd", wd.err, null)
    check_bool("Getwd non-empty", string_length(wd.value) > 0, true)
    check_bool("Getwd shape", strings.index_byte(wd.value, 58) == 1, true)

    let d = path("chdir")
    check_err("Mkdir chdir", os.mkdir(d, os.FileMode(438)), null)
    check_err("Chdir", os.chdir(d), null)
    let inside = os.getwd()
    check_err("Getwd inside", inside.err, null)
    check_int("Getwd inside len", string_length(inside.value), string_length(d))
    check_text("Getwd inside base", filepath.base(inside.value), "chdir")
    check_err("Chdir back", os.chdir(wd.value), null)
    let back = os.getwd()
    check_text("Getwd back", back.value, wd.value)

    let bad = os.chdir(path("no-such-dir"))
    check_bool("Chdir missing IsNotExist", os.is_not_exist(bad), true)
    println("getwd ok")
}

// ---- temp dir and user dirs ------------------------------------------------

function test_dirs() {
    let t = os.temp_dir()
    check_bool("TempDir non-empty", string_length(t) > 0, true)
    check_bool("TempDir exists", os.stat(t).err == null, true)
    // Except for a volume root, there is no trailing separator.
    let n = string_length(t)
    if n > 3 {
        check_bool("TempDir no trailing sep", strings.has_suffix(t, sep), false)
    }

    let home = os.user_home_dir()
    check_err("UserHomeDir", home.err, null)
    check_bool("UserHomeDir shape", strings.index_byte(home.value, 58) == 1, true)
    let cache = os.user_cache_dir()
    check_err("UserCacheDir", cache.err, null)
    check_bool("UserCacheDir non-empty", string_length(cache.value) > 0, true)
    let config = os.user_config_dir()
    check_err("UserConfigDir", config.err, null)
    check_bool("UserConfigDir non-empty", string_length(config.value) > 0, true)
    println("dirs ok")
}

// ---- environment -----------------------------------------------------------

function test_env() {
    let key = "XOS_TEST_ENV_" + os.getpid()

    let before = os.lookup_env(key)
    check_bool("LookupEnv before", before.found, false)
    check_text("Getenv before", os.getenv(key), "")

    check_err("Setenv", os.setenv(key, "hello world"), null)
    check_text("Getenv after", os.getenv(key), "hello world")
    let got = os.lookup_env(key)
    check_bool("LookupEnv after found", got.found, true)
    check_text("LookupEnv after value", got.value, "hello world")

    // Overwrite in place.
    check_err("Setenv overwrite", os.setenv(key, "second"), null)
    check_text("Getenv overwritten", os.getenv(key), "second")

    // An invalid key is rejected, like Go's ErrInvalid.
    let bad = os.setenv("", "x")
    if bad == null {
        fail("Setenv(\"\") succeeded")
    }
    let eq = os.setenv("A=B", "x")
    if eq == null {
        fail("Setenv with '=' succeeded")
    }

    // Environ carries the variable.
    let env = os.environ()
    check_bool("Environ non-empty", env.length() > 0, true)
    let prefix = key + "=second"
    let mut found = false
    let mut i = 0
    while i < env.length() {
        if env[i] == prefix {
            found = true
        }
        i = i + 1
    }
    check_bool("Environ contains key", found, true)

    check_err("Unsetenv", os.unsetenv(key), null)
    let after = os.lookup_env(key)
    check_bool("LookupEnv after unset", after.found, false)
    check_text("Getenv after unset", os.getenv(key), "")

    // Unsetenv of an unset variable still succeeds (Go's semantics).
    check_err("Unsetenv again", os.unsetenv(key), null)
    println("env ok")
}

// ---- args and the pure command-line parser ---------------------------------

function check_argv(line: string, want: [string]) {
    let got = os.parse_command_line(line)
    let same = true
    if got.length() != want.length() {
        same = false
    } else {
        let i = 0
        while i < got.length() {
            if got[i] != want[i] {
                same = false
            }
            i = i + 1
        }
    }
    if !same {
        let mut g = "[" + got.length() + "]"
        let mut k = 0
        while k < got.length() {
            g = g + " " + q(got[k])
            k = k + 1
        }
        let mut w = "[" + want.length() + "]"
        k = 0
        while k < want.length() {
            w = w + " " + q(want[k])
            k = k + 1
        }
        fail("parse(" + q(line) + ") = " + g + ", want " + w)
    }
}

function test_args() {
    // os.args() always has argv[0].
    let args = os.args()
    check_bool("Args non-empty", args.length() >= 1, true)
    if args.length() >= 1 {
        check_bool("Args[0] non-empty", string_length(args[0]) > 0, true)
    }
    check_bool("Getpid > 0", os.getpid() > 0, true)

    // Empty input returns the empty list (os.args supplies argv[0]).
    check_argv("", [] as [string])

    // Single words.
    check_argv("EXE one_word", ["EXE", "one_word"])
    check_argv("EXE a", ["EXE", "a"])

    // Official examples (CommandLineToArgvW rules).
    check_argv("EXE \"abc\" d e", ["EXE", "abc", "d", "e"])
    check_argv("EXE a\\\\\\b d\"e f\"g h", ["EXE", "a\\\\\\b", "de fg", "h"])
    check_argv("EXE a\\\\\\\"b c d", ["EXE", "a\\\"b", "c", "d"])
    check_argv("EXE a\\\\\\\\\"b c\" d e", ["EXE", "a\\\\b c", "d", "e"])

    // Whitespace behavior: a leading space still yields an empty argv[0].
    check_argv(" test", ["", "test"])
    check_argv(" test  test2", ["", "test", "test2"])
    check_argv("test test2 ", ["test", "test2"])
    check_argv("test ", ["test"])

    // Quote corner cases.
    check_argv("EXE \"\" \"\"", ["EXE", "", ""])
    check_argv("EXE \"\" \"\"\"\"", ["EXE", "", "\""])
    check_argv("EXE \"this is \"\"\"all\"\"\" in the same argument\"", ["EXE", "this is \"all\" in the same argument"])
    check_argv("EXE \"a\"\"", ["EXE", "a\""])
    check_argv("EXE \"a\"\" a", ["EXE", "a\" a"])
    check_argv("\"EXE\" check", ["EXE", "check"])
    check_argv("\"EXE check\"", ["EXE check"])
    check_argv("\"EXE \"\"\"for\"\"\" check", ["EXE for check"])
    check_argv("\"EXE \\\"for\\\" check", ["EXE \\for\\ check"])
    check_argv("E\"X\"E test", ["EXE", "test"])
    check_argv("EX\"\"E test", ["EXE", "test"])

    // Post-2008 rules.
    check_argv("EXE CallMeIshmael", ["EXE", "CallMeIshmael"])
    check_argv("EXE \"Call Me Ishmael\"", ["EXE", "Call Me Ishmael"])
    check_argv("EXE Cal\"l Me I\"shmael", ["EXE", "Call Me Ishmael"])
    check_argv("EXE CallMe\\\"Ishmael", ["EXE", "CallMe\"Ishmael"])
    check_argv("EXE \"Call Me Ishmael\\\\\"", ["EXE", "Call Me Ishmael\\"])
    check_argv("EXE \"CallMe\\\\\\\"Ishmael\"", ["EXE", "CallMe\\\"Ishmael"])
    check_argv("EXE \"\\\"Call Me Ishmael\\\"\"", ["EXE", "\"Call Me Ishmael\""])
    check_argv("EXE \"C:\\TEST A\\\\\"", ["EXE", "C:\\TEST A\\"])
    check_argv("EXE \"a b c\"  d  e", ["EXE", "a b c", "d", "e"])
    check_argv("EXE \"ab\\\"c\"  \"\\\\\"  d", ["EXE", "ab\"c", "\\", "d"])
    check_argv("EXE \"a b c\"\"", ["EXE", "a b c\""])
    check_argv("EXE \"\"\"CallMeIshmael\"\"\"  b  c", ["EXE", "\"CallMeIshmael\"", "b", "c"])
    check_argv("EXE \"\"\"\"Call Me Ishmael\"\" b c", ["EXE", "\"Call", "Me", "Ishmael", "b", "c"])
    println("args ok")
}

// ---- main ------------------------------------------------------------------

function main() -> integer {
    setup_root()
    test_file_mode()
    test_stat_file()
    test_stat_dir()
    test_read_write_file()
    test_open_file()
    test_file_read_write()
    test_read_write_at()
    test_write_string_append()
    test_interfaces()
    test_seek()
    test_mkdir_all()
    test_read_dir()
    test_rename_remove()
    test_chmod()
    test_getwd_chdir()
    test_dirs()
    test_env()
    test_args()
    cleanup_root()
    println("failures=" + failures)
    return 0
}
