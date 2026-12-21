/**************************************************************************/
/*  ride_pager.h                                                          */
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

#ifndef RIDE_PAGER_H
#define RIDE_PAGER_H

// Order is part of both the field stream and the save format.
enum Ride { ON_FOOT,
	TAUROS,
	STOUTLAND,
	LAPRAS,
	CHARIZARD,
	MUDSDALE,
	SHARPEDO,
	MACHAMP,
	RIDE_COUNT };
static const char *const ride_names[] = { "On foot", "Tauros Charge", "Stoutland Search", "Lapras Paddle", "Charizard Glide", "Mudsdale Gallop", "Sharpedo Jet", "Machamp Shove" };
static const char *const ride_help[] = { "Return to walking", "Hold B to smash rocks", "Hold B to sniff out hidden items", "Cross water and fish at ripples", "Fly to a visited landing site", "Cross rough ground", "Hold B to smash water rocks", "Hold B and move to shove boulders" };
struct RideProfile {
	int gate, art, seat, size;
	bool paired;
	int forward, lift;
};
struct Pager {
	int active, keys[4], choice;
	bool assign, action;
};
static RideProfile rides[RIDE_COUNT];
static Pager pager;
static bool water_ride(int id) {
	return id == LAPRAS || id == SHARPEDO;
}
static bool riding() {
	return ultra_rules && pager.active != ON_FOOT;
}
static int field_player() {
	if (riding()) {
		int suit = ride_wear[water_ride(pager.active)];
		if (suit) {
			return suit;
		}
	}
	return player;
}
static bool has_ride(int id, const Progress &progress = game) {
	if (!ultra_rules || id <= ON_FOOT || id >= RIDE_COUNT) {
		return false;
	}
	int code = rides[id].gate;
	if (code >= 256) {
		return code - 256 < num_trainers && progress.won[code - 256];
	}
	return code == -1 || (code > 0 && code <= num_items && progress.stock[code - 1]);
}
static bool can_launch() {
	return has_ride(LAPRAS) || has_ride(SHARPEDO);
}
static int ride_rate(int base) {
	// Scale the final rate, without also applying the old Surf modifier.
	static const int percent[] = { 100, 50, 55, 20, 100, 65, 15, 100 };
	return base * percent[pager.active] / 100;
}
static float ride_speed() {
	static const float speed[] = { 0, 5.8f, 4.8f, 4.2f, 0, 5.1f, 6.5f, 3.9f };
	if (pager.action) {
		switch (pager.active) {
			case TAUROS:
				return 9.f;
			case SHARPEDO:
				return 9.f;
			case STOUTLAND:
				return 2.8f;
			case MACHAMP:
				return 2.4f;
		}
	}
	return speed[pager.active];
}
// Bit 15 marks a Gen 7 save. Bits 0..8 and 16..21 hold five 3-bit IDs.
// This leaves direction, light, shared EXP, repellent and checkpoint intact.
static unsigned pack_pager() {
	return 0x8000u | pager.active | (pager.keys[0] << 3) | (pager.keys[1] << 6) | (pager.keys[2] << 16) | (pager.keys[3] << 19);
}
static bool unpack_pager(Pager &result, unsigned bits, const Progress &p, const Cell *at) {
	bool marked = bits & 0x8000u;
	int id = marked ? bits & 7 : ON_FOOT;
	if (marked && (bits & 512u)) {
		return false;
	}
	if (id == CHARIZARD || (id && !has_ride(id, p))) {
		return false;
	}
	// Old Sun saves have no pager bits. On water, require a real unlock.
	if (!marked && at->reserved == 1) {
		id = has_ride(LAPRAS, p) ? LAPRAS : has_ride(SHARPEDO, p) ? SHARPEDO
																  : ON_FOOT;
	}
	if (water_ride(id) ? (!at->reserved || !(maps[p.map].flags & SURF_OK)) : (at->reserved == 1 || (id && !(maps[p.map].flags & BIKE_OK)))) {
		return false;
	}
	result.active = id;
	if (marked) {
		int used = 0;
		const int shift[] = { 3, 6, 16, 19 };
		for (int i = 0; i < 4; i++) {
			int key = (bits >> shift[i]) & 7;
			if (!key) {
				continue;
			}
			if (used & (1 << key)) {
				return false;
			}
			used |= 1 << key;
			if (has_ride(key, p)) {
				result.keys[i] = key;
			}
		}
	}
	return true;
}
static const uint32_t pager_keys[] = { KEY_DUP, KEY_DRIGHT, KEY_DDOWN, KEY_DLEFT };
static const char *const pager_directions[] = { "Up", "Right", "Down", "Left" };
static const uint32_t pager_pad = KEY_DUP | KEY_DRIGHT | KEY_DDOWN | KEY_DLEFT;
static void open_pager(int select = 0);
static void use_ride(int id);
#endif // RIDE_PAGER_H
