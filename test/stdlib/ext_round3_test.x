import errors
import collections
import vecx
import rc
import rc2x
import coll2x
import str2x
import asyncx
import hash2x
import fmt2x
import error3x
import sync3x
import os3x
import plat3x
import net3x
import miscx
import testing

function main() {
    let a = rc2x.arc_new_in(5)
    testing.equal(rc.arc_strong_count(a), 1)
    let b = rc2x.box_map(rc.boxed_new(3), function(v: integer) -> integer { return v + 1 })
    when rc2x.box_take(b) is {
        Option.some(value: value) => { testing.equal(value, 4) }
        Option.none => { testing.fail("box take empty") }
    }

    let v = VecEx(items: [1, 2], capacity: [4])
    let (parts_items, parts_cap) = coll2x.vec_into_parts(v)
    testing.equal(parts_items.length(), 2)
    testing.equal(parts_cap, 4)
    testing.equal(coll2x.vec_allocator(v), 0)
    let spare = coll2x.vec_spare_capacity_mut(v)
    testing.equal(spare.length(), 0)
    let d = collections.deque_from_list([1, 2, 3])
    testing.equal(coll2x.deque_capacity(d), 3)
    let removed = coll2x.deque_extract_if(d, function(x: integer) -> boolean { return x == 2 })
    testing.equal(removed[0], 2)

    testing.equal(str2x.string_capacity("abc"), 3)
    let searcher = str2x.pattern_into_searcher("a", "banana")
    when str2x.searcher_next(searcher) is {
        Option.some(value: pos) => { testing.equal(pos, 1) }
        Option.none => { testing.fail("searcher none") }
    }

    let ai = asyncx.into_async_iter([7, 8])
    when asyncx.poll_next(ai) is {
        Poll.ready(value: item) => {
            when item is {
                Option.some(value: value) => { testing.equal(value, 7) }
                Option.none => { testing.fail("async none") }
            }
        }
        Poll.pending => { testing.fail("async pending") }
    }

    let h = hash2x.siphasher_new()
    let hash = hash2x.hasher_write_str(h, "abc")
    testing.is_true(hash != 0)
    let dh = hash2x.default_hasher_new()
    testing.equal(dh.state[0], 2166136261)

    let plus = fmt2x.sign_plus()
    let minus = fmt2x.sign_minus()
    when plus is {
        Sign.plus => { }
        Sign.minus => { testing.fail("sign plus") }
    }
    when minus is {
        Sign.plus => { testing.fail("sign minus") }
        Sign.minus => { }
    }
    let ff = fmt2x.from_fn(function(n: integer) -> string { return "5" })
    testing.equal(fmt2x.from_fn_call(ff, 5), "5")

    let req = error3x.request_new("T")
    error3x.request_provide_ref(req, "value")
    when error3x.request_ref(req, "T") is {
        Option.some(value: value) => { testing.equal(value, "value") }
        Option.none => { testing.fail("request none") }
    }
    let report = error3x.report_new(errors.new(kind: ErrorKind.other, message: "boom"))
    let pretty = error3x.report_pretty(report)
    testing.is_true(pretty.pretty_mode)
    testing.equal(pretty.message, "boom")

    let m = sync3x.mutex_new(9)
    let guard = sync3x.mutex_lock(m)
    testing.equal(sync3x.mutexguard_get(guard), 9)
    sync3x.mutexguard_unlock(guard)
    let lock = sync3x.oncelock_new_init(33)
    testing.equal(sync3x.oncelock_wait(lock), 33)
    let rw = sync3x.rwlock_new(44)
    let rg = sync3x.rwlock_read(rw)
    testing.equal(sync3x.rwlock_readguard_get(rg), 44)
    sync3x.rwlock_readguard_unlock(rg)
    let (tx, rx) = sync3x.oneshot_channel()
    let ignored = sync3x.oneshot_send(tx, 12)
    when sync3x.oneshot_try_recv(rx) is {
        Result.ok(value: value) => { testing.equal(value, 12) }
        Result.error(problem: _) => { testing.fail("oneshot err") }
    }

    testing.equal(os3x.as_fd(7), 7)
    testing.equal(os3x.as_raw_handle(9), 9)
    testing.equal(os3x.borrow_raw(3), 3)
    when os3x.try_clone(5) is {
        Result.ok(value: fd) => { testing.equal(fd, 5) }
        Result.error(problem: _) => { testing.fail("try_clone err") }
    }
    let perms = os3x.permissions_from_mode(438)
    testing.equal(os3x.permissions_mode(perms), 438)
    testing.is_false(os3x.is_symlink("this-path-should-not-exist-xyz"))

    testing.equal(plat3x.borrowedbuf_capacity(plat3x.borrowedbuf_new(0, 8)), 8)
    testing.equal(plat3x.component_as_os_str(plat3x.component_cur_dir()), ".")
    testing.equal(plat3x.pathiter_as_path(PathIter(path_text: "a/b")), "a/b")

    when net3x.shutdown_read() is {
        Shutdown.read_shutdown => { }
        Shutdown.write_shutdown => { testing.fail("shutdown") }
        Shutdown.both_shutdown => { testing.fail("shutdown") }
    }
    when net3x.ipv6_from_bits(0, 1) is {
        Result.ok(value: ip) => { testing.equal(net3x.ipv6_to_bits(ip)[0], 0) }
        Result.error(problem: _) => { testing.fail("ipv6 bits") }
    }

}
