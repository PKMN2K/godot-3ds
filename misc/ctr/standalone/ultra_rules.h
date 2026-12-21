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
enum Trait {
	Stamina = 192,
	WimpOut,
	EmergencyExit,
	WaterCompaction,
	Merciless,
	ShieldsDown,
	Stakeout,
	WaterBubble,
	Steelworker,
	Berserk,
	SlushRush,
	LongReach,
	LiquidVoice,
	Triage,
	Galvanize,
	SurgeSurfer,
	Schooling,
	Disguise,
	BattleBond,
	PowerConstruct,
	Corrosion,
	Comatose,
	QueenlyMajesty,
	InnardsOut,
	Dancer,
	Battery,
	Fluffy,
	Dazzling,
	SoulHeart,
	TanglingHair,
	Receiver,
	PowerOfAlchemy,
	BeastBoost,
	RksSystem,
	ElectricSurge,
	PsychicSurge,
	MistySurge,
	GrassySurge,
	FullMetalBody,
	ShadowShield,
	PrismArmor,
	Neuroforce
};
static_assert(Neuroforce == 233);
constexpr int call_chance(int rate, int hp, int max_hp, bool orb) {
	return rate * (hp * 5 < max_hp ? 5 : hp * 2 <= max_hp ? 3
														  : 1) *
			(orb ? 2 : 1);
}
// Hundredths of one percent, including both fractional answer multipliers.
constexpr int answer_chance(int rate, bool pressure, bool consecutive, bool failed, bool effective) {
	return 4 * rate * (pressure ? 12 : 10) * (consecutive ? 15 : 10) * (failed ? 3 : 1) * (effective ? 2 : 1);
}
constexpr int perfect_ivs(int chain) {
	return chain >= 30 ? 4 : chain >= 20 ? 3
			: chain >= 10				 ? 2
			: chain >= 5				 ? 1
										 : 0;
}
constexpr int shiny_rolls(int chain) {
	return chain >= 31 ? 13 : chain >= 21 ? 9
			: chain >= 11				  ? 5
										  : 1;
}
constexpr int hidden_chance(int chain) {
	return chain >= 30 ? 15 : chain >= 20 ? 10
			: chain >= 10				  ? 5
										  : 0;
}
constexpr bool permanent_trait(int id) {
	return id == ShieldsDown || id == Schooling || id == Disguise || id == BattleBond || id == Comatose || id == PowerConstruct || id == RksSystem;
}
constexpr bool dance(int id) {
	return id == 14 || id == 80 || id == 297 || id == 298 || id == 349 || id == 461 || id == 483 || id == 552 || id == 686;
}
constexpr bool healing(int id) {
	switch (id) {
		case 71:
		case 72:
		case 105:
		case 135:
		case 138:
		case 141:
		case 156:
		case 202:
		case 208:
		case 234:
		case 235:
		case 236:
		case 256:
		case 303:
		case 355:
		case 361:
		case 409:
		case 456:
		case 505:
		case 532:
		case 570:
		case 577:
		case 613:
		case 659:
		case 666:
		case 668:
		case 685:
			return true;
		default:
			return false;
	}
}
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
