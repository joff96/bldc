// Tests for motor/hall_speed.c against a simulated Hall motor
#include "hall_speed.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

#define FS			15000.0
#define DT			(1.0 / FS)
#define TURN		(2.0 * M_PI)
#define ERPM(x)		((x) * 60.0 / TURN)
#define PP			23

// Hall table from the real motor: states in order 4, 6, 2, 3, 1, 5
static const uint8_t table[8] = {255, 163, 91, 126, 27, 197, 57, 255};
static const int state_order[6] = {4, 6, 2, 3, 1, 5};
static const int table_ang[6] = {27, 57, 91, 126, 163, 197};

static double edge_err[PP][6]; // [deg]
static double th;
static hall_speed_state s;
static int fails;
static double load_shift; // [deg] How far one sensor moves with the motor current

static bool can_learn = true;
static double rnd(void) { return 2.0 * rand() / RAND_MAX - 1.0; }

// Edge at the end of sector i of pole pair p, absolute electrical angle
static double edge(int p, int i) {
	double a = table_ang[i], b = i == 5 ? table_ang[0] + 200 : table_ang[i + 1];
	return p * TURN + (a + b) / 400.0 * TURN + (edge_err[p][i] + (i % 3 == 1 ? load_shift : 0.0)) * M_PI / 180.0;
}

static int hall(double ang) {
	double w = fmod(ang, PP * TURN);
	if (w < 0) w += PP * TURN;
	int p = (int)(w / TURN);
	for (int pp = p - 1;pp <= p + 1;pp++) {
		int q = (pp + PP) % PP;
		double x = w - (pp - q) * TURN;
		for (int i = 0;i < 6;i++) {
			double lo = i == 0 ? edge((q + PP - 1) % PP, 5) - (q == 0 ? PP * TURN : 0) : edge(q, i - 1);
			if (x >= lo && x < edge(q, i)) return state_order[i];
		}
	}
	return state_order[0];
}

static void setup(double stat, double magnet, unsigned seed) {
	srand(seed);
	double e[6];
	for (int i = 0;i < 6;i++) e[i] = stat * rnd();
	for (int p = 0;p < PP;p++) for (int i = 0;i < 6;i++) edge_err[p][i] = e[i] + magnet * rnd();
	hall_speed_reset(&s);
	th = 0.3;
}

static double tick(double erpm) {
	th += erpm / 60.0 * TURN * DT;
	hall_speed_update(&s, hall(th), table, DT, can_learn);
	return ERPM(s.speed);
}

static void ride(double sec, double e0, double e1) {
	for (int i = 0;i < sec * FS;i++) tick(e0 + (e1 - e0) * i / (sec * FS));
}

static double ripple(double erpm) { // worst deviation in %
	double worst = 0;
	ride(0.3, erpm, erpm);
	for (int i = 0;i < 1.5 * FS;i++) {
		double e = fabs(tick(erpm) / erpm - 1.0);
		if (e > worst) worst = e;
	}
	return worst * 100.0;
}

static void check(const char *name, int ok, double val) {
	printf("%-58s %8.2f  %s\n", name, val, ok ? "ok" : "FAIL");
	fails += !ok;
}

int main(void) {
	double v, before, after;

	setup(0, 0, 1);
	v = ripple(1800);
	check("perfect table: ripple at 1800 ERPM %", v < 3, v);

	setup(8, 0, 2);
	before = 0;
	for (int i = 0;i < 0.06 * FS;i++) { // Too short to learn anything
		v = fabs(tick(1800) / 1800 - 1.0) * 100;
		if (i > 0.02 * FS && v > before) before = v;
	}
	check("8 deg sensor error: ripple before learning %", before > 5, before);
	setup(8, 0, 2);
	ride(1, 0, 1800);
	int n = 0;
	while (!s.ready && n < 60 * FS) { tick(1800); n++; }
	check("  ready after, seconds at 1800 ERPM", s.ready && n / FS < 8, n / FS);
	after = ripple(1800);
	check("  ripple after learning %", after < 3, after);
	v = ripple(900);
	check("  ripple at 900 ERPM %", v < 3, v);
	v = ripple(3300);
	check("  ripple at 3300 ERPM %", v < 4, v);
	v = ripple(7000);
	check("  ripple at 7000 ERPM %", v < 6, v);
	v = ripple(-1800);
	check("  reverse ripple %", v < 3, v);
	check("  reverse sign", ERPM(s.speed) < -1700, ERPM(s.speed));

	double worst = 0;
	for (int k = 0;k < 200;k++) {
		setup(8, 2, 100 + k);
		ride(1, 0, 1800);
		ride(8, 1800, 1800);
		v = s.ready ? ripple(1800) : 999;
		if (v > worst) worst = v;
	}
	check("200 motors, 8 deg sensor + 2 deg magnet: worst ripple %", worst < 12, worst);

	// Learning only while speeding up and slowing down must not bias the sizes
	setup(8, 0, 3);
	for (int k = 0;k < 12;k++) { ride(3, 800, 3500); ride(3, 3500, 800); }
	check("learned during hard speed changes: ready", s.ready, s.learned[0]);
	v = ripple(1800);
	check("  ripple %", v < 3, v);

	// Wheel locks in 40 ms from 1800 ERPM
	setup(8, 2, 4);
	ride(1, 0, 1800);
	ride(8, 1800, 1800);
	n = 0;
	for (int i = 0;i < 0.3 * FS;i++) {
		double w = 1800 * (1.0 - i / (0.04 * FS));
		if (w < 0) w = 0;
		if (tick(w) > 1500) n = i;
	}
	check("lock-up: time to see a 17% drop, ms (true 6.7)", n / FS * 1000 < 22, n / FS * 1000);
	check("  speed 0.3 s after start of lock", fabs(ERPM(s.speed)) < 60, ERPM(s.speed));
	ride(0.3, 0, 0);
	check("  speed after standstill", s.speed == 0, ERPM(s.speed));

	// Sizes learned while driving, then one sensor moves when braking hard
	worst = 0;
	for (int m = 0;m < 50;m++) {
		load_shift = 0;
		setup(6, 4, 300 + m);
		ride(1, 0, 1800);
		ride(9, 1800, 2600);
		for (int i = 0;i < 4 * FS;i++) {
			double t = i * DT, e = 5300 - 1100 * t;
			load_shift = -7.0 * (t < 0.3 ? t / 0.3 : 1.0);
			v = (e - tick(e)) / e * 100;
			if (t > 0.02 && v > worst) worst = v;
		}
	}
	load_shift = 0;
	check("50 motors, sensor moves 7 deg in braking: worst dip %", worst < 7, worst);
	setup(8, 2, 4);
	ride(1, 0, 1800);
	ride(8, 1800, 1800);
	ride(0.7, 0, 0);

	// Rocking over one edge must not look like speed
	double mx = 0;
	for (int i = 0;i < 2 * FS;i++) {
		v = fabs(tick(300 * sin(i * DT * TURN * 5)));
		if (v > mx) mx = v;
	}
	check("rocking at standstill: highest ERPM", mx < 500, mx);

	// Broken wire: one Hall bit stuck
	setup(0, 0, 5);
	mx = 0;
	for (int i = 0;i < 3 * FS;i++) {
		th += 1800 / 60.0 * TURN * DT;
		hall_speed_update(&s, hall(th) & 6, table, DT, can_learn);
		if (!isfinite(s.speed)) mx = 1e9;
	}
	check("broken Hall wire: never ready", !s.ready && mx == 0, s.skips);

	// One missed step now and then must only dip until the next step comes
	double low_ms = 0;
	for (int m = 0;m < 50;m++) {
		load_shift = 0;
		int run = 0;
		setup(6, 4, 500 + m);
		ride(1, 0, 1800);
		ride(9, 1800, 2600);
		load_shift = -7.0;
		ride(0.2, 2600, 2600);
		int last = 0, hold = 0;
		for (int i = 0;i < 2 * FS;i++) {
			th += 2600 / 60.0 * TURN * DT;
			int h = hall(th);
			if (i % (int)(0.1 * FS) == 0) hold = 1;
			if (hold == 1 && h != last) hold = 2 + h;		// This state is never seen
			if (hold >= 2 && h != hold - 2 && h != last) hold = 0;
			if (hold < 2) last = h;
			hall_speed_update(&s, last, table, DT, can_learn);
			v = (2600 - ERPM(s.speed)) / 2600 * 100;
			run = i > 0.05 * FS && v > 15 ? run + 1 : 0;
			if (run / FS * 1000 > low_ms) low_ms = run / FS * 1000;
		}
	}
	load_shift = 0;
	check("50 motors, missed step every 0.1 s: longest dip over 15 %, ms", low_ms < 5, low_ms);

	// Step sizes stay as they are when learning is off
	setup(8, 0, 7);
	ride(1, 0, 1800);
	ride(8, 1800, 1800);
	float w0 = s.width[0], sc = s.scatter;
	can_learn = false;
	load_shift = -7.0;
	ride(4, 1800, 1500);
	load_shift = 0;
	can_learn = true;
	check("no learning while braking", s.width[0] == w0 && s.scatter == sc && s.ready, 0);

	// Bad table
	uint8_t bad[8] = {255, 255, 91, 126, 27, 197, 57, 255};
	hall_speed_reset(&s);
	for (int i = 0;i < FS;i++) { th += 0.01; hall_speed_update(&s, hall(th), bad, DT, can_learn); }
	check("incomplete Hall table: off", !s.table_ok && !s.ready && s.speed == 0, 0);

	// Single wrong readings
	setup(8, 2, 6);
	ride(1, 0, 1800);
	ride(8, 1800, 1800);
	mx = 0;
	double mn = 1e9;
	for (int i = 0;i < 20 * FS;i++) {
		th += 1800 / 60.0 * TURN * DT;
		hall_speed_update(&s, rand() % 100 == 0 ? rand() % 8 : hall(th), table, DT, can_learn);
		if (ERPM(s.speed) > mx) mx = ERPM(s.speed);
		if (ERPM(s.speed) < mn) mn = ERPM(s.speed);
	}
	check("1% bad readings at 1800: highest ERPM", mx < 2100, mx);
	check("  lowest ERPM", mn > 1500, mn);

	printf("%s\n", fails ? "FAILED" : "ALL OK");
	return fails != 0;
}
