// Shared arithmetic encoder/decoder for the LangArena Compress::Arith*
// tasks (port of compress.c from LangArena's C reference, MIT).  The
// 32-bit range coder, pending-bit handling and final flush match the
// reference exactly, so the encoded size is identical.
import helper

let ar_data = array_filled_int(100010, 0)
let ar_dec = array_filled_int(100010, 0)
let ar_out = array_filled_int(60000, 0)
let ar_freq = array_filled_int(256, 0)
let ar_lowt = array_filled_int(256, 0)
let ar_hight = array_filled_int(256, 0)
let mutable ar_total = 0
let mutable ar_cur = 0
let mutable ar_bpos = 0
let mutable ar_outn = 0
let mutable ar_bits = 0
let mutable ar_bytes_size = 0
let mutable ar_bits_written = 0
let mutable ar_in_pos = 0
let mutable ar_in_bpos = 0
let mutable ar_in_cur = 0

function ar_generate(n: integer) -> unit {
    let pattern = "ABRACADABRA"
    let mutable i = 0
    while i < n {
        ar_data[i] = pattern[i % 11]
        i = i + 1
    }
    return
}

function ar_count_freq(n: integer) -> unit {
    let mutable i = 0
    while i < 256 {
        ar_freq[i] = 0
        i = i + 1
    }
    i = 0
    while i < n {
        ar_freq[ar_data[i]] = ar_freq[ar_data[i]] + 1
        i = i + 1
    }
    return
}

function ar_wbit(bit: integer) -> unit {
    ar_cur = ar_cur | ((bit & 1) << (7 - ar_bpos))
    ar_bpos = ar_bpos + 1
    ar_bits = ar_bits + 1
    if ar_bpos == 8 {
        ar_out[ar_outn] = ar_cur
        ar_outn = ar_outn + 1
        ar_cur = 0
        ar_bpos = 0
    }
    return
}

function ar_encode(n: integer) -> integer {
    ar_total = n
    let mutable cum = 0
    let mutable i = 0
    while i < 256 {
        ar_lowt[i] = cum
        cum = cum + ar_freq[i]
        ar_hight[i] = cum
        i = i + 1
    }
    let mutable low = 0
    let mutable high = 4294967295
    let mutable pending = 0
    ar_cur = 0
    ar_bpos = 0
    ar_outn = 0
    ar_bits = 0
    i = 0
    while i < n {
        let idx = ar_data[i]
        let range = high - low + 1
        high = low + (range * ar_hight[idx]) / ar_total - 1
        low = low + (range * ar_lowt[idx]) / ar_total
        while true {
            if high < 2147483648 {
                ar_wbit(0)
                let mutable p = 0
                while p < pending {
                    ar_wbit(1)
                    p = p + 1
                }
                pending = 0
            } else if low >= 2147483648 {
                ar_wbit(1)
                let mutable p = 0
                while p < pending {
                    ar_wbit(0)
                    p = p + 1
                }
                pending = 0
                low = low - 2147483648
                high = high - 2147483648
            } else if low >= 1073741824 && high < 3221225472 {
                pending = pending + 1
                low = low - 1073741824
                high = high - 1073741824
            } else {
                break
            }
            low = low << 1
            high = ((high << 1) | 1) & 4294967295
        }
        i = i + 1
    }
    pending = pending + 1
    if low < 1073741824 {
        ar_wbit(0)
        let mutable p = 0
        while p < pending {
            ar_wbit(1)
            p = p + 1
        }
    } else {
        ar_wbit(1)
        let mutable p = 0
        while p < pending {
            ar_wbit(0)
            p = p + 1
        }
    }
    if ar_bpos > 0 {
        ar_out[ar_outn] = ar_cur
        ar_outn = ar_outn + 1
        ar_cur = 0
        ar_bpos = 0
    }
    ar_bytes_size = ar_outn
    ar_bits_written = ar_bits
    return ar_outn
}

function ar_rbit() -> integer {
    if ar_in_bpos == 8 {
        ar_in_pos = ar_in_pos + 1
        ar_in_bpos = 0
        if ar_in_pos < ar_bytes_size {
            ar_in_cur = ar_out[ar_in_pos]
        } else {
            ar_in_cur = 0
        }
    }
    let bit = (ar_in_cur >> (7 - ar_in_bpos)) & 1
    ar_in_bpos = ar_in_bpos + 1
    return bit
}

function ar_decode() -> integer {
    let total = ar_total
    let mutable cum = 0
    let mutable i = 0
    while i < 256 {
        ar_lowt[i] = cum
        cum = cum + ar_freq[i]
        ar_hight[i] = cum
        i = i + 1
    }
    ar_in_pos = 0
    ar_in_bpos = 0
    ar_in_cur = 0
    if ar_bytes_size > 0 { ar_in_cur = ar_out[0] }
    let mutable value = 0
    i = 0
    while i < 32 {
        value = (value << 1) | ar_rbit()
        i = i + 1
    }
    let mutable low = 0
    let mutable high = 4294967295
    i = 0
    while i < total {
        let range = high - low + 1
        let scaled = ((value - low + 1) * total - 1) / range
        let mutable left = 0
        let mutable right = 256
        while left < right {
            let mid = (left + right) / 2
            if ar_hight[mid] <= scaled {
                left = mid + 1
            } else {
                right = mid
            }
        }
        let symbol = left
        ar_dec[i] = symbol
        high = low + (range * ar_hight[symbol]) / total - 1
        low = low + (range * ar_lowt[symbol]) / total
        while true {
            if high < 2147483648 {
            } else if low >= 2147483648 {
                value = value - 2147483648
                low = low - 2147483648
                high = high - 2147483648
            } else if low >= 1073741824 && high < 3221225472 {
                value = value - 1073741824
                low = low - 1073741824
                high = high - 1073741824
            } else {
                break
            }
            low = low << 1
            high = ((high << 1) | 1) & 4294967295
            value = (value << 1) | ar_rbit()
        }
        i = i + 1
    }
    return total
}
