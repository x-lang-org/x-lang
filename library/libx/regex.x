// Each token accepts a set of bytes, stored in four 64-bit words.
function libx_regex_add(table: [integer], token: integer, byte: integer) -> unit {
    let word = token * 4 + (byte >> 6)
    table[word] = table[word] | (1 << (byte & 63))
}

function libx_regex_contains(table: [integer], token: integer, byte: integer) -> boolean {
    let word = token * 4 + (byte >> 6)
    return ((table[word] >> (byte & 63)) & 1) != 0
}

class LibxRegex {
    public let mutable count: integer
    public let lengths: [integer]
    public let table: [integer]
}

function libx_regex_compile(pattern: string) -> LibxRegex {
    let regex = LibxRegex(0, array_filled_int(64, 0), array_filled_int(64 * 64 * 4, 0))
    let size = x_string_length(pattern)
    let mut start = 0
    while start < size && regex.count < 64 {
        let mut end = start
        while end < size && pattern[end] != 124 {
            end = end + 1
        }
        if start < end {
            let mut n = 0
            let mut pos = start
            while pos < end && n < 64 {
                let token = regex.count * 64 + n
                let byte = pattern[pos]
                pos = pos + 1
                if byte == 91 {
                    while pos < end && pattern[pos] != 93 {
                        libx_regex_add(regex.table, token, pattern[pos] & 255)
                        pos = pos + 1
                    }
                    if pos < end { pos = pos + 1 }
                } else {
                    libx_regex_add(regex.table, token, byte & 255)
                }
                n = n + 1
            }
            regex.lengths[regex.count] = n
            regex.count = regex.count + 1
        }
        start = end + 1
    }
    return regex
}

function libx_regex_free(regex: LibxRegex) -> unit {
    let lengths = regex.lengths as *()
    let table = regex.table as *()
    free((lengths as LibxArray).data)
    free(lengths)
    free((table as LibxArray).data)
    free(table)
    free(regex as *())
}

function libx_regex_matches(regex: LibxRegex, alternative: integer, text: string, pos: integer, size: integer) -> boolean {
    let n = regex.lengths[alternative]
    if n > size - pos { return false }
    let token = alternative * 64
    for i in 0..n {
        if !libx_regex_contains(regex.table, token + i, text[pos + i] & 255) {
            return false
        }
    }
    return true
}

export function regex_match_count(text: string, pattern: string) -> integer {
    let regex = libx_regex_compile(pattern)
    let size = x_string_length(text)
    let mut count = 0
    for alternative in 0..regex.count {
        let n = regex.lengths[alternative]
        let mut pos = 0
        while pos <= size - n {
            if libx_regex_matches(regex, alternative, text, pos, size) {
                count = count + 1
                pos = pos + n
            } else {
                pos = pos + 1
            }
        }
    }
    libx_regex_free(regex)
    return count
}

export function regex_replace_all(text: string, pattern: string, replacement: string) -> string {
    let regex = libx_regex_compile(pattern)
    let size = x_string_length(text)
    let replacement_size = x_string_length(replacement)
    let mut capacity = size + 17
    let mut buffer = malloc(capacity)
    let mut written = 0
    let mut pos = 0
    while pos < size {
        let mut source = libx_offset(text as *(), pos)
        let mut length = 1
        let mut consumed = 1
        for alternative in 0..regex.count {
            if libx_regex_matches(regex, alternative, text, pos, size) {
                source = replacement as *()
                length = replacement_size
                consumed = regex.lengths[alternative]
                break
            }
        }
        if written + length >= capacity {
            while written + length >= capacity { capacity = capacity * 2 }
            buffer = realloc(buffer, capacity)
        }
        if length > 0 {
            memcpy(libx_offset(buffer, written), source, length)
        }
        written = written + length
        pos = pos + consumed
    }
    libx_write_byte(buffer, written, 0)
    libx_regex_free(regex)
    return buffer as string
}
