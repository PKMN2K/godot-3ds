// Compare both the material link and every decoded byte against SPICA's output.
#include "../../../editor/ctr/bch_reader.h"
#include <cassert>
#include <cstdio>
#include <fstream>
static std::vector<uint8_t> read_file(std::string name) {
	std::ifstream f(name, std::ios::binary);
	assert(f);
	return std::vector<uint8_t>((std::istreambuf_iterator<char>(f)), {});
}
int main(int argc, char **argv) {
	for (int i = 1; i < argc; i++) {
		auto bytes = read_file(argv[i]), ref = read_file(std::string(argv[i]) + ".rgba");
		ctr_bch::Reader r;
		if (!r.parse(bytes.data(), bytes.size())) {
			puts(r.error.c_str());
			return 1;
		}
		assert(r.surfaces.at(0).texture == "Flare" && r.textures.at(0).name == "Flare");
		assert(ref.size() == 256 && r.textures[0].pixels.size() == 256);
		for (size_t j = 0; j < ref.size(); j++) {
			if (ref[j] != r.textures[0].pixels[j]) {
				printf("%s: byte %zu expected %d got %d\n", argv[i], j, ref[j], r.textures[0].pixels[j]);
				return 1;
			}
		}
		printf("%s matched SPICA output.\n", argv[i]);
	}
}
