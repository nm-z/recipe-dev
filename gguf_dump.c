/* Print tensor names, ggml type and dims from a GGUF file header. */
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
static FILE *f;
static uint64_t rd(int n) { uint64_t v = 0; fread(&v, n, 1, f); return v; }
static void skip_str(void) { uint64_t n = rd(8); fseek(f, (long)n, SEEK_CUR); }
static void skip_val(uint32_t t);
static void skip_val(uint32_t t) {
  switch (t) {
    case 0: case 1: case 7: fseek(f, 1, SEEK_CUR); break;
    case 2: case 3: fseek(f, 2, SEEK_CUR); break;
    case 4: case 5: case 6: fseek(f, 4, SEEK_CUR); break;
    case 10: case 11: case 12: fseek(f, 8, SEEK_CUR); break;
    case 8: skip_str(); break;
    case 9: { uint32_t et = (uint32_t)rd(4); uint64_t c = rd(8); for (uint64_t i = 0; i < c; i++) skip_val(et); break; }
  }
}
static const char *tname(uint32_t t) {
  switch (t) { case 0: return "F32"; case 1: return "F16"; case 8: return "Q8_0"; case 12: return "Q4_K";
    case 13: return "Q5_K"; case 14: return "Q6_K"; case 2: return "Q4_0"; case 3: return "Q4_1"; default: return "other"; }
}
int main(int argc, char **argv) {
  f = fopen(argv[1], "rb");
  char magic[4]; fread(magic, 4, 1, f); uint32_t ver; fread(&ver, 4, 1, f);
  uint64_t nt = rd(8), nkv = rd(8);
  for (uint64_t i = 0; i < nkv; i++) {
    uint64_t kl = rd(8); char key[256] = {0}; fread(key, 1, kl < 255 ? kl : 255, f); if (kl > 255) fseek(f, (long)(kl - 255), SEEK_CUR);
    uint32_t vt = (uint32_t)rd(4);
    if (vt == 4 || vt == 5 || vt == 10 || vt == 11 || vt == 6 || vt == 7 || vt == 8) {
      if (vt == 8) { uint64_t sl = rd(8); char s[512] = {0}; fread(s, 1, sl < 511 ? sl : 511, f); if (sl > 511) fseek(f, (long)(sl - 511), SEEK_CUR); if (strstr(key, "arch") || strstr(key, "name")) printf("KV %s = %s\n", key, s); }
      else { uint64_t v = 0; int sz = (vt == 4 || vt == 5 || vt == 6) ? 4 : (vt == 7 ? 1 : 8); fread(&v, sz, 1, f); if (strstr(key, "expert") || strstr(key, "block_count") || strstr(key, "embedding") || strstr(key, "feed_forward") || strstr(key, "head") || strstr(key, "shortconv") || strstr(key, "context")) printf("KV %s = %llu\n", key, (unsigned long long)v); }
    } else if (vt == 9) {
      uint32_t et = (uint32_t)rd(4); uint64_t c = rd(8);
      if (strstr(key, "kv_head") || strstr(key, "head_count_kv") || strstr(key, "is_recurrent") || strstr(key, "feed_forward") || strstr(key, "layer")) {
        printf("KV %s = [", key); for (uint64_t j = 0; j < c; j++) { uint64_t v = 0; int sz = et == 4 || et == 5 || et == 6 ? 4 : (et == 7 ? 1 : 8); fread(&v, sz, 1, f); printf("%llu%s", (unsigned long long)v, j + 1 < c ? "," : ""); } printf("]\n");
      } else { for (uint64_t j = 0; j < c; j++) skip_val(et); }
    } else skip_val(vt);
  }
  for (uint64_t i = 0; i < nt; i++) {
    uint64_t nl = rd(8); char nm[256] = {0}; fread(nm, 1, nl < 255 ? nl : 255, f); if (nl > 255) fseek(f, (long)(nl - 255), SEEK_CUR);
    uint32_t nd = (uint32_t)rd(4); uint64_t dims[4] = {0};
    for (uint32_t d = 0; d < nd; d++) dims[d] = rd(8);
    uint32_t t = (uint32_t)rd(4); rd(8);
    if (i < 400) { printf("T %-40s %-5s [", nm, tname(t)); for (uint32_t d = 0; d < nd; d++) printf("%llu%s", (unsigned long long)dims[d], d + 1 < nd ? "," : ""); printf("]\n"); }
  }
  return 0;
}
