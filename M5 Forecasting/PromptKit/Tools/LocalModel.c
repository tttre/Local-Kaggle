// Isolate Metal inference from the editor. No sockets, temporary prompts or shell calls.
// stdin = [32-bit length][ChatML bytes]. stdout = [length][token] ... [0] or [-error].
#include "llama.h"
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

enum { CTX = 8192, BATCH = 512, MAX_BYTES = 256 * 1024 };
static llama_token cache[CTX], tokens[CTX];
static int cached = 0;

static void quiet(enum ggml_log_level level, const char *s, void *user) {}
static void frame(int32_t n, const char *bytes) {
    fwrite(&n, 4, 1, stdout);
    if (n > 0) fwrite(bytes, 1, n, stdout);
    fflush(stdout);
}

static int generate(struct llama_context *ctx, const struct llama_vocab *vocab,
                    const char *prompt, int length) {
    int n = llama_tokenize(vocab, prompt, length, tokens, CTX, false, true);
    if (n < 1 || n > CTX - 256) return -1;
    int pos = 0;
    while (pos < cached && pos < n-1 && cache[pos] == tokens[pos]) pos++;
    llama_memory_t mem = llama_get_memory(ctx);
    if (!pos || !llama_memory_seq_rm(mem, 0, pos, -1)) {
        llama_memory_clear(mem, false);
        pos = 0;
    }
    cached = 0;
    while (pos < n) {
        int count = n-pos > BATCH ? BATCH : n-pos;
        if (llama_decode(ctx, llama_batch_get_one(tokens + pos, count))) return -2;
        pos += count;
    }
    memcpy(cache, tokens, n * sizeof(*tokens));
    cached = n;
    struct llama_sampler *sampler = llama_sampler_init_greedy();
    int status = -3;
    for (int i=0; i<2048 && i+n < CTX; i++) {
        llama_token token = llama_sampler_sample(sampler, ctx, -1);
        if (llama_vocab_is_eog(vocab, token)) { status=0; break; }
        char part[4096];
        int size = llama_token_to_piece(vocab, token, part, sizeof(part), 0, false);
        if (size < 0) { status=-2; break; }
        if (size) frame(size, part);
        if (llama_decode(ctx, llama_batch_get_one(&token, 1))) { status=-2; break; }
    }
    llama_sampler_free(sampler);
    return status;
}

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    if (!getenv("PK_DEBUG")) llama_log_set(quiet, NULL);
    llama_backend_init();
    struct llama_model_params mp = llama_model_default_params();
    mp.n_gpu_layers = 99;
    struct llama_model *model = llama_model_load_from_file(argv[1], mp);
    if (!model) return 2;
    struct llama_context_params cp = llama_context_default_params();
    cp.n_ctx = CTX;
    cp.n_batch = cp.n_ubatch = BATCH;
    cp.n_threads = cp.n_threads_batch = 4;
    struct llama_context *ctx = llama_init_from_model(model, cp);
    if (!ctx) return 3;
    int32_t n;
    char buf[MAX_BYTES];
    while (fread(&n, 4, 1, stdin) == 1 && n > 0 && n <= MAX_BYTES) {
        if (fread(buf, 1, n, stdin) != n) break;
        int status = generate(ctx, llama_model_get_vocab(model), buf, n);
        frame(status, NULL);
        if (status == -2) break;
    }
    llama_free(ctx);
    llama_model_free(model);
    llama_backend_free();
    return 0;
}
