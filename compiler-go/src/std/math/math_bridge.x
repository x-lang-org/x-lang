module std.math

function arch_max(x: float, y: float) -> float {
    return GoMax(x, y)
}

function arch_min(x: float, y: float) -> float {
    return GoMin(x, y)
}

function arch_exp(x: float) -> float {
    return GoExp(x)
}

function arch_floor(x: float) -> float {
    return GoFloor(x)
}

function arch_ceil(x: float) -> float {
    return GoCeil(x)
}

function arch_trunc(x: float) -> float {
    return GoTrunc(x)
}

@target(architecture is arm64 or architecture is loong64 or architecture is riscv64)
function arch_exp2(x: float) -> float {
    return GoExp2(x)
}

@target(architecture is 386 or architecture is amd64)
function arch_hypot(p: float, q: float) -> float {
    return GoHypot(p, q)
}

@target(architecture is amd64 or architecture is s390x)
function arch_log(x: float) -> float {
    return GoLog(x)
}
