import bytes
import image
import testing

function main() {
    let bounds = image.rect(0, 0, 2, 2)
    testing.equal(image.rect_dx(bounds), 2)
    testing.equal(image.rect_dy(bounds), 2)
    testing.equal(image.rect_empty(image.rect_zero()), true)
    let intersect = image.rect_intersect(image.rect(0, 0, 4, 4), image.rect(2, 2, 6, 6))
    testing.equal(image.rect_dx(intersect), 2)
    testing.equal(image.rect_eq(intersect, image.rect(2, 2, 4, 4)), true)
    let p = image.pt(1, 1)
    testing.equal(image.point_in(p, bounds), true)
    testing.equal(image.point_in(p, intersect), false)
    testing.equal(image.point_eq(image.point_add(p, image.pt(1, 1)), image.pt(2, 2)), true)
    testing.equal(image.point_string(p), "(1,1)")
    let img = image.new_rgba(bounds)
    image.rgba_set(img, 0, 0, image.rgba_color(255, 0, 0, 255))
    image.rgba_set_rgba(img, 1, 1, 0, 128, 255, 128)
    let c = image.rgba_at(img, 0, 0)
    testing.equal(c.r, 255)
    testing.equal(c.g, 0)
    testing.equal(c.a, 255)
    testing.equal(image.rgba_at(img, 1, 1).g, 128)
    testing.equal(image.rgba_at(img, 5, 5).a, 0)
    testing.equal(image.rgba_opaque(img), false)
    let encoded = image.png_encode_rgba(img)
    let mutable png = bytes.new()
    when encoded is {
        Result.ok(value: raw) => { png = raw }
        Result.error(problem: e) => { testing.fail("encode failed: " + e.message) }
    }
    testing.equal(_runtime_bytes_get(png, 0), 137)
    testing.equal(_runtime_bytes_get(png, 1), 80)
    let decoded = image.png_decode(png)
    when decoded is {
        Result.ok(value: back) => {
            testing.equal(image.rect_dx(back.rect), 2)
            testing.equal(image.rect_dy(back.rect), 2)
            testing.equal(image.rgba_at(back, 0, 0).r, 255)
            testing.equal(image.rgba_at(back, 1, 1).b, 255)
            testing.equal(image.rgba_at(back, 1, 1).a, 128)
        }
        Result.error(problem: e) => { testing.fail("decode failed: " + e.message) }
    }
    let bad = image.png_decode(bytes.from_string("not a png"))
    when bad is {
        Result.ok(value: back) => { testing.fail("expected decode failure") }
        Result.error(problem: e) => { testing.equal(e.message, "png: not a PNG file") }
    }
    write_string("image_test ok\n")
}
