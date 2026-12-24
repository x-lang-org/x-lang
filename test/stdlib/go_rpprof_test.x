import rpprof
import context
import filesystem
import bytes
import compression
import errors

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
    let labels = rpprof.labels(["k", "v", "a", "b", "k", "z"])
    print("labels n={labels.labels.length()} {labels.labels[0].key}={labels.labels[0].value} {labels.labels[1].key}={labels.labels[1].value}\n")
    let encoded = rpprof.labels_encode(labels)
    let decoded = rpprof.labels_decode(encoded)
    print("codec n={decoded.labels.length()} enc={encoded.length() > 0}\n")
    let ctx = context.background()
    let ctx2 = rpprof.with_labels(ctx, labels)
    let (av, aok) = rpprof.label(ctx2, "a")
    let (missing, mok) = rpprof.label(ctx2, "zz")
    print("label a={av} ok={aok} missing={mok}\n")
    let mutable seen = 0
    rpprof.for_labels(ctx2, function (key: string, value: string) -> boolean {
        seen += 1
        return true
    })
    print("for_labels={seen}\n")
    let mutable inner_count = -1
    rpprof.do(ctx2, rpprof.labels(["x", "y"]), function (c: Context) -> unit {
        let cur = rpprof.current_goroutine_labels()
        inner_count = cur.labels.length()
    })
    let after = rpprof.current_goroutine_labels()
    print("do inner={inner_count} after={after.labels.length()}\n")
    let prof = rpprof.new_profile("probe")
    print("profile name={rpprof.profile_name(prof)}\n")
    let found = rpprof.lookup("probe")
    let has_heap = rpprof.lookup("heap")
    let all = rpprof.profiles()
    let mutable has = false
    when has_heap is {
        Option.some(value: h) => { has = true }
        Option.none => {}
    }
    print("lookup={has} profiles={all.length()}\n")
    print("heapcount={rpprof.profile_count(prof) >= 0}\n")
    let (path, file, opened) = open_tmp()
    print("tmp_open={opened}\n")
    if opened then {
        let w = rpprof.profile_write_to(prof, file.handle, 1)
        let s = filesystem.file_seek_start(file, 0)
        let txt = filesystem.file_read_all_text(file)
        when txt is {
            Result.ok(value: t) => { print("text dump len={t.length() > 10}\n") }
            Result.error(problem: e) => { print("text err\n") }
        }
        let s2 = filesystem.file_seek_start(file, 0)
        let h = rpprof.profile_write_to(prof, file.handle, 0)
        let s3 = filesystem.file_seek_start(file, 0)
        let dat = filesystem.file_read_all(file)
        when dat is {
            Result.ok(value: b) => { print("binary len={bytes.length(b)} magic={_runtime_bytes_get(b, 0)},{_runtime_bytes_get(b, 1)}\n") }
            Result.error(problem: e) => { print("bin err\n") }
        }
        let c = filesystem.file_close(file)
        let rm = filesystem.remove_file(path)
    }
    let dup = rpprof.profile_add(prof, 42, 0)
    print("add count={rpprof.profile_count(prof)}\n")
    rpprof.profile_remove(prof, 42)
    print("remove count={rpprof.profile_count(prof)}\n")
    rpprof.profile_remove(prof, 42)
    // CPU profile
    let (cpath, cfile, copened) = open_tmp()
    if copened then {
        let started = rpprof.start_cpu_profile(cfile.handle)
        when started is {
            Result.ok(value: ok) => {
                let second = rpprof.start_cpu_profile(cfile.handle)
                when second is {
                    Result.ok(value: s) => { print("second=unexpected\n") }
                    Result.error(problem: e) => { print("second=error\n") }
                }
                let mutable sum = 0
                let mutable i = 0
                while i < 200000 {
                    sum += i
                    i += 1
                }
                rpprof.stop_cpu_profile()
                let s = filesystem.file_seek_start(cfile, 0)
                let data = filesystem.file_read_all(cfile)
                when data is {
                    Result.ok(value: b) => {
                        print("cpu len={bytes.length(b) > 10} magic={_runtime_bytes_get(b, 0)},{_runtime_bytes_get(b, 1)} sum={sum > 0}\n")
                        let dec = compression.gzip_decompress(b)
                        when dec is {
                            Result.ok(value: pb) => { print("cpu plain={bytes.length(pb) > 0}\n") }
                            Result.error(problem: e) => { print("cpu dec err {e.message}\n") }
                        }
                    }
                    Result.error(problem: e) => { print("cpu read err\n") }
                }
            }
            Result.error(problem: e) => { print("cpu start err\n") }
        }
        let c = filesystem.file_close(cfile)
        let rm = filesystem.remove_file(cpath)
    }
    // heap profile
    let (hpath, hfile, hopened) = open_tmp()
    if hopened then {
        let wr = rpprof.write_heap_profile(hfile.handle)
        let s = filesystem.file_seek_start(hfile, 0)
        let data = filesystem.file_read_all(hfile)
        when data is {
            Result.ok(value: b) => { print("heap len={bytes.length(b) > 10} magic={_runtime_bytes_get(b, 0)},{_runtime_bytes_get(b, 1)}\n") }
            Result.error(problem: e) => { print("heap read err\n") }
        }
        let c = filesystem.file_close(hfile)
        let rm = filesystem.remove_file(hpath)
    }
    print("go_rpprof_test ok\n")
}
