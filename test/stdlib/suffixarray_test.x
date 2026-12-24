import bytes
import errors
import suffixarray
import testing

function main() {
    let data = bytes.from_string("banana")
    let index = suffixarray.new(data)
    let found = suffixarray.lookup(index, bytes.from_string("ana"), -1)
    testing.equal(found.length(), 2)
    let all = suffixarray.find_all_index(index, bytes.from_string("ana"))
    testing.equal(all.length(), 4)
    testing.equal(all[0], 1)
    testing.equal(all[1], 4)
    testing.equal(all[2], 3)
    testing.equal(all[3], 6)
    let serialized = suffixarray.write(index)
    let back = suffixarray.read(serialized)
    when back is {
        Result.ok(value: restored) => {
            testing.is_true(bytes.equal(restored.data, data))
            testing.equal(restored.suffixes.length(), 6)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("suffixarray ok")
}
