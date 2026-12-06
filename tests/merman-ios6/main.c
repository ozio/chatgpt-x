#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef int (*CGXWriteDrawList)(void *, const uint8_t *, size_t);
extern int CGXMermanDrawList(const uint8_t *source, size_t length,
                            CGXWriteDrawList write, void *context);
typedef struct { const uint8_t *bytes; size_t length; } CGXMermaidFont;
extern int CGXMermanRender(const uint8_t *, size_t, const uint8_t *, size_t,
                           const CGXMermaidFont *, size_t, uint32_t, CGXWriteDrawList, void *);
#ifdef CGX_MERMAN_IOS6
extern int CGXMermanCheckLegacyRuntime(void);
#endif

static int CGXWriteJSON(void *context, const uint8_t *bytes, size_t length)
{
    FILE *output = context;
    if (fwrite(bytes, 1, length, output) != length || fputc('\n', output) == EOF) {
        return 3;
    }
    return fflush(output) == EOF ? 3 : 0;
}

static int CGXWritePNG(void *context, const uint8_t *bytes, size_t length)
{
    FILE *output = context;
    return fwrite(bytes, 1, length, output) != length || fflush(output) == EOF ? 3 : 0;
}

int main(int argc, char **argv)
{
#ifdef CGX_MERMAN_IOS6
    if (!CGXMermanCheckLegacyRuntime()) {
        return 4;
    }
#endif
    uint8_t source[64 * 1024 + 1];
    size_t length = fread(source, 1, sizeof(source), stdin);
    if (ferror(stdin) || length == 0 || length == sizeof(source)) {
        return 1;
    }
    if (argc == 1) return CGXMermanDrawList(source, length, CGXWriteJSON, stdout);
    if (argc != 3 || strcmp(argv[1], "--png") != 0) return 1;
    FILE *font_file = fopen(argv[2], "rb");
    if (!font_file) return 1;
    size_t capacity = 16 * 1024 * 1024 + 1;
    uint8_t *font_bytes = malloc(capacity);
    if (!font_bytes) { fclose(font_file); return 1; }
    size_t font_length = fread(font_bytes, 1, capacity, font_file);
    int failed = ferror(font_file);
    fclose(font_file);
    CGXMermaidFont font = {font_bytes, font_length};
    int result = (failed || !font_length || font_length == capacity) ? 1 :
        CGXMermanRender(source, length, NULL, 0, &font, 1, 1536, CGXWritePNG, stdout);
    free(font_bytes);
    return result;
}
