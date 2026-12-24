import bytes
import testing
import zigio2

function main() {
    when zigio2.ip4_parse("192.168.1.5", 8080) is {
        Result.ok(value: a) => {
            testing.equal(zigio2.ip4_format(a), "192.168.1.5")
            testing.equal(a.port, 8080)
            testing.equal(zigio2.ip4_to_string(zigio2.ip4_loopback(1)), "127.0.0.1:1")
        }
        Result.error(problem: e) => { testing.fail("ip4 parse failed") }
    }
    when zigio2.ip6_parse("2001:db8::1", 443) is {
        Result.ok(value: v6) => {
            testing.equal(zigio2.ip6_format(v6), "2001:db8::1")
            testing.is_false(zigio2.ip6_is_multicast(v6))
        }
        Result.error(problem: e) => { testing.fail("ip6 parse failed") }
    }
    when zigio2.ip4_parse("300.1.1.1", 1) is {
        Result.ok(value: bad) => { testing.fail("bad ipv4 accepted") }
        Result.error(problem: e) => { }
    }
    testing.is_true(zigio2.host_name_validate("example.com"))
    testing.is_false(zigio2.host_name_validate("bad host"))
    testing.is_true(zigio2.permissions_has_executable_bit(zigio2.permissions_executable_file()))
    testing.is_true(zigio2.interface_is_none(zigio2.interface_none()))
    testing.equal(zigio2.permissions_default_dir().mode, 493)
    let chunks: [Bytes] = [bytes.from_string("ab"), bytes.from_string("cd")]
    let mr = zigio2.multi_reader_init(chunks)
    testing.equal(zigio2.multi_reader_fill(mr), 4)
    when bytes.to_string(zigio2.multi_reader_to_owned_slice(mr)) is {
        Result.ok(value: text) => { testing.equal(text, "abcd") }
        Result.error(problem: e) => { testing.fail("bytes to string failed") }
    }

    // Fixed regression checks: file mode roundtrip, read-only mask,
    // allocating capacity, multi-reader end consistency, and path join.
    testing.equal(zigio2.file_from_mode(zigio2.file_to_mode("read_only")), "read_only")
    testing.equal(zigio2.file_from_mode(zigio2.file_to_mode("write_only")), "write_only")
    testing.equal(zigio2.file_from_mode(zigio2.file_to_mode("read_write")), "read_write")
    testing.equal(zigio2.file_from_mode(73), "write_only")
    let read_only = zigio2.permissions_set_read_only(zigio2.permissions_default_dir())
    testing.equal(read_only.mode, 292)
    testing.is_false(zigio2.permissions_has_executable_bit(read_only))

    let mutable allocating = zigio2.allocating_init_owned_slice(bytes.from_string("ab"))
    allocating = zigio2.allocating_ensure_unused_capacity(allocating, 6)
    testing.equal(allocating.length, 2)
    testing.equal(bytes.length(allocating.data), 8)
    when bytes.to_string(zigio2.allocating_to_owned_slice(allocating)) is {
        Result.ok(value: text) => { testing.equal(text, "ab") }
        Result.error(problem: e) => { testing.fail("allocating slice failed") }
    }

    let mutable mr_end = zigio2.multi_reader_init(chunks)
    mr_end.index = 2
    mr_end.offset = 0
    testing.equal(zigio2.multi_reader_fill(mr_end), 0)
    testing.is_false(zigio2.multi_reader_check_any_error(mr_end))
    testing.equal(bytes.length(zigio2.multi_reader_to_owned_slice(mr_end)), 0)
    mr_end.offset = 1
    testing.equal(zigio2.multi_reader_fill(mr_end), 0)
    testing.is_true(zigio2.multi_reader_check_any_error(mr_end))

    testing.equal(zigio2.join_path(".", ""), ".")
    testing.equal(zigio2.join_path("", "a"), "a")
    testing.equal(zigio2.join_path("a", ""), "a")
    testing.equal(zigio2.join_path("a", "/b"), "/b")
    testing.equal(zigio2.join_path("a", "C:/b"), "C:/b")
    testing.equal(zigio2.join_path("a", "1:b"), "a/1:b")
    testing.equal(zigio2.join_path("a", "b"), "a/b")
    print("zigio2 ok")
}
