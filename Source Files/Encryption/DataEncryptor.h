//
//  DataEncryptor.h
//  Pantheon
//
//  Authenticated encryption for the local conversation archive.
//
//  New writes use AES-256-GCM through wolfCrypt.  The AES key is a
//  random 256-bit value generated once and stored in the Keychain under
//  kGB1KeychainServiceDataKey.  It is never derived from the app-lock
//  password, so app-lock remains an independent UI gate.
//
//  Version 2 on-disk format:
//    [ 4 bytes magic "PENC" ]
//    [ 1 byte version = 2 ]
//    [ 12 bytes GCM nonce ]
//    [ ciphertext ... ]
//    [ 16 bytes GCM authentication tag ]
//
//  The five-byte magic/version header is authenticated as GCM AAD.
//  Legacy pre-release AES-256-CBC archives ([16-byte IV][ciphertext])
//  remain readable for migration, but every new save is written as GCM.
//

#import <Foundation/Foundation.h>

@interface DataEncryptor : NSObject
{
}

+ (DataEncryptor *)sharedEncryptor;

// Encrypts `plainData` with authenticated AES-256-GCM, generating and
// storing the master data key in Keychain on first use. Returns nil on
// failure.
- (NSData *)encryptData:(NSData *)plainData;

// Decrypts the current authenticated format and the legacy CBC format.
// Current-format authentication failures are rejected before plaintext
// is returned. Returns nil for malformed, tampered, or undecryptable data.
- (NSData *)decryptData:(NSData *)encryptedData;

@end
