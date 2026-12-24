import testing
import bigint
import zbigalg

function main() {
    let v = bigint.from_integer(3)
    let notv = zbigalg.bit_not_wrap(v, "unsigned", 8)
    testing.equal(bigint.to_integer(notv), 252)
    let rev = zbigalg.bit_reverse(v, "unsigned", 8)
    testing.equal(bigint.to_integer(rev), 192)
    let swapped = zbigalg.byte_swap(v, "unsigned", 2)
    testing.equal(bigint.to_integer(swapped), 768)
    testing.equal(zbigalg.bit_count_twos_comp_for_signedness(v, "signed"), 3)
    testing.equal(zbigalg.const_clz(v, 8), 6)
    let lim = zbigalg.twos_comp_int_limit("max", "signed", 8)
    testing.equal(bigint.to_integer(lim), 127)
    let lim2 = zbigalg.twos_comp_int_limit("min", "signed", 8)
    testing.equal(bigint.to_integer(lim2), -128)
    let md = zbigalg.managed_set_metadata(true, 2, v)
    testing.equal(md.length, 2)
    let md2 = zbigalg.managed_set_len(md, 1)
    testing.equal(md2.length, 1)
    print("zbigalg ok")
}
