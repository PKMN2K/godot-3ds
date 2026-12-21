/**************************************************************************/
/*  ultra_rules.h                                                         */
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

#ifndef ULTRA_RULES_H
#define ULTRA_RULES_H

// Ordinary projects retain their original format and their Gen 6 probabilities.
namespace UltraRules {
constexpr int paralysis(bool sun) {
	return sun ? 2 : 4;
}
constexpr int residual(bool sun, bool burn) {
	return sun && burn ? 16 : 8;
}
constexpr int confusion(bool sun) {
	return sun ? 3 : 2;
}
constexpr int critical(bool sun, int stage) {
	if (stage >= 3) {
		return 1;
	}
	if (stage > 0) {
		return stage == 2 ? 2 : 8;
	}
	return sun ? 24 : 16;
}
constexpr bool exclusive(int serial) {
	return serial == 658 || (serial >= 695 && serial <= 703) || serial == 719 || (serial >= 723 && serial <= 728);
}
constexpr bool powered_only(int serial) {
	return (serial >= 622 && serial <= 657) || exclusive(serial);
}
constexpr bool compatible(bool sun, bool spent, int element, int type, int power, int category, int pp, int bonus = -1) {
	return sun && !spent && pp > 0 && element && element == type + 1 && (category == 2 ? bonus >= 0 && bonus <= 30 : power > 0);
}
constexpr bool signature(int crystal, int allowed, int required, int serial) {
	return crystal && crystal == allowed && required && required == serial;
}
constexpr bool ignores_ability(bool sun, int serial) {
	return sun && (serial == 713 || serial == 714 || (serial >= 722 && serial <= 725));
}
constexpr int guardian_damage(int hp) {
	return hp < 2 ? hp : hp * 3 / 4;
}
constexpr int protected_damage(int damage) {
	return damage <= 0 ? 0 : (damage < 4 ? 1 : damage / 4);
}
} // namespace UltraRules

#endif // ULTRA_RULES_H
