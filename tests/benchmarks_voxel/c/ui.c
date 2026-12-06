/* ui.c — layout and draw-list generation for ~20k widgets of 6 kinds.
 *
 * Each widget has a kind, a flex weight and intrinsic sizes. The layout pass
 * stacks widgets in a vertical flow (kind-dependent spacing), the draw pass
 * emits quads into a flat vertex buffer, and a final pass folds vertex
 * positions and the widget count. Only + - * / enters the checksum.
 *
 * The reference engine dispatches per-widget geometry through a function
 * pointer table; this reference keeps the same *order* with a switch, which is
 * what the checksum sees.
 */
#include "voxel.h"

#include <stdlib.h>

enum { WIDGETS = 20000, VERTS = 6, FRAMES = 32 };

/* Widget kinds: their layout height factors. */
static const double HEIGHT[6] = { 18.0, 24.0, 32.0, 16.0, 48.0, 12.0 };

typedef struct {
    int kind;
    double flex;
    double width;
    double height;
    double x; /* laid-out top-left */
    double y;
} Widget;

typedef struct {
    Widget *widgets;
    double *verts; /* WIDGETS * VERTS * 2 (x, y) */
    double *base_flex;
} Ui;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Ui *u = state;
    u->widgets = xalloc((size_t)WIDGETS * sizeof(Widget));
    u->verts = xalloc((size_t)WIDGETS * VERTS * 2 * sizeof(double));
    u->base_flex = xalloc((size_t)WIDGETS * sizeof(double));
    for (int i = 0; i < WIDGETS; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x1a2b);
        u->widgets[i].kind = (int)((h & 0x7fffffffull) % 6);
        u->widgets[i].flex = 1.0 + (double)((h >> 8) & 7) * 0.25;
        u->base_flex[i] = u->widgets[i].flex;
        u->widgets[i].width = 64.0 + (double)((h >> 16) & 255) * 1.5;
        u->widgets[i].height = HEIGHT[u->widgets[i].kind];
    }
}

static uint64_t run(void *state) {
    Ui *u = state;
    /* Restore the baseline flex so repetitions are identical. */
    for (int i = 0; i < WIDGETS; i++) u->widgets[i].flex = u->base_flex[i];
    uint64_t h = 0;
    for (int frame = 0; frame < FRAMES; frame++) {
        /* Layout: vertical flow with a per-kind gap. */
        double cursor = 0.0;
        for (int i = 0; i < WIDGETS; i++) {
            Widget *w = &u->widgets[i];
            double gap = HEIGHT[w->kind] * 0.5;
            cursor += gap;
            w->x = (cursor * 0.25);
            w->y = cursor;
            cursor += w->height * w->flex;
            /* Rotate the flex slightly per frame so layout changes. */
            w->flex = w->flex + 0.001 * (double)((frame + i) & 3);
        }
        /* Draw: two triangles per widget, six vertices, in widget order. */
        for (int i = 0; i < WIDGETS; i++) {
            Widget *w = &u->widgets[i];
            double *v = &u->verts[(size_t)i * VERTS * 2];
            double x0 = w->x, y0 = w->y;
            double x1 = w->x + w->width * w->flex;
            double y1 = w->y + w->height;
            v[0] = x0; v[1] = y0;
            v[2] = x1; v[3] = y0;
            v[4] = x1; v[5] = y1;
            v[6] = x0; v[7] = y0;
            v[8] = x1; v[9] = y1;
            v[10] = x0; v[11] = y1;
            if ((i & 255) == 0) {
                h = hash_add(h, f64_bits(v[0]));
                h = hash_add(h, f64_bits(v[i % 8]));
            }
        }
        /* Fold the cursor after layout and a per-frame widget sample. */
        h = hash_add(h, f64_bits(cursor));
        h = hash_add(h, f64_bits(u->widgets[(frame * 617) % WIDGETS].x));
    }
    return hash_add(h, (uint64_t)WIDGETS);
}

static void teardown(void *state) {
    Ui *u = state;
    free(u->widgets);
    free(u->verts);
    free(u->base_flex);
}

const Case ui_case = { "ui", sizeof(Ui), setup, run, teardown };
