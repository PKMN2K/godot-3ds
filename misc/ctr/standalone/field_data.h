/**************************************************************************/
/*  field_data.h                                                          */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/
/* Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md). */
/* Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.                  */
/*                                                                        */
/* Permission is hereby granted, free of charge, to any person obtaining  */
/* a copy of this software and associated documentation files (the        */
/* "Software"), to deal in the Software without restriction, including    */
/* without limitation the rights to use, copy, modify, merge, publish,    */
/* distribute, sublicense, and/or sell copies of the Software, and to     */
/* permit persons to whom the Software is furnished to do so, subject to  */
/* the following conditions:                                              */
/*                                                                        */
/* The above copyright notice and this permission notice shall be         */
/* included in all copies or substantial portions of the Software.        */
/*                                                                        */
/* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,        */
/* EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF     */
/* MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. */
/* IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY   */
/* CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,   */
/* TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE      */
/* SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.                 */
/**************************************************************************/

#ifndef FIELD_DATA_H
#define FIELD_DATA_H

// MTE9 wire indices also appear in field_rules.gd.
enum { GRASS,
	CAVE,
	SURF,
	FISH, // Old Rod, including existing "fish" rows
	GOOD_ROD,
	SUPER_ROD,
	SEAWEED,
	SMASH_ROCK,
	DEEP_SAND };
enum { MEDICINE,
	CAPSULE,
	HOLD,
	CURE,
	REVIVE,
	REPEL,
	ADRENALINE };
enum { STANDARD,
	GREAT,
	ULTRA,
	NET,
	DIVE,
	NEST,
	REPEAT,
	TIMER,
	QUICK,
	DUSK,
	MASTER,
	HEAL_BALL };
enum { UNHELD,
	LEFTOVERS,
	ORAN,
	SITRUS,
	LUM,
	BAND,
	GLASSES,
	SASH,
	CLEANSE_TAG,
	Z_CRYSTAL,
	MEMORY_DISC };
enum { REGULAR,
	SWIFT,
	HIGH_CRIT,
	MERCY,
	GUARD,
	RECOVER,
	BARRAGE,
	TOXIC,
	RAIN,
	SUN,
	SAND,
	HAIL };
// See ZoneData.encounter_word. Old 0..100 map words retain fixed odds.
enum { CURVE_COUNT = 5 };
static bool read_pacing(Map *m, uint32_t code) {
	if (code <= 100) {
		m->adaptive = false;
		m->chance = code;
		return true;
	}
	if (!(code & 128) || (code & 127) > 100 || code >> 17) {
		return false;
	}
	for (int i = 0; i < 3; ++i) {
		int value = (code >> (8 + 3 * i)) & 7;
		if (value >= CURVE_COUNT) {
			return false;
		}
		m->curves[i] = value;
	}
	m->horde_rate = code & 127;
	m->adaptive = true;
	return true;
}
static int habitat(const Map *map, int index) {
	int code = map->methods ? map->methods[index] : 0;
	return (code & 3) + (code >> 16);
}
static int encounter_guest(int code) {
	return ((code & 0xffff) >> 4) - 1;
}
static bool valid_habitat(const Map *m, int i, bool multi) {
	int code = m->methods ? m->methods[i] : 0;
	if (code < 0 || (code >> 16) > DEEP_SAND - FISH || (code >= 65536 && (code & 3) != FISH)) {
		return false;
	}
	code &= 0xffff;
	return multi ? code / 16 <= num_species && (code & 15) < 12 && (code < 16 || (code & 12)) : code <= FISH;
}
static bool item_valid(const Item *item) {
	int param = item->param;
	switch (item->effect) {
		case MEDICINE:
		case REPEL:
			return param >= 1 && param <= 999;
		case REVIVE:
			return param >= 1 && param <= 100;
		case CAPSULE:
			return param >= 0 && param <= HEAL_BALL;
		case HOLD:
			return param >= 0 && param <= MEMORY_DISC;
		case ADRENALINE:
			return param == 0;
		case CURE:
			return param >= 0 && param <= 5;
	}
	return false;
}

#endif // FIELD_DATA_H
