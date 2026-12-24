// Focused regression tests for platform/net, sync, database and system fixes.

import buildinfo
import bytes
import errors
import gosyswin2
import gowinffi
import gowinnet
import net
import netconn
import netif
import netsock
import runtime_ext
import sql
import sqldriver
import sync
import sync3x
import threadx
import time
import testing

function writer_negative(piece: Bytes) -> Result<integer, Error> {
    return Result.ok(value: -1)
}

function writer_too_large(piece: Bytes) -> Result<integer, Error> {
    return Result.ok(value: bytes.length(piece) + 1)
}

function mask_from_values(values: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < values.length() {
        bytes.append(out, values[i])
        i += 1
    }
    return out
}

function append_varbytes(data: Bytes, raw: Bytes) {
    let mutable n = bytes.length(raw)
    while n >= 128 {
        bytes.append(data, (n & 127) | 128)
        n = n >> 7
    }
    bytes.append(data, n & 127)
    let mutable i = 0
    while i < bytes.length(raw) {
        bytes.append(data, _runtime_bytes_get(raw, i) & 255)
        i += 1
    }
}

function build_framed_buildinfo(inner_text: string, corrupt_sentinel: boolean) -> Bytes {
    let data = bytes.new()
    let magic = [255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58]
    let mutable m = 0
    while m < 14 {
        bytes.append(data, magic[m])
        m += 1
    }
    bytes.append(data, 8)
    bytes.append(data, 2)
    let mutable z = 0
    while z < 16 {
        bytes.append(data, 0)
        z += 1
    }
    append_varbytes(data, bytes.from_string("go1.27.5"))
    let start_sentinel = [48, 119, 175, 12, 146, 116, 8, 2, 65, 225, 193, 7, 230, 214, 24, 230]
    let end_sentinel = [249, 50, 67, 49, 134, 24, 32, 114, 0, 130, 66, 16, 65, 22, 216, 242]
    let framed = bytes.new()
    m = 0
    while m < 16 {
        if corrupt_sentinel and m == 0 then {
            bytes.append(framed, 0)
        } else {
            bytes.append(framed, start_sentinel[m])
        }
        m += 1
    }
    m = 0
    while m < inner_text.length() {
        bytes.append(framed, inner_text[m] as integer)
        m += 1
    }
    m = 0
    while m < 16 {
        bytes.append(framed, end_sentinel[m])
        m += 1
    }
    append_varbytes(data, framed)
    return data
}

function main() {
    // net flags include NET_FLAG_RUNNING and keep the established order.
    testing.equal(net.flags_string(32), "running", "net flags running")
    testing.equal(net.flags_string(63), "up|broadcast|loopback|pointtopoint|multicast|running", "net flags all")

    // net buffers reject negative and oversized writer counts without moving the buffer.
    let mutable chunks: [Bytes] = []
    chunks.push(bytes.from_string("abc"))
    let mutable buf_neg = net.buffers_new(chunks)
    when net.buffers_write_to(buf_neg, writer_negative) is {
        Result.ok(value: _) => { testing.fail("negative write count accepted") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input), "negative count invalid_input") }
    }
    testing.equal(net.buffers_remaining(buf_neg), 3, "negative count leaves buffer intact")
    let mutable buf_big = net.buffers_new(chunks)
    when net.buffers_write_to(buf_big, writer_too_large) is {
        Result.ok(value: _) => { testing.fail("oversized write count accepted") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input), "oversized count invalid_input") }
    }
    testing.equal(net.buffers_remaining(buf_big), 3, "oversized count leaves buffer intact")

    // netconn family matching treats names with both 4 and 6 (tcp46) as dual-stack.
    when net.parse_ip("127.0.0.1") is {
        Result.ok(value: v4) => {
            when net.parse_ip("::1") is {
                Result.ok(value: v6) => {
                    testing.is_true(netconn.matches_family("tcp46", v4), "tcp46 accepts ipv4")
                    testing.is_true(netconn.matches_family("tcp46", v6), "tcp46 accepts ipv6")
                    testing.is_true(netconn.matches_family("tcp4", v4), "tcp4 accepts ipv4")
                    testing.is_false(netconn.matches_family("tcp4", v6), "tcp4 rejects ipv6")
                    testing.is_false(netconn.matches_family("tcp6", v4), "tcp6 rejects ipv4")
                    testing.is_true(netconn.matches_family("tcp6", v6), "tcp6 accepts ipv6")
                }
                Result.error(problem: e) => { testing.fail("parse ::1: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("parse 127.0.0.1: " + e.message) }
    }

    // netif MAC validation and canonical mask-ones rejection.
    testing.equal(netif.normalize_mac("zzzzzzzzzzzz").text, "zzzzzzzzzzzz", "invalid bare MAC not colonized")
    testing.equal(netif.normalize_mac("aabbccddeeff").text, "aa:bb:cc:dd:ee:ff", "valid bare MAC colonized")
    testing.equal(netif.normalize_mac("AA-BB-CC-DD-EE-FF").text, "aa:bb:cc:dd:ee:ff", "dash MAC normalized")
    testing.equal(netif.mask_ones(NetIPMask(octets: mask_from_values([255, 255, 255, 0]))), 24, "contiguous /24 mask")
    testing.equal(netif.mask_ones(NetIPMask(octets: mask_from_values([128]))), 1, "single leading bit")
    testing.equal(netif.mask_ones(NetIPMask(octets: mask_from_values([0]))), 0, "zero mask")
    testing.equal(netif.mask_ones(NetIPMask(octets: mask_from_values([255, 0, 255]))), -1, "non-contiguous mask rejected")
    testing.equal(netif.mask_ones(NetIPMask(octets: mask_from_values([240, 15]))), -1, "non-contiguous low bits rejected")

    // netsock IPv4 text validation enforces four decimal octets 0..255 without leading zeros.
    testing.is_true(netsock.is_ipv4_text("192.168.1.1"), "ipv4 valid host")
    testing.is_true(netsock.is_ipv4_text("0.0.0.0"), "ipv4 zero")
    testing.is_true(netsock.is_ipv4_text("255.255.255.255"), "ipv4 broadcast")
    testing.is_false(netsock.is_ipv4_text("999.999.999.999"), "ipv4 octets over 255")
    testing.is_false(netsock.is_ipv4_text("256.0.0.1"), "ipv4 first octet over 255")
    testing.is_false(netsock.is_ipv4_text(".1.2.3"), "ipv4 leading empty segment")
    testing.is_false(netsock.is_ipv4_text("1.2.3."), "ipv4 trailing empty segment")
    testing.is_false(netsock.is_ipv4_text("1.2..3"), "ipv4 middle empty segment")
    testing.is_false(netsock.is_ipv4_text("01.2.3.4"), "ipv4 leading zero rejected")
    testing.is_false(netsock.is_ipv4_text("1.2.3.4.5"), "ipv4 five segments")
    testing.is_false(netsock.is_ipv4_text("1.2.3.4 "), "ipv4 trailing space")

    // sync atomic bitwise RMW operations are single runtime intrinsics and return the previous value.
    let atom = sync.atomic_integer(6)
    when sync.atomic_integer_or(atom, 9) is {
        Result.ok(value: previous) => { testing.equal(previous, 6, "atomic or returns previous") }
        Result.error(problem: e) => { testing.fail("atomic or: " + e.message) }
    }
    when sync.atomic_integer_load(atom) is {
        Result.ok(value: value) => { testing.equal(value, 15, "atomic or updates value") }
        Result.error(problem: e) => { testing.fail("atomic load: " + e.message) }
    }
    when sync.atomic_integer_and(atom, 12) is {
        Result.ok(value: previous) => { testing.equal(previous, 15, "atomic and returns previous") }
        Result.error(problem: e) => { testing.fail("atomic and: " + e.message) }
    }
    when sync.atomic_integer_load(atom) is {
        Result.ok(value: value) => { testing.equal(value, 12, "atomic and updates value") }
        Result.error(problem: e) => { testing.fail("atomic load2: " + e.message) }
    }
    when sync.atomic_integer_xor(atom, 5) is {
        Result.ok(value: previous) => { testing.equal(previous, 12, "atomic xor returns previous") }
        Result.error(problem: e) => { testing.fail("atomic xor: " + e.message) }
    }
    when sync.atomic_integer_load(atom) is {
        Result.ok(value: value) => { testing.equal(value, 9, "atomic xor updates value") }
        Result.error(problem: e) => { testing.fail("atomic load3: " + e.message) }
    }

    // sync3x Once caches the first action result.
    let once = sync3x.once_new()
    let mutable once_calls = 0
    let first = sync3x.once_wait(once, function() -> integer {
        once_calls += 1
        return 41
    })
    let second = sync3x.once_wait(once, function() -> integer {
        once_calls += 1
        return 99
    })
    testing.equal(first, 41, "once first value")
    testing.equal(second, 41, "once cached value")
    testing.equal(once_calls, 1, "once action executed once")

    // sync3x timeout loop checks predicate, waits, and reports timeout from the final predicate.
    let cond = threadx.condvar_new()
    let mutex = sync.mutex()
    when sync.mutex_lock(mutex) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("cond mutex lock: " + e.message) }
    }
    let mutable checks = 0
    let timed = sync3x.condvar_wait_timeout_while(cond, mutex, time.milliseconds(1), function() -> boolean {
        checks += 1
        if checks == 1 then { return true }
        return false
    })
    testing.is_false(timed, "timeout while predicate cleared")
    testing.equal(checks, 2, "timeout while loops after timeout")
    let timed_out = sync3x.condvar_wait_timeout_while(cond, mutex, time.milliseconds(1), function() -> boolean {
        return true
    })
    testing.is_true(timed_out, "timeout while reports true timeout")
    when sync.mutex_unlock(mutex) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("cond mutex unlock: " + e.message) }
    }

    // sync3x reentrant lock supports nested lock/unlock on the same thread.
    let rlock = sync3x.reentrantlock_new(17)
    let g1 = sync3x.reentrantlock_lock(rlock)
    let g2 = sync3x.reentrantlock_lock(rlock)
    testing.equal(sync3x.reentrantlock_get_mut(rlock), 17, "reentrant value")
    sync3x.reentrantlockguard_unlock(g2)
    sync3x.reentrantlockguard_unlock(g1)
    let g3 = sync3x.reentrantlock_lock(rlock)
    sync3x.reentrantlockguard_unlock(g3)

    // sync3x rwlock downgrade releases write lock then acquires read lock.
    let rw = sync3x.rwlock_new(23)
    let wg = sync3x.rwlock_write(rw)
    testing.equal(sync3x.rwlock_writeguard_get(wg), 23, "rw write guard value")
    let rg = sync3x.rwlock_writeguard_downgrade(wg)
    testing.equal(sync3x.rwlock_readguard_get(rg), 23, "rw downgraded read guard value")
    sync3x.rwlock_readguard_unlock(rg)
    let wg2 = sync3x.rwlock_write(rw)
    sync3x.rwlock_writeguard_unlock(wg2)

    // sync3x mpsc enforces capacity.
    let (mpsc_tx, mpsc_rx) = sync3x.mpsc_channel(2)
    when sync3x.mpsc_send(mpsc_tx, 1) is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => { testing.fail("mpsc send 1 failed") }
    }
    when sync3x.mpsc_send(mpsc_tx, 2) is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => { testing.fail("mpsc send 2 failed") }
    }
    when sync3x.mpsc_send(mpsc_tx, 3) is {
        Result.ok(value: _) => { testing.fail("mpsc send over capacity accepted") }
        Result.error(problem: value) => { testing.equal(value, 3, "mpsc rejected value returned") }
    }
    testing.equal(sync3x.mpsc_sender_len(mpsc_tx), 2, "mpsc length at capacity")
    testing.is_true(sync3x.mpsc_sender_is_full(mpsc_tx), "mpsc sender full")
    when sync3x.mpsc_try_recv(mpsc_rx) is {
        Result.ok(value: first_value) => { testing.equal(first_value, 1, "mpsc fifo first") }
        Result.error(problem: _) => { testing.fail("mpsc recv first failed") }
    }
    when sync3x.mpsc_send(mpsc_tx, 3) is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => { testing.fail("mpsc send after recv failed") }
    }

    // sql registry mutation persists through push and duplicate registration still fails.
    let opener = function(dsn: string) -> Result<SqlDB, Error> {
        let mutable tables: [SqlTable] = []
        return Result.ok(value: SqlDB(tables: tables, closed: false, last_insert_id: 0, max_open_conns: 1, max_idle_conns: 1, driver_name: "fix-driver", conn_max_lifetime_ns: 0, conn_max_idle_time_ns: 0, opened_at_ns: 0, last_used_at_ns: 0))
    }
    when sql.register_driver("fix-driver", opener) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("register fix-driver: " + e.message) }
    }
    when sql.open("fix-driver", "dsn") is {
        Result.ok(value: opened) => { testing.equal(opened.driver_name, "fix-driver", "custom driver opened") }
        Result.error(problem: e) => { testing.fail("open fix-driver: " + e.message) }
    }
    let mutable found_driver = false
    let names = sql.drivers()
    let mutable ni = 0
    while ni < names.length() {
        if names[ni] == "fix-driver" then { found_driver = true }
        ni += 1
    }
    testing.is_true(found_driver, "registered driver listed")
    when sql.register_driver("fix-driver", opener) is {
        Result.ok(value: _) => { testing.fail("duplicate driver accepted") }
        Result.error(problem: _) => {}
    }

    // sql value predicates accept all six SqlValue variants.
    testing.is_true(sql.is_value(SqlValue.null_value), "is_value null")
    testing.is_true(sql.is_value(SqlValue.integer_value(value: 1)), "is_value int")
    testing.is_true(sql.is_value(SqlValue.float_value(value: 1.5)), "is_value float")
    testing.is_true(sql.is_value(SqlValue.text_value(value: "x")), "is_value text")
    testing.is_true(sql.is_value(SqlValue.bytes_value(value: bytes.from_string("x"))), "is_value bytes")
    testing.is_true(sql.is_value(SqlValue.boolean_value(value: true)), "is_value bool")
    testing.is_true(sql.is_scan_value(SqlValue.text_value(value: "x")), "is_scan_value text")

    // sql row scan failure does not consume the row.
    let sample_rows = SqlRows(columns: ["id"], data: [[SqlValue.integer_value(value: 5)]], cursor: 0, closed: false, has_error: false, error_message: "", rows_affected: 0)
    let mutable bad_row = SqlRow(rows: sample_rows, has_error: false, error_message: "", scanned: false)
    when sql.row_scan(bad_row) is {
        Result.ok(value: _) => { testing.fail("row scan before Next accepted") }
        Result.error(problem: _) => {}
    }
    testing.is_false(bad_row.scanned, "failed row scan leaves scanned false")
    let good_rows = SqlRows(columns: ["id"], data: [[SqlValue.integer_value(value: 7)]], cursor: 1, closed: false, has_error: false, error_message: "", rows_affected: 0)
    let mutable good_row = SqlRow(rows: good_rows, has_error: false, error_message: "", scanned: false)
    when sql.row_scan(good_row) is {
        Result.ok(value: values) => { testing.equal(values.length(), 1, "row scan success values") }
        Result.error(problem: e) => { testing.fail("row scan success: " + e.message) }
    }
    testing.is_true(good_row.scanned, "successful row scan marks scanned")
    when sql.row_scan(good_row) is {
        Result.ok(value: _) => { testing.fail("second row scan accepted") }
        Result.error(problem: _) => {}
    }

    // sql exec executes SELECT, rejects trailing CREATE comma, and config setters preserve opened_at_ns.
    let open_mem = sql.open("mem", "")
    when open_mem is {
        Result.ok(value: opened_value) => {
            let mutable db = opened_value
            let no_args: [SqlValue] = []
            when sql.db_exec(db, "CREATE TABLE items (id INTEGER, name TEXT)", no_args) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("create items: " + e.message) }
            }
            when sql.db_exec(db, "INSERT INTO items VALUES (1, 'a')", no_args) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("insert items: " + e.message) }
            }
            when sql.db_exec(db, "SELECT * FROM items", no_args) is {
                Result.ok(value: result) => { testing.equal(result.rows_affected, 0, "exec select rows affected") }
                Result.error(problem: e) => { testing.fail("exec select: " + e.message) }
            }
            when sql.db_exec(db, "CREATE TABLE bad (id INTEGER,)", no_args) is {
                Result.ok(value: _) => { testing.fail("trailing comma accepted") }
                Result.error(problem: _) => {}
            }
            let mutable timestamp_db = SqlDB(tables: [], closed: false, last_insert_id: 0, max_open_conns: 1, max_idle_conns: 1, driver_name: "mem", conn_max_lifetime_ns: 0, conn_max_idle_time_ns: 0, opened_at_ns: 123456789, last_used_at_ns: 987654321)
            sql.db_set_conn_max_lifetime(timestamp_db, 500)
            sql.db_set_conn_max_idle_time(timestamp_db, 250)
            testing.equal(timestamp_db.opened_at_ns, 123456789, "config setters preserve opened_at_ns")
            testing.equal(timestamp_db.conn_max_lifetime_ns, 500, "lifetime set")
            testing.equal(timestamp_db.conn_max_idle_time_ns, 250, "idle time set")
        }
        Result.error(problem: e) => { testing.fail("open mem: " + e.message) }
    }

    // sqldriver string converter converts bytes to text.
    when sqldriver.convert_value(sqldriver.string_converter(), SqlValue.bytes_value(value: bytes.from_string("hello"))) is {
        Result.ok(value: converted) => {
            when converted is {
                SqlValue.text_value(value: text) => { testing.equal(text, "hello", "bytes converted to text") }
                SqlValue.integer_value(value: _) => { testing.fail("unexpected int from string converter") }
                SqlValue.float_value(value: _) => { testing.fail("unexpected float from string converter") }
                SqlValue.bytes_value(value: _) => { testing.fail("bytes remained bytes in string converter") }
                SqlValue.boolean_value(value: _) => { testing.fail("unexpected bool from string converter") }
                SqlValue.null_value => { testing.fail("unexpected null from string converter") }
            }
        }
        Result.error(problem: e) => { testing.fail("string converter: " + e.message) }
    }

    // buildinfo replacement state resets on path/build lines.
    let mod_reset = "path\texample.com/app\n" +
        "dep\texample.com/dep\tv1.2.3\th1:dep\n" +
        "build\tmode=test\n" +
        "=>\texample.com/other\tv1.2.4\th1:dep2\n"
    when buildinfo.parse_modinfo(mod_reset) is {
        Result.ok(value: info) => {
            testing.equal(info.deps.length(), 1, "reset dep count")
            testing.equal(info.deps[0].replace_path, "", "build resets pending dep replacement")
            testing.equal(info.main.replace_path, "", "build reset leaves main replacement empty")
        }
        Result.error(problem: e) => { testing.fail("parse_modinfo reset: " + e.message) }
    }
    let path_reset = "dep\texample.com/dep\tv1.2.3\th1:dep\n" +
        "path\texample.com/app\n" +
        "=>\texample.com/other\tv1.2.4\th1:dep2\n"
    when buildinfo.parse_modinfo(path_reset) is {
        Result.ok(value: info) => {
            testing.equal(info.deps[0].replace_path, "", "path resets pending dep replacement")
        }
        Result.error(problem: e) => { testing.fail("parse_modinfo path reset: " + e.message) }
    }

    // buildinfo blob framing validates raw sentinel bytes and accepts non-UTF8 start sentinel.
    let good_payload = build_framed_buildinfo("path\texample.com/app\nmod\texample.com/app\tv1.0.0\th1:abc\n", false)
    when buildinfo.read(good_payload) is {
        Result.ok(value: info) => {
            testing.equal(info.path, "example.com/app", "framed buildinfo path")
            testing.equal(info.main.version, "v1.0.0", "framed buildinfo main version")
        }
        Result.error(problem: e) => { testing.fail("framed buildinfo: " + e.message) }
    }
    let bad_payload = build_framed_buildinfo("path\texample.com/app\n", true)
    when buildinfo.read(bad_payload) is {
        Result.ok(value: info) => {
            testing.equal(info.path, "", "bad sentinel discards module info")
            testing.equal(info.main.path, "", "bad sentinel main empty")
        }
        Result.error(problem: e) => { testing.fail("bad sentinel should parse empty module info: " + e.message) }
    }

    // runtime_ext GOMAXPROCS keeps explicit 1 and preserves previous effective default.
    let original_procs = runtime_ext.gomaxprocs(0)
    testing.is_true(original_procs >= 1, "default gomaxprocs positive")
    let previous_procs = runtime_ext.gomaxprocs(1)
    testing.equal(previous_procs, original_procs, "set gomaxprocs returns previous effective")
    testing.equal(runtime_ext.gomaxprocs(0), 1, "query returns explicit gomaxprocs 1")
    testing.equal(runtime_ext.effective_gomaxprocs(), 1, "effective gomaxprocs 1")
    let default_previous = runtime_ext.set_default_gomaxprocs()
    testing.equal(default_previous, 1, "set_default returns previous effective")
    let restored_previous = runtime_ext.gomaxprocs(original_procs)
    testing.equal(restored_previous, runtime_ext.effective_gomaxprocs(), "restore returns previous default")
    testing.equal(runtime_ext.gomaxprocs(0), original_procs, "restored gomaxprocs query")

    // runtime_ext cleanup registry retains pending entries beyond the old 1024 reset threshold.
    let mutable added_cleanups = 0
    while added_cleanups < 1100 {
        let _ = runtime_ext.add_cleanup("arg", "cb")
        added_cleanups += 1
    }
    testing.equal(runtime_ext.pending_cleanup_count(), 1100, "cleanup count beyond 1024 preserved")
    testing.equal(runtime_ext.run_cleanups(), 1100, "all 1100 cleanups run")
    testing.equal(runtime_ext.pending_cleanup_count(), 0, "cleanup registry cleared after run")

    // gosyswin2 SID fallback length is clamped to 1024.
    let sid_ptr = _runtime_mem_alloc(8)
    let sid_bytes = bytes.new()
    bytes.append(sid_bytes, 1)
    bytes.append(sid_bytes, 255)
    bytes.append(sid_bytes, 0)
    bytes.append(sid_bytes, 0)
    _runtime_mem_write(sid_ptr, sid_bytes)
    testing.equal(gosyswin2.sid_fallback_length(sid_ptr), 1024, "SID fallback length clamped")
    bytes.set(sid_bytes, 1, 2)
    _runtime_mem_write(sid_ptr, sid_bytes)
    testing.equal(gosyswin2.sid_fallback_length(sid_ptr), 16, "SID fallback length normal")
    _runtime_mem_free(sid_ptr)

    // gowinnet RawConn callbacks loop until the callback reports done.
    let raw = gowinnet.new_raw_conn(123, "tcp")
    let mutable read_calls = 0
    when raw.read(function(handle: integer) -> boolean {
        testing.equal(handle, 123, "RawConn read handle")
        read_calls += 1
        return read_calls >= 3
    }) is {
        Result.ok(value: _) => { testing.equal(read_calls, 3, "RawConn read loops until done") }
        Result.error(problem: e) => { testing.fail("RawConn read: " + e.message) }
    }
    let mutable write_calls = 0
    when raw.write(function(handle: integer) -> boolean {
        testing.equal(handle, 123, "RawConn write handle")
        write_calls += 1
        return write_calls >= 2
    }) is {
        Result.ok(value: _) => { testing.equal(write_calls, 2, "RawConn write loops until done") }
        Result.error(problem: e) => { testing.fail("RawConn write: " + e.message) }
    }
    let closed_raw = gowinnet.new_raw_conn(0, "")
    when closed_raw.read(function(handle: integer) -> boolean {
        let _ = handle
        return true
    }) is {
        Result.ok(value: _) => { testing.fail("closed RawConn read accepted") }
        Result.error(problem: e) => { testing.equal(e.code, 6, "closed RawConn code") }
    }

    print("platform_research_fixes_test ok\n")
}
