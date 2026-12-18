/**************************************************************************/
/*  wild_generation.h                                                     */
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

#ifndef WILD_GENERATION_H
#define WILD_GENERATION_H

// The low byte holds a one-based project type. Each rule rolls once before
// choosing a row. Keep its result local to this group, never on the lead.
enum {
	WILD_TYPE_MASK = 255,
	WILD_HIGH = 1 << 8,
	WILD_DETER = 1 << 9,
	WILD_SYNC = 1 << 10,
	WILD_ITEMS = 1 << 11,
	WILD_CHARM = 1 << 12
};
typedef struct {
	int traits, levels[5], hidden_index;
} WildPlan;
static int wild_traits(void) {
	return ability_event(0, AE_WILD, NULL, 0, false, 0);
}
// One shared ticket for the two cumulative boundaries. DllField.cro
// 0xe5c70 checks equal slots first. The third slot has zero weight.
static int wild_item(const Species *s, int traits) {
	if (s->wild[0] == s->wild[1]) {
		return s->wild[0];
	}
	int ticket = roll(100);
	bool improved = traits & WILD_ITEMS;
	if (ticket < (improved ? 60 : 50)) {
		return s->wild[0];
	}
	return ticket < (improved ? 80 : 55) ? s->wild[1] : 0;
}
static int wild_gender(int id, int traits) {
	int ratio = evolution_sets[id].gender;
	if (ratio == 255) {
		return 2;
	}
	if ((traits & WILD_CHARM) && ratio > 0 && ratio < 254 && journey.partners[0].gender != 2) {
		return !journey.partners[0].gender;
	}
	return ratio == 254 || roll(252) < ratio;
}
static void wild_member(Partner *p, const WildPlan *plan, int index, int *held, int *gender) {
	int traits = plan ? plan->traits : 0;
	const Species *s = species + p->id;
	if (traits & WILD_SYNC) {
		p->nature = lead.nature;
	}
	if (plan && plan->hidden_index == index && s->abilities[2] >= 0) {
		p->slot = 2;
	}
	*held = wild_item(s, traits);
	*gender = wild_gender(p->id, traits);
}
#endif // WILD_GENERATION_H
