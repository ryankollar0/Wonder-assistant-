#import "LlamaBridge.h"
#import "llama.h"

#import <stdatomic.h>

/// ChatML, which Qwen2.5 and Qwen3 GGUF builds both understand.
static NSString *WonderChatML(NSString *messagesJSON) {
    NSData *data = [messagesJSON dataUsingEncoding:NSUTF8StringEncoding];
    id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSArray *msgs = [parsed isKindOfClass:[NSArray class]] ? parsed : @[];
    NSMutableString *out = [NSMutableString string];
    BOOL any = NO;
    for (id item in msgs) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *msg = item;
        NSString *role = [msg[@"role"] isKindOfClass:[NSString class]] ? msg[@"role"] : @"user";
        if (!([role isEqualToString:@"system"] || [role isEqualToString:@"user"] || [role isEqualToString:@"assistant"])) {
            role = @"user";
        }
        id content = msg[@"content"];
        NSString *text = @"";
        if ([content isKindOfClass:[NSString class]]) {
            text = content;
        } else if ([content isKindOfClass:[NSArray class]]) {
            NSMutableString *joined = [NSMutableString string];
            for (id part in (NSArray *)content) {
                if ([part isKindOfClass:[NSString class]]) [joined appendString:part];
                else if ([part isKindOfClass:[NSDictionary class]] && [part[@"text"] isKindOfClass:[NSString class]]) [joined appendString:part[@"text"]];
            }
            text = joined;
        }
        [out appendFormat:@"<|im_start|>%@\n%@<|im_end|>\n", role, text];
        any = YES;
    }
    if (!any) {
        [out appendString:@"<|im_start|>user\nHello<|im_end|>\n"];
    }
    [out appendString:@"<|im_start|>assistant\n"];
    return out;
}

@implementation LlamaBridge {
    struct llama_model *_model;
    struct llama_context *_ctx;
    NSString *_loadedPath;
    BOOL _backendReady;
    dispatch_queue_t _queue;
    atomic_int _generation;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queue = dispatch_queue_create("wonder.llama", DISPATCH_QUEUE_SERIAL);
        atomic_store(&_generation, 0);
    }
    return self;
}

- (void)dealloc {
    if (_ctx) llama_free(_ctx);
    if (_model) llama_model_free(_model);
    if (_backendReady) llama_backend_free();
}

- (void)emit:(NSDictionary *)obj {
    NSData *data = [NSJSONSerialization dataWithJSONObject:obj options:0 error:nil];
    if (!data) return;
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    void (^cb)(NSString *) = self.onEvent;
    if (json && cb) cb(json);
}

- (BOOL)stillCurrent:(int)generation {
    return atomic_load(&_generation) == generation;
}

- (void)generateWithId:(NSString *)requestId
          messagesJSON:(NSString *)messagesJSON
             modelPath:(NSString *)modelPath
             maxTokens:(int)maxTokens
           temperature:(float)temperature {
    int generation = atomic_fetch_add(&_generation, 1) + 1;
    NSString *rid = [requestId copy] ?: @"";
    NSString *msgs = [messagesJSON copy] ?: @"[]";
    NSString *path = [modelPath copy] ?: @"";
    int cap = maxTokens < 1 ? 1 : (maxTokens > 1024 ? 1024 : maxTokens);
    float temp = temperature < 0 ? 0 : (temperature > 2 ? 2 : temperature);
    dispatch_async(_queue, ^{
        [self runId:rid messages:msgs path:path maxTokens:cap temperature:temp generation:generation];
    });
}

- (void)stop {
    atomic_fetch_add(&_generation, 1);
}

- (void)runId:(NSString *)requestId
     messages:(NSString *)messagesJSON
         path:(NSString *)modelPath
    maxTokens:(int)maxTokens
  temperature:(float)temperature
   generation:(int)generation {
    self->_busy = YES;
    NSDate *t0 = [NSDate date];
    __block int firstMs = 0;
    NSMutableString *acc = [NSMutableString string];
    struct llama_batch_ext *batch = NULL;
    struct llama_sampler *smpl = NULL;
    llama_token *tokens = NULL;

    [self emit:@{@"type": @"loading", @"id": requestId}];
    if (![self stillCurrent:generation]) {
        [self finishId:requestId text:acc tokens:0 t0:t0 firstMs:0];
        return;
    }
    NSString *loadError = [self ensureModel:modelPath];
    if (loadError) {
        [self emit:@{@"type": @"error", @"id": requestId, @"error": @"load_failed", @"msg": loadError}];
        self->_busy = NO;
        return;
    }
    [self emit:@{@"type": @"loaded", @"id": requestId}];
    if (![self stillCurrent:generation]) {
        [self finishId:requestId text:acc tokens:0 t0:t0 firstMs:0];
        return;
    }

    NSString *prompt = WonderChatML(messagesJSON);
    const char *utf8 = prompt.UTF8String;
    int32_t textLen = (int32_t)strlen(utf8);
    int32_t cap = textLen + 16;
    if (cap < 32) cap = 32;
    tokens = calloc((size_t)cap, sizeof(llama_token));
    const struct llama_vocab *vocab = llama_model_get_vocab(_model);
    int32_t n = llama_tokenize(vocab, utf8, textLen, tokens, cap, true, true);
    if (n < 0) {
        cap = -n + 8;
        free(tokens);
        tokens = calloc((size_t)cap, sizeof(llama_token));
        n = llama_tokenize(vocab, utf8, textLen, tokens, cap, true, true);
    }
    if (n <= 0) {
        free(tokens);
        [self emit:@{@"type": @"error", @"id": requestId, @"error": @"load_failed", @"msg": @"I couldn't read that prompt for the on-device model."}];
        self->_busy = NO;
        return;
    }

    uint32_t nCtx = llama_n_ctx(_ctx);
    int reserve = maxTokens + 8;
    if (reserve > (int)nCtx / 2) reserve = (int)nCtx / 2;
    if (n > (int)nCtx - reserve) {
        int keep = (int)nCtx - reserve;
        if (keep < 8) keep = 8;
        memmove(tokens, tokens + (n - keep), (size_t)keep * sizeof(llama_token));
        n = keep;
    }

    batch = llama_batch_ext_init(_ctx);
    if (!batch) {
        free(tokens);
        [self emit:@{@"type": @"error", @"id": requestId, @"error": @"load_failed", @"msg": @"I couldn't start the on-device model."}];
        self->_busy = NO;
        return;
    }

    int32_t nPast = 0;
    const int32_t chunk = 256;
    for (int32_t i = 0; i < n; ) {
        if (![self stillCurrent:generation]) {
            llama_batch_ext_free(batch);
            free(tokens);
            [self finishId:requestId text:acc tokens:0 t0:t0 firstMs:0];
            return;
        }
        llama_batch_ext_clear(batch);
        int32_t end = i + chunk;
        if (end > n) end = n;
        for (int32_t j = i; j < end; j++) {
            int32_t idx = llama_batch_ext_add_token(batch, 0, tokens[j]);
            if (idx < 0) {
                llama_batch_ext_free(batch);
                free(tokens);
                [self emit:@{@"type": @"error", @"id": requestId, @"error": @"load_failed", @"msg": @"The on-device model rejected the prompt."}];
                self->_busy = NO;
                return;
            }
            llama_pos pos = (llama_pos)nPast;
            llama_batch_ext_set_pos(batch, idx, &pos);
            llama_batch_ext_set_output_logits(batch, idx, j == n - 1);
            nPast++;
        }
        int32_t rc = llama_process(_ctx, LLAMA_PROCESS_TYPE_DECODE, batch);
        if (rc != 0) {
            llama_batch_ext_free(batch);
            free(tokens);
            [self emit:@{@"type": @"error", @"id": requestId, @"error": @"load_failed", @"msg": @"The on-device model stopped while reading the prompt."}];
            self->_busy = NO;
            return;
        }
        i = end;
    }
    free(tokens);
    tokens = NULL;

    struct llama_sampler_chain_params sparams = llama_sampler_chain_default_params();
    smpl = llama_sampler_chain_init(sparams);
    if (temperature < 0.05f) {
        llama_sampler_chain_add(smpl, llama_sampler_init_greedy());
    } else {
        llama_sampler_chain_add(smpl, llama_sampler_init_temp(temperature));
        llama_sampler_chain_add(smpl, llama_sampler_init_dist(LLAMA_DEFAULT_SEED));
    }

    int generated = 0;
    char pieceBuf[256];
    while (generated < maxTokens && [self stillCurrent:generation]) {
        llama_token tok = llama_sampler_sample(smpl, _ctx, -1);
        if (llama_vocab_is_eog(vocab, tok)) break;
        int32_t pieceLen = llama_token_to_piece(vocab, tok, pieceBuf, (int32_t)sizeof(pieceBuf), 0, false);
        if (pieceLen < 0 && -pieceLen < 4096) {
            char *big = malloc((size_t)(-pieceLen));
            if (big) {
                pieceLen = llama_token_to_piece(vocab, tok, big, -pieceLen, 0, false);
                if (pieceLen > 0) {
                    NSString *piece = [[NSString alloc] initWithBytes:big length:(NSUInteger)pieceLen encoding:NSUTF8StringEncoding];
                    if (piece.length) {
                        if (firstMs == 0) firstMs = (int)([[NSDate date] timeIntervalSinceDate:t0] * 1000);
                        [acc appendString:piece];
                        [self emit:@{@"type": @"token", @"id": requestId, @"text": piece}];
                    }
                }
                free(big);
            }
        } else if (pieceLen > 0) {
            NSString *piece = [[NSString alloc] initWithBytes:pieceBuf length:(NSUInteger)pieceLen encoding:NSUTF8StringEncoding];
            if (piece.length) {
                if (firstMs == 0) firstMs = (int)([[NSDate date] timeIntervalSinceDate:t0] * 1000);
                [acc appendString:piece];
                [self emit:@{@"type": @"token", @"id": requestId, @"text": piece}];
            }
        }
        llama_batch_ext_clear(batch);
        int32_t idx = llama_batch_ext_add_token(batch, 0, tok);
        if (idx < 0) break;
        llama_pos pos = (llama_pos)nPast;
        llama_batch_ext_set_pos(batch, idx, &pos);
        llama_batch_ext_set_output_logits(batch, idx, true);
        nPast++;
        if (llama_process(_ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) break;
        generated++;
    }

    llama_sampler_free(smpl);
    llama_batch_ext_free(batch);
    [self finishId:requestId text:acc tokens:generated t0:t0 firstMs:firstMs];
}

- (void)finishId:(NSString *)requestId text:(NSString *)text tokens:(int)tokens t0:(NSDate *)t0 firstMs:(int)firstMs {
    int ms = (int)([[NSDate date] timeIntervalSinceDate:t0] * 1000);
    [self emit:@{
        @"type": @"done",
        @"id": requestId,
        @"text": text ?: @"",
        @"tokens": @(tokens),
        @"ms": @(ms),
        @"firstMs": @(firstMs)
    }];
    self->_busy = NO;
}

- (NSString *)ensureModel:(NSString *)path {
    if (path.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        return @"That model file isn't on this iPhone yet.";
    }
    if (_ctx && _model && [_loadedPath isEqualToString:path]) return nil;
    if (_ctx) { llama_free(_ctx); _ctx = NULL; }
    if (_model) { llama_model_free(_model); _model = NULL; }
    _loadedPath = nil;
    if (!_backendReady) {
        llama_backend_init();
        _backendReady = YES;
    }
    struct llama_model_params mparams = llama_model_default_params();
    mparams.n_gpu_layers = 0;
    _model = llama_model_load_from_file(path.fileSystemRepresentation, mparams);
    if (!_model) return @"I couldn't load the model. Your iPhone may be low on memory. Close other apps, or try the smaller one.";
    struct llama_context_params cparams = llama_context_default_params();
    int threads = (int)MIN(4, MAX(1, (long)[[NSProcessInfo processInfo] processorCount]));
    cparams.n_ctx = 2048;
    cparams.n_batch = 512;
    cparams.n_ubatch = 512;
    cparams.n_threads = threads;
    cparams.n_threads_batch = threads;
    cparams.offload_kqv = false;
    _ctx = llama_init_from_model(_model, cparams);
    if (!_ctx) {
        llama_model_free(_model);
        _model = NULL;
        return @"I couldn't start the model context. Your iPhone may be low on memory.";
    }
    _loadedPath = [path copy];
    return nil;
}

@end
