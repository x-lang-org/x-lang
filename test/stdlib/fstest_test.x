import bytes
import errors
import fstest
import testing

function main() {
    let mutable fs = fstest.new_map_fs()
    fstest.put(fs, "hello.txt", fstest.map_file(bytes.from_string("hello")))
    fstest.put(fs, "dir/a.txt", fstest.map_file(bytes.from_string("alpha"), 420))
    fstest.put(fs, "dir/b.txt", fstest.map_file(bytes.from_string("beta"), 420))
    fstest.put(fs, "link", fstest.map_file(bytes.from_string("hello.txt"), 134217728))
    when fstest.read_file(fs, "hello.txt") is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "hello") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.read_file(fs, "link") is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "hello") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.stat(fs, "dir/a.txt") is {
        Result.ok(value: info) => {
            testing.equal(info.name, "a.txt")
            testing.equal(info.size, 5)
            testing.is_false(info.is_dir)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.stat(fs, "dir") is {
        Result.ok(value: info) => {
            testing.is_true(info.is_dir)
            testing.equal(info.name, "dir")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.read_dir(fs, "dir") is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 2)
            testing.equal(entries[0].name, "a.txt")
            testing.equal(entries[1].name, "b.txt")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.lstat(fs, "link") is {
        Result.ok(value: info) => {
            testing.equal(info.mode, 134217728)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.read_link(fs, "link") is {
        Result.ok(value: target) => { testing.equal(target, "hello.txt") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    errors.is_error(fstest.read_link(fs, "hello.txt"))
    errors.is_error(fstest.read_file(fs, "../bad"))
    errors.is_error(fstest.read_file(fs, "missing"))
    when fstest.open(fs, "hello.txt") is {
        Result.ok(value: handle) => {
            let read = fstest.handle_read(handle, 2)
            when read is {
                Result.ok(value: chunk) => { testing.equal(bytes.length(chunk), 2) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let seek_result = fstest.handle_seek(handle, 0, 0)
            errors.is_ok(seek_result)
            let read_more = fstest.handle_read(handle, 10)
            when read_more is {
                Result.ok(value: chunk) => { testing.equal(bytes.length(chunk), 5) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let info = fstest.handle_stat(handle)
            testing.equal(info.name, "hello.txt")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.glob(fs, "dir/*.txt") is {
        Result.ok(value: names) => {
            testing.equal(names.length(), 2)
            testing.equal(names[0], "dir/a.txt")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when fstest.sub(fs, "dir") is {
        Result.ok(value: sub) => {
            when fstest.read_file(sub, "a.txt") is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => { testing.equal(text, "alpha") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable expected: [string] = []
    expected.push("hello.txt")
    expected.push("dir/a.txt")
    errors.is_ok(fstest.test_fs(fs, expected))
    print("fstest ok")
}
