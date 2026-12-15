module explicit

import testshared.implicit

export function e() -> integer {
    return implicit::i()
}
