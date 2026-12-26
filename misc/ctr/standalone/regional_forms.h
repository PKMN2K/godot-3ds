/**************************************************************************/
/*  regional_forms.h                                                      */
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

#ifndef REGIONAL_FORMS_H
#define REGIONAL_FORMS_H

// Indices here reference the compiled species array. Party/storage data
// continues to save the individual record, including after evolution.
struct PermanentForm {
	int base, index, child, item, group1, group2;
	const char *origin;

	bool group(int id) const { return group1 == id || group2 == id; }
};

static bool valid_forms(const PermanentForm *table, int count, int items) {
	for (int i = 0; i < count; i++) {
		const auto &f = table[i];
		if (f.base < 0 || f.base >= count || table[f.base].base != f.base ||
				f.index < 0 || f.index > 31 || (i == f.base) != (f.index == 0) ||
				!f.origin || (f.index != 0) != (*f.origin != 0) ||
				f.child < 0 || f.child >= count || f.item < 0 || f.item > items ||
				(f.item && !table[f.child].index) ||
				f.group1 < 1 || f.group1 > 15 || f.group2 < 1 || f.group2 > 15) {
			return false;
		}
		for (int j = 0; f.index && j < i; j++) {
			if (table[j].base == f.base && table[j].index == f.index) {
				return false;
			}
		}
	}
	return true;
}

// Ditto uses the other parent's rule. Otherwise the female supplies the
// species. The optional item is checked on that parent, never consumed.
static int inherited_form(const PermanentForm *table, int a, int b, int gender_a, int gender_b, int held_a, int held_b) {
	const auto &x = table[a];
	const auto &y = table[b];
	if (x.group(15) || y.group(15) || (x.group(13) && y.group(13))) {
		return -1;
	}
	bool first = y.group(13);
	if (!first && !x.group(13)) {
		if (gender_a + gender_b != 1 || (!x.group(y.group1) && !x.group(y.group2))) {
			return -1;
		}
		first = gender_a == 1;
	}
	const auto &parent = first ? x : y;
	return parent.item && parent.item != (first ? held_a : held_b) ? table[parent.child].base : parent.child;
}

// Count families once but keep per-form discovery and ownership private.
template <typename Known>
static int family_count(const PermanentForm *table, int count, Known known) {
	uint32_t flags[(MAX_SPECIES + 31) / 32] = {};
	int total = 0;
	for (int i = 0; i < count; i++) {
		if (!known(i)) {
			continue;
		}
		int base = table[i].base;
		uint32_t bit = 1u << (base % 32);
		if (!(flags[base / 32] & bit)) {
			flags[base / 32] |= bit;
			total++;
		}
	}
	return total;
}

template <typename Known>
static int browse_form(const PermanentForm *table, int count, int current, int dir, bool same, Known known) {
	int family = table[current].base;
	// Cycle by authored form number, including zero. For other families
	// prefer the base when seen, otherwise show their lowest known form.
	int best = current;
	int distance = same ? 32 : count;
	for (int i = 0; i < count; i++) {
		if ((table[i].base == family) != same || !known(i)) {
			continue;
		}
		int d = same ? ((table[i].index - table[current].index) * dir + 32) % 32
					 : ((table[i].base - family) * dir + count) % count;
		if (d && (d < distance || (d == distance && table[i].index < table[best].index))) {
			best = i;
			distance = d;
		}
	}
	return best;
}
// The ordinary A-button sequence is one continuous set of pages per
// species. Only discovered records contribute, including the base.
struct DexPages {
	int page = 0, count = 0;
};

template <typename Known, typename Pages>
static DexPages visible_pages(const PermanentForm *table, int count, int current, int page, Known known, Pages pages) {
	DexPages result{ page + 1, 0 };
	const auto &form = table[current];
	for (int i = 0; i < count; ++i) {
		if (table[i].base != form.base || !known(i)) {
			continue;
		}
		int n = pages(i);
		result.count += n;
		if (table[i].index < form.index) {
			result.page += n;
		}
	}
	return result;
}

template <typename Known>
static void turn_dex_page(const PermanentForm *table, int count, int &current, int &page, int pages, Known known) {
	if (++page >= pages) {
		page = 0;
		current = browse_form(table, count, current, 1, true, known);
	}
}

// Entries use the same wrapping for display and pagination.
static int dex_line(const char *&entry) {
	int n = 0;
	while (n < 46 && entry[n]) {
		n++;
	}
	if (entry[n]) {
		int split = n;
		while (split && entry[split] != ' ') {
			split--;
		}
		if (split) {
			n = split;
		}
	}
	entry += n;
	while (*entry == ' ') {
		++entry;
	}
	return n;
}

static int entry_pages(const char *entry) {
	int lines = 0;
	while (*entry) {
		dex_line(entry);
		lines++;
	}
	return lines ? (lines + 4) / 5 : 1;
}

#endif // REGIONAL_FORMS_H
