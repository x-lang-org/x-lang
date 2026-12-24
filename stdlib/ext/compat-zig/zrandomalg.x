// X standard library: remaining std.Random ziggurat/IoSource helpers (module zrandomalg)

module zrandomalg

import random
import math
import bytes

constant ZRANDOMALG_NORM_R = 3.6541528853610088
constant ZRANDOMALG_EXP_R = 7.69711747013104972

record ZigRandomIoSource {
    seed: integer,
}

function zrandomalg_io_source_init(seed: integer) -> ZigRandomIoSource {
    return ZigRandomIoSource(seed: seed)
}
function zrandomalg_io_source_interface(source: ZigRandomIoSource) -> ZigRandomIoSource {
    return source
}
function zrandomalg_io_source_fill(mutable source: ZigRandomIoSource, buffer: Bytes) -> Bytes {
    let mutable r = random.from_seed(source.seed)
    let count = bytes.length(buffer)
    let mutable i = 0
    while i < count {
        let value = random.next_u32(r)
        bytes.set(buffer, i, value & 255)
        i = i + 1
    }
    source.seed = r.state
    return buffer
}

function zrandomalg_norm_zero_case(mutable r: Random, u: float) -> float {
    let mutable mut_x = 1.0
    let mutable mut_y = 0.0
    let mutable mut_go = true
    while mut_go and (-2.0 * mut_y < mut_x * mut_x) {
        mut_x = math.log(random.next_float(r)) / ZRANDOMALG_NORM_R
        mut_y = math.log(random.next_float(r))
        if not (-2.0 * mut_y < mut_x * mut_x) then { mut_go = false }
    }
    if u < 0.0 then { return mut_x - ZRANDOMALG_NORM_R }
    return ZRANDOMALG_NORM_R - mut_x
}

function zrandomalg_exp_zero_case(mutable r: Random, u: float) -> float {
    return ZRANDOMALG_EXP_R - math.log(random.next_float(r))
}
