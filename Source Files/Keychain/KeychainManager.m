//
//  KeychainManager.m
//  Pantheon
//

#import "KeychainManager.h"
#import <Security/Security.h>

NSString * const kGB1KeychainServiceAPIKey = @"Pantheon-APIKey";
NSString * const kGB1KeychainServiceDataKey = @"Pantheon-DataKey";
NSString * const kGB1KeychainServiceAppLock = @"Pantheon-AppLock";
NSString * const kGB1KeychainServiceBraveSearch = @"Pantheon-BraveSearch-APIKey";
NSString * const kGB1KeychainAccount = @"PantheonUser";

@implementation KeychainManager

static KeychainManager *sSharedManager = nil;

+ (void)disableSystemUIPrompts
{
    OSStatus status = SecKeychainSetUserInteractionAllowed(false);
    if (status != noErr) {
        NSLog(@"KeychainManager: failed to disable system UI prompts (OSStatus %d)",
              (int)status);
    }
}

+ (KeychainManager *)sharedManager
{
    if (sSharedManager == nil) {
        sSharedManager = [[KeychainManager alloc] init];
    }
    return sSharedManager;
}

// Looks up the existing SecKeychainItemRef for a given service/account
// pair, if one exists. Returns NULL (via *outItem) and the underlying
// OSStatus if no item is found -- callers should treat errSecItemNotFound
// as "no item", not as a hard failure.
- (OSStatus)findItemForService:(NSString *)serviceName item:(SecKeychainItemRef *)outItem
{
    const char *serviceUTF8 = [serviceName UTF8String];
    const char *accountUTF8 = [kGB1KeychainAccount UTF8String];

    OSStatus status = SecKeychainFindGenericPassword(
        NULL,                              // default keychain search list
        (UInt32)strlen(serviceUTF8), serviceUTF8,
        (UInt32)strlen(accountUTF8), accountUTF8,
        NULL, NULL,                        // don't need the password data here
        outItem
    );

    return status;
}

- (BOOL)setSecretData:(NSData *)secretData forService:(NSString *)serviceName
{
    if (secretData == nil || serviceName == nil) {
        return NO;
    }

    const char *serviceUTF8 = [serviceName UTF8String];
    const char *accountUTF8 = [kGB1KeychainAccount UTF8String];
    const void *dataBytes = [secretData bytes];
    UInt32 dataLength = (UInt32)[secretData length];

    SecKeychainItemRef existingItem = NULL;
    OSStatus findStatus = [self findItemForService:serviceName item:&existingItem];

    OSStatus status;

    if (findStatus == noErr && existingItem != NULL) {
        // Item already exists -- update its data in place rather than
        // creating a duplicate.
        status = SecKeychainItemModifyAttributesAndData(
            existingItem,
            NULL,           // no attribute changes, only the secret data
            dataLength,
            dataBytes
        );
        CFRelease(existingItem);
    } else {
        // No existing item -- create a new one.
        status = SecKeychainAddGenericPassword(
            NULL,                              // default keychain
            (UInt32)strlen(serviceUTF8), serviceUTF8,
            (UInt32)strlen(accountUTF8), accountUTF8,
            dataLength, dataBytes,
            NULL                               // don't need the item ref back
        );
    }

    if (status != noErr) {
        NSLog(@"KeychainManager: failed to store secret for service '%@' (OSStatus %d)",
              serviceName, (int)status);
        return NO;
    }

    return YES;
}

- (BOOL)setSecretString:(NSString *)secretString forService:(NSString *)serviceName
{
    if (secretString == nil) {
        return NO;
    }
    NSData *data = [secretString dataUsingEncoding:NSUTF8StringEncoding];
    return [self setSecretData:data forService:serviceName];
}

- (NSData *)secretDataForService:(NSString *)serviceName
{
    if (serviceName == nil) {
        return nil;
    }

    const char *serviceUTF8 = [serviceName UTF8String];
    const char *accountUTF8 = [kGB1KeychainAccount UTF8String];

    UInt32 passwordLength = 0;
    void *passwordData = NULL;

    OSStatus status = SecKeychainFindGenericPassword(
        NULL,
        (UInt32)strlen(serviceUTF8), serviceUTF8,
        (UInt32)strlen(accountUTF8), accountUTF8,
        &passwordLength, &passwordData,
        NULL
    );

    if (status != noErr) {
        // errSecItemNotFound is the expected/normal case when nothing
        // has been stored yet -- not worth logging as an error.
        //
        // errSecInteractionNotAllowed means the user's keychain is
        // locked and we've disabled system UI prompts (see
        // +disableSystemUIPrompts in the app delegate), so Keychain
        // Services won't pop its own "unlock keychain" dialog. Callers
        // should treat a nil return here as "couldn't read secret,
        // possibly because the keychain is locked" and show their own
        // in-app messaging rather than assume the secret just isn't set.
        if (status != errSecItemNotFound && status != errSecInteractionNotAllowed) {
            NSLog(@"KeychainManager: lookup failed for service '%@' (OSStatus %d)",
                  serviceName, (int)status);
        } else if (status == errSecInteractionNotAllowed) {
            NSLog(@"KeychainManager: keychain is locked, cannot read secret for service '%@'",
                  serviceName);
        }
        return nil;
    }

    NSData *result = [NSData dataWithBytes:passwordData length:passwordLength];

    // Must release the buffer Keychain Services allocated for us.
    SecKeychainItemFreeContent(NULL, passwordData);

    return result;
}

- (NSString *)secretStringForService:(NSString *)serviceName
{
    NSData *data = [self secretDataForService:serviceName];
    if (data == nil) {
        return nil;
    }
    return [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
}

- (BOOL)hasSecretForService:(NSString *)serviceName
{
    SecKeychainItemRef item = NULL;
    OSStatus status = [self findItemForService:serviceName item:&item];
    if (item != NULL) {
        CFRelease(item);
    }
    return (status == noErr);
}

- (BOOL)deleteSecretForService:(NSString *)serviceName
{
    SecKeychainItemRef item = NULL;
    OSStatus findStatus = [self findItemForService:serviceName item:&item];

    if (findStatus == errSecItemNotFound) {
        // Nothing to delete -- treat as success, since the end state
        // the caller wants (no secret stored) is already true.
        return YES;
    }

    if (findStatus != noErr || item == NULL) {
        NSLog(@"KeychainManager: could not look up item to delete for service '%@' (OSStatus %d)",
              serviceName, (int)findStatus);
        return NO;
    }

    OSStatus deleteStatus = SecKeychainItemDelete(item);
    CFRelease(item);

    if (deleteStatus != noErr) {
        NSLog(@"KeychainManager: failed to delete item for service '%@' (OSStatus %d)",
              serviceName, (int)deleteStatus);
        return NO;
    }

    return YES;
}

@end
