// X standard library: std.testing allocator/Smith helpers (module ztestalg)

module ztestalg

import bytes
import errors
import format
import strings
import testing

record ZigTestAllocator {
    fail_index: integer,
    allocation_count: integer,
    failed: boolean,
}

record ZigTestReader {
    data: string,
    pos: integer,
}

record ZigTestWriter {
    data: string,
}

record ZigTestSmith {
    seed: integer,
    weights: [integer],
}

function ztestalg_failing_allocator_init(fail_index: integer) -> ZigTestAllocator {
    return ZigTestAllocator(fail_index: fail_index, allocation_count: 0, failed: false)
}
function ztestalg_failing_allocator_allocator(state: ZigTestAllocator) -> ZigTestAllocator {
    let mutable mut_count = state.allocation_count + 1
    let mutable mut_failed = state.failed or mut_count == state.fail_index
    return ZigTestAllocator(fail_index: state.fail_index, allocation_count: mut_count, failed: mut_failed)
}
function ztestalg_failing_allocator_get_stack_trace(state: ZigTestAllocator) -> [string] {
    if state.failed then { return ["allocation failed at index " + format.integer(state.fail_index)] }
    return []
}

function ztestalg_reader_init(data: string) -> ZigTestReader {
    return ZigTestReader(data: data, pos: 0)
}
function ztestalg_reader_indirect_init(data: string) -> ZigTestReader {
    return ZigTestReader(data: data, pos: 0)
}
function ztestalg_writer_indirect_init() -> ZigTestWriter {
    return ZigTestWriter(data: "")
}

function ztestalg_smith_init(seed: integer) -> ZigTestSmith {
    return ZigTestSmith(seed: seed, weights: ztestalg_smith_baseline_weights())
}
function ztestalg_smith_baseline_weights() -> [integer] {
    return [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
}
function ztestalg_smith_next(seed: integer) -> (integer, integer) {
    let mutable mut_next = (((seed & 65535) * 32749) + 12345) & 0x7fffffff
    return (mut_next, mut_next)
}
function ztestalg_smith_bool_weighted_with_hash(smith: ZigTestSmith, weight: integer, hash: integer) -> (boolean, integer) {
    let (value, next) = ztestalg_smith_next(smith.seed + hash)
    let mutable mut_b = (value % 100) < weight
    return (mut_b, next)
}
function ztestalg_smith_value_with_hash(smith: ZigTestSmith, hash: integer) -> (integer, integer) {
    return ztestalg_smith_next(smith.seed + hash)
}
function ztestalg_smith_value_weighted_with_hash(smith: ZigTestSmith, weight: integer, hash: integer) -> (integer, integer) {
    let (value, next) = ztestalg_smith_next(smith.seed + hash)
    return ((value % 100) * weight, next)
}
function ztestalg_smith_value_range_less_than_with_hash(smith: ZigTestSmith, limit: integer, hash: integer) -> (integer, integer) {
    let (value, next) = ztestalg_smith_next(smith.seed + hash)
    let mutable mut_limit = limit
    if mut_limit <= 0 then { return (0, next) }
    return (value % mut_limit, next)
}
function ztestalg_smith_value_range_at_most_with_hash(smith: ZigTestSmith, limit: integer, hash: integer) -> (integer, integer) {
    return ztestalg_smith_value_range_less_than_with_hash(smith, limit + 1, hash)
}
function ztestalg_smith_bytes_with_hash(smith: ZigTestSmith, max_len: integer, hash: integer) -> (Bytes, integer) {
    let (value, next) = ztestalg_smith_next(smith.seed + hash)
    let mutable mut_len = max_len
    if mut_len < 0 then { mut_len = 0 }
    let n = value % (mut_len + 1)
    let mutable mut_out = bytes.new()
    let mutable i = 0
    while i < n { bytes.append(mut_out, (value + i) & 255); i = i + 1 }
    return (mut_out, next)
}
function ztestalg_smith_bytes_weighted_with_hash(smith: ZigTestSmith, weight: integer, hash: integer) -> (Bytes, integer) {
    return ztestalg_smith_bytes_with_hash(smith, weight, hash)
}
function ztestalg_smith_slice_with_hash(smith: ZigTestSmith, max_len: integer, hash: integer) -> (string, integer) {
    let (value, next) = ztestalg_smith_next(smith.seed + hash)
    let mutable mut_len = max_len
    if mut_len < 0 then { mut_len = 0 }
    let n = value % (mut_len + 1)
    let mutable mut_sb = new_string_builder()
    let mutable i = 0
    while i < n { mut_sb.append_char(('a' as integer + (value + i) % 26) as character); i = i + 1 }
    return (mut_sb.to_string(), next)
}
function ztestalg_smith_slice_weighted_with_hash(smith: ZigTestSmith, weight: integer, hash: integer) -> (string, integer) {
    return ztestalg_smith_slice_with_hash(smith, weight, hash)
}
function ztestalg_smith_slice_weighted_bytes_with_hash(smith: ZigTestSmith, weight: integer, hash: integer) -> (Bytes, integer) {
    return ztestalg_smith_bytes_with_hash(smith, weight, hash)
}
function ztestalg_smith_eos_with_hash(smith: ZigTestSmith, hash: integer) -> (boolean, integer) {
    let (value, next) = ztestalg_smith_next(smith.seed + hash)
    return ((value % 8) == 0, next)
}
function ztestalg_smith_eos_weighted_with_hash(smith: ZigTestSmith, weight: integer, hash: integer) -> (boolean, integer) {
    let (value, next) = ztestalg_smith_next(smith.seed + hash)
    return ((value % 100) < weight, next)
}
function ztestalg_smith_eos_weighted_simple_with_hash(smith: ZigTestSmith, weight: integer, hash: integer) -> (boolean, integer) {
    return ztestalg_smith_eos_weighted_with_hash(smith, weight, hash)
}
function ztestalg_smith_index_with_hash(smith: ZigTestSmith, limit: integer, hash: integer) -> (integer, integer) {
    return ztestalg_smith_value_range_less_than_with_hash(smith, limit, hash)
}

function ztestalg_check_all_allocation_failures(runs: integer, action: function(integer) -> boolean) -> Result<unit, Error> {
    let mutable i = 1
    while i <= runs {
        if not action(i) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "allocation failure run " + format.integer(i) + " failed"))
        }
        i = i + 1
    }
    return Result.ok(value: ())
}
function ztestalg_expect_fmt(actual: string, expected: string) -> boolean {
    return actual == expected
}
function ztestalg_fuzz(inputs: [string], action: function(string) -> boolean) -> integer {
    let mutable mut_runs = 0
    let mutable i = 0
    while i < inputs.length() {
        let ok = action(inputs[i])
        mut_runs = mut_runs + 1
        i = i + 1
    }
    return mut_runs
}
function ztestalg_ref_all_decls(names: [string]) -> integer {
    return names.length()
}
function ztestalg_write(text: string) -> integer {
    print(text)
    return text.length()
}
function ztestalg_write_length(text: string) -> integer { return text.length() }
