//
//  GB1Network.m
//  Pantheon
//
//  HTTP/HTTPS transport update: trusted local endpoints may use plain HTTP;
//  Internet/default API endpoints continue to use wolfSSL TLS.
//

#import "GB1Network.h"
#import "GB1JSON.h"

#define WOLFSSL_USE_OPTIONS_H
#include <wolfssl/options.h>
#include <wolfssl/ssl.h>

#include <sys/types.h>
#include <sys/socket.h>
#include <netdb.h>
#include <netinet/in.h>
#include <unistd.h>
#include <string.h>
#include <stdio.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/time.h>
#include <sys/select.h>

typedef struct {
    int socketFD;
    WOLFSSL_CTX *context;
    WOLFSSL *ssl;
} GB1TLSConnection;

static int gb1ActiveSocketFD = -1;
static volatile int gb1CancellationRequested = 0;
static NSLock *gb1RequestLock = nil;
static NSLock *gb1ConfigurationLock = nil;
static BOOL gb1UseCustomCABundle = NO;
static NSString *gb1CustomCABundlePath = nil;

static void GB1CloseSocketSafely(int socketFD)
{
    if (socketFD < 0) return;
    if (gb1ActiveSocketFD == socketFD) gb1ActiveSocketFD = -1;
    close(socketFD);
}

@interface GB1Network (Private)

+ (int)connectedSocketForHost:(NSString *)host
                         port:(int)port
                        error:(NSString **)errorMessage;

+ (BOOL)socketPeerIsTrustedLocal:(int)socketFD;

+ (BOOL)shouldUseTLSForSocket:(int)socketFD
                         port:(int)port;

+ (BOOL)writeAllData:(NSData *)data
             socketFD:(int)socketFD
                error:(NSString **)errorMessage;

+ (int)readFromSocketFD:(int)socketFD
                  buffer:(unsigned char *)buffer
                  length:(int)length
                cleanEOF:(BOOL *)cleanEOF
                   error:(NSString **)errorMessage;

+ (NSString *)HTTPHostHeaderForHost:(NSString *)host
                               port:(int)port
                             useTLS:(BOOL)useTLS;

+ (BOOL)openTLSConnection:(GB1TLSConnection *)connection
                 socketFD:(int)socketFD
                     host:(NSString *)host
                    error:(NSString **)errorMessage;

+ (void)closeTLSConnection:(GB1TLSConnection *)connection;

+ (BOOL)writeAllData:(NSData *)data
       TLSConnection:(GB1TLSConnection *)connection
               error:(NSString **)errorMessage;

+ (int)readFromTLSConnection:(GB1TLSConnection *)connection
                      buffer:(unsigned char *)buffer
                      length:(int)length
                    cleanEOF:(BOOL *)cleanEOF
                       error:(NSString **)errorMessage;

+ (NSString *)wolfSSLErrorForOperation:(NSString *)operation
                                  ssl:(WOLFSSL *)ssl
                               result:(int)result;

+ (NSData *)buildHTTPRequestWithMethod:(NSString *)method
                                  path:(NSString *)path
                                  host:(NSString *)host
                                  port:(int)port
                                useTLS:(BOOL)useTLS
                          bearerAPIKey:(NSString *)apiKey
                               headers:(NSDictionary *)headers
                              jsonBody:(NSData *)jsonBody;

+ (NSData *)performUnlockedRequestWithMethod:(NSString *)method
                                    jsonData:(NSData *)jsonData
                                      toHost:(NSString *)host
                                        port:(int)port
                                        path:(NSString *)path
                                bearerAPIKey:(NSString *)apiKey
                                     headers:(NSDictionary *)headers
                                  statusCode:(int *)outStatusCode
                                       error:(NSString **)errorMessage;

+ (NSData *)performRequestWithMethod:(NSString *)method
                            jsonData:(NSData *)jsonData
                              toHost:(NSString *)host
                                port:(int)port
                                path:(NSString *)path
                        bearerAPIKey:(NSString *)apiKey
                             headers:(NSDictionary *)headers
                          statusCode:(int *)outStatusCode
                               error:(NSString **)errorMessage;

+ (BOOL)parseHTTPResponse:(NSData *)rawResponse
               statusCode:(int *)outStatusCode
                     body:(NSData **)outBody
                    error:(NSString **)errorMessage;

+ (NSData *)dechunkBody:(NSData *)chunkedData
                  error:(NSString **)errorMessage;

+ (void)deliverStreamingText:(NSString *)text
                      target:(id)target
                    selector:(SEL)selector;

+ (BOOL)consumeSSEData:(NSData *)data
               pending:(NSMutableData *)pending
             fullReply:(NSMutableString *)fullReply
                target:(id)target
              selector:(SEL)selector
        deliveryBuffer:(NSMutableString *)deliveryBuffer
          lastDelivery:(CFAbsoluteTime *)lastDelivery
     toolCallFragments:(NSMutableDictionary *)toolCallFragments
           usageResult:(NSMutableDictionary *)usageResult
                  done:(BOOL *)done;

@end

@implementation GB1Network

+ (void)initialize
{
    if (self == [GB1Network class]) {
        if (gb1RequestLock == nil) {
            gb1RequestLock = [[NSLock alloc] init];
        }
        if (gb1ConfigurationLock == nil) {
            gb1ConfigurationLock = [[NSLock alloc] init];
        }
        wolfSSL_Init();
    }
}

+ (void)configureCustomCABundleEnabled:(BOOL)enabled
                                 path:(NSString *)path
{
    [gb1ConfigurationLock lock];

    gb1UseCustomCABundle = enabled;
    [gb1CustomCABundlePath release];
    gb1CustomCABundlePath = nil;

    if (enabled && path != nil && [path length] > 0) {
        gb1CustomCABundlePath = [path copy];
    }

    [gb1ConfigurationLock unlock];
}

+ (BOOL)validateCABundleAtPath:(NSString *)path
                         error:(NSString **)errorMessage
{
    if (path == nil || [path length] == 0) {
        if (errorMessage != NULL) {
            *errorMessage = @"No CA certificate bundle was selected";
        }
        return NO;
    }

    BOOL isDirectory = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:path
                                               isDirectory:&isDirectory] ||
        isDirectory ||
        ![[NSFileManager defaultManager] isReadableFileAtPath:path]) {
        if (errorMessage != NULL) {
            *errorMessage = [NSString stringWithFormat:
                @"The CA certificate bundle '%@' is not a readable file", path];
        }
        return NO;
    }

    WOLFSSL_CTX *context = wolfSSL_CTX_new(wolfTLS_client_method());
    if (context == NULL) {
        if (errorMessage != NULL) {
            *errorMessage = @"Failed to create a wolfSSL context while validating the CA bundle";
        }
        return NO;
    }

    int result = wolfSSL_CTX_load_verify_locations(
        context, [path fileSystemRepresentation], NULL);
    wolfSSL_CTX_free(context);

    if (result != SSL_SUCCESS) {
        if (errorMessage != NULL) {
            *errorMessage = [NSString stringWithFormat:
                @"wolfSSL could not load certificates from '%@'", path];
        }
        return NO;
    }

    return YES;
}

+ (NSData *)postJSONData:(NSData *)jsonData
                  toHost:(NSString *)host
                    port:(int)port
                    path:(NSString *)path
            bearerAPIKey:(NSString *)apiKey
              statusCode:(int *)outStatusCode
                   error:(NSString **)errorMessage
{
    return [self postJSONData:jsonData toHost:host port:port path:path
                 bearerAPIKey:apiKey headers:nil
                   statusCode:outStatusCode error:errorMessage];
}

+ (NSData *)postJSONData:(NSData *)jsonData
                  toHost:(NSString *)host
                    port:(int)port
                    path:(NSString *)path
            bearerAPIKey:(NSString *)apiKey
                 headers:(NSDictionary *)headers
              statusCode:(int *)outStatusCode
                   error:(NSString **)errorMessage
{
    return [self performRequestWithMethod:@"POST"
                                 jsonData:jsonData
                                   toHost:host
                                     port:port
                                     path:path
                             bearerAPIKey:apiKey
                                  headers:headers
                               statusCode:outStatusCode
                                    error:errorMessage];
}

+ (NSData *)getFromHost:(NSString *)host
                   port:(int)port
                   path:(NSString *)path
           bearerAPIKey:(NSString *)apiKey
             statusCode:(int *)outStatusCode
                  error:(NSString **)errorMessage
{
    return [self getFromHost:host port:port path:path
                bearerAPIKey:apiKey headers:nil
                  statusCode:outStatusCode error:errorMessage];
}

/* OpenAI-style {"error":{"message":...}}, or {"error":"..."}. Any provider. */
+ (NSString *)providerErrorMessageFromBody:(NSData *)body
{
    NSString *parseError = nil;
    id parsed, error, message;

    if (body == nil || [body length] == 0) return nil;
    parsed = [GB1JSON parseJSONData:body error:&parseError];
    if (![parsed isKindOfClass:[NSDictionary class]]) return nil;
    error = [(NSDictionary *)parsed objectForKey:@"error"];
    message = [error isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)error objectForKey:@"message"] : error;
    if (![message isKindOfClass:[NSString class]] || [(NSString *)message length] == 0) return nil;
    if ([(NSString *)message length] > 1000) return [[(NSString *)message substringToIndex:1000] stringByAppendingString:@"..."];
    return message;
}

+ (NSData *)getFromHost:(NSString *)host
                   port:(int)port
                   path:(NSString *)path
           bearerAPIKey:(NSString *)apiKey
                headers:(NSDictionary *)headers
             statusCode:(int *)outStatusCode
                  error:(NSString **)errorMessage
{
    return [self performRequestWithMethod:@"GET"
                                 jsonData:nil
                                   toHost:host
                                     port:port
                                     path:path
                             bearerAPIKey:apiKey
                                  headers:headers
                               statusCode:outStatusCode
                                    error:errorMessage];
}

+ (NSData *)getFromHost:(NSString *)host
                   port:(int)port
                   path:(NSString *)path
                headers:(NSDictionary *)headers
             statusCode:(int *)outStatusCode
                  error:(NSString **)errorMessage
{
    return [self performRequestWithMethod:@"GET"
                                 jsonData:nil
                                   toHost:host
                                     port:port
                                     path:path
                             bearerAPIKey:nil
                                  headers:headers
                               statusCode:outStatusCode
                                    error:errorMessage];
}

+ (NSString *)wolfSSLErrorForOperation:(NSString *)operation
                                  ssl:(WOLFSSL *)ssl
                               result:(int)result
{
    int wolfError;
    char errorBuffer[WOLFSSL_MAX_ERROR_SZ];

    if (ssl == NULL) {
        return [NSString stringWithFormat:@"%@ failed", operation];
    }

    wolfError = wolfSSL_get_error(ssl, result);
    memset(errorBuffer, 0, sizeof errorBuffer);
    wolfSSL_ERR_error_string((unsigned long)wolfError, errorBuffer);

    {
        NSString *wolfText = [NSString stringWithUTF8String:errorBuffer];
        NSString *lower = (wolfText != nil ? [wolfText lowercaseString] : @"");
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        if (now < 1577836800.0 ||
            [lower rangeOfString:@"expired"].location != NSNotFound ||
            [lower rangeOfString:@"date"].location != NSNotFound ||
            [lower rangeOfString:@"not yet valid"].location != NSNotFound) {
            return [NSString stringWithFormat:
                @"%@ failed because certificate date validation did not succeed. Check your Mac's date and time; older Macs with exhausted PRAM batteries can start with an incorrect date. (wolfSSL error %d: %s)",
                operation, wolfError, errorBuffer];
        }
    }

    if (errno != 0) {
        return [NSString stringWithFormat:
            @"%@ failed (wolfSSL error %d: %s; socket error: %s)",
            operation, wolfError, errorBuffer, strerror(errno)];
    }

    return [NSString stringWithFormat:
        @"%@ failed (wolfSSL error %d: %s)",
        operation, wolfError, errorBuffer];
}

+ (BOOL)openTLSConnection:(GB1TLSConnection *)connection
                 socketFD:(int)socketFD
                     host:(NSString *)host
                    error:(NSString **)errorMessage
{
    NSString *caPath = nil;
    BOOL usingCustomCA = NO;
    const char *hostUTF8;
    int hostLength;
    int result;

    if (connection == NULL) {
        if (errorMessage != NULL) {
            *errorMessage = @"Internal TLS connection error";
        }
        return NO;
    }

    memset(connection, 0, sizeof *connection);
    connection->socketFD = socketFD;

    [gb1ConfigurationLock lock];
    usingCustomCA = gb1UseCustomCABundle;
    if (usingCustomCA && gb1CustomCABundlePath != nil) {
        caPath = [gb1CustomCABundlePath copy];
    }
    [gb1ConfigurationLock unlock];

    if (!usingCustomCA) {
        caPath = [[[NSBundle mainBundle] pathForResource:@"cacert" ofType:@"pem"] copy];
    }

    if (caPath == nil || [caPath length] == 0) {
        if (errorMessage != NULL) {
            *errorMessage = usingCustomCA
                ? @"Custom CA bundle is enabled, but no certificate file is configured"
                : @"The bundled CA certificate file cacert.pem could not be found";
        }
        [caPath release];
        return NO;
    }

    connection->context = wolfSSL_CTX_new(wolfTLS_client_method());
    if (connection->context == NULL) {
        if (errorMessage != NULL) {
            *errorMessage = @"Failed to create the wolfSSL client context";
        }
        [caPath release];
        return NO;
    }

    wolfSSL_CTX_set_verify(connection->context, WOLFSSL_VERIFY_PEER, NULL);

    result = wolfSSL_CTX_load_verify_locations(
        connection->context, [caPath fileSystemRepresentation], NULL);
    if (result != SSL_SUCCESS) {
        if (errorMessage != NULL) {
            *errorMessage = [NSString stringWithFormat:
                usingCustomCA
                    ? @"Failed to load the selected custom CA certificates from '%@'. Choose another bundle or disable Custom CA Bundle in Preferences."
                    : @"Failed to load the bundled CA certificates from '%@'",
                caPath];
        }
        [caPath release];
        [self closeTLSConnection:connection];
        return NO;
    }

    [caPath release];
    connection->ssl = wolfSSL_new(connection->context);
    if (connection->ssl == NULL) {
        if (errorMessage != NULL) {
            *errorMessage = @"Failed to create the wolfSSL session";
        }
        [self closeTLSConnection:connection];
        return NO;
    }

    hostUTF8 = [host UTF8String];
    hostLength = (int)strlen(hostUTF8);

    result = wolfSSL_UseSNI(connection->ssl,
                            WOLFSSL_SNI_HOST_NAME,
                            (void *)hostUTF8,
                            (unsigned short)hostLength);
    if (result != SSL_SUCCESS) {
        if (errorMessage != NULL) {
            *errorMessage = @"Failed to configure TLS Server Name Indication";
        }
        [self closeTLSConnection:connection];
        return NO;
    }

    result = wolfSSL_check_domain_name(connection->ssl, hostUTF8);
    if (result != SSL_SUCCESS) {
        if (errorMessage != NULL) {
            *errorMessage = @"Failed to configure TLS hostname verification";
        }
        [self closeTLSConnection:connection];
        return NO;
    }

    result = wolfSSL_set_fd(connection->ssl, socketFD);
    if (result != SSL_SUCCESS) {
        if (errorMessage != NULL) {
            *errorMessage = @"Failed to attach the socket to wolfSSL";
        }
        [self closeTLSConnection:connection];
        return NO;
    }

    errno = 0;
    result = wolfSSL_connect(connection->ssl);
    if (result != SSL_SUCCESS) {
        if (errorMessage != NULL) {
            if (gb1CancellationRequested) {
                *errorMessage = @"Request cancelled";
            } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
                *errorMessage = @"TLS handshake timed out";
            } else {
                *errorMessage = [self wolfSSLErrorForOperation:@"TLS handshake"
                                                           ssl:connection->ssl
                                                        result:result];
            }
        }
        [self closeTLSConnection:connection];
        return NO;
    }

    return YES;
}

+ (void)closeTLSConnection:(GB1TLSConnection *)connection
{
    if (connection == NULL) {
        return;
    }

    if (connection->ssl != NULL) {
        if (!gb1CancellationRequested) {
            wolfSSL_shutdown(connection->ssl);
        }
        wolfSSL_free(connection->ssl);
        connection->ssl = NULL;
    }

    if (connection->context != NULL) {
        wolfSSL_CTX_free(connection->context);
        connection->context = NULL;
    }
}

+ (BOOL)writeAllData:(NSData *)data
       TLSConnection:(GB1TLSConnection *)connection
               error:(NSString **)errorMessage
{
    const unsigned char *bytes;
    unsigned int totalLength;
    unsigned int offset;

    if (connection == NULL || connection->ssl == NULL) {
        if (errorMessage != NULL) {
            *errorMessage = @"Internal TLS write error";
        }
        return NO;
    }

    bytes = (const unsigned char *)[data bytes];
    totalLength = (unsigned int)[data length];
    offset = 0;

    while (offset < totalLength) {
        int result;
        int wolfError;

        if (gb1CancellationRequested) {
            if (errorMessage != NULL) {
                *errorMessage = @"Request cancelled";
            }
            return NO;
        }

        errno = 0;
        result = wolfSSL_write(connection->ssl,
                               bytes + offset,
                               (int)(totalLength - offset));
        if (result > 0) {
            offset += (unsigned int)result;
            continue;
        }

        wolfError = wolfSSL_get_error(connection->ssl, result);
        if (wolfError == WOLFSSL_ERROR_WANT_READ ||
            wolfError == WOLFSSL_ERROR_WANT_WRITE) {
            continue;
        }

        if (errorMessage != NULL) {
            if (errno == EAGAIN || errno == EWOULDBLOCK) {
                *errorMessage = @"Request timed out while sending data";
            } else {
                *errorMessage = [self wolfSSLErrorForOperation:@"TLS write"
                                                           ssl:connection->ssl
                                                        result:result];
            }
        }
        return NO;
    }

    return YES;
}

+ (int)readFromTLSConnection:(GB1TLSConnection *)connection
                      buffer:(unsigned char *)buffer
                      length:(int)length
                    cleanEOF:(BOOL *)cleanEOF
                       error:(NSString **)errorMessage
{
    int result;
    int wolfError;

    if (cleanEOF != NULL) {
        *cleanEOF = NO;
    }

    for (;;) {
        if (gb1CancellationRequested) {
            if (errorMessage != NULL) {
                *errorMessage = @"Request cancelled";
            }
            return -1;
        }

        errno = 0;
        result = wolfSSL_read(connection->ssl, buffer, length);
        if (result > 0) {
            return result;
        }

        wolfError = wolfSSL_get_error(connection->ssl, result);

        if (wolfError == WOLFSSL_ERROR_WANT_READ ||
            wolfError == WOLFSSL_ERROR_WANT_WRITE) {
            continue;
        }

        if (wolfError == WOLFSSL_ERROR_ZERO_RETURN ||
            result == 0) {
            if (cleanEOF != NULL) {
                *cleanEOF = YES;
            }
            return 0;
        }

        if (errorMessage != NULL) {
            if (errno == EAGAIN || errno == EWOULDBLOCK) {
                *errorMessage = @"Request timed out waiting for data";
            } else {
                *errorMessage = [self wolfSSLErrorForOperation:@"TLS read"
                                                           ssl:connection->ssl
                                                        result:result];
            }
        }
        return -1;
    }
}


+ (BOOL)socketPeerIsTrustedLocal:(int)socketFD
{
    struct sockaddr_storage storage;
    socklen_t storageLength;

    memset(&storage, 0, sizeof storage);
    storageLength = (socklen_t)sizeof storage;

    if (getpeername(socketFD, (struct sockaddr *)&storage, &storageLength) != 0) {
        return NO;
    }

    if (storage.ss_family == AF_INET) {
        const struct sockaddr_in *address;
        const unsigned char *bytes;

        address = (const struct sockaddr_in *)&storage;
        bytes = (const unsigned char *)&address->sin_addr.s_addr;

        if (bytes[0] == 10) return YES;
        if (bytes[0] == 127) return YES;
        if (bytes[0] == 169 && bytes[1] == 254) return YES;
        if (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) return YES;
        if (bytes[0] == 192 && bytes[1] == 168) return YES;
        if (bytes[0] == 100 && bytes[1] >= 64 && bytes[1] <= 127) return YES;

        return NO;
    }

    if (storage.ss_family == AF_INET6) {
        const struct sockaddr_in6 *address6;
        const unsigned char *bytes6;
        int i;
        BOOL loopback;

        address6 = (const struct sockaddr_in6 *)&storage;
        bytes6 = (const unsigned char *)&address6->sin6_addr;

        loopback = YES;
        for (i = 0; i < 15; i++) {
            if (bytes6[i] != 0) {
                loopback = NO;
                break;
            }
        }
        if (loopback && bytes6[15] == 1) return YES;

        /* fc00::/7 -- IPv6 unique-local addresses. */
        if ((bytes6[0] & 0xFE) == 0xFC) return YES;

        /* fe80::/10 -- IPv6 link-local addresses. */
        if (bytes6[0] == 0xFE && (bytes6[1] & 0xC0) == 0x80) return YES;

        return NO;
    }

    return NO;
}

+ (BOOL)shouldUseTLSForSocket:(int)socketFD
                         port:(int)port
{
    BOOL customCAEnabled;

    /* Standard HTTP is always plain; common HTTPS ports remain explicitly TLS. */
    if (port == 80) return NO;
    if (port == 443 || port == 8443 || port == 9443) return YES;

    /* A deliberately selected CA bundle is evidence that TLS is intended. */
    [gb1ConfigurationLock lock];
    customCAEnabled = gb1UseCustomCABundle;
    [gb1ConfigurationLock unlock];
    if (customCAEnabled) return YES;

    /*
     * Pantheon's public API predates an explicit scheme argument.  Preserve
     * existing HTTPS behaviour for public endpoints, while allowing the
     * conventional local-LLM case (localhost/private LAN + non-TLS port) to
     * use plain HTTP without changing every historical caller.
     */
    if ([self socketPeerIsTrustedLocal:socketFD]) return NO;

    return YES;
}

+ (BOOL)writeAllData:(NSData *)data
             socketFD:(int)socketFD
                error:(NSString **)errorMessage
{
    const unsigned char *bytes;
    unsigned int totalLength;
    unsigned int offset;

    bytes = (const unsigned char *)[data bytes];
    totalLength = (unsigned int)[data length];
    offset = 0;

    while (offset < totalLength) {
        ssize_t result;

        if (gb1CancellationRequested) {
            if (errorMessage != NULL) *errorMessage = @"Request cancelled";
            return NO;
        }

        errno = 0;
        result = send(socketFD,
                      bytes + offset,
                      (size_t)(totalLength - offset),
                      0);

        if (result > 0) {
            offset += (unsigned int)result;
            continue;
        }

        if (result < 0 && errno == EINTR) continue;

        if (errorMessage != NULL) {
            if (errno == EAGAIN || errno == EWOULDBLOCK) {
                *errorMessage = @"Request timed out while sending data";
            } else {
                *errorMessage = [NSString stringWithFormat:
                    @"Socket write failed: %s", strerror(errno)];
            }
        }
        return NO;
    }

    return YES;
}

+ (int)readFromSocketFD:(int)socketFD
                  buffer:(unsigned char *)buffer
                  length:(int)length
                cleanEOF:(BOOL *)cleanEOF
                   error:(NSString **)errorMessage
{
    ssize_t result;

    if (cleanEOF != NULL) *cleanEOF = NO;

    for (;;) {
        if (gb1CancellationRequested) {
            if (errorMessage != NULL) *errorMessage = @"Request cancelled";
            return -1;
        }

        errno = 0;
        result = recv(socketFD, buffer, (size_t)length, 0);

        if (result > 0) return (int)result;

        if (result == 0) {
            if (cleanEOF != NULL) *cleanEOF = YES;
            return 0;
        }

        if (errno == EINTR) continue;

        if (errorMessage != NULL) {
            if (errno == EAGAIN || errno == EWOULDBLOCK) {
                *errorMessage = @"Request timed out waiting for data";
            } else {
                *errorMessage = [NSString stringWithFormat:
                    @"Socket read failed: %s", strerror(errno)];
            }
        }
        return -1;
    }
}

+ (NSString *)HTTPHostHeaderForHost:(NSString *)host
                               port:(int)port
                             useTLS:(BOOL)useTLS
{
    NSString *authorityHost;
    BOOL needsPort;

    authorityHost = host;

    if ([host rangeOfString:@":"].location != NSNotFound &&
        ![host hasPrefix:@"["]) {
        authorityHost = [NSString stringWithFormat:@"[%@]", host];
    }

    needsPort = (useTLS ? (port != 443) : (port != 80));
    if (needsPort) {
        return [NSString stringWithFormat:@"%@:%d", authorityHost, port];
    }

    return authorityHost;
}

+ (void)deliverStreamingText:(NSString *)text
                      target:(id)target
                    selector:(SEL)selector
{
    NSString *fragment;

    if (target == nil || selector == NULL || [text length] == 0) {
        return;
    }

    fragment = [text copy];
    [target performSelector:selector withObject:fragment];
    [fragment release];
}

+ (BOOL)consumeSSEData:(NSData *)data
               pending:(NSMutableData *)pending
             fullReply:(NSMutableString *)fullReply
                target:(id)target
              selector:(SEL)selector
        deliveryBuffer:(NSMutableString *)deliveryBuffer
          lastDelivery:(CFAbsoluteTime *)lastDelivery
     toolCallFragments:(NSMutableDictionary *)toolCallFragments
           usageResult:(NSMutableDictionary *)usageResult
                  done:(BOOL *)done
{
    [pending appendData:data];

    while ([pending length] > 0) {
        const unsigned char *bytes;
        unsigned int length;
        unsigned int lineEnd;
        unsigned int contentLength;
        BOOL found;
        NSData *lineData;
        NSString *line;
        NSString *payload;
        NSData *payloadData;
        NSString *parseError;
        id parsed;
        NSArray *choices;
        NSDictionary *choice;
        NSDictionary *delta;
        NSString *content;
        NSArray *deltaToolCalls;
        CFAbsoluteTime now;

        bytes = (const unsigned char *)[pending bytes];
        length = (unsigned int)[pending length];
        lineEnd = 0;
        found = NO;

        for (lineEnd = 0; lineEnd < length; lineEnd++) {
            if (bytes[lineEnd] == '\n') {
                found = YES;
                break;
            }
        }
        if (!found) {
            break;
        }

        contentLength = lineEnd;
        if (contentLength > 0 && bytes[contentLength - 1] == '\r') {
            contentLength--;
        }

        lineData = [NSData dataWithBytes:bytes length:contentLength];
        line = [[[NSString alloc] initWithData:lineData
                                      encoding:NSUTF8StringEncoding] autorelease];
        [pending replaceBytesInRange:NSMakeRange(0, lineEnd + 1)
                           withBytes:NULL
                              length:0];

        if (![line hasPrefix:@"data:"]) {
            continue;
        }

        payload = [line substringFromIndex:5];
        while ([payload hasPrefix:@" "]) {
            payload = [payload substringFromIndex:1];
        }

        if ([payload isEqualToString:@"[DONE]"]) {
            *done = YES;
            break;
        }

        payloadData = [payload dataUsingEncoding:NSUTF8StringEncoding];
        parseError = nil;
        parsed = [GB1JSON parseJSONData:payloadData error:&parseError];
        if (![parsed isKindOfClass:[NSDictionary class]]) {
            continue;
        }

        {
            id usage = [(NSDictionary *)parsed objectForKey:@"usage"];
            if ([usage isKindOfClass:[NSDictionary class]] && usageResult != nil) {
                [usageResult setDictionary:(NSDictionary *)usage];
                /* Pantheon 2: Minerva's timing figures arrive beside usage. */
                id minervaStats = [(NSDictionary *)parsed objectForKey:@"minerva"];
                if ([minervaStats isKindOfClass:[NSDictionary class]]) {
                    [usageResult setObject:minervaStats forKey:@"minerva"];
                }
            }
        }

        /*
         * Pantheon 2: Minerva's prompt-reading progress, sent only when the
         * request asked for it. Other servers never send this object.
         */
        if ([[(NSDictionary *)parsed objectForKey:@"object"] isEqual:@"minerva.progress"]) {
            if (target != nil && [target respondsToSelector:@selector(streamingProgress:)]) {
                [target performSelector:@selector(streamingProgress:) withObject:parsed];
            }
            continue;
        }

        choices = [(NSDictionary *)parsed objectForKey:@"choices"];
        if (![choices isKindOfClass:[NSArray class]] || [choices count] == 0) {
            continue;
        }

        choice = [choices objectAtIndex:0];
        delta = [choice objectForKey:@"delta"];

        /*
         * OpenAI-compatible streamed tool calls arrive as fragments. Preserve
         * them by their integer index and concatenate id/name/arguments pieces.
         * This is deliberately transport-level and provider-neutral.
         */
        deltaToolCalls = [delta objectForKey:@"tool_calls"];
        if ([deltaToolCalls isKindOfClass:[NSArray class]]) {
            unsigned int toolDeltaIndex;
            for (toolDeltaIndex = 0; toolDeltaIndex < [deltaToolCalls count]; toolDeltaIndex++) {
                NSDictionary *toolDelta = [deltaToolCalls objectAtIndex:toolDeltaIndex];
                NSNumber *indexNumber = [toolDelta objectForKey:@"index"];
                if (![indexNumber isKindOfClass:[NSNumber class]]) {
                    indexNumber = [NSNumber numberWithUnsignedInt:toolDeltaIndex];
                }

                NSMutableDictionary *fragment =
                    [toolCallFragments objectForKey:indexNumber];
                if (fragment == nil) {
                    fragment = [NSMutableDictionary dictionary];
                    [fragment setObject:[NSMutableString string] forKey:@"id"];
                    [fragment setObject:[NSMutableString string] forKey:@"name"];
                    [fragment setObject:[NSMutableString string] forKey:@"arguments"];
                    [toolCallFragments setObject:fragment forKey:indexNumber];
                }

                NSString *identifier = [toolDelta objectForKey:@"id"];
                if ([identifier isKindOfClass:[NSString class]] && [identifier length] > 0) {
                    [[fragment objectForKey:@"id"] appendString:identifier];
                }

                NSDictionary *functionDelta = [toolDelta objectForKey:@"function"];
                if ([functionDelta isKindOfClass:[NSDictionary class]]) {
                    NSString *nameFragment = [functionDelta objectForKey:@"name"];
                    NSString *argumentFragment = [functionDelta objectForKey:@"arguments"];
                    if ([nameFragment isKindOfClass:[NSString class]]) {
                        [[fragment objectForKey:@"name"] appendString:nameFragment];
                    }
                    if ([argumentFragment isKindOfClass:[NSString class]]) {
                        [[fragment objectForKey:@"arguments"] appendString:argumentFragment];
                    }
                }
            }
        }

        content = [delta objectForKey:@"content"];
        if ([content isKindOfClass:[NSString class]] && [content length] > 0) {
            [fullReply appendString:content];
            [deliveryBuffer appendString:content];

            now = CFAbsoluteTimeGetCurrent();
            if ([deliveryBuffer length] >= 96 || (now - *lastDelivery) >= 0.10) {
                NSString *batch;
                batch = [[deliveryBuffer copy] autorelease];
                [deliveryBuffer setString:@""];
                *lastDelivery = now;
                [self deliverStreamingText:batch target:target selector:selector];
            }
        }
    }

    return YES;
}

+ (NSString *)postStreamingJSONData:(NSData *)jsonData
                             toHost:(NSString *)host
                               port:(int)port
                               path:(NSString *)path
                       bearerAPIKey:(NSString *)apiKey
                             target:(id)target
                           selector:(SEL)selector
                         statusCode:(int *)outStatusCode
                              error:(NSString **)errorMessage
{
    return [self postStreamingJSONData:jsonData
                                toHost:host
                                  port:port
                                  path:path
                          bearerAPIKey:apiKey
                                target:target
                              selector:selector
                            toolCalls:NULL
                                usage:NULL
                            statusCode:outStatusCode
                                 error:errorMessage];
}

+ (NSString *)postStreamingJSONData:(NSData *)jsonData
                             toHost:(NSString *)host
                               port:(int)port
                               path:(NSString *)path
                       bearerAPIKey:(NSString *)apiKey
                             target:(id)target
                           selector:(SEL)selector
                         toolCalls:(NSArray **)outToolCalls
                         statusCode:(int *)outStatusCode
                              error:(NSString **)errorMessage
{
    return [self postStreamingJSONData:jsonData
                                toHost:host
                                  port:port
                                  path:path
                          bearerAPIKey:apiKey
                                target:target
                              selector:selector
                            toolCalls:outToolCalls
                                usage:NULL
                            statusCode:outStatusCode
                                 error:errorMessage];
}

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
                              error:(NSString **)errorMessage
{
    return [self postStreamingJSONData:jsonData toHost:host port:port path:path
                          bearerAPIKey:apiKey headers:nil
                                target:target selector:selector
                             toolCalls:outToolCalls usage:outUsage
                            statusCode:outStatusCode error:errorMessage];
}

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
                              error:(NSString **)errorMessage
{
    int socketFD;
    GB1TLSConnection tls;
    BOOL useTLS;
    NSData *requestData;
    NSMutableData *wire;
    NSMutableData *ssePending;
    NSMutableString *fullReply;
    NSMutableString *deliveryBuffer;
    NSMutableDictionary *toolCallFragments;
    NSMutableDictionary *usageResult;
    CFAbsoluteTime lastDelivery;
    BOOL headersParsed;
    BOOL chunked;
    BOOL done;
    unsigned int bodyOffset;
    unsigned int chunkCursor;
    unsigned int chunkRemaining;
    int statusCode;
    unsigned char readBuffer[8192];
    NSString *readError;
    BOOL cleanEOF;

    if (outStatusCode != NULL) {
        *outStatusCode = 0;
    }
    if (outUsage != NULL) *outUsage = nil;
    if (errorMessage != NULL) {
        *errorMessage = nil;
    }
    if (outToolCalls != NULL) {
        *outToolCalls = nil;
    }

    [gb1RequestLock lock];
    if (gb1CancellationRequested) {
        [gb1RequestLock unlock];
        if (errorMessage != NULL) *errorMessage = @"Request cancelled";
        return nil;
    }

    socketFD = [self connectedSocketForHost:host port:port error:errorMessage];
    if (socketFD < 0) {
        [gb1RequestLock unlock];
        return nil;
    }
    gb1ActiveSocketFD = socketFD;
    memset(&tls, 0, sizeof tls);
    useTLS = [self shouldUseTLSForSocket:socketFD port:port];

    if (useTLS && ![self openTLSConnection:&tls
                                socketFD:socketFD
                                    host:host
                                   error:errorMessage]) {
        GB1CloseSocketSafely(socketFD);
        [gb1RequestLock unlock];
        return nil;
    }

    requestData = [self buildHTTPRequestWithMethod:@"POST"
                                              path:path
                                              host:host
                                              port:port
                                            useTLS:useTLS
                                      bearerAPIKey:apiKey
                                           headers:headers
                                          jsonBody:jsonData];

    if (useTLS) {
        if (![self writeAllData:requestData TLSConnection:&tls error:errorMessage]) {
            [self closeTLSConnection:&tls];
            GB1CloseSocketSafely(socketFD);
            [gb1RequestLock unlock];
            return nil;
        }
    } else {
        if (![self writeAllData:requestData socketFD:socketFD error:errorMessage]) {
            GB1CloseSocketSafely(socketFD);
            [gb1RequestLock unlock];
            return nil;
        }
    }

    wire = [NSMutableData data];
    ssePending = [NSMutableData data];
    fullReply = [NSMutableString string];
    deliveryBuffer = [NSMutableString string];
    toolCallFragments = [NSMutableDictionary dictionary];
    usageResult = [NSMutableDictionary dictionary];
    lastDelivery = CFAbsoluteTimeGetCurrent();

    headersParsed = NO;
    chunked = NO;
    done = NO;
    bodyOffset = 0;
    chunkCursor = 0;
    chunkRemaining = 0;
    statusCode = 0;
    readError = nil;
    cleanEOF = NO;

    while (!gb1CancellationRequested && !done) {
        int bytesRead;

        if (useTLS) {
            bytesRead = [self readFromTLSConnection:&tls
                                             buffer:readBuffer
                                             length:(int)sizeof readBuffer
                                           cleanEOF:&cleanEOF
                                              error:&readError];
        } else {
            bytesRead = [self readFromSocketFD:socketFD
                                        buffer:readBuffer
                                        length:(int)sizeof readBuffer
                                      cleanEOF:&cleanEOF
                                         error:&readError];
        }
        if (bytesRead <= 0) {
            break;
        }

        [wire appendBytes:readBuffer length:(unsigned int)bytesRead];

        if (!headersParsed) {
            const unsigned char *bytes;
            unsigned int length;
            unsigned int i;
            unsigned int headerEnd;
            NSData *headerData;
            NSString *headerString;
            NSScanner *scanner;

            bytes = (const unsigned char *)[wire bytes];
            length = (unsigned int)[wire length];
            headerEnd = 0;

            for (i = 0; i + 3 < length; i++) {
                if (bytes[i] == '\r' && bytes[i + 1] == '\n' &&
                    bytes[i + 2] == '\r' && bytes[i + 3] == '\n') {
                    headerEnd = i + 4;
                    break;
                }
            }
            if (headerEnd == 0) {
                continue;
            }

            headerData = [NSData dataWithBytes:bytes length:headerEnd];
            headerString = [[[NSString alloc] initWithData:headerData
                                                   encoding:NSISOLatin1StringEncoding] autorelease];
            scanner = [NSScanner scannerWithString:headerString];
            [scanner scanUpToString:@" " intoString:NULL];
            [scanner scanString:@" " intoString:NULL];
            [scanner scanInt:&statusCode];

            chunked = ([headerString rangeOfString:@"Transfer-Encoding: chunked"
                                           options:NSCaseInsensitiveSearch].location != NSNotFound);
            headersParsed = YES;
            bodyOffset = headerEnd;
            chunkCursor = headerEnd;

            if (outStatusCode != NULL) {
                *outStatusCode = statusCode;
            }
        }

        if (statusCode < 200 || statusCode >= 300) {
            continue;
        }

        if (!chunked) {
            unsigned int currentLength;

            currentLength = (unsigned int)[wire length];
            if (bodyOffset < currentLength) {
                NSData *newBody;

                newBody = [NSData dataWithBytes:
                    ((const unsigned char *)[wire bytes]) + bodyOffset
                                           length:currentLength - bodyOffset];

                [self consumeSSEData:newBody
                             pending:ssePending
                           fullReply:fullReply
                              target:target
                            selector:selector
                      deliveryBuffer:deliveryBuffer
                        lastDelivery:&lastDelivery
                   toolCallFragments:toolCallFragments
                         usageResult:usageResult
                                done:&done];
                bodyOffset = currentLength;
            }
        } else {
            while (!done) {
                const unsigned char *bytes;
                unsigned int length;

                bytes = (const unsigned char *)[wire bytes];
                length = (unsigned int)[wire length];

                if (chunkRemaining == 0) {
                    unsigned int lineEnd;
                    BOOL foundLine;
                    NSData *sizeData;
                    NSString *sizeString;
                    NSScanner *sizeScanner;
                    unsigned int parsedSize;

                    lineEnd = chunkCursor;
                    foundLine = NO;

                    while (lineEnd + 1 < length) {
                        if (bytes[lineEnd] == '\r' && bytes[lineEnd + 1] == '\n') {
                            foundLine = YES;
                            break;
                        }
                        lineEnd++;
                    }
                    if (!foundLine) {
                        break;
                    }

                    sizeData = [NSData dataWithBytes:bytes + chunkCursor
                                             length:lineEnd - chunkCursor];
                    sizeString = [[[NSString alloc] initWithData:sizeData
                                                        encoding:NSASCIIStringEncoding] autorelease];
                    sizeScanner = [NSScanner scannerWithString:sizeString];
                    parsedSize = 0;

                    if (![sizeScanner scanHexInt:&parsedSize]) {
                        done = YES;
                        break;
                    }

                    chunkCursor = lineEnd + 2;
                    chunkRemaining = parsedSize;

                    if (chunkRemaining == 0) {
                        done = YES;
                        break;
                    }
                }

                if (chunkCursor + chunkRemaining + 2 > length) {
                    break;
                }

                {
                    NSData *chunk;
                    chunk = [NSData dataWithBytes:bytes + chunkCursor
                                           length:chunkRemaining];

                    [self consumeSSEData:chunk
                                 pending:ssePending
                               fullReply:fullReply
                                  target:target
                                selector:selector
                          deliveryBuffer:deliveryBuffer
                            lastDelivery:&lastDelivery
                       toolCallFragments:toolCallFragments
                             usageResult:usageResult
                                    done:&done];
                }

                chunkCursor += chunkRemaining + 2;
                chunkRemaining = 0;
            }
        }
    }

    if ([deliveryBuffer length] > 0) {
        NSString *finalBatch;
        finalBatch = [[deliveryBuffer copy] autorelease];
        [self deliverStreamingText:finalBatch target:target selector:selector];
        [deliveryBuffer setString:@""];
    }

    if ([toolCallFragments count] > 0) {
        NSArray *indexes = [[toolCallFragments allKeys]
            sortedArrayUsingSelector:@selector(compare:)];
        NSMutableArray *completedCalls = [NSMutableArray array];
        unsigned int toolIndex;
        BOOL malformedToolCall = NO;

        for (toolIndex = 0; toolIndex < [indexes count]; toolIndex++) {
            NSDictionary *fragment =
                [toolCallFragments objectForKey:[indexes objectAtIndex:toolIndex]];
            NSString *identifier = [fragment objectForKey:@"id"];
            NSString *name = [fragment objectForKey:@"name"];
            NSString *arguments = [fragment objectForKey:@"arguments"];

            if ([identifier length] == 0) {
                malformedToolCall = YES;
                break;
            }

            {
                NSDictionary *function = [NSDictionary dictionaryWithObjectsAndKeys:
                    (name != nil ? name : @""), @"name",
                    (arguments != nil ? arguments : @""), @"arguments",
                    nil];
                NSDictionary *call = [NSDictionary dictionaryWithObjectsAndKeys:
                    identifier, @"id",
                    @"function", @"type",
                    function, @"function",
                    nil];
                [completedCalls addObject:call];
            }
        }

        if (malformedToolCall) {
            if (useTLS) [self closeTLSConnection:&tls];
            GB1CloseSocketSafely(socketFD);
            [gb1RequestLock unlock];
            if (errorMessage != NULL) {
                *errorMessage = @"Streaming tool call was missing its provider-supplied id";
            }
            return nil;
        }

        if (outToolCalls != NULL) {
            *outToolCalls = [[completedCalls copy] autorelease];
        }
    }
    if (outUsage != NULL && [usageResult count] > 0) {
        *outUsage = [[usageResult copy] autorelease];
    }

    if (useTLS) [self closeTLSConnection:&tls];
    GB1CloseSocketSafely(socketFD);
    [gb1RequestLock unlock];

    if (gb1CancellationRequested) {
        if (errorMessage != NULL) {
            *errorMessage = @"Request cancelled";
        }
        return [[fullReply copy] autorelease];
    }

    /* An error status that arrived is the answer, even if the connection then ended badly. */
    if (readError != nil && !(headersParsed && (statusCode < 200 || statusCode >= 300))) {
        if (errorMessage != NULL) {
            *errorMessage = readError;
        }
        return nil;
    }

    if (!headersParsed) {
        if (errorMessage != NULL) {
            *errorMessage = @"The server closed the connection before returning HTTP headers";
        }
        return nil;
    }

    if (statusCode < 200 || statusCode >= 300) {
        if (errorMessage != NULL) {
            NSData *errorBody = nil;
            NSString *detail = nil;
            if ([self parseHTTPResponse:wire statusCode:NULL body:&errorBody error:NULL])
                detail = [self providerErrorMessageFromBody:errorBody];
            *errorMessage = (detail != nil) ? detail : [NSString stringWithFormat:
                @"Streaming request failed with status %d", statusCode];
        }
        return nil;
    }

    return [[fullReply copy] autorelease];
}

+ (void)setPatientLocalReceiveForCurrentThread:(BOOL)patient
{
    NSMutableDictionary *threadDictionary = [[NSThread currentThread] threadDictionary];

    if (patient) {
        [threadDictionary setObject:[NSNumber numberWithBool:YES]
                             forKey:@"GB1PatientLocalReceive"];
    } else {
        [threadDictionary removeObjectForKey:@"GB1PatientLocalReceive"];
    }
}

+ (void)beginNewOperation
{
    gb1CancellationRequested = 0;
}

+ (void)cancelCurrentRequest
{
    gb1CancellationRequested = 1;
    if (gb1ActiveSocketFD >= 0) {
        shutdown(gb1ActiveSocketFD, SHUT_RDWR);
    }
}

+ (NSData *)performRequestWithMethod:(NSString *)method
                            jsonData:(NSData *)jsonData
                              toHost:(NSString *)host
                                port:(int)port
                                path:(NSString *)path
                        bearerAPIKey:(NSString *)apiKey
                             headers:(NSDictionary *)headers
                          statusCode:(int *)outStatusCode
                               error:(NSString **)errorMessage
{
    NSData *result;

    [gb1RequestLock lock];
    result = [self performUnlockedRequestWithMethod:method
                                           jsonData:jsonData
                                             toHost:host
                                               port:port
                                               path:path
                                       bearerAPIKey:apiKey
                                            headers:headers
                                         statusCode:outStatusCode
                                              error:errorMessage];
    [gb1RequestLock unlock];

    return result;
}

+ (NSData *)performUnlockedRequestWithMethod:(NSString *)method
                                    jsonData:(NSData *)jsonData
                                      toHost:(NSString *)host
                                        port:(int)port
                                        path:(NSString *)path
                                bearerAPIKey:(NSString *)apiKey
                                     headers:(NSDictionary *)headers
                                  statusCode:(int *)outStatusCode
                                       error:(NSString **)errorMessage
{
    int socketFD;
    GB1TLSConnection tls;
    BOOL useTLS;
    NSData *requestData;
    NSMutableData *responseData;
    unsigned char readBuffer[16384];
    BOOL cleanEOF;
    NSString *readError;
    int statusCode;
    NSData *bodyData;
    NSString *parseError;

    if (outStatusCode != NULL) {
        *outStatusCode = 0;
    }
    if (errorMessage != NULL) {
        *errorMessage = nil;
    }

    if (gb1CancellationRequested) {
        if (errorMessage != NULL) *errorMessage = @"Request cancelled";
        return nil;
    }

    socketFD = [self connectedSocketForHost:host port:port error:errorMessage];
    if (socketFD < 0) {
        return nil;
    }
    gb1ActiveSocketFD = socketFD;
    memset(&tls, 0, sizeof tls);
    useTLS = [self shouldUseTLSForSocket:socketFD port:port];

    if (useTLS && ![self openTLSConnection:&tls
                                socketFD:socketFD
                                    host:host
                                   error:errorMessage]) {
        GB1CloseSocketSafely(socketFD);
        return nil;
    }

    requestData = [self buildHTTPRequestWithMethod:method
                                              path:path
                                              host:host
                                              port:port
                                            useTLS:useTLS
                                      bearerAPIKey:apiKey
                                           headers:headers
                                          jsonBody:jsonData];

    if (useTLS) {
        if (![self writeAllData:requestData TLSConnection:&tls error:errorMessage]) {
            [self closeTLSConnection:&tls];
            GB1CloseSocketSafely(socketFD);
            return nil;
        }
    } else {
        if (![self writeAllData:requestData socketFD:socketFD error:errorMessage]) {
            GB1CloseSocketSafely(socketFD);
            return nil;
        }
    }

    responseData = [NSMutableData data];
    cleanEOF = NO;
    readError = nil;

    while (!gb1CancellationRequested) {
        int bytesRead;

        if (useTLS) {
            bytesRead = [self readFromTLSConnection:&tls
                                             buffer:readBuffer
                                             length:(int)sizeof readBuffer
                                           cleanEOF:&cleanEOF
                                              error:&readError];
        } else {
            bytesRead = [self readFromSocketFD:socketFD
                                        buffer:readBuffer
                                        length:(int)sizeof readBuffer
                                      cleanEOF:&cleanEOF
                                         error:&readError];
        }
        if (bytesRead <= 0) {
            break;
        }
        [responseData appendBytes:readBuffer length:(unsigned int)bytesRead];
    }

    if (useTLS) [self closeTLSConnection:&tls];
    GB1CloseSocketSafely(socketFD);

    if (gb1CancellationRequested) {
        if (errorMessage != NULL) {
            *errorMessage = @"Request cancelled";
        }
        return nil;
    }

    if (readError != nil) {
        if (errorMessage != NULL) {
            *errorMessage = readError;
        }
        return nil;
    }

    if ([responseData length] == 0) {
        if (errorMessage != NULL) {
            *errorMessage = @"No data received from server";
        }
        return nil;
    }

    statusCode = 0;
    bodyData = nil;
    parseError = nil;

    if (![self parseHTTPResponse:responseData
                      statusCode:&statusCode
                            body:&bodyData
                           error:&parseError]) {
        if (errorMessage != NULL) {
            *errorMessage = parseError;
        }
        return nil;
    }

    if (outStatusCode != NULL) {
        *outStatusCode = statusCode;
    }

    return bodyData;
}

+ (int)connectedSocketForHost:(NSString *)host
                         port:(int)port
                        error:(NSString **)errorMessage
{
    const char *hostUTF8;
    char portString[16];
    int families[2];
    int familyIndex;
    int socketFD;
    NSString *lastConnectError;

    hostUTF8 = [host UTF8String];
    sprintf(portString, "%d", port);

    families[0] = AF_INET;
    families[1] = AF_INET6;
    socketFD = -1;
    lastConnectError = nil;

    for (familyIndex = 0; familyIndex < 2 && socketFD < 0; familyIndex++) {
        struct addrinfo hints;
        struct addrinfo *results;
        struct addrinfo *addr;
        int gaiResult;

        memset(&hints, 0, sizeof hints);
        hints.ai_family = families[familyIndex];
        hints.ai_socktype = SOCK_STREAM;
        results = NULL;

        gaiResult = getaddrinfo(hostUTF8, portString, &hints, &results);
        if (gaiResult != 0 || results == NULL) {
            continue;
        }

        addr = results;
        while (addr != NULL) {
            socketFD = socket(addr->ai_family, addr->ai_socktype, addr->ai_protocol);
            if (socketFD >= 0) {
                int noSigPipe = 1;
                setsockopt(socketFD, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, sizeof noSigPipe);
                int originalFlags;
                int connectResult;

                originalFlags = fcntl(socketFD, F_GETFL, 0);
                connectResult = -1;

                if (originalFlags >= 0) {
                    fcntl(socketFD, F_SETFL, originalFlags | O_NONBLOCK);
                }

                connectResult = connect(socketFD, addr->ai_addr, addr->ai_addrlen);
                if (connectResult < 0 && errno == EINPROGRESS) {
                    fd_set writeSet;
                    struct timeval connectTimeout;
                    int selectResult;

                    FD_ZERO(&writeSet);
                    FD_SET(socketFD, &writeSet);
                    connectTimeout.tv_sec =
                        ([host isEqualToString:@"en.wikipedia.org"] ? 12 : 8);
                    connectTimeout.tv_usec = 0;

                    selectResult = select(socketFD + 1,
                                          NULL,
                                          &writeSet,
                                          NULL,
                                          &connectTimeout);

                    if (selectResult > 0 && FD_ISSET(socketFD, &writeSet)) {
                        int socketError;
                        socklen_t socketErrorLength;

                        socketError = 0;
                        socketErrorLength = sizeof socketError;

                        if (getsockopt(socketFD,
                                       SOL_SOCKET,
                                       SO_ERROR,
                                       &socketError,
                                       &socketErrorLength) == 0 &&
                            socketError == 0) {
                            connectResult = 0;
                        } else if (socketError != 0) {
                            lastConnectError = [NSString stringWithFormat:
                                @"Connection failed: %s", strerror(socketError)];
                        }
                    } else if (selectResult == 0) {
                        lastConnectError = @"Connection timed out";
                    }
                } else if (connectResult < 0) {
                    lastConnectError = [NSString stringWithFormat:
                        @"Connection failed: %s", strerror(errno)];
                }

                if (originalFlags >= 0) {
                    fcntl(socketFD, F_SETFL, originalFlags);
                }

                if (connectResult == 0) {
                    struct timeval ioTimeout;
                    struct timeval receiveTimeout;

                    ioTimeout.tv_sec =
                        ([host isEqualToString:@"en.wikipedia.org"] ? 30 : 12);
                    ioTimeout.tv_usec = 0;

                    /*
                     * Pantheon 2: Minerva may be silent for longer while it
                     * reads a long prompt on an older Mac (it reports after
                     * each 64-token batch, about 20 s apart on a Power Mac
                     * G5). Only for a Minerva request (flagged on this
                     * thread) to a server on this Mac or the local network,
                     * wait up to 5 minutes for data. Stop is unaffected: it
                     * shuts the socket down at once. Every other request
                     * keeps 1.1's limits.
                     */
                    receiveTimeout = ioTimeout;
                    if ([[[[NSThread currentThread] threadDictionary]
                            objectForKey:@"GB1PatientLocalReceive"] boolValue] &&
                        [self socketPeerIsTrustedLocal:socketFD]) {
                        receiveTimeout.tv_sec = 300;
                    }

                    setsockopt(socketFD,
                               SOL_SOCKET,
                               SO_RCVTIMEO,
                               &receiveTimeout,
                               sizeof receiveTimeout);
                    setsockopt(socketFD,
                               SOL_SOCKET,
                               SO_SNDTIMEO,
                               &ioTimeout,
                               sizeof ioTimeout);
                    break;
                }

                GB1CloseSocketSafely(socketFD);
                socketFD = -1;
            }

            addr = addr->ai_next;
        }

        freeaddrinfo(results);
    }

    if (socketFD < 0 && errorMessage != NULL) {
        if (lastConnectError != nil) {
            *errorMessage = lastConnectError;
        } else {
            *errorMessage = [NSString stringWithFormat:
                @"DNS lookup or connection failed for host '%@'", host];
        }
    }

    return socketFD;
}

+ (NSData *)buildHTTPRequestWithMethod:(NSString *)method
                                  path:(NSString *)path
                                  host:(NSString *)host
                                  port:(int)port
                                useTLS:(BOOL)useTLS
                          bearerAPIKey:(NSString *)apiKey
                               headers:(NSDictionary *)headers
                              jsonBody:(NSData *)jsonBody
{
    NSMutableString *header;
    NSMutableData *requestData;

    header = [NSMutableString string];
    [header appendFormat:@"%@ %@ HTTP/1.1\r\n", method, path];
    [header appendFormat:@"Host: %@\r\n",
        [self HTTPHostHeaderForHost:host port:port useTLS:useTLS]];

    if (apiKey != nil) {
        apiKey = [apiKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (apiKey != nil && [apiKey length] > 0) {
        [header appendFormat:@"Authorization: Bearer %@\r\n", apiKey];
    }

    if (headers != nil) {
        NSEnumerator *keyEnumerator;
        NSString *headerName;

        keyEnumerator = [headers keyEnumerator];
        headerName = nil;

        while ((headerName = [keyEnumerator nextObject]) != nil) {
            NSString *headerValue;

            headerValue = [headers objectForKey:headerName];

            if (![headerName isKindOfClass:[NSString class]] ||
                ![headerValue isKindOfClass:[NSString class]] ||
                [headerName rangeOfString:@"\r"].location != NSNotFound ||
                [headerName rangeOfString:@"\n"].location != NSNotFound ||
                [headerValue rangeOfString:@"\r"].location != NSNotFound ||
                [headerValue rangeOfString:@"\n"].location != NSNotFound) {
                continue;
            }

            [header appendFormat:@"%@: %@\r\n", headerName, headerValue];
        }
    }

    if (jsonBody != nil) {
        [header appendString:@"Content-Type: application/json\r\n"];
        [header appendFormat:@"Content-Length: %u\r\n",
            (unsigned int)[jsonBody length]];
    }

    [header appendString:@"Connection: close\r\n"];
    [header appendString:@"\r\n"];

    requestData = [NSMutableData dataWithData:
        [header dataUsingEncoding:NSUTF8StringEncoding]];

    if (jsonBody != nil) {
        [requestData appendData:jsonBody];
    }

    return requestData;
}

+ (BOOL)parseHTTPResponse:(NSData *)rawResponse
               statusCode:(int *)outStatusCode
                     body:(NSData **)outBody
                    error:(NSString **)errorMessage
{
    const unsigned char *bytes;
    unsigned int length;
    unsigned int separatorIndex;
    BOOL foundSeparator;
    unsigned int i;
    NSData *headerData;
    unsigned int bodyStart;
    NSData *bodyData;
    NSString *headerString;
    NSRange firstLineEnd;
    NSString *statusLine;
    NSArray *statusParts;
    int statusCode;
    BOOL isChunked;
    NSData *finalBody;

    bytes = (const unsigned char *)[rawResponse bytes];
    length = (unsigned int)[rawResponse length];
    separatorIndex = 0;
    foundSeparator = NO;

    for (i = 0; i + 3 < length; i++) {
        if (bytes[i] == '\r' && bytes[i + 1] == '\n' &&
            bytes[i + 2] == '\r' && bytes[i + 3] == '\n') {
            separatorIndex = i;
            foundSeparator = YES;
            break;
        }
    }

    if (!foundSeparator) {
        if (errorMessage != NULL) {
            *errorMessage = @"Malformed HTTP response: no header/body separator found";
        }
        return NO;
    }

    headerData = [rawResponse subdataWithRange:NSMakeRange(0, separatorIndex)];
    bodyStart = separatorIndex + 4;
    bodyData = [rawResponse subdataWithRange:
        NSMakeRange(bodyStart, length - bodyStart)];

    headerString = [[[NSString alloc] initWithData:headerData
                                          encoding:NSASCIIStringEncoding] autorelease];
    if (headerString == nil) {
        if (errorMessage != NULL) {
            *errorMessage = @"Malformed HTTP response: headers are not valid ASCII";
        }
        return NO;
    }

    firstLineEnd = [headerString rangeOfString:@"\r\n"];
    statusLine = (firstLineEnd.location != NSNotFound)
        ? [headerString substringToIndex:firstLineEnd.location]
        : headerString;

    statusParts = [statusLine componentsSeparatedByString:@" "];
    if ([statusParts count] < 2) {
        if (errorMessage != NULL) {
            *errorMessage = [NSString stringWithFormat:
                @"Malformed HTTP status line: '%@'", statusLine];
        }
        return NO;
    }

    statusCode = [[statusParts objectAtIndex:1] intValue];

    isChunked = ([headerString rangeOfString:@"Transfer-Encoding: chunked"
                                      options:NSCaseInsensitiveSearch].location != NSNotFound);

    finalBody = bodyData;
    if (isChunked) {
        NSString *dechunkError;

        dechunkError = nil;
        finalBody = [self dechunkBody:bodyData error:&dechunkError];
        if (finalBody == nil) {
            if (errorMessage != NULL) {
                *errorMessage = dechunkError;
            }
            return NO;
        }
    }

    if (outStatusCode != NULL) {
        *outStatusCode = statusCode;
    }
    if (outBody != NULL) {
        *outBody = finalBody;
    }

    return YES;
}

+ (NSData *)dechunkBody:(NSData *)chunkedData
                  error:(NSString **)errorMessage
{
    const unsigned char *bytes;
    unsigned int length;
    unsigned int cursor;
    NSMutableData *result;

    bytes = (const unsigned char *)[chunkedData bytes];
    length = (unsigned int)[chunkedData length];
    cursor = 0;
    result = [NSMutableData data];

    while (cursor < length) {
        unsigned int lineStart;
        unsigned int lineEnd;
        BOOL foundLineEnd;
        NSData *sizeLineData;
        NSString *sizeLine;
        NSRange semicolonRange;
        unsigned int chunkSize;
        unsigned int sizeLineLength;
        BOOL validHex;
        unsigned int hexIndex;

        lineStart = cursor;
        lineEnd = lineStart;
        foundLineEnd = NO;

        while (lineEnd + 1 < length) {
            if (bytes[lineEnd] == '\r' && bytes[lineEnd + 1] == '\n') {
                foundLineEnd = YES;
                break;
            }
            lineEnd++;
        }

        if (!foundLineEnd) {
            if (errorMessage != NULL) {
                *errorMessage = @"Malformed chunked response: missing chunk size line";
            }
            return nil;
        }

        sizeLineData = [NSData dataWithBytes:(bytes + lineStart)
                                      length:(lineEnd - lineStart)];
        sizeLine = [[[NSString alloc] initWithData:sizeLineData
                                          encoding:NSASCIIStringEncoding] autorelease];

        semicolonRange = [sizeLine rangeOfString:@";"];
        if (semicolonRange.location != NSNotFound) {
            sizeLine = [sizeLine substringToIndex:semicolonRange.location];
        }

        chunkSize = 0;
        sizeLineLength = (unsigned int)[sizeLine length];
        validHex = (sizeLineLength > 0);

        for (hexIndex = 0; hexIndex < sizeLineLength; hexIndex++) {
            unichar c;
            unsigned int digitValue;

            c = [sizeLine characterAtIndex:hexIndex];

            if (c >= '0' && c <= '9') {
                digitValue = c - '0';
            } else if (c >= 'a' && c <= 'f') {
                digitValue = 10 + (c - 'a');
            } else if (c >= 'A' && c <= 'F') {
                digitValue = 10 + (c - 'A');
            } else {
                validHex = NO;
                break;
            }

            chunkSize = (chunkSize << 4) | digitValue;
        }

        if (!validHex) {
            if (errorMessage != NULL) {
                *errorMessage = [NSString stringWithFormat:
                    @"Malformed chunk size: '%@'", sizeLine];
            }
            return nil;
        }

        cursor = lineEnd + 2;

        if (chunkSize == 0) {
            break;
        }

        if (cursor + chunkSize > length) {
            if (errorMessage != NULL) {
                *errorMessage =
                    @"Malformed chunked response: chunk extends past end of data";
            }
            return nil;
        }

        [result appendBytes:(bytes + cursor) length:chunkSize];
        cursor += chunkSize;

        if (cursor + 1 < length &&
            bytes[cursor] == '\r' &&
            bytes[cursor + 1] == '\n') {
            cursor += 2;
        }
    }

    return result;
}

@end
