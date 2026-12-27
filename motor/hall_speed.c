/*
	Corrected Hall sensor speed.

	This file is part of the VESC firmware.

	The VESC firmware is free software: you can redistribute it and/or modify
	it under the terms of the GNU General Public License as published by
	the Free Software Foundation, either version 3 of the License, or
	(at your option) any later version.

	The VESC firmware is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program.  If not, see <http://www.gnu.org/licenses/>.
	*/

#include "hall_speed.h"
#include <math.h>
#include <string.h>

#define TURN				(2.0f * (float)M_PI)
#define DEG(x)				((x) * (float)M_PI / 180.0f)

// A step size is an average of up to this many electrical turns
#define LEARN_MAX			230
// Ready when every step has been measured this many times
#define LEARN_READY			115
// Only learn between these speeds [rad/s electrical]
#define LEARN_SPEED_MIN		(700.0f / 60.0f * TURN)
#define LEARN_SPEED_MAX		(4500.0f / 60.0f * TURN)
// Only learn if the speed changed less than this in one electrical turn
#define LEARN_MAX_CHANGE	0.10f
// Step sizes outside this range are not believable
#define WIDTH_MIN			DEG(35.0f)
#define WIDTH_MAX			DEG(85.0f)
// Always measure at least half an electrical turn. The two edges of one sensor are half a turn
// apart, so an edge that moves with the motor current or a badly placed sensor cancels out.
#define SPAN_STEPS			3
// A single step may be this much longer than expected before it counts as slowing down
#define LATE_MARGIN			1.3f
// Average over enough steps to cover this time, as steps are timed in whole control cycles
#define SPAN_MIN			0.003f
// A new Hall state must last this many control cycles, so that single bad readings are ignored
#define DEBOUNCE			3
// No step for this long means standstill [s]
#define STOP_TIME			0.5f

static int wrap6(int i) {
	return ((i % 6) + 6) % 6;
}

static void load_table(hall_speed_state *s, const uint8_t *hall_table) {
	memcpy(s->table, hall_table, sizeof(s->table));
	memset(s->sector_of_hall, -1, sizeof(s->sector_of_hall));
	s->table_ok = false;
	s->ready = false;
	s->scatter = 0.0f;
	s->sector = -1;
	s->pending = -1;
	s->pending_cnt = 0;
	s->dir = 0;
	s->hist_len = 0;
	s->speed = 0.0f;
	memset(s->learned, 0, sizeof(s->learned));

	// Sort the valid states by angle
	int order[6];
	int cnt = 0;
	for (int i = 0;i < 8;i++) {
		if (hall_table[i] > 200) {
			continue;
		}

		if (cnt >= 6) {
			return;
		}

		int j = cnt++;
		while (j > 0 && hall_table[order[j - 1]] > hall_table[i]) {
			order[j] = order[j - 1];
			j--;
		}
		order[j] = i;
	}

	if (cnt != 6) {
		return;
	}

	// The table has the middle of each state. A step starts and ends half way to its neighbours.
	for (int i = 0;i < 6;i++) {
		int diff = (int)hall_table[order[wrap6(i + 1)]] - (int)hall_table[order[wrap6(i - 1)]];
		if (diff <= 0) {
			diff += 200;
		}

		s->width[i] = (float)diff / 400.0f * TURN;
		if (s->width[i] < WIDTH_MIN || s->width[i] > WIDTH_MAX) {
			return;
		}

		s->sector_of_hall[order[i]] = i;
	}

	s->table_ok = true;
}

void hall_speed_reset(hall_speed_state *s) {
	memset(s, 0, sizeof(*s));
	memset(s->table, 255, sizeof(s->table));
	s->sector = -1;
	s->pending = -1;
}

static void push_step(hall_speed_state *s, int sector, float time) {
	for (int i = HALL_SPEED_HIST - 1;i > 0;i--) {
		s->t_hist[i] = s->t_hist[i - 1];
		s->sec_hist[i] = s->sec_hist[i - 1];
	}
	s->t_hist[0] = time;
	s->sec_hist[0] = sector;
	if (s->hist_len < HALL_SPEED_HIST) {
		s->hist_len++;
	}
}

/*
 * Compare one step with the full electrical turn centered on it. The first and last of
 * the seven steps are the same sector, so half of each makes exactly one turn. As the
 * turn is centered, steady acceleration cancels out.
 */
static void learn(hall_speed_state *s) {
	if (s->hist_len < 7) {
		return;
	}

	const float *t = s->t_hist;
	float turn = 0.5f * (t[0] + t[6]) + t[1] + t[2] + t[3] + t[4] + t[5];
	float speed = TURN / turn;

	if (speed < LEARN_SPEED_MIN || speed > LEARN_SPEED_MAX) {
		return;
	}

	if (fabsf(t[0] - t[6]) > LEARN_MAX_CHANGE * 0.5f * (t[0] + t[6])) {
		return;
	}

	float width = t[3] / turn * TURN;
	if (width < WIDTH_MIN || width > WIDTH_MAX) {
		return;
	}

	int sec = s->sec_hist[3];
	float err = width - s->width[sec];

	if (s->learned[sec] < LEARN_MAX) {
		s->learned[sec]++;
	}

	s->width[sec] += err / (float)s->learned[sec];
	s->scatter += 0.005f * (fabsf(err) - s->scatter);

	// One turn is always one turn
	float sum = 0.0f;
	bool ready = true;
	for (int i = 0;i < 6;i++) {
		sum += s->width[i];
		ready = ready && s->learned[i] >= LEARN_READY;
	}
	for (int i = 0;i < 6;i++) {
		s->width[i] *= TURN / sum;
	}

	if (ready) {
		s->ready = true;
	}
}

/**
 * Run once every control cycle.
 *
 * @param hall_val
 * Hall sensor state, 0 to 7.
 *
 * @param hall_table
 * foc_hall_table from the motor configuration.
 *
 * @param dt
 * Time since the last call in seconds.
 *
 * @param can_learn
 * False keeps the step sizes as they are, for when the wheel may be sliding.
 */
void hall_speed_update(hall_speed_state *s, int hall_val, const uint8_t *hall_table, float dt, bool can_learn) {
	if (memcmp(s->table, hall_table, sizeof(s->table)) != 0) {
		load_table(s, hall_table);
	}

	if (!s->table_ok) {
		return;
	}

	if (s->t_now < 10.0f) {
		s->t_now += dt;
	}

	int sec = s->sector_of_hall[hall_val & 7];

	if (sec == s->sector || sec < 0) {
		s->pending = -1;
		s->pending_cnt = 0;
	} else if (sec != s->pending) {
		s->pending = sec;
		s->pending_cnt = 1;
	} else {
		s->pending_cnt++;
	}

	if (s->pending_cnt >= DEBOUNCE) {
		int step = s->sector < 0 ? 0 : wrap6(sec - s->sector);
		int dir = step == 1 ? 1 : (step == 5 ? -1 : 0);

		// One missed step in the direction it was already turning
		bool missed = s->hist_len > 0 && ((step == 2 && s->dir == 1) || (step == 4 && s->dir == -1));
		if (missed) {
			dir = s->dir;
		}

		if (dir == 0) {
			// First reading, or several sectors were missed. Keep the speed and start over.
			if (s->sector >= 0) {
				s->skips++;
			}
			s->hist_len = 0;
		} else if (s->dir == 0) {
			// First whole sector after a restart begins here
			s->hist_len = 0;
		} else if (dir != s->dir) {
			// Turned around. The last step was not a complete one.
			s->hist_len = 0;
			s->speed = 0.0f;
		} else {
			if (missed) {
				// The time covers two steps. Share it by their sizes, so the measurement goes on
				int mid = wrap6(s->sector + dir);
				float t_first = s->t_now * s->width[s->sector] / (s->width[s->sector] + s->width[mid]);
				push_step(s, s->sector, t_first);
				push_step(s, mid, s->t_now - t_first);
				s->no_learn = HALL_SPEED_HIST;
				s->skips++;
			} else {
				push_step(s, s->sector, s->t_now);
				if (s->no_learn > 0) {
					s->no_learn--;
				} else if (can_learn) {
					learn(s);
				}
			}

			float ang = 0.0f;
			float time = 0.0f;
			for (int i = 0;i < s->hist_len && i < 6;i++) {
				ang += s->width[s->sec_hist[i]];
				time += s->t_hist[i];
				if (i >= SPAN_STEPS - 1 && time >= SPAN_MIN) {
					break;
				}
			}
			s->speed = (float)dir * ang / time;
		}

		s->dir = dir;
		s->sector = sec;
		s->t_now = 0.0f;
		s->pending = -1;
		s->pending_cnt = 0;
	} else if (s->sector >= 0) {
		// The next edge is late, so the motor must be slower than the last step said
		if (s->t_now > STOP_TIME) {
			s->speed = 0.0f;
			s->hist_len = 0;
		} else if (s->speed != 0.0f) {
			// Half a turn ending with the step that is still running
			float ang = s->width[s->sector];
			float time = s->t_now;
			for (int i = 0;i < s->hist_len && i < SPAN_STEPS - 1;i++) {
				ang += s->width[s->sec_hist[i]];
				time += s->t_hist[i];
			}

			float limit = ang / time;
			float limit_step = LATE_MARGIN * s->width[s->sector] / s->t_now;
			if (limit_step < limit) {
				limit = limit_step;
			}

			if (fabsf(s->speed) > limit) {
				s->speed = s->speed > 0.0f ? limit : -limit;
			}
		}
	}
}
