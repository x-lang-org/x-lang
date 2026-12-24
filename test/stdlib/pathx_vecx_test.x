import pathx
import vecx
import testing

function main() {
    testing.equal(pathx.file_name("dir/sub/file.txt"), "file.txt")
    testing.equal(pathx.with_extension("dir/file.txt", "md"), "dir/file.md")
    testing.equal(pathx.with_extension("dir/file", "md"), "dir/file.md")
    testing.equal(pathx.add_extension("dir/file.txt", "bak"), "dir/file.txt.bak")
    testing.equal(pathx.with_file_name("dir/file.txt", "other.rs"), "dir/other.rs")
    testing.is_true(pathx.has_trailing_sep("dir/"))
    testing.is_false(pathx.has_trailing_sep("dir"))
    testing.equal(pathx.push_trailing_sep("dir"), "dir/")
    testing.equal(pathx.pop_trailing_sep("dir/"), "dir")
    let v = vecx.with_capacity(2)
    testing.equal(vecx.capacity(v), 2)
    testing.is_true(vecx.is_empty(v))
    vecx.push(v, 10)
    vecx.push(v, 20)
    testing.equal(vecx.capacity(v), 2)
    vecx.push(v, 30)
    testing.is_true(vecx.capacity(v) >= 4)
    testing.equal(vecx.len(v), 3)
    when vecx.get(v, 1) is {
        Option.some(value: x) => { testing.equal(x, 20) }
        Option.none => { testing.fail("get failed") }
    }
    when vecx.pop(v) is {
        Option.some(value: x) => { testing.equal(x, 30) }
        Option.none => { testing.fail("pop failed") }
    }
    vecx.shrink_to_fit(v)
    testing.equal(vecx.capacity(v), 2)
    vecx.reserve(v, 10)
    testing.equal(vecx.capacity(v), 12)
    let w = vecx.from_fn(4, function(i: integer) -> integer { return i * i })
    testing.equal(vecx.len(w), 4)
    testing.equal(w.items[3], 9)
    let tail = vecx.split_off(w, 2)
    testing.equal(vecx.len(w), 2)
    testing.equal(vecx.len(tail), 2)
}
