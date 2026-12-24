// X standard library: remaining std.mem iterator/helper operations (module zmem2)

module zmem2

import bytes
import errors
import strings

record ZigMemReverseIterator<T> {
    items: [T],
    index: integer,
}

record ZigMemSplitIterator {
    text: string,
    delimiter: string,
    position: integer,
    index: integer,
}

record ZigMemTokenIterator {
    text: string,
    delimiters: string,
    position: integer,
    index: integer,
}

record ZigMemWindowIterator<T> {
    items: [T],
    width: integer,
    index: integer,
}

record ZigMemMinMax {
    min: integer,
    max: integer,
}

function zmem2_allocator_no_alloc(size: integer) -> Option<Bytes> { return Option.none }
function zmem2_allocator_no_free() -> boolean { return false }
function zmem2_allocator_no_remap() -> boolean { return false }
function zmem2_allocator_no_resize() -> boolean { return false }
function zmem2_allocator_print(text: string) -> string { return text }
function zmem2_allocator_print_sentinel(text: string) -> string { return text }

function zmem2_reverse_iterator<T>(items: [T]) -> ZigMemReverseIterator<T> {
    return ZigMemReverseIterator(items: items, index: items.length())
}
function zmem2_reverse_iterator_next_ptr<T>(iter: ZigMemReverseIterator<T>) -> (Option<T>, ZigMemReverseIterator<T>) {
    if iter.index <= 0 then { return (Option.none, iter) }
    let next_index = iter.index - 1
    return (Option.some(value: iter.items[next_index]), ZigMemReverseIterator(items: iter.items, index: next_index))
}

function zmem2_split_iterator(text: string, delimiter: string) -> ZigMemSplitIterator {
    return ZigMemSplitIterator(text: text, delimiter: delimiter, position: 0, index: 0)
}
function zmem2_split_iterator_next(iter: ZigMemSplitIterator) -> (Option<string>, ZigMemSplitIterator) {
    if iter.position > iter.text.length() then { return (Option.none, iter) }
    if iter.delimiter.length() == 0 then {
        let start = iter.position
        let mutable mut_piece = ""
        if start < iter.text.length() then {
            mut_piece = iter.text[from start until start + 1]
        }
        let next_empty = ZigMemSplitIterator(text: iter.text, delimiter: iter.delimiter, position: start + 1, index: iter.index + 1)
        return (Option.some(value: mut_piece), next_empty)
    }
    let found = strings.find(iter.text[from iter.position until iter.text.length()], iter.delimiter)
    let mutable mut_part = ""
    let mutable mut_next = iter.text.length() + 1
    when found is {
        Option.some(value: rel) => {
            let start = iter.position
            mut_part = iter.text[from start until start + rel]
            mut_next = start + rel + iter.delimiter.length()
        }
        Option.none => {
            if iter.position <= iter.text.length() then {
                mut_part = iter.text[from iter.position until iter.text.length()]
            }
        }
    }
    let next = ZigMemSplitIterator(text: iter.text, delimiter: iter.delimiter, position: mut_next, index: iter.index + 1)
    return (Option.some(value: mut_part), next)
}
function zmem2_split_iterator_reset(iter: ZigMemSplitIterator) -> ZigMemSplitIterator {
    return ZigMemSplitIterator(text: iter.text, delimiter: iter.delimiter, position: 0, index: 0)
}
function zmem2_split_backwards_iterator(text: string, delimiter: string) -> ZigMemSplitIterator {
    return ZigMemSplitIterator(text: text, delimiter: delimiter, position: text.length(), index: 0)
}
function zmem2_split_backwards_iterator_reset(iter: ZigMemSplitIterator) -> ZigMemSplitIterator {
    return ZigMemSplitIterator(text: iter.text, delimiter: iter.delimiter, position: iter.text.length(), index: 0)
}
function zmem2_token_iterator(text: string, delimiters: string) -> ZigMemTokenIterator {
    return ZigMemTokenIterator(text: text, delimiters: delimiters, position: 0, index: 0)
}
function zmem2_is_delimiter(delimiters: string, ch: string) -> boolean {
    when strings.find(delimiters, ch) is {
        Option.some(value: pos) => { return true }
        Option.none => { return false }
    }
    return false
}
function zmem2_token_iterator_next(iter: ZigMemTokenIterator) -> (Option<string>, ZigMemTokenIterator) {
    let mutable mut_i = iter.position
    let mutable mut_scan = true
    while mut_scan and mut_i < iter.text.length() {
        if zmem2_is_delimiter(iter.delimiters, iter.text[from mut_i until mut_i + 1]) then { mut_i = mut_i + 1 }
        else { mut_scan = false }
    }
    if mut_i >= iter.text.length() then { return (Option.none, iter) }
    let start = mut_i
    let mutable mut_tok = true
    while mut_tok and mut_i < iter.text.length() {
        if zmem2_is_delimiter(iter.delimiters, iter.text[from mut_i until mut_i + 1]) then { mut_tok = false }
        else { mut_i = mut_i + 1 }
    }
    let token = iter.text[from start until mut_i]
    return (Option.some(value: token), ZigMemTokenIterator(text: iter.text, delimiters: iter.delimiters, position: mut_i, index: iter.index + 1))
}
function zmem2_token_iterator_reset(iter: ZigMemTokenIterator) -> ZigMemTokenIterator {
    return ZigMemTokenIterator(text: iter.text, delimiters: iter.delimiters, position: 0, index: 0)
}

function zmem2_window_iterator<T>(items: [T], width: integer) -> ZigMemWindowIterator<T> {
    return ZigMemWindowIterator(items: items, width: width, index: 0)
}
function zmem2_window_iterator_next<T>(iter: ZigMemWindowIterator<T>) -> (Option<[T]>, ZigMemWindowIterator<T>) {
    if iter.width <= 0 or iter.index + iter.width > iter.items.length() then { return (Option.none, iter) }
    let mutable mut_win: [T] = []
    let mutable i = 0
    while i < iter.width {
        mut_win.push(iter.items[iter.index + i])
        i = i + 1
    }
    return (Option.some(value: mut_win), ZigMemWindowIterator(items: iter.items, width: iter.width, index: iter.index + 1))
}
function zmem2_window_iterator_reset<T>(iter: ZigMemWindowIterator<T>) -> ZigMemWindowIterator<T> {
    return ZigMemWindowIterator(items: iter.items, width: iter.width, index: 0)
}

function zmem2_absorb_sentinel(data: Bytes, sentinel: integer) -> Bytes {
    let len = bytes.length(data)
    if len > 0 then {
        when bytes.get(data, len - 1) is {
            Option.some(value: v) => {
                if v == sentinel then { return bytes.slice(data, 0, len - 1) }
            }
            Option.none => { return data }
        }
    }
    return data
}
function zmem2_do_not_optimize_away<T>(value: T) -> T { return value }

function zmem2_min_max(values: [integer]) -> ZigMemMinMax {
    if values.length() == 0 then { return ZigMemMinMax(min: 0, max: 0) }
    let mutable mut_min = values[0]
    let mutable mut_max = values[0]
    let mutable i = 1
    while i < values.length() {
        if values[i] < mut_min then { mut_min = values[i] }
        if values[i] > mut_max then { mut_max = values[i] }
        i = i + 1
    }
    return ZigMemMinMax(min: mut_min, max: mut_max)
}
function zmem2_find_min_max(values: [integer]) -> ZigMemMinMax {
    return zmem2_min_max(values)
}

function zmem2_read_var_packed_int(data: Bytes, bit_offset: integer, bit_count: integer, big_endian: boolean) -> integer {
    let mutable mut_value = 0
    let mutable i = 0
    while i < bit_count {
        let bit_index = bit_offset + i
        let byte_index = bit_index / 8
        let bit_in_byte = bit_index % 8
        let mutable mut_bit = 0
        when bytes.get(data, byte_index) is {
            Option.some(value: b) => { mut_bit = (b >> bit_in_byte) & 1 }
            Option.none => { mut_bit = 0 }
        }
        if big_endian then { mut_value = mut_value | (mut_bit << (bit_count - 1 - i)) }
        else { mut_value = mut_value | (mut_bit << i) }
        i = i + 1
    }
    return mut_value
}

function zmem2_slice_to(text: string, delimiter: string) -> string {
    when strings.find(text, delimiter) is {
        Option.some(value: pos) => { return text[from 0 until pos] }
        Option.none => { return text }
    }
    return text
}
function zmem2_span(data: Bytes) -> Bytes {
    let mutable i = 0
    while i < bytes.length(data) {
        when bytes.get(data, i) is {
            Option.some(value: b) => {
                if b == 0 then { return bytes.slice(data, 0, i) }
            }
            Option.none => { break }
        }
        i = i + 1
    }
    return data
}
