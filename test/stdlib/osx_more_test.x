import bytes
import errors
import filesystem
import iofs
import os
import osx
import path
import testing
import time

function main() {
    testing.is_true(osx.page_size() > 0)
    testing.is_true(osx.parent_process_id() >= 0)
    testing.is_true(osx.user_id() >= 0)
    testing.is_true(osx.groups().length() >= 0)
    when osx.hostname_runtime() is {
        Result.ok(value: name) => {
            testing.is_true(name.length() > 0)
            when osx.hostname() is {
                Result.ok(value: host) => { testing.equal(host, name) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when osx.environ() is {
        Result.ok(value: entries) => { testing.is_true(entries.length() > 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    let created = filesystem.temporary_directory()
    let mutable base = ""
    when created is {
        Result.ok(value: directory) => { base = directory }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let original = path.join([base, "original.txt"])
    filesystem.write_text(original, "data")
    let link = path.join([base, "link.txt"])
    when osx.symlink(original, link) is {
        Result.ok(value: _) => {
            when osx_readlink_ok(link) is {
                Result.ok(value: target) => { testing.is_true(target.length() > 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => {
            // Symlink creation can require privileges on Windows; skip if denied.
            let kind_code = errors.kind_code(e.kind)
            testing.is_true(kind_code == 1 or kind_code == 6)
        }
    }
    let hard = path.join([base, "hard.txt"])
    when osx.link(original, hard) is {
        Result.ok(value: _) => {
            when filesystem.read_text(hard) is {
                Result.ok(value: text) => { testing.equal(text, "data") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when osx.lstat(hard) is {
        Result.ok(value: info) => { testing.equal(info.size, 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when osx.canonicalize(original) is {
        Result.ok(value: canonical) => { testing.is_true(canonical.length() > 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when osx.absolute("some/relative/file.txt") is {
        Result.ok(value: absolute) => { testing.is_true(path.is_absolute(absolute)) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when osx.chmod(original, 420) is {
        Result.ok(value: _) => { }
        Result.error(problem: ignored) => { }
    }
    let now = time.now_utc()
    when osx.chtimes(original, now, now) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // CreateTemp / MkdirTemp.
    when osx.mkdir_temp(base, "dir-*") is {
        Result.ok(value: directory) => {
            testing.is_true(directory.length() > base.length())
            when osx.create_temp(directory, "file-*.txt") is {
                Result.ok(value: file) => {
                    filesystem.file_write_text(file, "temp")
                    filesystem.file_close(file)
                    when osx.create_temp(directory, "file-*.txt") is {
                        Result.ok(value: second) => {
                            testing.is_true(second.handle != file.handle)
                            filesystem.file_close(second)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // CopyFS clones a rooted tree.
    let copy_target = path.join([base, "copy"])
    let dir_fs = iofs.dir_fs(base)
    when osx.copy_fs(copy_target, dir_fs) is {
        Result.ok(value: _) => {
            when filesystem.read_text(path.join([copy_target, "original.txt"])) is {
                Result.ok(value: text) => { testing.equal(text, "data") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let underlying = errors.new(kind: ErrorKind.not_found, message: "missing")
    let link_error = osx.link_error_new("link", "old", "new", underlying)
    testing.equal(osx.link_error_error(link_error), "link old new: missing")
    testing.equal(osx.link_error_unwrap(link_error).message, "missing")
    let syscall_error = osx.syscall_error_new("CreateFile", underlying)
    testing.equal(osx.syscall_error_error(syscall_error), "CreateFile: missing")
    testing.equal(osx.syscall_error_unwrap(syscall_error).message, "missing")
    testing.equal(osx.new_syscall_error("ReadFile", underlying).message, "ReadFile: missing")
    filesystem.remove_all(base)
    let attr = ProcAttr(dir: ".", env: ["A=1"], files: [0, 1, 2], sys: 0)
    testing.equal(attr.dir, ".")
    testing.equal(attr.env.length(), 1)
    testing.is_true(errors.is_error(osx.chown("target", 0, 0)))
    testing.is_true(errors.is_error(osx.lchown("target", 0, 0)))
    testing.is_true(osx.syscall_error_timeout(osx.syscall_error_new("Read", errors.new(kind: ErrorKind.other, message: "i/o timeout"))))
    testing.is_false(osx.syscall_error_timeout(osx.syscall_error_new("Read", errors.new(kind: ErrorKind.other, message: "boom"))))
    print("osx more ok")
}

function osx_readlink_ok(link: string) -> Result<string, Error> {
    return osx.readlink(link)
}
