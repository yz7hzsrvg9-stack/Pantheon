//
//  KeychainManager.h
//  Pantheon
//
//  Thin wrapper around Security.framework's Keychain Services C API
//  (available since classic Keychain Manager days, fully present on
//  Mac OS X 10.4 Tiger). Used to store three distinct secrets:
//
//    1. The user's Locai API key       (service: kGB1KeychainServiceAPIKey)
//    2. The local data-encryption key  (service: kGB1KeychainServiceDataKey)
//    3. The app-lock password hash     (service: kGB1KeychainServiceAppLock)
//
//  Each secret is stored under its own "service" name with a fixed
//  account name, so callers don't need to think about Keychain
//  plumbing -- just get/set/delete a named secret.
//

#import <Foundation/Foundation.h>

// Service name constants -- each secret lives under its own service
// so they can be individually added, updated, or removed without
// touching the others.
extern NSString * const kGB1KeychainServiceAPIKey;
extern NSString * const kGB1KeychainServiceDataKey;
extern NSString * const kGB1KeychainServiceAppLock;
extern NSString * const kGB1KeychainServiceBraveSearch;

// Fixed account name used for all Pantheon keychain items. Since each
// secret already has its own service name, the account name just
// needs to be consistent -- it does not need to vary per-secret.
extern NSString * const kGB1KeychainAccount;

@interface KeychainManager : NSObject
{
}

// Disables Keychain Services' own system UI (the "unlock keychain"
// authorization dialog). Call this ONCE at app startup, before any
// other KeychainManager method is used -- e.g. in
// -applicationDidFinishLaunching: in the app delegate.
//
// With this disabled, a locked keychain causes lookups to fail with
// errSecInteractionNotAllowed instead of popping a system dialog, so
// Pantheon can show its own "please unlock your keychain" message
// rather than have the OS interrupt with an unexplained prompt.
+ (void)disableSystemUIPrompts;

// Returns a shared singleton instance. Not strictly required (all
// methods are stateless), but keeps call sites tidy:
//   [[KeychainManager sharedManager] setSecret:... forService:...]
+ (KeychainManager *)sharedManager;

// Stores `secretData` under `serviceName` / kGB1KeychainAccount.
// If an item already exists for that service, its data is
// overwritten (via SecKeychainItemModifyAttributesAndData) rather
// than duplicated. Returns YES on success.
- (BOOL)setSecretData:(NSData *)secretData forService:(NSString *)serviceName;

// Convenience wrapper for string secrets (e.g. the API key), UTF-8
// encoded under the hood.
- (BOOL)setSecretString:(NSString *)secretString forService:(NSString *)serviceName;

// Retrieves the secret stored under `serviceName`. Returns nil if
// no item exists or the lookup fails for any reason.
- (NSData *)secretDataForService:(NSString *)serviceName;

// Convenience wrapper for string secrets. Returns nil if no item
// exists, the lookup fails, or the stored bytes aren't valid UTF-8.
- (NSString *)secretStringForService:(NSString *)serviceName;

// Returns YES if a keychain item exists for `serviceName`.
- (BOOL)hasSecretForService:(NSString *)serviceName;

// Deletes the item stored under `serviceName`, if any. Returns YES
// if an item was deleted or if none existed to begin with (i.e.
// YES means "there is now definitely no secret under this service").
- (BOOL)deleteSecretForService:(NSString *)serviceName;

@end
