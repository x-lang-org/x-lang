import gofstest
import rtrace
import context
import time
import bytes
import errors
import filesystem
import testing

function open_tmp() -> (string, File, boolean) {
    let tmp = filesystem.temporary_file()
    when tmp is {
        Result.ok(value: path) => {
            let opened = filesystem.open(path, read: true, write: true, create: true, truncate: true)
            when opened is {
                Result.ok(value: file) => { return (path, file, true) }
                Result.error(problem: e) => { return (path, File(handle: 0), false) }
            }
        }
        Result.error(problem: e) => { return ("", File(handle: 0), false) }
    }
    return ("", File(handle: 0), false)
}

function main() {
    // ---- fstest ----
    let mutable files: {string: GoFstestMapFile} = {}
    files["hello.txt"] = gofstest.text_file("hello")
    files["dir/a.txt"] = gofstest.text_file("alpha")
    files["dir/b.txt"] = gofstest.text_file("beta")
    files["link"] = gofstest.symlink_file("hello.txt")
    let fs = gofstest.map_fs(files)
    let rf = gofstest.map_fs_read_file(fs, "hello.txt")
    when rf is {
        Result.ok(value: b) => { testing.is_true(bytes.equal(b, bytes.from_string("hello"))) }
        Result.error(problem: e) => { testing.fail("fstest read hello") }
    }
    let lrf = gofstest.map_fs_read_file(fs, "link")
    when lrf is {
        Result.ok(value: b) => { testing.is_true(bytes.equal(b, bytes.from_string("hello"))) }
        Result.error(problem: e) => { testing.fail("fstest read link: {e.message}") }
    }
    let st = gofstest.map_fs_stat(fs, "link")
    when st is {
        Result.ok(value: info) => {
            testing.equal(info.size, 5)
            testing.is_true(not info.is_dir)
        }
        Result.error(problem: e) => { testing.fail("fstest stat link") }
    }
    let lst = gofstest.map_fs_lstat(fs, "link")
    when lst is {
        Result.ok(value: info) => { testing.is_true(gofstest.is_symlink_mode(info.mode)) }
        Result.error(problem: e) => { testing.fail("fstest lstat link") }
    }
    let rl = gofstest.map_fs_read_link(fs, "link")
    when rl is {
        Result.ok(value: target) => { testing.equal(target, "hello.txt") }
        Result.error(problem: e) => { testing.fail("fstest readlink") }
    }
    let dir = gofstest.map_fs_read_dir(fs, ".")
    when dir is {
        Result.ok(value: entries) => {
            let mutable names = ""
            let mutable i = 0
            while i < entries.length() {
                names = names + entries[i].name + ","
                i += 1
            }
            testing.equal(names, "dir,hello.txt,link,")
        }
        Result.error(problem: e) => { testing.fail("fstest readdir root") }
    }
    let dir2 = gofstest.map_fs_read_dir(fs, "dir")
    when dir2 is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 2)
            testing.equal(entries[0].name, "a.txt")
            testing.equal(entries[1].name, "b.txt")
        }
        Result.error(problem: e) => { testing.fail("fstest readdir dir") }
    }
    let glob = gofstest.map_fs_glob(fs, "dir/*.txt")
    when glob is {
        Result.ok(value: matches) => {
            testing.equal(matches.length(), 2)
            testing.equal(matches[0], "dir/a.txt")
            testing.equal(matches[1], "dir/b.txt")
        }
        Result.error(problem: e) => { testing.fail("fstest glob") }
    }
    let sub = gofstest.map_fs_sub(fs, "dir")
    when sub is {
        Result.ok(value: subfs) => {
            let one = gofstest.map_fs_read_file(subfs, "a.txt")
            when one is {
                Result.ok(value: b) => { testing.is_true(bytes.equal(b, bytes.from_string("alpha"))) }
                Result.error(problem: e) => { testing.fail("fstest sub read") }
            }
        }
        Result.error(problem: e) => { testing.fail("fstest sub") }
    }
    let opened = gofstest.map_fs_open(fs, "hello.txt")
    when opened is {
        Result.ok(value: of) => {
            testing.is_true(not of.is_dir)
            let p1 = gofstest.open_file_read(of, 2)
            let p2 = gofstest.open_file_read(of, 10)
            when p1 is {
                Result.ok(value: b) => { testing.is_true(bytes.equal(b, bytes.from_string("he"))) }
                Result.error(problem: e) => { testing.fail("fstest open read1") }
            }
            when p2 is {
                Result.ok(value: b) => { testing.is_true(bytes.equal(b, bytes.from_string("llo"))) }
                Result.error(problem: e) => { testing.fail("fstest open read2") }
            }
            let closed = gofstest.open_file_close(of)
        }
        Result.error(problem: e) => { testing.fail("fstest open") }
    }
    let missing = gofstest.map_fs_read_file(fs, "nope.txt")
    when missing is {
        Result.ok(value: b) => { testing.fail("fstest missing ok") }
        Result.error(problem: e) => {}
    }
    let test_ok = gofstest.test_fs(fs, ["hello.txt", "dir", "dir/a.txt", "dir/b.txt", "link"])
    when test_ok is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("fstest TestFS: {e.message}") }
    }
    let test_bad = gofstest.test_fs(fs, ["not-there.txt"])
    when test_bad is {
        Result.ok(value: ok) => { testing.fail("fstest TestFS bad ok") }
        Result.error(problem: e) => {}
    }

    // ---- trace ----
    testing.is_false(rtrace.is_enabled())
    let ctx = context.background()
    let (tpath, tfile, topened) = open_tmp()
    if topened then {
        let started = rtrace.start(tfile.handle)
        when started is {
            Result.ok(value: ok) => {}
            Result.error(problem: e) => { testing.fail("trace start") }
        }
        testing.is_true(rtrace.is_enabled())
        let again = rtrace.start(tfile.handle)
        when again is {
            Result.ok(value: ok) => { testing.fail("trace second start ok") }
            Result.error(problem: e) => { testing.is_true(errors.kind_code(e.kind) >= 0) }
        }
        rtrace.log(ctx, "cat1", "hello trace")
        rtrace.logf(ctx, "cat2", "value=%d %s %%", [7, "ok"])
        let (task_ctx, task) = rtrace.new_task(ctx, "work")
        rtrace.log(task_ctx, "taskcat", "inside task")
        let mutable region = rtrace.start_region(task_ctx, "reg")
        rtrace.log(task_ctx, "regcat", "in region")
        rtrace.region_end(region)
        rtrace.task_end(task)
        let mutable with_ran = false
        rtrace.with_region(task_ctx, "wreg", function () -> unit {
            with_ran = true
            rtrace.log(task_ctx, "wcat", "in with")
        })
        testing.is_true(with_ran)
        rtrace.stop()
        testing.is_false(rtrace.is_enabled())
        let s = filesystem.file_seek_start(tfile, 0)
        let data = filesystem.file_read_all_text(tfile)
        when data is {
            Result.ok(value: text) => {
                print("TRACE<<<\n{text}>>>\n")
                testing.is_true(text.length() > 40)
            }
            Result.error(problem: e) => { testing.fail("trace read") }
        }
        let closed = filesystem.file_close(tfile)
        let rm = filesystem.remove_file(tpath)
    }
    // Flight recorder
    let cfg = GoTraceFlightRecorderConfig(max_bytes: 0, min_age: time.nanoseconds(0))
    let mutable rec = rtrace.new_flight_recorder(cfg)
    testing.is_false(rtrace.flight_recorder_enabled(rec))
    let (rpath, rfile, ropened) = open_tmp()
    if ropened then {
        let fstart = rtrace.flight_recorder_start(rec)
        when fstart is {
            Result.ok(value: ok) => {}
            Result.error(problem: e) => { testing.fail("recorder start") }
        }
        testing.is_true(rtrace.flight_recorder_enabled(rec))
        testing.is_true(rtrace.is_enabled())
        let fsecond = rtrace.flight_recorder_start(rec)
        when fsecond is {
            Result.ok(value: ok) => { testing.fail("recorder second start ok") }
            Result.error(problem: e) => {}
        }
        rtrace.log(ctx, "rec", "recorded one")
        rtrace.log(ctx, "rec", "recorded two")
        testing.is_true(rtrace.flight_recorder_count(rec) >= 2)
        let wr = rtrace.flight_recorder_write_to(rec, rfile.handle)
        when wr is {
            Result.ok(value: count) => { testing.is_true(count > 20) }
            Result.error(problem: e) => { testing.fail("recorder write") }
        }
        let s = filesystem.file_seek_start(rfile, 0)
        let data = filesystem.file_read_all_text(rfile)
        when data is {
            Result.ok(value: text) => {
                print("REC<<<\n{text}>>>\n")
                testing.is_true(text.length() > 20)
            }
            Result.error(problem: e) => { testing.fail("recorder read") }
        }
        rtrace.flight_recorder_stop(rec)
        testing.is_false(rtrace.flight_recorder_enabled(rec))
        testing.is_false(rtrace.is_enabled())
        let after = rtrace.flight_recorder_write_to(rec, rfile.handle)
        when after is {
            Result.ok(value: c) => { testing.fail("recorder write after stop ok") }
            Result.error(problem: e) => {}
        }
        let closed = filesystem.file_close(rfile)
        let rm = filesystem.remove_file(rpath)
    }
    // small max bytes eviction
    let small_cfg = GoTraceFlightRecorderConfig(max_bytes: 80, min_age: time.nanoseconds(0))
    let mutable small = rtrace.new_flight_recorder(small_cfg)
    let f = rtrace.flight_recorder_start(small)
    let mutable j = 0
    while j < 5 {
        rtrace.log(ctx, "small", "event number {j} with padding text")
        j += 1
    }
    let small_count = rtrace.flight_recorder_count(small)
    print("SMALLCOUNT={small_count}\n")
    testing.is_true(small_count < 5)
    rtrace.flight_recorder_stop(small)
    print("go_trace_fstest_test ok\n")
}
