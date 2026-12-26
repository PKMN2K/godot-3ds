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

#define MAX_SPECIES 512
#include "../regional_forms.h"

int main() {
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
