//
//  AppLockManager.h
//  Pantheon
//
//  Handles Pantheon's optional launch password.  App-lock is a UI gate
//  and remains independent of DataEncryptor's Keychain-held archive key.
//
//  New records use PBKDF2-HMAC-SHA256 with a random 16-byte salt and a
//  versioned record format.  Version-1 pre-release iterated-SHA1 records
//  remain verifiable solely so a successful unlock can migrate them to
//  the current format.
//

#import <Foundation/Foundation.h>

@interface AppLockManager : NSObject
{
}

+ (AppLockManager *)sharedManager;

- (BOOL)isEnabled;
- (BOOL)setPassword:(NSString *)password;
- (BOOL)verifyPassword:(NSString *)password;
- (BOOL)removePassword;

@end
