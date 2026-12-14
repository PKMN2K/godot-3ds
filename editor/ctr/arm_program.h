// SPDX-License-Identifier: MIT
#pragma once

#include "core/io/file_access.h"
#include "core/object/script_language.h"
#include "misc/ctr/runtime/abi.h"
#include "modules/modules_enabled.gen.h"

#ifdef MODULE_GDSCRIPT_ENABLED
#include "modules/gdscript/gdscript_parser.h"
#endif

// A32 hard-float ABI. R4 points at a 512-byte actor state, R5 at the math
// function table. S0 is the expression result and S1 the left operand.
// All addresses and branch destinations are assigned by the compiler.
struct CTRProgram {
	struct Actor {
		Vector3 origin;
		float initial[CTR_TEMP - CTR_VARIABLES] = {};
	};
	Vector<Actor> actors;
	LocalVector<uint32_t> words;
	String error;

	void emit(uint32_t instruction) {
		words.push_back(instruction);
	}

	CTRProgram() {
		emit(0xe92d4070); // push {r4,r5,r6,lr} (preserve stack alignment)
		emit(0xe1a04000); // mov r4,r0
		emit(0xe1a05001); // mov r5,r1
	}

	bool link(const String &source, const String &destination) {
		emit(0xe8bd8070); // pop {r4,r5,r6,pc}
		if (words.size() > CTR_CODE_BYTES / 4) {
			error = "Compiled scripts exceed 64 KiB of ARM code.";
			return false;
		}
		PackedByteArray elf = FileAccess::get_file_as_bytes(source);
		const int tag = sizeof(CTR_SIGNATURE) - 1;
		if (elf.size() < 52 || memcmp(elf.ptr(), "\x7f"
												 "ELF\1\1",
									   6) ||
				elf[18] != 40 || elf[19] != 0) {
			error = "Expected a little-endian ARM32 ELF template.";
			return false;
		}
		// Both markers must be in the same executable PT_LOAD segment.
		const uint8_t *b = elf.ptr();
		auto u16 = [&](int i) -> uint32_t { return b[i] | (uint32_t(b[i + 1]) << 8); };
		auto u32 = [&](int i) -> uint32_t { return u16(i) | (u16(i + 2) << 16); };
		uint64_t ph = u32(28);
		const uint32_t stride = u16(42), count = u16(44);
		int location = -1;
		if (stride >= 32 && ph + uint64_t(stride) * count <= uint64_t(elf.size())) {
			for (unsigned p = 0; p < count; ++p, ph += stride) {
				uint64_t off = u32(ph + 4), end = off + u32(ph + 16);
				if (u32(ph) != 1 || !(u32(ph + 24) & 1) || end > uint64_t(elf.size())) {
					continue;
				}
				for (uint64_t i = off; i + tag * 2 + CTR_CODE_BYTES <= end; i += 4) {
					if (memcmp(b + i, CTR_SIGNATURE, tag) == 0 && memcmp(b + i + tag + CTR_CODE_BYTES, CTR_END_SIGNATURE, tag) == 0) {
						if (location >= 0) {
							error = "Ambiguous ARM template.";
							return false;
						}
						location = i + tag;
					}
				}
			}
		}
		if (location < 0) {
			error = "Incompatible ARM template. Install the matching Godot CTR runtime.elf.";
			return false;
		}
		uint8_t *dst = elf.ptrw() + location;
		for (uint32_t word : words) {
			for (unsigned shift = 0; shift < 32; shift += 8) {
				*dst++ = uint8_t(word >> shift);
			}
		}
		Ref<FileAccess> out = FileAccess::open(destination, FileAccess::WRITE);
		if (out.is_null() || !out->store_buffer(elf)) {
			error = "Could not write compiled ARM program.";
			return false;
		}
		return true;
	}

#ifdef MODULE_GDSCRIPT_ENABLED
	using P = GDScriptParser;
	using E = P::ExpressionNode;
	using B = P::BinaryOpNode;
	using A = P::AssignmentNode;
	HashMap<StringName, int> slots;
	String script_name;
	int next_slot = CTR_VARIABLES;

	bool fail(P::Node *node, const String &reason) {
		if (error.is_empty()) {
			error = script_name + ":" + itos(node ? node->start_line : 1) + ": " + reason;
		}
		return false;
	}

	void literal(float f) {
		uint32_t bits;
		memcpy(&bits, &f, 4);
		emit(0xed9f0a00); // vldr s0,[pc]
		emit(0xea000000); // skip constant
		emit(bits);
	}
	void load(int i) { emit(0xed940a00u | i); } // vldr s0,[r4,#4*i]
	void save(int i) { emit(0xed840a00u | i); } // vstr s0,[r4,#4*i]
	void left(int i) { emit(0xedd40a00u | i); } // vldr s1,[r4,#4*i]
	void compare(bool zero) {
		emit(zero ? 0xeeb50a40 : 0xeef40a40); // vcmp s0,#0 or vcmp s1,s0
		emit(0xeef1fa10); // vmrs APSR_nzcv,fpscr
	}
	void boolean(unsigned condition) {
		emit(0xe3a02000); // mov r2,#0
		emit((condition << 28) | 0x03a02001); // mov<cond> r2,#1
		emit(0xee002a10); // vmov s0,r2
		emit(0xeeb80ac0); // vcvt.f32.s32 s0,s0
	}
	void resolve(unsigned site) {
		// A32 reads PC two words ahead. Only compiler-created forward edges.
		words[site] |= (words.size() - site - 2) & 0x00ffffff;
	}
	static StringName identifier(E *e) {
		return e && e->type == P::Node::IDENTIFIER ? static_cast<P::IdentifierNode *>(e)->name : StringName();
	}
	int slot(E *e) {
		if (e->type == P::Node::IDENTIFIER) {
			StringName name = identifier(e);
			if (name == "visible") {
				return 4;
			}
			const int *id = slots.getptr(name);
			return id ? *id : -1;
		}
		if (e->type == P::Node::SUBSCRIPT) {
			auto *s = static_cast<P::SubscriptNode *>(e);
			if (s->is_attribute) {
				StringName base = identifier(s->base), name = s->attribute->name;
				if (base == "position") {
					return name == "x" ? 0 : name == "y" ? 1
							: name == "z"				 ? 2
														 : -1;
				}
				if (base == "rotation" && name == "y") {
					return 3;
				}
			}
		}
		return -1;
	}
	static bool constant(E *e, float &out) {
		if (!e) {
			return false;
		}
		bool negate = false;
		if (e->type == P::Node::UNARY_OPERATOR && static_cast<P::UnaryOpNode *>(e)->operation == P::UnaryOpNode::OP_NEGATIVE) {
			negate = true;
			e = static_cast<P::UnaryOpNode *>(e)->operand;
		}
		if (e->type == P::Node::LITERAL) {
			const Variant &v = static_cast<P::LiteralNode *>(e)->value;
			if (v.get_type() != Variant::FLOAT && v.get_type() != Variant::INT && v.get_type() != Variant::BOOL) {
				return false;
			}
			out = float(v);
		} else if (identifier(e) == "PI") {
			out = Math_PI;
		} else if (identifier(e) == "TAU") {
			out = Math_TAU;
		} else {
			return false;
		}
		out = negate ? -out : out;
		return Math::is_finite(out);
	}
	static int action(E *e) {
		if (e->type != P::Node::LITERAL) {
			return -1;
		}
		const Variant &v = static_cast<P::LiteralNode *>(e)->value;
		if (v.get_type() != Variant::STRING && v.get_type() != Variant::STRING_NAME) {
			return -1;
		}
		const char *names[] = { "ui_left", "ui_right", "ui_up", "ui_down", "ui_accept", "ui_cancel", "ctr_x", "ctr_y" };
		for (int i = 0; i < 8; ++i) {
			if (String(v) == names[i]) {
				return i;
			}
		}
		return -1;
	}
	bool expression(E *e, unsigned depth = 0) {
		if (!e || depth >= 48 || words.size() > CTR_CODE_BYTES / 4) {
			return fail(e, "Expression too deep or native program too large.");
		}
		int index = slot(e);
		if (index >= 0) {
			load(index);
			return true;
		}
		float f;
		if (constant(e, f)) {
			literal(f);
			return true;
		}
		if (e->type == P::Node::UNARY_OPERATOR) {
			auto *u = static_cast<P::UnaryOpNode *>(e);
			if (!expression(u->operand, depth + 1)) {
				return false;
			}
			if (u->operation == P::UnaryOpNode::OP_NEGATIVE) {
				emit(0xeeb10a40); // vneg
			} else if (u->operation == P::UnaryOpNode::OP_LOGIC_NOT) {
				compare(true);
				boolean(0);
			} else if (u->operation != P::UnaryOpNode::OP_POSITIVE) {
				return fail(e, "Unsupported unary operator.");
			}
			return true;
		}
		if (e->type == P::Node::BINARY_OPERATOR) {
			auto *op = static_cast<B *>(e);
			if (!expression(op->left_operand, depth + 1)) {
				return false;
			}
			save(CTR_TEMP + depth);
			if (!expression(op->right_operand, depth + 1)) {
				return false;
			}
			left(CTR_TEMP + depth);
			switch (op->operation) {
				case B::OP_ADDITION:
					emit(0xee300a80);
					break;
				case B::OP_SUBTRACTION:
					emit(0xee300ac0);
					break;
				case B::OP_MULTIPLICATION:
					emit(0xee200a80);
					break;
				case B::OP_DIVISION:
					emit(0xee800a80);
					break;
				case B::OP_COMP_EQUAL:
					compare(false);
					boolean(0);
					break;
				case B::OP_COMP_NOT_EQUAL:
					compare(false);
					boolean(1);
					break;
				case B::OP_COMP_LESS:
					compare(false);
					boolean(4);
					break;
				case B::OP_COMP_LESS_EQUAL:
					compare(false);
					boolean(9);
					break;
				case B::OP_COMP_GREATER:
					compare(false);
					boolean(12);
					break;
				case B::OP_COMP_GREATER_EQUAL:
					compare(false);
					boolean(10);
					break;
				default:
					return fail(e, "Unsupported binary operator.");
			}
			return true;
		}
		if (e->type == P::Node::CALL) {
			auto *c = static_cast<P::CallNode *>(e);
			const auto &args = c->arguments;
			StringName name = c->function_name;
			if (c->get_callee_type() == P::Node::SUBSCRIPT) {
				auto *receiver = static_cast<P::SubscriptNode *>(c->callee);
				if (receiver->is_attribute && identifier(receiver->base) == "Input") {
					int a = args.size() ? action(args[0]) : -1;
					if (a >= 0 && args.size() == 1 && (name == "is_action_pressed" || name == "is_action_just_pressed" || name == "get_action_strength")) {
						load(a + (name == "is_action_just_pressed" ? CTR_PRESSED : CTR_HELD));
						if (name == "is_action_pressed") {
							compare(true);
							boolean(1);
						}
						return true;
					}
					if (a >= 0 && args.size() == 2 && name == "get_axis" && action(args[1]) >= 0) {
						load(CTR_HELD + a);
						left(CTR_HELD + action(args[1]));
						emit(0xee300ac0);
						return true;
					}
					return fail(e, "Use a supported Input action literal and signature.");
				}
			} else if (c->get_callee_type() == P::Node::IDENTIFIER && args.size() == 1) {
				if (!expression(args[0], depth + 1)) {
					return false;
				}
				if (name == "sin" || name == "cos") {
					emit(name == "sin" ? 0xe5953000 : 0xe5953004); // load sinf/cosf
					emit(0xe12fff33); // blx r3
					return true;
				}
				if (name == "absf" || name == "sqrt") {
					emit(name == "absf" ? 0xeeb00ac0 : 0xeeb10ac0);
					return true;
				}
			}
		}
		return fail(e, "Unsupported expression in 3DS script.");
	}

	bool declare(P::VariableNode *var) {
		StringName name = var->identifier->name;
		if (!var->initializer || var->property != P::VariableNode::PROP_NONE || var->is_static || !var->annotations.is_empty() ||
				slots.has(name) || name == "visible" || next_slot >= CTR_TEMP) {
			return fail(var, "Use unique, initialized scalar variables without annotations. Limit 42 per script.");
		}
		if (var->datatype_specifier) {
			const auto &t = var->datatype_specifier->type_chain;
			if (t.size() != 1 || (t[0]->name != "bool" && t[0]->name != "float")) {
				return fail(var, "Only float and bool variables are supported.");
			}
		}
		slots[name] = next_slot++;
		return true;
	}

	bool suite(P::SuiteNode *block, int depth = 0) {
		if (depth > 24) {
			return fail(block, "Too many nested conditions.");
		}
		for (P::Node *n : block->statements) {
			if (n->type == P::Node::PASS) {
				continue;
			}
			if (n->type == P::Node::IF) {
				auto *conditional = static_cast<P::IfNode *>(n);
				if (!expression(conditional->condition)) {
					return false;
				}
				compare(true);
				unsigned branch = words.size();
				emit(0x0a000000); // beq else
				if (!suite(conditional->true_block, depth + 1)) {
					return false;
				}
				if (conditional->false_block) {
					unsigned end = words.size();
					emit(0xea000000);
					resolve(branch);
					if (!suite(conditional->false_block, depth + 1)) {
						return false;
					}
					branch = end;
				}
				resolve(branch);
			} else if (n->type == P::Node::VARIABLE) {
				auto *v = static_cast<P::VariableNode *>(n);
				if (!expression(v->initializer) || !declare(v)) {
					return false;
				}
				save(next_slot - 1);
			} else if (n->type == P::Node::ASSIGNMENT) {
				auto *a = static_cast<A *>(n);
				int dst = slot(a->assignee);
				if (dst < 0 || dst == 5) {
					return fail(n, "Write to position.x/y/z, rotation.y, visible or a scalar variable.");
				}
				if (!expression(a->assigned_value)) {
					return false;
				}
				if (a->operation != A::OP_NONE) {
					left(dst);
					switch (a->operation) {
						case A::OP_ADDITION:
							emit(0xee300a80);
							break;
						case A::OP_SUBTRACTION:
							emit(0xee300ac0);
							break;
						case A::OP_MULTIPLICATION:
							emit(0xee200a80);
							break;
						case A::OP_DIVISION:
							emit(0xee800a80);
							break;
						default:
							return fail(n, "Unsupported assignment.");
					}
				}
				save(dst);
			} else {
				return fail(n, "Unsupported statement in 3DS script.");
			}
		}
		return true;
	}
#endif

	bool compile(const Ref<Script> &script, const Vector3 &origin) {
#ifdef MODULE_GDSCRIPT_ENABLED
		script_name = script->get_path();
		if (actors.size() >= CTR_MAX_ACTORS || script->get_class() != "GDScript" || script->is_tool() || !script->is_valid()) {
			return fail(nullptr, "Use a valid non-tool GDScript. Limit 32 scripted actors per scene.");
		}
		P parser;
		String code = script->get_source_code();
		if (code.length() > 32768 || parser.parse(code, script_name, false) != OK) {
			return fail(nullptr, "Could not parse script or source exceeds 32 KiB.");
		}
		auto *klass = parser.get_tree();
		if (klass->extends.size() != 1 || (klass->extends[0]->name != "Node3D" && klass->extends[0]->name != "MeshInstance3D") || !klass->extends_path.is_empty()) {
			return fail(klass, "Extend Node3D or MeshInstance3D directly.");
		}
		slots.clear();
		next_slot = CTR_VARIABLES;
		Actor actor;
		actor.origin = origin;
		P::FunctionNode *fn = nullptr;
		for (const auto &m : klass->members) {
			if (m.type == P::ClassNode::Member::VARIABLE) {
				if (!declare(m.variable) || !constant(m.variable->initializer, actor.initial[next_slot - CTR_VARIABLES - 1])) {
					return fail(m.variable, "Initialize member variables with numeric or boolean literals.");
				}
			} else if (m.type == P::ClassNode::Member::FUNCTION && m.get_name() == "_process" && !fn) {
				fn = m.function;
			} else {
				return fail(klass, "Only scalar members and _process(delta) can run on 3DS.");
			}
		}
		if (!fn || fn->parameters.size() != 1 || fn->is_static || !fn->annotations.is_empty() || slots.has(fn->parameters[0]->identifier->name)) {
			return fail(klass, "3DS scripts require func _process(delta).");
		}
		slots[fn->parameters[0]->identifier->name] = 5;
		if (!actors.is_empty()) {
			emit(0xe2844c02); // add r4,r4,#512
		}
		if (!suite(fn->body)) {
			return false;
		}
		actors.push_back(actor);
		return true;
#else
		error = "Build this editor with GDScript enabled.";
		return false;
#endif
	}
};
