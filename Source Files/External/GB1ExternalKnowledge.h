// GB1ExternalKnowledge.h
#import <Cocoa/Cocoa.h>

extern NSString * const kGB1ExternalKnowledgeModeOff;
extern NSString * const kGB1ExternalKnowledgeModeOn;
extern NSString * const kGB1ExternalKnowledgeModeAskFirst;

@interface GB1ExternalKnowledge : NSObject
+ (BOOL)queryLikelyNeedsExternalKnowledge:(NSString *)query;
+ (NSDictionary *)retrieveForQuery:(NSString *)query
                    searchProvider:(NSString *)searchProvider
                       searchAPIKey:(NSString *)searchAPIKey
                    progressTarget:(id)progressTarget
                          selector:(SEL)progressSelector
                             error:(NSString **)errorMessage;
@end
