/* N-body simulation — C reference implementation.
 *
 * Same initial conditions, integration order and 9-digit formatting as
 * n-body.toml.
 */
#include <math.h>
#include <stdio.h>

#ifndef STEPS
#define STEPS 1000
#endif

typedef struct Body {
    double x, y, z;
    double vx, vy, vz;
    double mass;
} Body;

static double energy(const Body *bodies, int n) {
    double e = 0.0;
    for (int i = 0; i < n; i++) {
        const Body *b1 = &bodies[i];
        e = e + 0.5 * b1->mass *
                    (b1->vx * b1->vx + b1->vy * b1->vy + b1->vz * b1->vz);
        for (int j = i + 1; j < n; j++) {
            const Body *b2 = &bodies[j];
            double dx = b1->x - b2->x;
            double dy = b1->y - b2->y;
            double dz = b1->z - b2->z;
            double distance = sqrt(dx * dx + dy * dy + dz * dz);
            e = e - (b1->mass * b2->mass) / distance;
        }
    }
    return e;
}

static void advance(Body *bodies, int n, double dt) {
    for (int i = 0; i < n; i++) {
        Body *b1 = &bodies[i];
        for (int j = i + 1; j < n; j++) {
            Body *b2 = &bodies[j];
            double dx = b1->x - b2->x;
            double dy = b1->y - b2->y;
            double dz = b1->z - b2->z;
            double dist_sq = dx * dx + dy * dy + dz * dz;
            double distance = sqrt(dist_sq);
            double mag = dt / (dist_sq * distance);

            b1->vx = b1->vx - dx * b2->mass * mag;
            b1->vy = b1->vy - dy * b2->mass * mag;
            b1->vz = b1->vz - dz * b2->mass * mag;

            b2->vx = b2->vx + dx * b1->mass * mag;
            b2->vy = b2->vy + dy * b1->mass * mag;
            b2->vz = b2->vz + dz * b1->mass * mag;
        }
    }

    for (int k = 0; k < n; k++) {
        Body *b = &bodies[k];
        b->x = b->x + dt * b->vx;
        b->y = b->y + dt * b->vy;
        b->z = b->z + dt * b->vz;
    }
}

static void format_float_9(char *out, double x) {
    const char *sign = "";
    double v = x;
    if (v < 0.0) {
        sign = "-";
        v = -v;
    }
    v = v + 0.0000000005;
    long long ip = (long long)floor(v);
    double fp = v - (double)ip;
    char frac[10];
    double temp = fp;
    for (int i = 0; i < 9; i++) {
        temp = temp * 10.0;
        long long digit = (long long)floor(temp);
        frac[i] = (char)('0' + digit);
        temp = temp - (double)digit;
    }
    frac[9] = '\0';
    sprintf(out, "%s%lld.%s", sign, ip, frac);
}

int main(void) {
    const double pi = 3.141592653589793;
    const double solar_mass = 4.0 * pi * pi;
    const double days_per_year = 365.24;

    Body bodies[5];
    Body *sun = &bodies[0];
    Body *jupiter = &bodies[1];
    Body *saturn = &bodies[2];
    Body *uranus = &bodies[3];
    Body *neptune = &bodies[4];

    jupiter->x = 4.84143144246472090;
    jupiter->y = -1.16032004402742839;
    jupiter->z = -0.103622044471123109;
    jupiter->vx = 0.00166007664274403694 * days_per_year;
    jupiter->vy = 0.00769901118419740425 * days_per_year;
    jupiter->vz = -0.0000690460016972063023 * days_per_year;
    jupiter->mass = 0.000954791938424326609 * solar_mass;

    saturn->x = 8.34336671824457987;
    saturn->y = 4.12479856412430479;
    saturn->z = -0.403523417114321381;
    saturn->vx = -0.00276742510726862411 * days_per_year;
    saturn->vy = 0.00499852801234917238 * days_per_year;
    saturn->vz = 0.0000230417297573763929 * days_per_year;
    saturn->mass = 0.000285885980666130812 * solar_mass;

    uranus->x = 12.8943695621391310;
    uranus->y = -15.1111514016986312;
    uranus->z = -0.223307578892655734;
    uranus->vx = 0.00296460137564761618 * days_per_year;
    uranus->vy = 0.00237847173959480950 * days_per_year;
    uranus->vz = -0.0000296589568540237556 * days_per_year;
    uranus->mass = 0.0000436624404335156298 * solar_mass;

    neptune->x = 15.3796971141409417;
    neptune->y = -25.9193146099879641;
    neptune->z = 0.179258772950371181;
    neptune->vx = 0.00268067772490389322 * days_per_year;
    neptune->vy = 0.00162824170038242295 * days_per_year;
    neptune->vz = -0.0000951592254519715870 * days_per_year;
    neptune->mass = 0.0000515138902046611451 * solar_mass;

    sun->x = 0.0;
    sun->y = 0.0;
    sun->z = 0.0;
    sun->vx = 0.0;
    sun->vy = 0.0;
    sun->vz = 0.0;
    sun->mass = solar_mass;

    double px = 0.0, py = 0.0, pz = 0.0;
    for (int i = 0; i < 5; i++) {
        px = px + bodies[i].vx * bodies[i].mass;
        py = py + bodies[i].vy * bodies[i].mass;
        pz = pz + bodies[i].vz * bodies[i].mass;
    }
    sun->vx = -px / solar_mass;
    sun->vy = -py / solar_mass;
    sun->vz = -pz / solar_mass;

    char buf[64];
    format_float_9(buf, energy(bodies, 5));
    printf("%s\n", buf);

    for (long long i = 0; i < STEPS; i++)
        advance(bodies, 5, 0.01);

    format_float_9(buf, energy(bodies, 5));
    printf("%s\n", buf);
    return 0;
}
