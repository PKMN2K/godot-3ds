#include "../../../editor/ctr/bch_reader.h"
#include <cassert>
#include <cstdio>
#include <fstream>
int main(int argc, char **argv) {
	assert(argc == 3);
	std::ifstream stream(argv[1], std::ios::binary);
	std::vector<uint8_t> bytes((std::istreambuf_iterator<char>(stream)), {});
	ctr_bch::Reader reader;
	if (!reader.parse(bytes.data(), bytes.size())) {
		puts(reader.error.c_str());
		return 1;
	}
	auto &s = reader.surfaces.at(0);
	auto &v = s.vertices[0];
	printf("%s: %zu vertices, %zu indices. P=(%g,%g,%g), color=(%g,%g,%g,%g), UV=(%g,%g)\n",
			s.name.c_str(), s.vertices.size(), s.indices.size(), v.xyz[0], v.xyz[1], v.xyz[2],
			v.rgba[0], v.rgba[1], v.rgba[2], v.rgba[3], v.uv[0], v.uv[1]);
	assert(s.name == "Sunstone_0" && s.indices.size() == 72 && s.vertices.size() == 72);
	assert(std::abs(v.xyz[0] - 0.38f) < 0.001 && std::abs(v.xyz[1] - 0.59f) < 0.001);
	assert(std::abs(v.rgba[1] - 0.28f) < 0.01 && std::abs(v.uv[1] - 0.41f) < 0.001);
	assert(s.indices[1] == 2 && s.indices[2] == 1);
	for (size_t n = 0; n < bytes.size(); n++) {
		assert(!reader.parse(bytes.data(), n));
	}
	for (size_t n = 0; n < bytes.size(); n++) {
		bytes[n] ^= 0xff;
		reader.parse(bytes.data(), bytes.size());
		bytes[n] ^= 0xff;
	}
	puts("Truncation and mutation sweep passed.");
	std::ifstream second(argv[2], std::ios::binary);
	std::vector<uint8_t> big((std::istreambuf_iterator<char>(second)), {});
	assert(reader.parse(big.data(), big.size()));
	const auto &wide = reader.surfaces.at(0);
	assert(wide.indices[0] == 288 && wide.vertices.size() == 289);
	const auto &w = wide.vertices.at(288);
	assert(std::abs(w.xyz[0] - 1.38f) < 0.001 && std::abs(w.xyz[1] - 2.59f) < 0.001 && std::abs(w.xyz[2] + 3.f) < 0.001);
	puts("16-bit indices and scaled signed shorts with XYZ offsets passed.");
}
