import testing
import ziglinux
import zigc
import zigdwarf
import zigelf
import zigmacho
import zigemscripten
import zigwindows

function main() {
    testing.equal(ziglinux.AF_INET, 2)
    testing.equal(ziglinux.AF_UNIX, 1)
    testing.equal(ziglinux.F_GETFD, 1)
    testing.equal(ziglinux.F_GETLK, 5)
    testing.equal(ziglinux.F_GETOWN, 8)
    testing.equal(ziglinux.FD_CLOEXEC, 1)
    testing.equal(ziglinux.R_OK, 4)
    testing.equal(ziglinux.PATH_MAX, 4096)
    testing.equal(ziglinux.SO_REUSEADDR, 2)
    testing.equal(zigc.F_GETFD, 1)
    testing.equal(zigc.AF_INET, 2)
    testing.equal(zigelf.ELFCLASS64, 2)
    testing.equal(zigelf.STB_GLOBAL, 1)
    testing.equal(zigdwarf.TAG_SUBPROGRAM, 46)
    testing.equal(zigdwarf.OP_REG0, 80)
    testing.equal(zigmacho.MH_EXECUTE, 2)
    testing.equal(zigmacho.CPU_TYPE_X86_64, 16777223)
    testing.equal(zigemscripten.F_GETFD, 1)
    testing.equal(zigwindows.EXCEPTION_ACCESS_VIOLATION, 3221225477)
    testing.equal(zigwindows.MAX_PATH, 260)
    testing.equal(zigwindows.WS2_32_AF_INET, 2)
}
