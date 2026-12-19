/**************************************************************************/
/*  field_defaults.h                                                      */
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

#ifndef FIELD_DEFAULTS_H
#define FIELD_DEFAULTS_H

// Flags disable defaults. Older maps need no section to get standard behavior.
enum FieldOverride : unsigned {
	HM_GUARD = 1,
	SWITCH_STYLE = 2,
	BLACKOUT = 4,
	REPROMPT = 8,
	SCENT_FALLBACK = 16,
	AUTO_SEARCH = 32,
	MOBILE_TARGET = 64,
	SURFACE_RESCUE = 128
};
struct ZoneRules {
	enum : unsigned { DARK = 1,
		SET_BATTLE = 2,
		SAFE_LOSS = 4,
		SCRIPTED_ROCK = 8,
		PER_STEP = 16,
		FOSSILS = 32,
		QUIET_ROCK = 64,
		CUSTOM_DROPS = 128 };
	uint8_t flags, battle, item, spawn;
	int count;
	const int *drops;
};
struct FieldPolicy {
	unsigned overrides;
	int share, detector, mobile, badges[8];
	bool enabled(FieldOverride flag) const {
		return !(overrides & flag);
	}
};
static FieldPolicy policy;
static int rock_items[15];
static ZoneRules zone_rules[MAX_MAPS];
static int checkpoint, repel_item;
static bool illuminated, had_share;
static bool condition_met(int code) {
	if (code >= 256) {
		return code - 256 < num_trainers && game.won[code - 256];
	}
	return code == -1 || (code > 0 && code <= num_items && game.stock[code - 1]);
}
static bool switch_style() {
	return policy.enabled(SWITCH_STYLE) && !(zone_rules[game.map].flags & ZoneRules::SET_BATTLE);
}
static bool dark_cave() {
	return zone_rules[game.map].flags & ZoneRules::DARK;
}
static bool read_defaults() {
	for (int &slot : rock_items) {
		slot = -1;
	}
	policy = FieldPolicy{ 0, 0, -1, -1, {} };
	for (int i = 0; i < num_maps; ++i) {
		zone_rules[i] = ZoneRules{ 0, 30, 20, 50, 0, nullptr };
	}
	uint32_t tag;
	if (end_data - cursor < 4) {
		return true;
	}
	memcpy(&tag, cursor, 4);
	bool legacy = tag == 0x3241464d;
	if (!legacy && tag != 0x3341464d) {
		return true;
	}
	word();
	policy.overrides = bounded(0, 255);
	auto gate = []() {
		int code = bounded(-1, 255 + num_trainers);
		if (code > num_items && code < 256) {
			failures = 1;
		}
		return code;
	};
	policy.share = gate();
	policy.detector = gate();
	policy.mobile = gate();
	for (int &code : policy.badges) {
		code = gate();
	}
	if (!legacy) {
		for (int &slot : rock_items) {
			slot = bounded(-1, num_items - 1);
		}
	}
	int n = bounded(0, num_maps);
	while (n--) {
		auto &r = zone_rules[bounded(0, num_maps - 1)];
		r.flags = bounded(0, legacy ? 7 : 255);
		if (legacy) {
			r.flags |= ZoneRules::SCRIPTED_ROCK | ZoneRules::PER_STEP | ZoneRules::CUSTOM_DROPS;
		}
		r.battle = bounded(0, 100);
		r.item = bounded(0, 100);
		r.spawn = bounded(0, 100);
		r.count = bounded(0, 128);
		r.drops = static_cast<const int *>(take(sizeof(int) * r.count));
		if (!r.drops || failures) {
			return false;
		}
		for (int i = 0; i < r.count; ++i) {
			if (r.drops[i] < 0 || r.drops[i] >= num_items) {
				return false;
			}
		}
	}
	return !failures;
}
#endif // FIELD_DEFAULTS_H
