//
//  GB1Network.h
//  Pantheon
//
//  Handles the HTTPS requests required by Pantheon using raw BSD sockets
//  plus wolfSSL. Tiger's native networking stack cannot negotiate the
//  modern TLS versions required by current HTTPS APIs.
//
//  This is intentionally not a general-purpose HTTP client. It supports
//  complete JSON responses, authenticated and caller-header GET requests,
//  and OpenAI-compatible SSE streaming responses.
//
//  IMPORTANT: every request blocks its calling thread for DNS lookup,
//  TCP connection, TLS negotiation and response handling. Call these
//  methods only from a background thread.
//
//  Requests are serialized internally because the transport maintains one
//  active cancellable socket.
//

#import <Foundation/Foundation.h>

@interface GB1Network : NSObject
{
}

+ (NSData *)postJSONData:(NSData *)jsonData
                  toHost:(NSString *)host
                    port:(int)port
                    path:(NSString *)path
            bearerAPIKey:(NSString *)apiKey
              statusCode:(int *)outStatusCode
                   error:(NSString **)errorMessage;

/* The headers: forms add request headers beside Authorization; nil or empty adds none. */
+ (NSData *)postJSONData:(NSData *)jsonData
                  toHost:(NSString *)host
                    port:(int)port
                    path:(NSString *)path
            bearerAPIKey:(NSString *)apiKey
                 headers:(NSDictionary *)headers
              statusCode:(int *)outStatusCode
                   error:(NSString **)errorMessage;

+ (NSString *)postStreamingJSONData:(NSData *)jsonData
                             toHost:(NSString *)host
                               port:(int)port
                               path:(NSString *)path
                       bearerAPIKey:(NSString *)apiKey
                             target:(id)target
                           selector:(SEL)selector
                         statusCode:(int *)outStatusCode
                              error:(NSString **)errorMessage;

+ (NSString *)postStreamingJSONData:(NSData *)jsonData
                             toHost:(NSString *)host
                               port:(int)port
                               path:(NSString *)path
                       bearerAPIKey:(NSString *)apiKey
                             target:(id)target
                           selector:(SEL)selector
                         toolCalls:(NSArray **)outToolCalls
                         statusCode:(int *)outStatusCode
                              error:(NSString **)errorMessage;

+ (NSString *)postStreamingJSONData:(NSData *)jsonData
                             toHost:(NSString *)host
                               port:(int)port
                               path:(NSString *)path
                       bearerAPIKey:(NSString *)apiKey
                             target:(id)target
                           selector:(SEL)selector
                         toolCalls:(NSArray **)outToolCalls
                             usage:(NSDictionary **)outUsage
                         statusCode:(int *)outStatusCode
                              error:(NSString **)errorMessage;

+ (NSString *)postStreamingJSONData:(NSData *)jsonData
                             toHost:(NSString *)host
                               port:(int)port
                               path:(NSString *)path
                       bearerAPIKey:(NSString *)apiKey
                            headers:(NSDictionary *)headers
                             target:(id)target
                           selector:(SEL)selector
                         toolCalls:(NSArray **)outToolCalls
                             usage:(NSDictionary **)outUsage
                         statusCode:(int *)outStatusCode
                              error:(NSString **)errorMessage;

+ (NSData *)getFromHost:(NSString *)host
                   port:(int)port
                   path:(NSString *)path
           bearerAPIKey:(NSString *)apiKey
             statusCode:(int *)outStatusCode
                  error:(NSString **)errorMessage;

+ (NSData *)getFromHost:(NSString *)host
                   port:(int)port
                   path:(NSString *)path
           bearerAPIKey:(NSString *)apiKey
                headers:(NSDictionary *)headers
             statusCode:(int *)outStatusCode
                  error:(NSString **)errorMessage;

/* The provider's own explanation in an error response body, or nil. */
+ (NSString *)providerErrorMessageFromBody:(NSData *)body;

+ (NSData *)getFromHost:(NSString *)host
                   port:(int)port
                   path:(NSString *)path
                headers:(NSDictionary *)headers
             statusCode:(int *)outStatusCode
                  error:(NSString **)errorMessage;

// Configures the CA trust source used by future TLS connections.  The
// bundled cacert.pem remains the default; an external path is used only
// when explicitly enabled by the application preferences.
+ (void)configureCustomCABundleEnabled:(BOOL)enabled
                                 path:(NSString *)path;

// Validates that a PEM bundle can be loaded by wolfSSL.  This performs
// no network request and is safe to call before storing the preference.
+ (BOOL)validateCABundleAtPath:(NSString *)path
                         error:(NSString **)errorMessage;

/*
 * A cancellation holds for every later request, so Stop ends a whole send
 * (search, retries and reply), until the next operation begins.
 */
+ (void)beginNewOperation;
+ (void)cancelCurrentRequest;

/*
 * Pantheon 2: while set on the calling thread, a connection to a server on
 * this Mac or the local network waits up to 5 minutes for data instead of
 * 12 seconds. Pantheon sets it only around a request to Minerva; every other
 * request keeps 1.1's limits.
 */
+ (void)setPatientLocalReceiveForCurrentThread:(BOOL)patient;

@end
