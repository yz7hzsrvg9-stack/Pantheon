//
//  DataEncryptor.m
//  Pantheon
//
//  New archive writes use AES-256-GCM through wolfCrypt so encryption
//  and integrity are provided together.  The former Tiger/OpenSSL CBC
//  implementation is retained only as a read-only migration path for
//  archives produced by pre-release Pantheon builds.
//

#import "DataEncryptor.h"
#import "KeychainManager.h"

#define WOLFSSL_USE_OPTIONS_H
#include <wolfssl/options.h>
#include <wolfssl/wolfcrypt/aes.h>

// Tiger's OpenSSL AES implementation is needed only to read the legacy
// [IV][CBC ciphertext] archive format.
#import <openssl/aes.h>

#import <stdio.h>
#import <string.h>

#define kGB1KeySize 32
#define kGB1GCMNonceSize 12
#define kGB1GCMTagSize 16
#define kGB1ArchiveHeaderSize 5
#define kGB1ArchiveVersion 2
#define kGB1LegacyIVSize AES_BLOCK_SIZE

static const unsigned char kGB1ArchiveMagic[4] = { 'P', 'E', 'N', 'C' };

@interface DataEncryptor (Private)
- (NSData *)dataEncryptionKey;
- (NSData *)generateRandomBytesOfLength:(unsigned int)length;
- (BOOL)isVersionedArchiveData:(NSData *)data;
- (NSData *)decryptVersionedArchiveData:(NSData *)encryptedData key:(NSData *)key;
- (NSData *)decryptLegacyCBCData:(NSData *)encryptedData key:(NSData *)key;
- (NSData *)pkcs7UnpadLegacyData:(NSData *)paddedData;
@end

@implementation DataEncryptor

static DataEncryptor *sSharedEncryptor = nil;

+ (DataEncryptor *)sharedEncryptor
{
    if (sSharedEncryptor == nil) {
        sSharedEncryptor = [[DataEncryptor alloc] init];
    }
    return sSharedEncryptor;
}

- (NSData *)generateRandomBytesOfLength:(unsigned int)length
{
    FILE *fp = fopen("/dev/random", "r");
    if (fp == NULL) {
        NSLog(@"DataEncryptor: could not open /dev/random");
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
        NSLog(@"DataEncryptor: short read from /dev/random (%lu of %lu bytes)",
              (unsigned long)bytesRead, (unsigned long)length);
        free(buffer);
        return nil;
    }

    NSData *result = [NSData dataWithBytes:buffer length:length];
    free(buffer);
    return result;
}

- (NSData *)dataEncryptionKey
{
    KeychainManager *keychain = [KeychainManager sharedManager];
    NSData *existingKey = [keychain secretDataForService:kGB1KeychainServiceDataKey];

    if (existingKey != nil && [existingKey length] == kGB1KeySize) {
        return existingKey;
    }

    NSData *newKey = [self generateRandomBytesOfLength:kGB1KeySize];
    if (newKey == nil) {
        NSLog(@"DataEncryptor: failed to generate a new data-encryption key");
        return nil;
    }

    if (![keychain setSecretData:newKey forService:kGB1KeychainServiceDataKey]) {
        NSLog(@"DataEncryptor: failed to store new data-encryption key in Keychain");
        return nil;
    }

    return newKey;
}

- (BOOL)isVersionedArchiveData:(NSData *)data
{
    if (data == nil || [data length] < kGB1ArchiveHeaderSize) {
        return NO;
    }

    const unsigned char *bytes = (const unsigned char *)[data bytes];
    return (memcmp(bytes, kGB1ArchiveMagic, 4) == 0);
}

- (NSData *)encryptData:(NSData *)plainData
{
    if (plainData == nil) {
        return nil;
    }

    NSData *key = [self dataEncryptionKey];
    if (key == nil) {
        NSLog(@"DataEncryptor: no data-encryption key available, cannot encrypt");
        return nil;
    }

    NSData *nonce = [self generateRandomBytesOfLength:kGB1GCMNonceSize];
    if (nonce == nil) {
        NSLog(@"DataEncryptor: failed to generate GCM nonce");
        return nil;
    }

    unsigned char header[kGB1ArchiveHeaderSize];
    memcpy(header, kGB1ArchiveMagic, 4);
    header[4] = kGB1ArchiveVersion;

    unsigned int plainLength = [plainData length];
    unsigned char *cipherBytes = (unsigned char *)malloc(plainLength > 0 ? plainLength : 1);
    if (cipherBytes == NULL) {
        return nil;
    }

    unsigned char authTag[kGB1GCMTagSize];
    Aes aes;
    int result = wc_AesInit(&aes, NULL, INVALID_DEVID);
    if (result != 0) {
        free(cipherBytes);
        NSLog(@"DataEncryptor: wc_AesInit failed (%d)", result);
        return nil;
    }

    result = wc_AesGcmSetKey(&aes,
                             (const byte *)[key bytes],
                             (word32)[key length]);
    if (result == 0) {
        result = wc_AesGcmEncrypt(&aes,
                                  (byte *)cipherBytes,
                                  (const byte *)[plainData bytes],
                                  (word32)plainLength,
                                  (const byte *)[nonce bytes],
                                  (word32)[nonce length],
                                  (byte *)authTag,
                                  kGB1GCMTagSize,
                                  (const byte *)header,
                                  kGB1ArchiveHeaderSize);
    }

    wc_AesFree(&aes);

    if (result != 0) {
        free(cipherBytes);
        NSLog(@"DataEncryptor: AES-GCM encryption failed (%d)", result);
        return nil;
    }

    NSMutableData *encrypted = [NSMutableData dataWithBytes:header
                                                      length:kGB1ArchiveHeaderSize];
    [encrypted appendData:nonce];
    if (plainLength > 0) {
        [encrypted appendBytes:cipherBytes length:plainLength];
    }
    free(cipherBytes);
    [encrypted appendBytes:authTag length:kGB1GCMTagSize];

    return encrypted;
}

- (NSData *)decryptVersionedArchiveData:(NSData *)encryptedData key:(NSData *)key
{
    unsigned int minimumLength = kGB1ArchiveHeaderSize + kGB1GCMNonceSize + kGB1GCMTagSize;
    if ([encryptedData length] < minimumLength) {
        NSLog(@"DataEncryptor: versioned archive is too short");
        return nil;
    }

    const unsigned char *allBytes = (const unsigned char *)[encryptedData bytes];
    if (allBytes[4] != kGB1ArchiveVersion) {
        NSLog(@"DataEncryptor: unsupported encrypted archive version %u", (unsigned int)allBytes[4]);
        return nil;
    }

    const unsigned char *nonce = allBytes + kGB1ArchiveHeaderSize;
    unsigned int cipherOffset = kGB1ArchiveHeaderSize + kGB1GCMNonceSize;
    unsigned int cipherLength = [encryptedData length] - cipherOffset - kGB1GCMTagSize;
    const unsigned char *cipherText = allBytes + cipherOffset;
    const unsigned char *authTag = allBytes + [encryptedData length] - kGB1GCMTagSize;

    unsigned char *plainBytes = (unsigned char *)malloc(cipherLength > 0 ? cipherLength : 1);
    if (plainBytes == NULL) {
        return nil;
    }

    Aes aes;
    int result = wc_AesInit(&aes, NULL, INVALID_DEVID);
    if (result != 0) {
        free(plainBytes);
        NSLog(@"DataEncryptor: wc_AesInit failed (%d)", result);
        return nil;
    }

    result = wc_AesGcmSetKey(&aes,
                             (const byte *)[key bytes],
                             (word32)[key length]);
    if (result == 0) {
        result = wc_AesGcmDecrypt(&aes,
                                  (byte *)plainBytes,
                                  (const byte *)cipherText,
                                  (word32)cipherLength,
                                  (const byte *)nonce,
                                  kGB1GCMNonceSize,
                                  (const byte *)authTag,
                                  kGB1GCMTagSize,
                                  (const byte *)allBytes,
                                  kGB1ArchiveHeaderSize);
    }

    wc_AesFree(&aes);

    if (result != 0) {
        free(plainBytes);
        NSLog(@"DataEncryptor: AES-GCM authentication/decryption failed (%d) -- archive may be corrupted or tampered with", result);
        return nil;
    }

    if (cipherLength == 0) {
        free(plainBytes);
        return [NSData data];
    }

    return [NSData dataWithBytesNoCopy:plainBytes
                                length:cipherLength
                          freeWhenDone:YES];
}

- (NSData *)pkcs7UnpadLegacyData:(NSData *)paddedData
{
    unsigned int paddedLength = [paddedData length];
    if (paddedLength == 0 || (paddedLength % kGB1LegacyIVSize) != 0) {
        return nil;
    }

    const unsigned char *bytes = (const unsigned char *)[paddedData bytes];
    unsigned char padLength = bytes[paddedLength - 1];

    if (padLength == 0 || padLength > kGB1LegacyIVSize || padLength > paddedLength) {
        return nil;
    }

    unsigned int i;
    for (i = 0; i < padLength; i++) {
        if (bytes[paddedLength - 1 - i] != padLength) {
            return nil;
        }
    }

    return [NSData dataWithBytes:bytes length:(paddedLength - padLength)];
}

- (NSData *)decryptLegacyCBCData:(NSData *)encryptedData key:(NSData *)key
{
    if ([encryptedData length] <= kGB1LegacyIVSize) {
        return nil;
    }

    NSData *iv = [encryptedData subdataWithRange:NSMakeRange(0, kGB1LegacyIVSize)];
    NSData *cipherText = [encryptedData subdataWithRange:
        NSMakeRange(kGB1LegacyIVSize, [encryptedData length] - kGB1LegacyIVSize)];

    unsigned int cipherLength = [cipherText length];
    if (cipherLength == 0 || (cipherLength % kGB1LegacyIVSize) != 0) {
        return nil;
    }

    AES_KEY aesKey;
    if (AES_set_decrypt_key([key bytes], kGB1KeySize * 8, &aesKey) != 0) {
        return nil;
    }

    unsigned char *decryptedBytes = (unsigned char *)malloc(cipherLength);
    if (decryptedBytes == NULL) {
        return nil;
    }

    unsigned char ivScratch[kGB1LegacyIVSize];
    memcpy(ivScratch, [iv bytes], kGB1LegacyIVSize);

    AES_cbc_encrypt((const unsigned char *)[cipherText bytes],
                    decryptedBytes,
                    cipherLength,
                    &aesKey,
                    ivScratch,
                    AES_DECRYPT);

    NSData *paddedResult = [NSData dataWithBytesNoCopy:decryptedBytes
                                                length:cipherLength
                                          freeWhenDone:YES];
    NSData *plainData = [self pkcs7UnpadLegacyData:paddedResult];
    if (plainData == nil) {
        NSLog(@"DataEncryptor: legacy CBC archive could not be decrypted");
        return nil;
    }

    NSLog(@"DataEncryptor: legacy CBC archive decrypted; the next save will migrate it to authenticated AES-GCM");
    return plainData;
}

- (NSData *)decryptData:(NSData *)encryptedData
{
    if (encryptedData == nil || [encryptedData length] == 0) {
        NSLog(@"DataEncryptor: encrypted data is missing");
        return nil;
    }

    NSData *key = [self dataEncryptionKey];
    if (key == nil) {
        NSLog(@"DataEncryptor: no data-encryption key available, cannot decrypt");
        return nil;
    }

    if ([self isVersionedArchiveData:encryptedData]) {
        return [self decryptVersionedArchiveData:encryptedData key:key];
    }

    return [self decryptLegacyCBCData:encryptedData key:key];
}

@end
