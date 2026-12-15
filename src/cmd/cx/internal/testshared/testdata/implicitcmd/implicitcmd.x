module main

import testshared.explicit
import testshared.implicit

function main() {
    println(implicit::i() + explicit::e())
}
