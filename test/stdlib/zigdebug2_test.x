import testing
import bytes
import zigdebug2

function main() {
    testing.equal(zigdebug2.coverage_string_slice_adapter_hash("abc"), zigdebug2.coverage_string_slice_adapter_hash("abc"))
    let bad = zigdebug2.line_entry_invalid()
    testing.is_true(zigdebug2.line_entry_is_invalid(bad))
    let mut_entries = [zigdebug2.line_entry_invalid()]
    let sym = DebugSymbol(name: "main", address: 4096, size: 16)
    let names = zigdebug2.coverage_resolve_addresses_dwarf([4100], [sym])
    testing.equal(names[0], "main")
    let b = bytes.new()
    bytes.append(b, 8)
    let mutable z = 0
    while z < 7 { bytes.append(b, 0); z = z + 1 }
    bytes.append(b, 1)
    let header = zigdebug2.unwind_eh_frame_header_parse(b, 0)
    when header is {
        Result.ok(value: h) => { testing.equal(h.version, 1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("zigdebug2 ok")
}
