import lists
import testing

function main() {
    let input = [1, 2, 3, 4, 5]
    let (left, right) = lists.split_at(input, 2)
    testing.equal(left.length(), 2)
    testing.equal(left[0], 1)
    testing.equal(right.length(), 3)
    testing.equal(right[0], 3)
    let first = lists.split_first(input)
    when first is {
        Option.some(value: pair) => {
            let (head, tail) = pair
            testing.equal(head, 1)
            testing.equal(tail.length(), 4)
            testing.equal(tail[0], 2)
        }
        Option.none => { testing.fail("expected split_first") }
    }
    let last = lists.split_last(input)
    when last is {
        Option.some(value: pair) => {
            let (tail_value, prefix) = pair
            testing.equal(tail_value, 5)
            testing.equal(prefix.length(), 4)
            testing.equal(prefix[3], 4)
        }
        Option.none => { testing.fail("expected split_last") }
    }
    let chunks = lists.chunks_exact(input, 2)
    testing.equal(chunks.length(), 2)
    testing.equal(chunks[0][0], 1)
    testing.equal(chunks[1][1], 4)
    print("lists extras ok")
}
