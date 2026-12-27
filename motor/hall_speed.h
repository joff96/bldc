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

#ifndef HALL_SPEED_H_
#define HALL_SPEED_H_

#include <stdint.h>
#include <stdbool.h>

/*
 * Speed from Hall sensor steps, using the real size of each of the six steps
 * instead of assuming 60 degrees. The sizes start from the Hall table and are
 * refined while the motor turns steadily.
 *
 * This only measures. Nothing here is used by the motor control.
 */

#define HALL_SPEED_HIST			8
// 2: speed is always measured over at least half an electrical turn
// 3: one missed step no longer restarts the measurement. No learning while braking
#define HALL_SPEED_VERSION		3

typedef struct {
	// Order of the Hall states around the electrical turn
	uint8_t table[8];
	int8_t sector_of_hall[8];
	bool table_ok;

	// Learned step sizes
	float width[6];				// [rad], always sums to one turn
	uint16_t learned[6];		// Number of samples in each width
	float scatter;				// [rad], average difference from the learned width
	bool ready;

	// Step timing
	int sector;					// Sector now, -1 = unknown
	int pending;				// New sector that has not lasted long enough yet
	int pending_cnt;
	int dir;					// Direction of the last edge, 0 = unknown
	float t_now;				// [s] since the last edge
	float t_hist[HALL_SPEED_HIST];	// [s] Complete steps, newest first
	uint8_t sec_hist[HALL_SPEED_HIST];
	int hist_len;				// Consecutive complete steps in the same direction
	int no_learn;				// Steps left to ignore for learning after a missed one
	uint32_t skips;				// Steps that jumped over a sector

	// Output
	float speed;				// [rad/s] electrical, signed
} hall_speed_state;

void hall_speed_reset(hall_speed_state *s);
void hall_speed_update(hall_speed_state *s, int hall_val, const uint8_t *hall_table, float dt, bool can_learn);

#endif /* HALL_SPEED_H_ */
