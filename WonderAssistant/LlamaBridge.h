#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Thin Objective-C wrapper around the llama.cpp C API so Swift never imports llama.h.
@interface LlamaBridge : NSObject

@property (nonatomic, copy, nullable) void (^onEvent)(NSString *json);
@property (atomic, readonly) BOOL busy;

/// Loads `modelPath` if needed and streams tokens for `requestId`. Returns immediately.
- (void)generateWithId:(NSString *)requestId
          messagesJSON:(NSString *)messagesJSON
             modelPath:(NSString *)modelPath
             maxTokens:(int)maxTokens
           temperature:(float)temperature;

/// Stops the in-flight generation. The engine emits a done event with the text so far.
- (void)stop;

@end

NS_ASSUME_NONNULL_END
