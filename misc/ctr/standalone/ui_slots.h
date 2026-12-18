/**************************************************************************/
/*  ui_slots.h                                                            */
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

#ifndef UI_SLOTS_H
#define UI_SLOTS_H
// Standalone texture IDs. Order and source dimensions match mte/ui_slots.gd.

enum UiSlot {
	UI_FIGHT,
	UI_FIGHT_SEL,
	UI_BAG,
	UI_BAG_SEL,
	UI_TEAM,
	UI_TEAM_SEL,
	UI_RUN,
	UI_RUN_SEL,
	UI_FIGHT_TEXT,
	UI_BAR,
	UI_ALLY,
	UI_FOE,
	UI_CUR,
	UI_ALIVE,
	UI_DEAD,
	UI_SICK,
	UI_MOVE,
	UI_MOVE_SEL,
	UI_ITEM,
	UI_ITEM_SEL,
	UI_MEGA,
	UI_MEGA_ON,
	UI_BACK,
	UI_SLEEP,
	UI_PARALYSIS,
	UI_BURN,
	UI_POISON,
	UI_FREEZE,
	UI_TYPE_NORMAL,
	UI_TYPE_FIRE,
	UI_TYPE_WATER,
	UI_TYPE_ELECTRIC,
	UI_TYPE_GRASS,
	UI_TYPE_ICE,
	UI_TYPE_FIGHTING,
	UI_TYPE_POISON,
	UI_TYPE_GROUND,
	UI_TYPE_FLYING,
	UI_TYPE_PSYCHIC,
	UI_TYPE_BUG,
	UI_TYPE_ROCK,
	UI_TYPE_GHOST,
	UI_TYPE_DRAGON,
	UI_TYPE_DARK,
	UI_TYPE_STEEL,
	UI_TYPE_FAIRY,
	UI_FIELD,
	UI_HEADER,
	UI_ICON_PARTY,
	UI_ICON_BAG,
	UI_ICON_SAVE,
	UI_ICON_LOAD,
	UI_TEXT_0,
	UI_TEXT_1,
	UI_TEXT_2,
	UI_TEXT_3,
	UI_TEXT_4,
	UI_TEXT_5,
	UI_TEXT_6,
	UI_TEXT_7,
	UI_TEXT_8,
	UI_TALK,
	UI_NEXT,
	UI_PARTY_BG,
	UI_PARTY_TOP,
	UI_PARTNER,
	UI_PARTNER_SEL,
	UI_HP,
	UI_XP,
	UI_BAG_TOP,
	UI_BAG_BG,
	UI_ROW,
	UI_ROW_SEL,
	UI_BALL,
	UI_MEDICINE,
	UI_KEY,
	UI_DEX_TITLE,
	UI_DEX_BG,
	UI_UNKNOWN,
	UI_CARD,
	UI_BADGE1,
	UI_BADGE2,
	UI_BADGE3,
	UI_BADGE4,
	UI_BADGE5,
	UI_BADGE6,
	UI_BADGE7,
	UI_BADGE8,
	UI_BOX_TITLE,
	UI_WALL,
	UI_HAND,
	UI_START,
	UI_LOAD,
	UI_COUNT
};
static const uint16_t ui_size[UI_COUNT][2] = {
	[UI_FIGHT] = { 128, 168 }, // or_5_0_0_41
	[UI_FIGHT_SEL] = { 128, 168 }, // or_5_0_0_41_s
	[UI_BAG] = { 128, 64 }, // or_213_0_2_4
	[UI_BAG_SEL] = { 128, 64 }, // or_213_0_2_4_s
	[UI_TEAM] = { 128, 64 }, // or_213_0_2_12
	[UI_TEAM_SEL] = { 128, 64 }, // or_213_0_2_12_s
	[UI_RUN] = { 100, 50 }, // or_213_0_2_13
	[UI_RUN_SEL] = { 100, 50 }, // or_213_0_2_13_s
	[UI_FIGHT_TEXT] = { 80, 50 }, // or_213_0_2_7
	[UI_BAR] = { 160, 32 }, // or_5_0_0_31
	[UI_ALLY] = { 128, 32 }, // or_213_0_2_3
	[UI_FOE] = { 128, 32 }, // or_213_0_2_6
	[UI_CUR] = { 16, 16 }, // or_5_18_0_7
	[UI_ALIVE] = { 14, 14 }, // or_4_0_0_36
	[UI_DEAD] = { 14, 14 }, // or_4_0_0_34
	[UI_SICK] = { 14, 14 }, // or_4_0_0_38
	[UI_MOVE] = { 190, 60 }, // or_5_1_0_64
	[UI_MOVE_SEL] = { 190, 60 }, // or_5_1_0_64_s
	[UI_ITEM] = { 160, 56 }, // or_5_14_0_14
	[UI_ITEM_SEL] = { 160, 56 }, // or_5_14_0_14_s
	[UI_MEGA] = { 150, 90 }, // or_213_0_2_8
	[UI_MEGA_ON] = { 150, 90 }, // or_213_0_2_10
	[UI_BACK] = { 100, 50 }, // or_5_1_0_44
	[UI_SLEEP] = { 50, 10 }, // or_212_0_2_21
	[UI_PARALYSIS] = { 50, 10 }, // or_212_0_2_20
	[UI_BURN] = { 50, 10 }, // or_212_0_2_23
	[UI_POISON] = { 50, 10 }, // or_212_0_2_24
	[UI_FREEZE] = { 50, 10 }, // or_212_0_2_22
	[UI_TYPE_NORMAL] = { 50, 20 }, // or_212_0_2_27
	[UI_TYPE_FIRE] = { 50, 20 }, // or_212_0_2_36
	[UI_TYPE_WATER] = { 50, 20 }, // or_212_0_2_37
	[UI_TYPE_ELECTRIC] = { 50, 20 }, // or_212_0_2_39
	[UI_TYPE_GRASS] = { 50, 20 }, // or_212_0_2_38
	[UI_TYPE_ICE] = { 50, 20 }, // or_212_0_2_41
	[UI_TYPE_FIGHTING] = { 50, 20 }, // or_212_0_2_28
	[UI_TYPE_POISON] = { 50, 20 }, // or_212_0_2_30
	[UI_TYPE_GROUND] = { 50, 20 }, // or_212_0_2_31
	[UI_TYPE_FLYING] = { 50, 20 }, // or_212_0_2_29
	[UI_TYPE_PSYCHIC] = { 50, 20 }, // or_212_0_2_40
	[UI_TYPE_BUG] = { 50, 20 }, // or_212_0_2_33
	[UI_TYPE_ROCK] = { 50, 20 }, // or_212_0_2_32
	[UI_TYPE_GHOST] = { 50, 20 }, // or_212_0_2_34
	[UI_TYPE_DRAGON] = { 50, 20 }, // or_212_0_2_42
	[UI_TYPE_DARK] = { 50, 20 }, // or_212_0_2_43
	[UI_TYPE_STEEL] = { 50, 20 }, // or_212_0_2_35
	[UI_TYPE_FAIRY] = { 50, 20 }, // or_212_0_2_44
	[UI_FIELD] = { 320, 240 }, // or_24_1_2_3
	[UI_HEADER] = { 160, 30 }, // or_24_0_0_62
	[UI_ICON_PARTY] = { 30, 30 }, // or_24_0_0_42
	[UI_ICON_BAG] = { 30, 30 }, // or_24_0_0_43
	[UI_ICON_SAVE] = { 30, 30 }, // or_24_0_0_44
	[UI_ICON_LOAD] = { 30, 30 }, // or_24_0_0_45
	[UI_TEXT_0] = { 8, 8 }, // or_94_0_0_32
	[UI_TEXT_1] = { 8, 8 }, // or_94_0_0_33
	[UI_TEXT_2] = { 8, 8 }, // or_94_0_0_34
	[UI_TEXT_3] = { 8, 8 }, // or_94_0_0_35
	[UI_TEXT_4] = { 8, 8 }, // or_94_0_0_36
	[UI_TEXT_5] = { 8, 8 }, // or_94_0_0_37
	[UI_TEXT_6] = { 8, 8 }, // or_94_0_0_38
	[UI_TEXT_7] = { 8, 8 }, // or_94_0_0_39
	[UI_TEXT_8] = { 8, 8 }, // or_94_0_0_40
	[UI_TALK] = { 20, 20 }, // or_94_0_0_45
	[UI_NEXT] = { 20, 20 }, // or_98_0_0_7
	[UI_PARTY_BG] = { 320, 240 }, // or_0_7_0_6
	[UI_PARTY_TOP] = { 400, 240 }, // or_0_7_0_7
	[UI_PARTNER] = { 160, 60 }, // or_2_1_0_31
	[UI_PARTNER_SEL] = { 160, 60 }, // or_2_1_0_37
	[UI_HP] = { 80, 10 }, // or_212_0_2_14
	[UI_XP] = { 100, 10 }, // or_212_0_2_10
	[UI_BAG_TOP] = { 400, 240 }, // or_61_0_0_50
	[UI_BAG_BG] = { 320, 210 }, // or_61_0_0_49
	[UI_ROW] = { 154, 30 }, // or_61_0_0_58
	[UI_ROW_SEL] = { 160, 40 }, // or_61_0_0_81
	[UI_BALL] = { 32, 32 }, // or_61_0_0_56
	[UI_MEDICINE] = { 32, 32 }, // or_61_0_0_74
	[UI_KEY] = { 32, 32 }, // or_61_0_0_85
	[UI_DEX_TITLE] = { 200, 56 }, // or_235_0_2_23
	[UI_DEX_BG] = { 250, 181 }, // or_248_0_0_45
	[UI_UNKNOWN] = { 30, 30 }, // or_248_0_0_69
	[UI_CARD] = { 16, 16 }, // or_109_0_0_49
	[UI_BADGE1] = { 64, 64 }, // or_109_0_0_27
	[UI_BADGE2] = { 64, 58 }, // or_109_0_0_29
	[UI_BADGE3] = { 52, 64 }, // or_109_0_0_31
	[UI_BADGE4] = { 64, 64 }, // or_109_0_0_33
	[UI_BADGE5] = { 64, 64 }, // or_109_0_0_35
	[UI_BADGE6] = { 56, 64 }, // or_109_0_0_37
	[UI_BADGE7] = { 64, 64 }, // or_109_0_0_39
	[UI_BADGE8] = { 58, 64 }, // or_109_0_0_41
	[UI_BOX_TITLE] = { 180, 30 }, // or_103_0_0_41
	[UI_WALL] = { 220, 210 }, // or_103_0_0_66
	[UI_HAND] = { 20, 30 }, // or_103_0_0_91
	[UI_START] = { 160, 30 }, // or_69_0_0_21
	[UI_LOAD] = { 160, 30 }, // or_69_0_0_22
};

#endif // UI_SLOTS_H
