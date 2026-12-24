import bytes
import filesystem
import testing
import zigio3

function main() {
    let mutable batch = zigio3.batch_init(4)
    testing.equal(zigio3.batch_add(batch, "read", 1), 0)
    let r = zigio3.batch_await_async(batch)
    when r is {
        Result.ok(value: n) => { testing.equal(n, 1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable group = zigio3.group_init()
    zigio3.group_async(group, "task-a")
    testing.equal(zigio3.threaded_max_iovecs_len(), 1024)
    testing.equal(zigio3.cmsg_align(5), 8)
    testing.is_false(zigio3.fiber_supported())
    testing.equal(zigio3.threaded_statx_kind(16384), "directory")

    // Fixed regression checks: join consistency, canceled group async,
    // writer capacity/reader state/send_file position, and resolv cap.
    testing.equal(zigio3.join(".", ""), ".")
    testing.equal(zigio3.join("", "a"), "a")
    testing.equal(zigio3.join("a", ""), "a")
    testing.equal(zigio3.join("a", "/b"), "/b")
    testing.equal(zigio3.join("a", "C:/b"), "C:/b")
    testing.equal(zigio3.join("a", "1:b"), "a/1:b")
    testing.equal(zigio3.join("a", "b"), "a/b")

    let mutable canceled = zigio3.group_init()
    zigio3.group_async(canceled, "first")
    testing.equal(zigio3.group_cancel(canceled), 1)
    zigio3.group_async(canceled, "ignored")
    testing.equal(canceled.tasks.length(), 0)
    when zigio3.group_await(canceled) is {
        Result.ok(value: completed) => { testing.equal(completed, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_false(canceled.canceled)

    let mutable writer = zigio3.writer_state_init("")
    testing.equal(zigio3.writer_ensure_unused_capacity(writer, 8), 8)
    testing.equal(bytes.length(writer.data), 8)
    testing.equal(zigio3.writer_ensure_unused_capacity(writer, 4), 8)
    let failing_reader = zigio3.writer_move_to_reader(zigio3.writer_failing())
    testing.is_true(failing_reader.failing)
    let hashed_writer = zigio3.writer_state_init("sha256")
    let hashed_reader = zigio3.writer_move_to_reader(hashed_writer)
    testing.is_false(hashed_reader.failing)
    testing.is_true(hashed_reader.hashing)

    let created = filesystem.temporary_file()
    when created is {
        Result.ok(value: file_path) => {
            when filesystem.write_text(file_path, "hello") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let mutable file_writer = zigio3.writer_state_init("")
            when zigio3.writer_send_file(file_writer, file_path) is {
                Result.ok(value: sent) => {
                    testing.equal(sent, 5)
                    testing.equal(file_writer.pos, 5)
                    testing.equal(bytes.length(file_writer.data), 5)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when zigio3.writer_send_file(file_writer, file_path + ".missing") is {
                Result.ok(value: _) => { testing.fail("missing send_file succeeded") }
                Result.error(problem: e) => {
                    testing.equal(file_writer.pos, 5)
                }
            }
            filesystem.remove_file(file_path)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    let conf = zigio3.resolv_conf_parse(
        "nameserver 1.1.1.1\nnameserver 8.8.8.8\nnameserver 9.9.9.9\nnameserver 4.4.4.4\n")
    testing.equal(conf.nameservers.length(), 3)
    testing.equal(conf.nameservers[0], "1.1.1.1")
    testing.equal(conf.nameservers[1], "8.8.8.8")
    testing.equal(conf.nameservers[2], "9.9.9.9")
    print("zigio3 ok")
}
