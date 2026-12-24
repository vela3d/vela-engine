// Stand-in for the Python interpreter when building without Python (see FindPython3.cmake).
// Invoked as: vela_python_fallback <script.py> -i <input-dir> -o <output-file>
// It copies the header that CMake pre-generated at configure time to <output-file>.

#include <stdio.h>
#include <string.h>

int main(int argc, char** argv) {
  const char* output = NULL;
  for (int i = 1; i + 1 < argc; i++) {
    if (!strcmp(argv[i], "-o")) {
      output = argv[i + 1];
    }
  }

  if (!output) {
    fprintf(stderr, "vela_python_fallback: missing -o <output>\n");
    return 1;
  }

  FILE* in = fopen(VELA_PREGENERATED, "rb");
  if (!in) {
    fprintf(stderr, "vela_python_fallback: cannot open %s\n", VELA_PREGENERATED);
    return 1;
  }

  FILE* out = fopen(output, "wb");
  if (!out) {
    fclose(in);
    fprintf(stderr, "vela_python_fallback: cannot write %s\n", output);
    return 1;
  }

  char buffer[8192];
  size_t n;
  while ((n = fread(buffer, 1, sizeof(buffer), in)) > 0) {
    fwrite(buffer, 1, n, out);
  }

  fclose(in);
  fclose(out);
  return 0;
}
