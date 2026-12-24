import bytes
import draw
import errors
import image
import palette
import testing

function main() {
    let rect = image.rect(0, 0, 4, 4)
    // Palette record and palette presets
    let web = palette.web_safe()
    testing.equal(web.length(), 216)
    let plan9 = palette.plan9()
    testing.equal(plan9.length(), 15)
    let pal = image.color_palette(web)
    let black = image.color_palette_convert(pal, image.rgba_color(0, 0, 0, 255))
    testing.equal(black.r, 0)
    testing.equal(image.rect_string(rect), "image.Rectangle{{{{0, 0}}, {{4, 4}}}}")
    // Color model conversion
    let src = image.rgba_color(200, 100, 50, 128)
    let gray = image.model_convert(IMAGE_MODEL_GRAY, src)
    testing.equal(gray.r, gray.g)
    testing.equal(gray.b, gray.g)
    let alpha = image.model_convert(IMAGE_MODEL_ALPHA, src)
    testing.equal(alpha.r, 128)
    testing.equal(image.model_func_convert(image.model_func(function (c: ImageColor) -> ImageColor { return c }), src).r, 200)
    // NRGBA
    let nrgbaimg = image.nrgba_new(rect)
    image.nrgba_set(nrgbaimg, 1, 1, image.rgba_color(255, 0, 0, 128))
    let raw = image.nrgba_at_raw(nrgbaimg, 1, 1)
    testing.equal(raw.r, 128)
    testing.equal(raw.a, 128)
    let premul = image.nrgba_at(nrgbaimg, 1, 1)
    testing.equal(premul.r, 64)
    testing.equal(premul.a, 128)
    testing.is_false(image.nrgba_opaque(nrgbaimg))
    // RGBA64
    let rgba64 = image.rgba64_new(rect)
    image.rgba64_set_rgba64(rgba64, 2, 2, image.rgba64_color(65535, 0, 32768, 65535))
    let c64 = image.rgba64_image_at(rgba64, 2, 2)
    testing.equal(c64.r16, 65535)
    testing.equal(c64.g16, 0)
    testing.equal(c64.b16, 32768)
    // Alpha / Alpha16 / Gray / Gray16
    let alpha_img = image.alpha_new(rect)
    image.alpha_set_alpha(alpha_img, 0, 0, 100)
    testing.equal(image.alpha_at(alpha_img, 0, 0).a, 100)
    let a16 = image.alpha16_new(rect)
    image.alpha16_set_alpha16(a16, 0, 0, 40000)
    testing.equal(image.alpha16_at(a16, 0, 0).a, 40000)
    let gray_img = image.gray_new(rect)
    image.gray_set_gray(gray_img, 0, 0, 77)
    testing.equal(image.gray_at(gray_img, 0, 0).y, 77)
    let g16 = image.gray16_new(rect)
    image.gray16_set_gray16(g16, 0, 0, 50000)
    testing.equal(image.gray16_at(g16, 0, 0).y, 50000)
    // CMYK
    let cmyk_img = image.cmyk_new(rect)
    image.cmyk_set_cmyk(cmyk_img, 0, 0, image.rgb_to_cmyk(255, 0, 0))
    let cmyk = image.cmyk_at_raw(cmyk_img, 0, 0)
    testing.equal(cmyk.c, 0)
    testing.equal(cmyk.m, 255)
    testing.equal(cmyk.y, 255)
    testing.equal(cmyk.k, 0)
    let (cr, cg, cb) = image.cmyk_to_rgb(cmyk)
    testing.equal(cr, 255)
    // YCbCr
    let ycbcr_img = image.ycbcr_new(rect, IMAGE_YCBCR_SUBSAMPLE_420)
    testing.equal(image.ycbcr_subsample_ratio_string(IMAGE_YCBCR_SUBSAMPLE_420), "YCbCrSubsampleRatio420")
    testing.is_true(image.ycbcr_bounds(ycbcr_img).max_x == 4)
    let ycc = image.rgb_to_ycbcr(10, 200, 30)
    let (yr, yg, yb) = image.ycbcr_to_rgb(ycc.y, ycc.cb, ycc.cr)
    testing.is_true(yr < 60 and yg > 150 and yb < 80)
    // Paletted
    let paletted = image.paletted_new(rect, [image.palette_entry(image.rgba_color(255, 0, 0, 255)), image.palette_entry(image.rgba_color(0, 255, 0, 255))])
    image.paletted_set_color_index(paletted, 1, 1, 1)
    testing.equal(image.paletted_color_index_at(paletted, 1, 1), 1)
    testing.equal(image.paletted_at(paletted, 1, 1).g, 255)
    image.paletted_set(paletted, 2, 2, image.rgba_color(255, 0, 0, 255))
    testing.equal(image.paletted_at(paletted, 2, 2).r, 255)
    // NYCbCrA
    let nycbcra = image.nycbcra_new(rect)
    testing.equal(image.nycbcra_bounds(nycbcra).max_y, 4)
    // draw: draw over and src
    let dst = image.new_rgba(rect)
    let s2 = image.new_rgba(rect)
    image.rgba_set(s2, 0, 0, image.rgba_color(0, 0, 255, 255))
    draw.draw_all(dst, s2)
    testing.equal(image.rgba_at(dst, 0, 0).b, 255)
    draw.uniform(dst, rect, image.rgba_color(10, 20, 30, 255))
    testing.equal(image.rgba_at(dst, 3, 3).g, 20)
    let drawer = draw.drawer_default()
    let src2 = image.new_rgba(rect)
    image.rgba_set(src2, 1, 1, image.rgba_color(1, 2, 3, 255))
    draw.drawer_draw(drawer, dst, rect, src2, image.pt(0, 0))
    testing.equal(image.rgba_at(dst, 1, 1).b, 3)
    let quant = image.quantize_rgba(src2, 4)
    testing.is_true(quant.length() >= 1)
    // registry
    image.register("TEST", "TEST", function (data: Bytes) -> Result<ImageRGBA, Error> {
        return image.png_decode(data)
    }, function (data: Bytes) -> Result<ImageConfig, Error> {
        return image.png_decode_config(data)
    })
    testing.is_true(image.registered_formats().length() >= 1)
    let png_img = image.new_rgba(rect)
    image.rgba_set(png_img, 0, 0, image.rgba_color(9, 8, 7, 255))
    let enc = image.png_encoder_encode(image.png_encoder_new(IMAGE_PNG_NO_COMPRESSION), png_img)
    when enc is {
        Result.ok(value: png_data) => {
            let dec = image.decode_any(png_data)
            when dec is {
                Result.ok(value: back) => { testing.equal(image.rgba_at(back, 0, 0).r, 9) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let cfg = image.png_decode_config(png_data)
            when cfg is {
                Result.ok(value: c) => { testing.equal(c.width, 4); testing.equal(c.height, 4) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // PNG encoder pool
    let pool = image.png_pool_new()
    testing.equal(image.png_pool_get(pool).compression_level, -1)
    print("image_models ok")
}
