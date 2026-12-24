import testing
import zigcoff

function main() {
    testing.equal(zigcoff.IMAGE_NT_OPTIONAL_HDR32_MAGIC, 267)
    testing.equal(zigcoff.IMAGE_NT_OPTIONAL_HDR64_MAGIC, 523)
    testing.equal(zigcoff.IMAGE_NUMBEROF_DIRECTORY_ENTRIES, 16)
    testing.equal(zigcoff.PE_POINTER_OFFSET, 60)
    print("verify_zigcoff ok")
}
