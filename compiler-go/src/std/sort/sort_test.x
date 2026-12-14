module std.sort_test

import std.sort
import testing

export function test_sort_and_reverse(t: &testing::T) {
    let nums = [5, 2, 9, 1, 5, 6]
    sort::ints(nums)
    if not sort::ints_are_sorted(nums) or nums[0] != 1 or nums[5] != 9 {
        t.Errorf("ints sort failed: %v", nums)
    }
    if sort::search_ints(nums, 5) != 2 {
        t.Errorf("search_ints(5) = %d, want 2", sort::search_ints(nums, 5))
    }

    let rev = sort::reverse(sort::IntSlice(nums))
    sort::sort(rev)
    if nums[0] != 9 or nums[5] != 1 {
        t.Errorf("Reverse sort failed: %v", nums)
    }

    let strs = ["pear", "apple", "orange"]
    sort::strings(strs)
    if strs[0] != "apple" or strs[2] != "pear" {
        t.Errorf("strings sort failed: %v", strs)
    }

    let pairs = [3, 1, 4, 2]
    sort::slice(pairs, function(i: integer, j: integer) -> boolean {
        return pairs[i] > pairs[j]
    })
    if pairs[0] != 4 or pairs[3] != 1 {
        t.Errorf("sort::slice failed: %v", pairs)
    }
}
