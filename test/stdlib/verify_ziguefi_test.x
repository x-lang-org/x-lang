import testing
import ziguefi

function main() {
    testing.equal(ziguefi.HII_PACKAGEHEADER_ANIMATIONS, 10)
    testing.equal(ziguefi.HII_PACKAGEHEADER_DEVICE_PATH, 8)
    testing.equal(ziguefi.HII_PACKAGEHEADER_END, 223)
    testing.equal(ziguefi.HII_PACKAGEHEADER_FONTS, 5)
    testing.equal(ziguefi.HII_PACKAGEHEADER_FORMS, 2)
    testing.equal(ziguefi.HII_PACKAGEHEADER_IMAGES, 6)
    testing.equal(ziguefi.HII_PACKAGEHEADER_KEYBOARD_LAYOUT, 9)
    testing.equal(ziguefi.HII_PACKAGEHEADER_SIMPLE_FONSTS, 7)
    testing.equal(ziguefi.HII_PACKAGEHEADER_STRINGS, 4)
    testing.equal(ziguefi.HII_PACKAGEHEADER_TYPE_ALL, 0)
    testing.equal(ziguefi.HII_PACKAGEHEADER_TYPE_GUID, 1)
    testing.equal(ziguefi.HII_PACKAGEHEADER_TYPE_SYSTEM_BEGIN, 224)
    testing.equal(ziguefi.HII_PACKAGEHEADER_TYPE_SYSTEM_END, 255)
    print("verify_ziguefi ok")
}
