import rdebug
import errors
import filesystem
import bytes
import time

function main() {
    let sample = "go\tgo1.24.2\npath\texample.com/app\nmod\texample.com/app\t(devel)\t\ndep\tgithub.com/x/y\tv1.2.3\th1:abc\n=>\tgithub.com/fork/y\tv1.2.4\th1:def\nbuild\t-compiler=gc\n"
    let parsed = rdebug.parse_build_info(sample)
    when parsed is {
        Result.ok(value: info) => {
            print("path={info.path} deps={info.deps.length()} settings={info.settings.length()} gov={info.go_version}\n")
            print("dep0={info.deps[0].path}@{info.deps[0].version} rep={info.deps[0].has_replace} {info.deps[0].replace_path}\n")
            print("setting={info.settings[0].key}={info.settings[0].value}\n")
            let text = rdebug.build_info_string(info)
            print("roundtrip={text.length() > 0}\n")
            when rdebug.module_replace(info.deps[0]) is {
                Option.some(value: r) => { print("replace={r.path}@{r.version}\n") }
                Option.none => { print("replace=none\n") }
            }
        }
        Result.error(problem: e) => { print("parse error {e.message}\n") }
    }
    let bad = rdebug.parse_build_info("")
    when bad is {
        Result.ok(value: b) => { print("empty ok path='{b.path}'\n") }
        Result.error(problem: e) => { print("empty err\n") }
    }
    let mutable stats = rdebug.new_gc_stats()
    stats.pause_quantiles = [time.nanoseconds(0), time.nanoseconds(0), time.nanoseconds(0), time.nanoseconds(0), time.nanoseconds(0)]
    rdebug.free_os_memory()
    rdebug.read_gc_stats(stats)
    print("gc num={stats.num_gc} pauses={stats.pause.length()} ends={stats.pause_end.length()} q={stats.pause_quantiles.length()}\n")
    let oldp = rdebug.set_gc_percent(150)
    let newp = rdebug.set_gc_percent(oldp)
    print("gcpercent old={oldp} restored={newp}\n")
    let oldm = rdebug.set_memory_limit(1 << 40)
    let newm = rdebug.set_memory_limit(oldm)
    print("memlimit old={oldm == 0} restored={newm > 0}\n")
    let oldstack = rdebug.set_max_stack(2000000000)
    let oldthreads = rdebug.set_max_threads(20000)
    let oldfault = rdebug.set_panic_on_fault(true)
    print("limits stack={oldstack} threads={oldthreads} fault={oldfault}\n")
    rdebug.set_traceback("all")
    let stack = rdebug.stack()
    print("stack bytes={bytes.length(stack) > 10}\n")
    let (found, ok) = rdebug.read_build_info()
    print("buildinfo_ok={ok}\n")
    let tmp = filesystem.temporary_file()
    when tmp is {
        Result.ok(value: path) => {
            let opened = filesystem.open(path, read: true, write: true, create: true, truncate: true)
            when opened is {
                Result.ok(value: file) => {
                    rdebug.write_heap_dump(file.handle)
                    let s = filesystem.file_seek_start(file, 0)
                    let data = filesystem.file_read_all_text(file)
                    let c = filesystem.file_close(file)
                    let rm = filesystem.remove_file(path)
                    when data is {
                        Result.ok(value: text) => { print("dump={text.length() > 10} gc={text.length() > 40}\n") }
                        Result.error(problem: e) => { print("dump err {e.message}\n") }
                    }
                }
                Result.error(problem: e) => { print("open err\n") }
            }
        }
        Result.error(problem: e) => { print("tmp err\n") }
    }
    print("go_rdebug_test ok\n")
}
