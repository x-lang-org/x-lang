import bytes
import errors
import filesystem
import iofs
import path
import strings
import testing
import time

function expect_ok_bytes_text(result: Result<Bytes, Error>, expected: string) {
    when result is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, expected) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    testing.is_true(iofs.valid_path("."))
    testing.is_true(iofs.valid_path("a/b/c.txt"))
    testing.is_false(iofs.valid_path(""))
    testing.is_false(iofs.valid_path("/abs"))
    testing.is_false(iofs.valid_path("a//b"))
    testing.is_false(iofs.valid_path("a/../b"))
    testing.is_false(iofs.valid_path("a/"))
    testing.is_false(iofs.valid_path("./a"))

    testing.equal(iofs.glob_root("*.txt"), ".")
    testing.equal(iofs.glob_root("dir/*.txt"), "dir")
    testing.equal(iofs.glob_root("dir/sub/*.txt"), "dir/sub")
    testing.equal(iofs.glob_root("/a/b/*.txt"), "/a/b")
    testing.equal(iofs.glob_root("/*.txt"), "/")
    testing.equal(iofs.glob_root("dir//sub/*.txt"), "dir/sub")
    testing.equal(iofs.glob_root("/a//b/*.txt"), "/a/b")
    testing.equal(iofs.glob_root(""), ".")

    let created = filesystem.temporary_directory()
    let mutable base = ""
    when created is {
        Result.ok(value: directory) => { base = directory }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.write_text(path.join([base, "one.txt"]), "one") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.write_text(path.join([base, "two.log"]), "two") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let normalized = strings.replace(base, "\\", "/")
    let pattern = normalized + "/*.txt"
    let matches = iofs.glob(pattern)
    when matches is {
        Result.ok(value: found) => {
            testing.equal(found.length(), 1)
            testing.is_true(strings.ends_with(found[0], "one.txt"))
        }
        Result.error(problem: e) => { testing.fail("glob failed: " + e.message) }
    }

    let sub = iofs.sub(base, ".")
    when sub is {
        Result.ok(value: fs) => {
            expect_ok_bytes_text(iofs.sub_read_file(fs, "one.txt"), "one")
            let info = iofs.sub_stat(fs, "one.txt")
            when info is {
                Result.ok(value: metadata) => {
                    testing.equal(metadata.is_file, true)
                    testing.equal(metadata.size, 3)
                    testing.is_true(strings.contains(iofs.format_file_info(metadata), "size=3"))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let bad = iofs.sub_path(fs, "../escape")
            testing.is_true(errors.is_error(bad))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    let dir_fs = iofs.dir_fs(base)
    expect_ok_bytes_text(iofs.dir_fs_read_file(dir_fs, "two.log"), "two")
    when filesystem.remove_all(base) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(iofs.file_mode_is_dir(2147483648))
    testing.is_false(iofs.file_mode_is_dir(0))
    testing.is_true(iofs.file_mode_is_regular(420))
    testing.is_false(iofs.file_mode_is_regular(2147483648))
    testing.equal(iofs.file_mode_perm(2147483648 + 493), 493)
    testing.equal(iofs.file_mode_type(2147483648 + 493), 2147483648)
    testing.equal(iofs.file_mode_string(2147483648 + 493), "drwxr-xr-x")
    testing.equal(iofs.file_mode_string(420), "-rw-r--r--")
    let pe = iofs.path_error_new("open", "a.txt", errors.new(kind: ErrorKind.not_found, message: "missing"))
    testing.equal(iofs.path_error_error(pe), "open a.txt: missing")
    testing.equal(iofs.path_error_unwrap(pe).message, "missing")
    testing.equal(iofs.file_info_to_dir_entry(FileInfo(size: 1, is_file: true, is_directory: false, modified: time.now_utc(), name_text: "", mode_value: 0, sys_value: 0), "f").name, "f")
    print("iofs ok")
}

