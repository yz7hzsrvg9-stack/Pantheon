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

// Pantheon 2, for Minerva: a short result. Tavily gives its own concise
// answer ("answer") from at most three results, without page text; other
// services' results are cut to about 300 tokens.
+ (NSDictionary *)retrieveConciseForQuery:(NSString *)query
                           searchProvider:(NSString *)searchProvider
                              searchAPIKey:(NSString *)searchAPIKey
                           progressTarget:(id)progressTarget
                                 selector:(SEL)progressSelector
                                    error:(NSString **)errorMessage;
@end
