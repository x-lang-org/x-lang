module std.image.color_test

import std.image.color
import testing

export function test_color_models(t: &testing::T) {
    let c = color::RGBA { r: 255, g: 0, b: 0, a: 255 }
    let (r, g, b, a) = c.rgba()
    if r != 0xffff or g != 0 or b != 0 or a != 0xffff {
        t.Errorf("RGBA.rgba = (%x,%x,%x,%x)", r, g, b, a)
    }

    let converted = color::gray_model.convert(c)
    let (gr, gg, gb, _) = converted.rgba()
    if gr != gg or gg != gb or gr == 0 {
        t.Errorf("gray_model conversion failed: (%x,%x,%x)", gr, gg, gb)
    }

    let (y, cb, cr) = color::rgb_to_y_cb_cr(100, 150, 200)
    let (rr, rg, rb) = color::y_cb_cr_to_rgb(y, cb, cr)
    if rr < 95 or rr > 105 or rg < 145 or rg > 155 or rb < 195 or rb > 205 {
        t.Errorf("YCbCr roundtrip out of tolerance: (%d,%d,%d)", rr, rg, rb)
    }
}
