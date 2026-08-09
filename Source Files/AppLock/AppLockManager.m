//
//  AppLockManager.m
//  Pantheon
//

#import "AppLockManager.h"
#import "KeychainManager.h"

#define WOLFSSL_USE_OPTIONS_H
#include <wolfssl/options.h>
#include <wolfssl/wolfcrypt/pwdbased.h>
#include <wolfssl/wolfcrypt/sha256.h>

// SHA-1 remains only for verifying/migrating the old version-1 record.
#import <openssl/sha.h>
#import <stdio.h>
#import <string.h>

#define kGB1SaltSize 16
#define kGB1LegacyHashSize SHA_DIGEST_LENGTH
#define kGB1CurrentHashSize 32
#define kGB1LegacyAppLockVersion 1
#define kGB1CurrentAppLockVersion 2

// Initial Tiger/PowerPC work factor. Benchmark this constant on the
// 667 MHz Titanium before release and raise it if unlock latency allows.
#define kGB1AppLockIterations 50000

#define kGB1AppLockHeaderSize 9
#define kGB1LegacyRecordSize (kGB1AppLockHeaderSize + kGB1SaltSize + kGB1LegacyHashSize)
#define kGB1CurrentRecordSize (kGB1AppLockHeaderSize + kGB1SaltSize + kGB1CurrentHashSize)

static const unsigned char kGB1AppLockMagic[4] = { 'G', 'B', '1', 'L' };

@interface AppLockManager (Private)
- (NSData *)generateRandomBytesOfLength:(unsigned int)length;
- (BOOL)deriveCurrentVerifierForPasswordData:(NSData *)passwordData
                                        salt:(NSData *)salt
                                  iterations:(unsigned int)iterations
                                      output:(unsigned char *)output;
- (void)deriveLegacyVerifierForPasswordData:(NSData *)passwordData
                                        salt:(NSData *)salt
                                  iterations:(unsigned int)iterations
                                      output:(unsigned char *)output;
- (int)recordVersionForData:(NSData *)data;
- (BOOL)constantTimeData:(const unsigned char *)left
                 equals:(const unsigned char *)right
                 length:(unsigned int)length;
@end

@implementation AppLockManager

static AppLockManager *sSharedManager = nil;

+ (AppLockManager *)sharedManager
{
    if (sSharedManager == nil) {
        sSharedManager = [[AppLockManager alloc] init];
    }
    return sSharedManager;
}

- (NSData *)generateRandomBytesOfLength:(unsigned int)length
{
    FILE *fp = fopen("/dev/random", "r");
    if (fp == NULL) {
        NSLog(@"AppLockManager: could not open /dev/random");
        return nil;
    }

    unsigned char *buffer = (unsigned char *)malloc(length);
    if (buffer == NULL) {
        fclose(fp);
        return nil;
    }

    size_t bytesRead = fread(buffer, 1, length, fp);
    fclose(fp);

    if (bytesRead != length) {
        NSLog(@"AppLockManager: short read from /dev/random (%lu of %lu bytes)",
              (unsigned long)bytesRead, (unsigned long)length);
        free(buffer);
        return nil;
    }

    NSData *result = [NSData dataWithBytes:buffer length:length];
    free(buffer);
    return result;
}

- (BOOL)deriveCurrentVerifierForPasswordData:(NSData *)passwordData
                                        salt:(NSData *)salt
                                  iterations:(unsigned int)iterations
                                      output:(unsigned char *)output
{
    int result = wc_PBKDF2((byte *)output,
                           (const byte *)[passwordData bytes],
                           (int)[passwordData length],
                           (const byte *)[salt bytes],
                           (int)[salt length],
                           (int)iterations,
                           kGB1CurrentHashSize,
                           WC_SHA256);

    if (result != 0) {
        NSLog(@"AppLockManager: PBKDF2-HMAC-SHA256 failed (%d)", result);
        return NO;
    }

    return YES;
}

- (void)deriveLegacyVerifierForPasswordData:(NSData *)passwordData
                                        salt:(NSData *)salt
                                  iterations:(unsigned int)iterations
                                      output:(unsigned char *)output
{
    NSMutableData *initialInput = [NSMutableData dataWithData:salt];
    [initialInput appendData:passwordData];

    SHA1((const unsigned char *)[initialInput bytes],
         [initialInput length],
         output);

    unsigned int iteration;
    for (iteration = 1; iteration < iterations; iteration++) {
        SHA_CTX context;
        SHA1_Init(&context);
        SHA1_Update(&context, output, kGB1LegacyHashSize);
        SHA1_Update(&context, [salt bytes], [salt length]);
        SHA1_Update(&context, [passwordData bytes], [passwordData length]);
        SHA1_Final(output, &context);
    }
}

- (int)recordVersionForData:(NSData *)data
{
    if (data == nil || [data length] < kGB1AppLockHeaderSize) {
        return 0;
    }

    const unsigned char *bytes = (const unsigned char *)[data bytes];
    if (memcmp(bytes, kGB1AppLockMagic, 4) != 0) {
        return 0;
    }

    int version = (int)bytes[4];
    if (version == kGB1LegacyAppLockVersion && [data length] == kGB1LegacyRecordSize) {
        return version;
    }
    if (version == kGB1CurrentAppLockVersion && [data length] == kGB1CurrentRecordSize) {
        return version;
    }

    return 0;
}

- (BOOL)constantTimeData:(const unsigned char *)left
                 equals:(const unsigned char *)right
                 length:(unsigned int)length
{
    unsigned char difference = 0;
    unsigned int index;

    for (index = 0; index < length; index++) {
        difference |= (unsigned char)(left[index] ^ right[index]);
    }

    return (difference == 0);
}

- (BOOL)isEnabled
{
    NSData *stored = [[KeychainManager sharedManager]
        secretDataForService:kGB1KeychainServiceAppLock];

    if (stored == nil) {
        return NO;
    }

    if ([self recordVersionForData:stored] == 0) {
        NSLog(@"AppLockManager: removing unsupported app-lock record.");
        [[KeychainManager sharedManager]
            deleteSecretForService:kGB1KeychainServiceAppLock];
        return NO;
    }

    return YES;
}

- (BOOL)setPassword:(NSString *)password
{
    if (password == nil || [password length] == 0) {
        return NO;
    }

    NSData *salt = [self generateRandomBytesOfLength:kGB1SaltSize];
    if (salt == nil) {
        return NO;
    }

    NSData *passwordData = [password dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char verifier[kGB1CurrentHashSize];

    if (![self deriveCurrentVerifierForPasswordData:passwordData
                                               salt:salt
                                         iterations:kGB1AppLockIterations
                                             output:verifier]) {
        return NO;
    }

    unsigned char header[kGB1AppLockHeaderSize];
    memcpy(header, kGB1AppLockMagic, 4);
    header[4] = kGB1CurrentAppLockVersion;
    header[5] = (unsigned char)((kGB1AppLockIterations >> 24) & 0xFF);
    header[6] = (unsigned char)((kGB1AppLockIterations >> 16) & 0xFF);
    header[7] = (unsigned char)((kGB1AppLockIterations >> 8) & 0xFF);
    header[8] = (unsigned char)(kGB1AppLockIterations & 0xFF);

    NSMutableData *stored = [NSMutableData dataWithBytes:header
                                                  length:kGB1AppLockHeaderSize];
    [stored appendData:salt];
    [stored appendBytes:verifier length:kGB1CurrentHashSize];

    return [[KeychainManager sharedManager]
        setSecretData:stored
           forService:kGB1KeychainServiceAppLock];
}

- (BOOL)verifyPassword:(NSString *)password
{
    NSData *stored = [[KeychainManager sharedManager]
        secretDataForService:kGB1KeychainServiceAppLock];

    int version = [self recordVersionForData:stored];
    if (version == 0) {
        return NO;
    }

    const unsigned char *bytes = (const unsigned char *)[stored bytes];
    unsigned int iterations =
        ((unsigned int)bytes[5] << 24) |
        ((unsigned int)bytes[6] << 16) |
        ((unsigned int)bytes[7] << 8) |
        (unsigned int)bytes[8];

    if (iterations == 0 || iterations > 10000000) {
        return NO;
    }

    NSData *salt = [NSData dataWithBytes:(bytes + kGB1AppLockHeaderSize)
                                  length:kGB1SaltSize];
    const unsigned char *storedVerifier =
        bytes + kGB1AppLockHeaderSize + kGB1SaltSize;

    NSString *safePassword = (password != nil) ? password : @"";
    NSData *passwordData = [safePassword dataUsingEncoding:NSUTF8StringEncoding];

    if (version == kGB1CurrentAppLockVersion) {
        unsigned char computedVerifier[kGB1CurrentHashSize];
        if (![self deriveCurrentVerifierForPasswordData:passwordData
                                                   salt:salt
                                             iterations:iterations
                                                 output:computedVerifier]) {
            return NO;
        }

        return [self constantTimeData:computedVerifier
                              equals:storedVerifier
                              length:kGB1CurrentHashSize];
    }

    // Version 1 is accepted only to allow a successful unlock to migrate
    // the Keychain record immediately to PBKDF2-HMAC-SHA256.
    unsigned char legacyVerifier[kGB1LegacyHashSize];
    [self deriveLegacyVerifierForPasswordData:passwordData
                                         salt:salt
                                   iterations:iterations
                                       output:legacyVerifier];

    BOOL matches = [self constantTimeData:legacyVerifier
                                   equals:storedVerifier
                                   length:kGB1LegacyHashSize];
    if (matches) {
        if ([self setPassword:safePassword]) {
            NSLog(@"AppLockManager: migrated version-1 app-lock verifier to PBKDF2-HMAC-SHA256.");
        } else {
            NSLog(@"AppLockManager: legacy password verified, but verifier migration failed.");
        }
    }

    return matches;
}

- (BOOL)removePassword
{
    return [[KeychainManager sharedManager]
        deleteSecretForService:kGB1KeychainServiceAppLock];
}

@end
