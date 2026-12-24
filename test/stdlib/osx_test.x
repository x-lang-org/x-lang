import bytes
import errors
import filesystem
import os
import osx
import path
import testing

function main() {
    testing.is_true(osx.dev_null().length() > 0)
    os.set_environment("OSX_TEST_GREETING", "hello")
    testing.equal(osx.expand_env("$OSX_TEST_GREETING|${{OSX_TEST_GREETING}}"), "hello|hello")
    let mapped = osx.expand("a-$X-b", function (name: string) -> string { return name })
    testing.equal(mapped, "a-X-b")
    testing.equal(osx.is_not_exist(errors.new(kind: ErrorKind.not_found, message: "x")), true)
    testing.equal(osx.is_permission(errors.new(kind: ErrorKind.permission_denied, message: "x")), true)
    os.remove_environment("OSX_TEST_GREETING")
    testing.is_true(errors.is_ok(osx.user_cache_dir()))
    testing.is_true(errors.is_ok(osx.user_config_dir()))

    let created = filesystem.temporary_directory()
    let mutable base = ""
    when created is {
        Result.ok(value: directory) => { base = directory }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let root_result = osx.open_root(base)
    when root_result is {
        Result.ok(value: root) => {
            when osx.root_write_file(root, "data.txt", bytes.from_string("abcdef")) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when osx.root_read_file(root, "data.txt") is {
                Result.ok(value: data) => {
                    testing.equal(errors.value_or(bytes.to_string(data), ""), "abcdef")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when osx.root_stat(root, "data.txt") is {
                Result.ok(value: info) => { testing.equal(info.size, 6) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when osx.root_open_file(root, "data.txt", true, true, false, false) is {
                Result.ok(value: file) => {
                    when osx.file_read_at(file, 2, 3) is {
                        Result.ok(value: chunk) => {
                            testing.equal(errors.value_or(bytes.to_string(chunk), ""), "cde")
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when osx.file_write_at(file, 1, bytes.from_string("XY")) is {
                        Result.ok(value: count) => { testing.equal(count, 2) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    filesystem.file_close(file)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when osx.truncate(path.join([base, "data.txt"]), 4) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when osx.root_read_file(root, "data.txt") is {
                Result.ok(value: data) => {
                    testing.equal(errors.value_or(bytes.to_string(data), ""), "aXYd")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let escaped = osx.root_path(root, "../escape")
            testing.is_true(errors.is_error(escaped))
            osx.root_close(root)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.remove_all(base) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("osx ok")
}
