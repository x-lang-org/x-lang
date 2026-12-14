// asmcheck

// X 0.0.1 — test/codegen/smallintiface.x
module codegen

function booliface() -> any {
    return true
}

function smallint8iface() -> any {
    return (-3) as int8
}

function smalluint8iface() -> any {
    return 3 as uint8
}
