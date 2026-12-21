/**************************************************************************/
/*  ultra_rules.cpp                                                       */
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

#include "../ultra_rules.h"

using namespace UltraRules;

static_assert(call_chance(9, 51, 100, false) == 9 && call_chance(9, 50, 100, false) == 27);
static_assert(call_chance(9, 20, 100, false) == 27 && call_chance(9, 19, 100, true) == 90);
static_assert(answer_chance(3, true, true, true, true) == 12960);
static_assert(answer_chance(3, false, false, false, false) == 1200);
static_assert(perfect_ivs(4) == 0 && perfect_ivs(5) == 1 && perfect_ivs(29) == 3 && perfect_ivs(30) == 4);
static_assert(shiny_rolls(10) == 1 && shiny_rolls(11) == 5 && shiny_rolls(21) == 9 && shiny_rolls(31) == 13);
static_assert(hidden_chance(9) == 0 && hidden_chance(10) == 5 && hidden_chance(20) == 10 && hidden_chance(30) == 15);
static_assert(permanent_trait(RksSystem) && !permanent_trait(Stamina));

static_assert(paralysis(false) == 4 && paralysis(true) == 2);
static_assert(confusion(false) == 2 && confusion(true) == 3);
static_assert(residual(false, true) == 8 && residual(true, true) == 16);
static_assert(residual(true, false) == 8);
static_assert(critical(false, 0) == 16 && critical(true, 0) == 24);
static_assert(critical(true, 1) == 8 && critical(true, 2) == 2 && critical(true, 3) == 1);
static_assert(compatible(true, false, 1, 0, 100, 0, 1));
static_assert(compatible(true, false, 6, 5, 100, 1, 10));
static_assert(!compatible(false, false, 1, 0, 100, 0, 1));
static_assert(!compatible(true, true, 1, 0, 100, 0, 1));
static_assert(!compatible(true, false, 2, 0, 100, 0, 1));
static_assert(!compatible(true, false, 1, 0, 0, 0, 1));
static_assert(!compatible(true, false, 1, 0, 100, 2, 1));
static_assert(!compatible(true, false, 1, 0, 100, 0, 0));
static_assert(protected_damage(0) == 0 && protected_damage(1) == 1 && protected_damage(103) == 25);
static_assert(compatible(true, false, 1, 0, 0, 2, 1, 0));
static_assert(compatible(true, false, 1, 0, 0, 2, 1, 30));
static_assert(!compatible(true, false, 1, 0, 0, 2, 1, 31));
static_assert(!compatible(true, true, 1, 0, 0, 2, 1, 3));
static_assert(!compatible(true, false, 1, 0, 0, 2, 0, 3));
static_assert(!compatible(false, false, 1, 0, 0, 2, 1, 3));
static_assert(signature(794, 794, 344, 344));
static_assert(!signature(794, 803, 344, 344) && !signature(794, 794, 344, 85));
static_assert(!signature(0, 0, 344, 344) && !signature(794, 794, 0, 0));
static_assert(exclusive(658) && exclusive(702) && exclusive(719) && exclusive(728));
static_assert(!exclusive(622) && powered_only(622) && !powered_only(722));
static_assert(guardian_damage(101) == 75 && protected_damage(guardian_damage(101)) == 18);
static_assert(guardian_damage(1) == 1 && guardian_damage(0) == 0);
static_assert(ignores_ability(true, 723) && !ignores_ability(false, 723) && !ignores_ability(true, 728));
