/**************************************************************************/
/*  regional_forms_test.cpp                                               */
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

#include <cassert>
#include <cstdint>

#define MAX_SPECIES 1200
#include "../regional_forms.h"

static void check_page_unlocks() {
	static PermanentForm entries[MAX_SPECIES];
	for (int i = 0; i < MAX_SPECIES; ++i) {
		entries[i] = { i, 0, i, 0, 1, 1, "" };
	}
	entries[1199] = { 0, 27, 1199, 0, 1, 1, "Mountain" };
	entries[900] = { 0, 2, 900, 0, 1, 1, "Coastal" };
	assert(valid_forms(entries, MAX_SPECIES, 0));
	bool seen[MAX_SPECIES] = {};
	seen[0] = true;
	auto known = [&](int id) { return seen[id]; };
	auto pages = [](int id) { return id == 0 ? 2 : 1; };
	int id = 0, page = 0;
	auto spread = [&]() { return visible_pages(entries, MAX_SPECIES, id, page, known, pages); };
	auto next = [&]() { turn_dex_page(entries, MAX_SPECIES, id, page, pages(id), known); };
	assert(spread().count == 2);
	next();
	assert(page == 1 && spread().page == 2);
	next();
	assert(page == 0 && id == 0);
	seen[1199] = true;
	assert(spread().count == 3 && family_count(entries, MAX_SPECIES, known) == 1);
	next();
	next();
	assert(id == 1199 && page == 0 && spread().page == 3);
	next();
	assert(id == 0 && page == 0);
	seen[900] = true;
	next();
	next();
	assert(id == 900 && spread().page == 3 && spread().count == 4);
	next();
	assert(id == 1199 && spread().page == 4);
	seen[0] = seen[900] = false;
	next();
	assert(id == 1199 && spread().page == 1 && spread().count == 1);
	seen[1198] = true;
	assert(family_count(entries, MAX_SPECIES, known) == 2);
	assert(browse_form(entries, MAX_SPECIES, id, 1, false, known) == 1198);
	assert(entry_pages("") == 1);
	char line[232];
	for (int i = 0; i < 231; ++i) {
		line[i] = 'a';
	}
	line[231] = 0;
	assert(entry_pages(line) == 2);
	line[230] = 0;
	assert(entry_pages(line) == 1);
}

int main() {
	check_page_unlocks();
	PermanentForm rows[] = {
		{ 2, 2, 0, 0, 5, 5, "Island" },
		{ 1, 0, 1, 0, 5, 5, "" },
		{ 2, 0, 2, 0, 5, 5, "" },
		{ 2, 1, 3, 4, 5, 5, "Mountain" },
		{ 4, 0, 4, 0, 13, 13, "" },
		{ 5, 0, 5, 0, 15, 15, "" },
	};
	assert(valid_forms(rows, 6, 4));
	assert(!valid_forms(rows, 6, 3));
	rows[0].index = 1;
	assert(!valid_forms(rows, 6, 4));
	rows[0].index = 2;
	rows[2].base = 0;
	assert(!valid_forms(rows, 6, 4));
	rows[2].base = 2;
	auto seen = [](int id) { return id != 2 && id < 4; };
	auto all = [](int) { return true; };
	assert(family_count(rows, 6, seen) == 2);
	assert(family_count(rows, 6, all) == 4);
	assert(browse_form(rows, 6, 1, 1, false, seen) == 3);
	assert(browse_form(rows, 6, 1, 1, false, all) == 2);
	assert(browse_form(rows, 6, 3, 1, true, seen) == 0);
	assert(browse_form(rows, 6, 0, -1, true, all) == 3);
	assert(browse_form(rows, 6, 0, 1, true, all) == 2);
	assert(browse_form(rows, 6, 1, 1, true, all) == 1);
	assert(inherited_form(rows, 3, 1, 1, 0, 4, 0) == 3);
	assert(inherited_form(rows, 3, 1, 1, 0, 0, 4) == 2);
	assert(inherited_form(rows, 4, 3, 2, 0, 0, 4) == 3);
	assert(inherited_form(rows, 3, 4, 2, 2, 0, 0) == 2);
	assert(inherited_form(rows, 4, 4, 2, 2, 0, 0) == -1);
	assert(inherited_form(rows, 5, 4, 1, 2, 0, 0) == -1);
	assert(inherited_form(rows, 1, 2, 1, 1, 0, 0) == -1);
	rows[1].group1 = rows[1].group2 = 3;
	assert(inherited_form(rows, 1, 2, 1, 0, 0, 0) == -1);
}
