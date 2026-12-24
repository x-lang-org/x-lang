import complex
import goreflect
import testing

function main() {
    let t_int = goreflect.type_for(2)
    // channels
    let t_chan = goreflect.chan_of(goreflect.BOTHDIR, t_int)
    let mutable ch = goreflect.make_chan(t_chan, 2)
    testing.is_true(goreflect.value_try_send(ch, goreflect.value_of_int(t_int, 7)))
    let (rv, ok) = goreflect.value_try_recv(ch)
    testing.is_true(ok)
    testing.equal(goreflect.value_int(rv), 7)
    let r0 = goreflect.value_send(ch, goreflect.value_of_int(t_int, 8))
    when r0 is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let (rv2, ok2) = goreflect.value_recv(ch)
    testing.is_true(ok2)
    testing.equal(goreflect.value_int(rv2), 8)
    let sent = goreflect.value_send(ch, goreflect.value_of_int(t_int, 9))
    let sel_cases = [ReflectSelectCase(chan: ch, dir: goreflect.SELECTRECV, send: goreflect.value_invalid()), ReflectSelectCase(chan: goreflect.value_invalid(), dir: goreflect.SELECTDEFAULT, send: goreflect.value_invalid())]
    let sel = goreflect.select(sel_cases)
    testing.equal(sel.chosen, 0)
    testing.is_true(sel.recv_ok)
    testing.equal(goreflect.value_int(sel.recv), 9)
    let sel_default = goreflect.select([ReflectSelectCase(chan: goreflect.value_invalid(), dir: goreflect.SELECTDEFAULT, send: goreflect.value_invalid())])
    testing.equal(sel_default.chosen, 0)
    goreflect.value_close(ch)
    testing.is_false(goreflect.value_try_send(ch, goreflect.value_of_int(t_int, 1)))
    let (rv3, ok3) = goreflect.value_try_recv(ch)
    testing.is_false(ok3)

    // functions
    let ft = goreflect.func_of([t_int], [t_int], false)
    let f = goreflect.make_func(ft, function(args: [ReflectValue]) -> [ReflectValue] {
        return [goreflect.value_of_int(t_int, goreflect.value_int(args[0]) + 1)]
    })
    let call_res = goreflect.value_call(f, [goreflect.value_of_int(t_int, 5)])
    testing.equal(call_res.length(), 1)
    testing.equal(goreflect.value_int(call_res[0]), 6)

    // variadic CallSlice
    let vt = goreflect.func_of([goreflect.slice_of(t_int)], [t_int], true)
    let vf = goreflect.make_func(vt, function(args: [ReflectValue]) -> [ReflectValue] {
        return [goreflect.value_of_int(t_int, args.length())]
    })
    let vs = goreflect.make_slice(goreflect.slice_of(t_int), 3, 3)
    let vres = goreflect.value_call_slice(vf, [vs])
    testing.equal(goreflect.value_int(vres[0]), 3)

    // methods
    let mutable t_method = goreflect.type_for(2)
    let mtype = goreflect.func_of([], [t_int], false)
    let m = ReflectMethod(name: "Double", pkg_path: "", type_node: mtype, func_node: 0, index: 0, callable: Option.some(value: function(recv: ReflectValue, args: [ReflectValue]) -> [ReflectValue] {
        return [goreflect.value_of_int(t_int, goreflect.value_int(recv) * 2)]
    }))
    t_method.methods = [m]
    let mv = goreflect.value_of_int(t_method, 21)
    testing.equal(goreflect.value_num_method(mv), 1)
    let bound = goreflect.value_method_named(mv, "Double")
    let mres = goreflect.value_call(bound, [])
    testing.equal(goreflect.value_int(mres[0]), 42)
    let bound2 = goreflect.value_method(mv, 0)
    testing.equal(goreflect.value_int(goreflect.value_call(bound2, [])[0]), 42)
    let mseq = goreflect.value_methods(mv)
    testing.equal(mseq.entries.length(), 1)

    // complex
    let mutable cv = goreflect.value_set_complex(goreflect.value_of_int(goreflect.type_for(16), 0), complex.new(real: 3.0, imaginary: 4.0))
    let cz = goreflect.value_complex(cv)
    testing.equal(cz.real, 3.0)
    testing.equal(cz.imaginary, 4.0)

    // pointers and handles
    let mutable av = goreflect.new_at(t_int)
    av = goreflect.value_set_int(av, 11)
    let p = goreflect.value_addr(av)
    testing.is_true(goreflect.value_pointer(p) > 0)
    testing.equal(goreflect.value_int(goreflect.value_elem(p)), 11)
    let ua = goreflect.value_unsafe_addr(av)
    testing.is_true(ua > 0)
    testing.is_true(goreflect.value_unsafe_pointer(p) > 0)
    let (w0, w1) = goreflect.value_interface_data(p)
    testing.equal(w0, goreflect.PTR)
    let handle = goreflect.value_pointer(p)
    let zp = goreflect.value_set_pointer(p, 0)
    testing.is_true(goreflect.value_is_nil(zp))
    let restored = goreflect.value_set_pointer(p, handle)
    testing.is_true(goreflect.value_is_nil(restored) == false)

    // seq / seq2
    let sl_type = goreflect.slice_of(t_int)
    let mutable sl = goreflect.make_slice(sl_type, 0, 2)
    sl.items.push(goreflect.value_of_int(t_int, 10))
    sl.items.push(goreflect.value_of_int(t_int, 20))
    let seq = goreflect.value_seq(sl)
    testing.equal(seq.items.length(), 2)
    testing.equal(goreflect.value_int(seq.items[1]), 1)
    let seq2 = goreflect.value_seq2(sl)
    testing.equal(seq2.keys.length(), 2)
    testing.equal(goreflect.value_int(seq2.values[1]), 20)
    let mutable count_seq = 0
    goreflect.seq_each(seq, function(item: ReflectValue) -> boolean {
        count_seq += 1
        return true
    })
    testing.equal(count_seq, 2)

    // grow / set cap / slice at
    let mutable grown = goreflect.value_grow(sl, 5)
    testing.is_true(goreflect.value_cap(grown) >= 7)
    let mutable capped = goreflect.value_set_cap(grown, 8)
    testing.equal(goreflect.value_cap(capped), 8)
    let empty_sa = goreflect.slice_at(t_int, 0, 0)
    testing.is_true(goreflect.value_is_nil(empty_sa))
    let sa = goreflect.slice_at(t_int, 99, 3)
    testing.equal(sa.items.length(), 3)
    testing.equal(goreflect.value_cap(sa), 3)

    // map iterator assignment
    let map_type = goreflect.map_of(goreflect.type_for(24), t_int)
    let mutable mp = goreflect.make_map(map_type)
    mp = goreflect.value_set_map_index(mp, "k", goreflect.value_of_int(t_int, 5))
    let iter = goreflect.value_map_range(mp)
    let mutable ktarget = goreflect.value_of_string(goreflect.type_for(24), "")
    ktarget = goreflect.value_set_iter_key(ktarget, iter)
    testing.equal(goreflect.value_string(ktarget), "k")
    let mutable vtarget = goreflect.value_of_int(t_int, 0)
    vtarget = goreflect.value_set_iter_value(vtarget, iter)
    testing.equal(goreflect.value_int(vtarget), 5)

    print("goreflect extra ok")
}
