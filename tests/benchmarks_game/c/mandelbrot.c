/* Mandelbrot ASCII generator — C reference implementation.
 *
 * Same iteration count, coordinate mapping and output as mandelbrot.toml.
 */
#include <stdio.h>

#ifndef SIZE
#define SIZE 40
#endif

int main(void) {
    const int size = SIZE;
    const int max_iter = 50;
    const double div = (double)(size - 1);

    for (int y = 0; y < size; y++) {
        double ci = -1.25 + (double)y * 2.5 / div;
        for (int x = 0; x < size; x++) {
            double cr = -2.0 + (double)x * 2.5 / div;

            double zr = 0.0;
            double zi = 0.0;
            int is_in = 1;
            int iter = 0;
            while (iter < max_iter) {
                double zr_new = zr * zr - zi * zi + cr;
                double zi_new = 2.0 * zr * zi + ci;
                zr = zr_new;
                zi = zi_new;
                if (zr * zr + zi * zi > 4.0) {
                    is_in = 0;
                    iter = max_iter;
                } else {
                    iter++;
                }
            }
            putchar(is_in ? '*' : ' ');
        }
        putchar('\n');
    }
    return 0;
}
