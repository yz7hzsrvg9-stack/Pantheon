// GB1ExternalKnowledge.m
#import "GB1ExternalKnowledge.h"
#import "GB1Network.h"
#import "GB1JSON.h"

NSString * const kGB1ExternalKnowledgeModeOff = @"Off";
NSString * const kGB1ExternalKnowledgeModeOn = @"On";
NSString * const kGB1ExternalKnowledgeModeAskFirst = @"Ask first";

#define kGB1WikiHost @"en.wikipedia.org"
#define kGB1DDGHost @"api.duckduckgo.com"
#define kGB1BraveHost @"api.search.brave.com"
#define kGB1ExaHost @"api.exa.ai"
#define kGB1LinkupHost @"api.linkup.so"
#define kGB1TavilyHost @"api.tavily.com"
#define kGB1KnowledgePort 443
#define kGB1MaximumExternalContextCharacters 12000
#define kGB1WikiSessionCacheLimit 40

static NSMutableDictionary *gb1WikiSessionCache = nil;
static NSMutableArray *gb1WikiSessionCacheOrder = nil;
static NSArray *gb1ExternalKnowledgeSignals = nil;

@interface GB1ExternalKnowledge (Private)
+ (NSString *)encoded:(NSString *)value;
+ (NSDictionary *)braveResultForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage;
+ (NSDictionary *)exaResultForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage;
+ (NSDictionary *)linkupResultForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage;
+ (NSDictionary *)tavilyResultForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage;
+ (NSDictionary *)tavilyAnswerForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage;
+ (NSDictionary *)normalisedResultWithProvider:(NSString *)provider query:(NSString *)query items:(NSArray *)items titleKey:(NSString *)titleKey urlKey:(NSString *)urlKey contentKey:(NSString *)contentKey;
+ (NSDictionary *)mediaWikiResultForQuery:(NSString *)query error:(NSString **)errorMessage;
+ (NSDictionary *)duckDuckGoResultForQuery:(NSString *)query error:(NSString **)errorMessage;
+ (NSString *)trimContext:(NSString *)context;
+ (void)notifyTarget:(id)target selector:(SEL)selector text:(NSString *)text;
+ (NSArray *)comparisonSubjectsFromQuery:(NSString *)query;
+ (NSString *)cleanSubject:(NSString *)subject;
+ (NSArray *)wikiPagesForTitles:(NSArray *)titles headers:(NSDictionary *)headers error:(NSString **)errorMessage;
+ (NSArray *)wikiPagesForSearchSubject:(NSString *)subject headers:(NSDictionary *)headers error:(NSString **)errorMessage;
+ (void)cacheWikiPage:(NSDictionary *)page forKey:(NSString *)key;
+ (NSDictionary *)wikiResultFromPages:(NSArray *)pages originalQuery:(NSString *)query;
+ (BOOL)result:(NSDictionary *)result isRelevantToQuery:(NSString *)query;
@end

@implementation GB1ExternalKnowledge

+ (void)initialize
{
    if (self == [GB1ExternalKnowledge class]) {
        gb1ExternalKnowledgeSignals = [[NSArray alloc] initWithObjects:
            @"latest", @"current", @"today", @"yesterday", @"this week",
            @"recent", @"newest", @"price", @"available", @"release",
            @"released", @"news", @"outage", @"compare", @"versus", @" vs ",
            @"look up", @"lookup", @"search", @"check wiki", @"wikipedia",
            @"verify", @"fact check", @"latest data", @"liquid glass",
            @"macos tahoe", @"ios 26", nil];
    }
}

+ (BOOL)queryLikelyNeedsExternalKnowledge:(NSString *)query
{
    if (query == nil) return NO;
    NSString *q = [query lowercaseString];
    unsigned int i;
    for (i = 0; i < [gb1ExternalKnowledgeSignals count]; i++) {
        if ([q rangeOfString:[gb1ExternalKnowledgeSignals objectAtIndex:i]].location != NSNotFound) return YES;
    }
    return NO;
}

+ (NSDictionary *)retrieveForQuery:(NSString *)query
                    searchProvider:(NSString *)searchProvider
                       searchAPIKey:(NSString *)searchAPIKey
                    progressTarget:(id)progressTarget
                          selector:(SEL)progressSelector
                             error:(NSString **)errorMessage
{
    if (errorMessage != NULL) *errorMessage = nil;
    if (query == nil || [query length] == 0) return nil;

    NSDictionary *result = nil;
    NSString *providerError = nil;
    NSString *authenticationError = nil;

    if (searchProvider != nil && ![searchProvider isEqualToString:@"None"] &&
        searchAPIKey != nil && [searchAPIKey length] > 0) {
        [self notifyTarget:progressTarget selector:progressSelector
                      text:[NSString stringWithFormat:@"GB1: Searching %@...", searchProvider]];
        if ([searchProvider isEqualToString:@"Brave"]) result = [self braveResultForQuery:query apiKey:searchAPIKey error:&providerError];
        else if ([searchProvider isEqualToString:@"Exa"]) result = [self exaResultForQuery:query apiKey:searchAPIKey error:&providerError];
        else if ([searchProvider isEqualToString:@"Linkup"]) result = [self linkupResultForQuery:query apiKey:searchAPIKey error:&providerError];
        else if ([searchProvider isEqualToString:@"Tavily"]) result = [self tavilyResultForQuery:query apiKey:searchAPIKey error:&providerError];
        if (result != nil && [self result:result isRelevantToQuery:query]) return result;
        result = nil;
        if (providerError != nil &&
            ([providerError rangeOfString:@"HTTP 401"].location != NSNotFound ||
             [providerError rangeOfString:@"HTTP 403"].location != NSNotFound)) {
            authenticationError = [[providerError copy] autorelease];
        }
    }

    providerError = nil;
    [self notifyTarget:progressTarget selector:progressSelector text:@"GB1: Searching Wikipedia..."];
    result = [self mediaWikiResultForQuery:query error:&providerError];
    if (result != nil && [self result:result isRelevantToQuery:query]) return result;
    result = nil;

    providerError = nil;
    [self notifyTarget:progressTarget selector:progressSelector text:@"GB1: Searching DuckDuckGo..."];
    result = [self duckDuckGoResultForQuery:query error:&providerError];
    if (result != nil && [self result:result isRelevantToQuery:query]) return result;

    if (errorMessage != NULL) {
        if (authenticationError != nil) *errorMessage = authenticationError;
        else *errorMessage = (providerError != nil ? providerError : @"No useful external information was found.");
    }
    return nil;
}

/*
 * About 1,200 characters is about 300 tokens: roughly 90 seconds of reading
 * for Minerva on a Power Mac G5 (measured at about 3.3 tokens a second),
 * against about 15 minutes for the full 12,000-character context.
 */
#define kGB1ConciseContextCharacters 1200

+ (NSDictionary *)retrieveConciseForQuery:(NSString *)query
                           searchProvider:(NSString *)searchProvider
                              searchAPIKey:(NSString *)searchAPIKey
                           progressTarget:(id)progressTarget
                                 selector:(SEL)progressSelector
                                    error:(NSString **)errorMessage
{
    NSDictionary *result = nil;
    NSString *context;

    if (errorMessage != NULL) *errorMessage = nil;
    if (query == nil || [query length] == 0) return nil;

    if ([searchProvider isEqualToString:@"Tavily"] && searchAPIKey != nil && [searchAPIKey length] > 0) {
        NSString *tavilyError = nil;
        [self notifyTarget:progressTarget selector:progressSelector text:@"Pantheon: Searching Tavily..."];
        result = [self tavilyAnswerForQuery:query apiKey:searchAPIKey error:&tavilyError];
        if (result != nil) return result;
        if (tavilyError != nil &&
            ([tavilyError rangeOfString:@"HTTP 401"].location != NSNotFound ||
             [tavilyError rangeOfString:@"HTTP 403"].location != NSNotFound)) {
            if (errorMessage != NULL) *errorMessage = tavilyError;
            return nil;
        }
    }

    result = [self retrieveForQuery:query searchProvider:searchProvider searchAPIKey:searchAPIKey
                     progressTarget:progressTarget selector:progressSelector error:errorMessage];
    context = [result objectForKey:@"context"];
    if (result == nil || [context length] <= kGB1ConciseContextCharacters) return result;
    {
        NSMutableDictionary *shortened = [NSMutableDictionary dictionaryWithDictionary:result];
        [shortened setObject:[NSString stringWithFormat:@"%@\n[Shortened by Pantheon to keep Minerva quick.]",
                                 [context substringToIndex:kGB1ConciseContextCharacters]]
                      forKey:@"context"];
        return shortened;
    }
}

+ (NSDictionary *)tavilyAnswerForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage
{
    NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:
        query, @"query", @"basic", @"search_depth", [NSNumber numberWithInt:3], @"max_results",
        @"basic", @"include_answer", [NSNumber numberWithBool:NO], @"include_raw_content", nil];
    NSData *jsonData = [[GB1JSON stringify:body] dataUsingEncoding:NSUTF8StringEncoding];
    int status = 0;
    NSString *networkError = nil, *parseError = nil;
    NSData *data = [GB1Network postJSONData:jsonData toHost:kGB1TavilyHost port:kGB1KnowledgePort path:@"/search"
                               bearerAPIKey:apiKey statusCode:&status error:&networkError];
    id parsed, answer, items;
    NSMutableString *context;
    NSMutableArray *sources = [NSMutableArray array];
    unsigned int i;

    if (data == nil || status < 200 || status >= 300) {
        if (errorMessage != NULL) *errorMessage = (networkError != nil ? networkError : [NSString stringWithFormat:@"Tavily returned HTTP %d.", status]);
        return nil;
    }
    parsed = [GB1JSON parseJSONData:data error:&parseError];
    answer = [parsed isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)parsed objectForKey:@"answer"] : nil;
    items = [parsed isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)parsed objectForKey:@"results"] : nil;
    if (![answer isKindOfClass:[NSString class]] || [answer length] == 0) {
        /* No answer: fall back to these same three results, shortened. */
        NSDictionary *plain = [self normalisedResultWithProvider:@"Tavily" query:query items:items
                                                        titleKey:@"title" urlKey:@"url" contentKey:@"content"];
        NSString *plainContext = [plain objectForKey:@"context"];
        if (plain != nil && [plainContext length] > kGB1ConciseContextCharacters) {
            NSMutableDictionary *shortened = [NSMutableDictionary dictionaryWithDictionary:plain];
            [shortened setObject:[NSString stringWithFormat:@"%@\n[Shortened by Pantheon to keep Minerva quick.]",
                                     [plainContext substringToIndex:kGB1ConciseContextCharacters]]
                          forKey:@"context"];
            return shortened;
        }
        return plain;
    }

    context = [NSMutableString stringWithFormat:@"Tavily's summary of the web results: %@\n\nSources:", answer];
    if ([items isKindOfClass:[NSArray class]]) {
        for (i = 0; i < [(NSArray *)items count] && i < 3; i++) {
            id item = [(NSArray *)items objectAtIndex:i];
            NSString *title, *url;
            if (![item isKindOfClass:[NSDictionary class]]) continue;
            title = [item objectForKey:@"title"];
            url = [item objectForKey:@"url"];
            if (![url isKindOfClass:[NSString class]] || [url length] == 0) continue;
            [context appendFormat:@"\n[%u] %@ (%@)", i + 1, ([title isKindOfClass:[NSString class]] ? title : @"Untitled"), url];
            [sources addObject:url];
        }
    }
    return [NSDictionary dictionaryWithObjectsAndKeys:
        [self trimContext:context], @"context", @"Tavily", @"provider", sources, @"sources",
        query, @"query", answer, @"answer", nil];
}

+ (BOOL)result:(NSDictionary *)result isRelevantToQuery:(NSString *)query
{
    if (![result isKindOfClass:[NSDictionary class]] || ![query isKindOfClass:[NSString class]]) return NO;
    NSString *context = [result objectForKey:@"context"];
    if (![context isKindOfClass:[NSString class]] || [context length] == 0) return NO;

    NSString *queryLower = [query lowercaseString];
    NSString *contextLower = [context lowercaseString];

    /*
     * Apply strict validation to the known high-risk current-knowledge topics.
     * This prevents an unrelated page (for example, Ur programming language)
     * from being cached or injected for an Apple Liquid Glass/Tahoe lookup.
     */
    if ([queryLower rangeOfString:@"liquid glass"].location != NSNotFound) {
        if ([contextLower rangeOfString:@"liquid glass"].location == NSNotFound) return NO;
    }
    if ([queryLower rangeOfString:@"tahoe"].location != NSNotFound) {
        if ([contextLower rangeOfString:@"tahoe"].location == NSNotFound) return NO;
    }
    if ([queryLower rangeOfString:@"sequoia"].location != NSNotFound) {
        if ([contextLower rangeOfString:@"sequoia"].location == NSNotFound) return NO;
    }
    return YES;
}

+ (NSDictionary *)normalisedResultWithProvider:(NSString *)provider query:(NSString *)query items:(NSArray *)items titleKey:(NSString *)titleKey urlKey:(NSString *)urlKey contentKey:(NSString *)contentKey
{
    if (![items isKindOfClass:[NSArray class]] || [items count] == 0) return nil;
    NSMutableString *context = [NSMutableString stringWithFormat:@"%@ web results:\n", provider];
    NSMutableArray *sources = [NSMutableArray array];
    unsigned int i, count = MIN((unsigned int)[items count], 5U);
    for (i = 0; i < count; i++) {
        id item = [items objectAtIndex:i];
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSString *title = [item objectForKey:titleKey];
        NSString *url = [item objectForKey:urlKey];
        NSString *content = [item objectForKey:contentKey];
        if (![title isKindOfClass:[NSString class]]) title = @"Untitled result";
        if (![content isKindOfClass:[NSString class]] || [content length] == 0) {
            id highlights = [item objectForKey:@"highlights"];
            if ([highlights isKindOfClass:[NSArray class]]) content = [highlights componentsJoinedByString:@" "];
        }
        if (![content isKindOfClass:[NSString class]] || [content length] == 0) continue;
        [context appendFormat:@"\n%u. %@\n%@\n", i + 1, title, content];
        if ([url isKindOfClass:[NSString class]] && [url length] > 0) {
            [context appendFormat:@"Source: %@\n", url];
            [sources addObject:url];
        }
    }
    if ([sources count] == 0) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:[self trimContext:context], @"context", provider, @"provider", sources, @"sources", query, @"query", nil];
}

+ (NSDictionary *)exaResultForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage
{
    NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:
        query, @"query", [NSNumber numberWithInt:5], @"numResults", @"fast", @"type",
        [NSDictionary dictionaryWithObject:[NSNumber numberWithBool:YES] forKey:@"highlights"], @"contents", nil];
    NSString *json = [GB1JSON stringify:body];
    NSData *jsonData = [json dataUsingEncoding:NSUTF8StringEncoding];
    int status = 0; NSString *networkError = nil;
    NSData *data = [GB1Network postJSONData:jsonData toHost:kGB1ExaHost port:kGB1KnowledgePort path:@"/search" bearerAPIKey:apiKey statusCode:&status error:&networkError];
    if (data == nil || status < 200 || status >= 300) { if (errorMessage != NULL) *errorMessage = (networkError != nil ? networkError : [NSString stringWithFormat:@"Exa returned HTTP %d.", status]); return nil; }
    NSString *parseError = nil; id parsed = [GB1JSON parseJSONData:data error:&parseError];
    NSArray *items = [parsed isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)parsed objectForKey:@"results"] : nil;
    return [self normalisedResultWithProvider:@"Exa" query:query items:items titleKey:@"title" urlKey:@"url" contentKey:@"text"];
}

+ (NSDictionary *)linkupResultForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage
{
    NSString *path = [NSString stringWithFormat:@"/v1/search?q=%@&depth=standard&outputType=searchResults&maxResults=5", [self encoded:query]];
    int status = 0; NSString *networkError = nil;
    NSData *data = [GB1Network getFromHost:kGB1LinkupHost port:kGB1KnowledgePort path:path bearerAPIKey:apiKey statusCode:&status error:&networkError];
    if (data == nil || status < 200 || status >= 300) { if (errorMessage != NULL) *errorMessage = (networkError != nil ? networkError : [NSString stringWithFormat:@"Linkup returned HTTP %d.", status]); return nil; }
    NSString *parseError = nil; id parsed = [GB1JSON parseJSONData:data error:&parseError];
    NSArray *items = nil;
    if ([parsed isKindOfClass:[NSArray class]]) items = parsed;
    else if ([parsed isKindOfClass:[NSDictionary class]]) {
        items = [(NSDictionary *)parsed objectForKey:@"results"];
        if (![items isKindOfClass:[NSArray class]]) items = [(NSDictionary *)parsed objectForKey:@"searchResults"];
    }
    return [self normalisedResultWithProvider:@"Linkup" query:query items:items titleKey:@"name" urlKey:@"url" contentKey:@"content"];
}

+ (NSDictionary *)tavilyResultForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage
{
    NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:
        query, @"query", @"basic", @"search_depth", [NSNumber numberWithInt:5], @"max_results",
        [NSNumber numberWithBool:NO], @"include_answer", [NSNumber numberWithBool:NO], @"include_raw_content", nil];
    NSString *json = [GB1JSON stringify:body];
    NSData *jsonData = [json dataUsingEncoding:NSUTF8StringEncoding];
    int status = 0; NSString *networkError = nil;
    NSData *data = [GB1Network postJSONData:jsonData toHost:kGB1TavilyHost port:kGB1KnowledgePort path:@"/search" bearerAPIKey:apiKey statusCode:&status error:&networkError];
    if (data == nil || status < 200 || status >= 300) { if (errorMessage != NULL) *errorMessage = (networkError != nil ? networkError : [NSString stringWithFormat:@"Tavily returned HTTP %d.", status]); return nil; }
    NSString *parseError = nil; id parsed = [GB1JSON parseJSONData:data error:&parseError];
    NSArray *items = [parsed isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)parsed objectForKey:@"results"] : nil;
    return [self normalisedResultWithProvider:@"Tavily" query:query items:items titleKey:@"title" urlKey:@"url" contentKey:@"content"];
}

+ (NSDictionary *)braveResultForQuery:(NSString *)query apiKey:(NSString *)apiKey error:(NSString **)errorMessage
{
    NSString *path = [NSString stringWithFormat:@"/res/v1/web/search?q=%@&count=5&text_decorations=false&safesearch=moderate", [self encoded:query]];
    NSDictionary *headers = [NSDictionary dictionaryWithObjectsAndKeys:
        apiKey, @"X-Subscription-Token", @"application/json", @"Accept",
        @"GB1-PowerPC/2.0.4 (privacy-first Tiger desktop client)", @"User-Agent", nil];
    int status = 0; NSString *networkError = nil;
    NSData *data = [GB1Network getFromHost:kGB1BraveHost port:kGB1KnowledgePort path:path headers:headers statusCode:&status error:&networkError];
    if (data == nil || status < 200 || status >= 300) {
        if (errorMessage != NULL) *errorMessage = (networkError != nil ? networkError : [NSString stringWithFormat:@"Brave Search returned HTTP %d.", status]);
        return nil;
    }
    NSString *parseError = nil; id parsed = [GB1JSON parseJSONData:data error:&parseError];
    if (![parsed isKindOfClass:[NSDictionary class]]) return nil;
    id web = [(NSDictionary *)parsed objectForKey:@"web"];
    id results = [web isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)web objectForKey:@"results"] : nil;
    if (![results isKindOfClass:[NSArray class]] || [results count] == 0) return nil;
    NSMutableString *context = [NSMutableString stringWithString:@"Brave Search web results:\n"];
    NSMutableArray *sources = [NSMutableArray array];
    unsigned int i, count = MIN((unsigned int)[results count], 5U);
    for (i = 0; i < count; i++) {
        id item = [results objectAtIndex:i]; if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSString *title = [item objectForKey:@"title"];
        NSString *url = [item objectForKey:@"url"];
        NSString *description = [item objectForKey:@"description"];
        if (![title isKindOfClass:[NSString class]] || ![description isKindOfClass:[NSString class]]) continue;
        [context appendFormat:@"\n%u. %@\n%@\n", i + 1, title, description];
        if ([url isKindOfClass:[NSString class]]) { [context appendFormat:@"Source: %@\n", url]; [sources addObject:url]; }
    }
    if ([sources count] == 0) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:[self trimContext:context], @"context", @"Brave Search", @"provider", sources, @"sources", query, @"query", nil];
}

+ (NSDictionary *)mediaWikiResultForQuery:(NSString *)query error:(NSString **)errorMessage
{
    if (gb1WikiSessionCache == nil) gb1WikiSessionCache = [[NSMutableDictionary alloc] init];
    if (gb1WikiSessionCacheOrder == nil) gb1WikiSessionCacheOrder = [[NSMutableArray alloc] init];

    NSDictionary *headers = [NSDictionary dictionaryWithObjectsAndKeys:
        @"GB1-PowerPC/2.0.4 (privacy-first Tiger desktop client; MediaWiki retrieval)", @"User-Agent",
        @"application/json", @"Accept", nil];
    NSArray *subjects = [self comparisonSubjectsFromQuery:query];
    NSMutableArray *titles = [NSMutableArray array];
    NSMutableArray *pages = [NSMutableArray array];
    unsigned int i;

    if ([subjects count] > 0) {
        for (i = 0; i < [subjects count]; i++) {
            NSString *subject = [subjects objectAtIndex:i];
            NSDictionary *cached = [gb1WikiSessionCache objectForKey:[subject lowercaseString]];
            if (cached != nil) [pages addObject:cached];
            else [titles addObject:subject];
        }

        if ([titles count] > 0) {
            NSArray *directPages = [self wikiPagesForTitles:titles headers:headers error:errorMessage];
            if (directPages != nil) [pages addObjectsFromArray:directPages];
        }

        /*
         * Verify coverage for every requested subject, regardless of raw page
         * count. Two returned pages do not necessarily mean that both subjects
         * were represented (for example, redirects may overlap).
         *
         * Missing subjects are recovered through the same one-request
         * generator=search path used by ordinary lookups. This avoids the older
         * search-title-then-fetch sequence and reuses the proven retrieval path.
         */
        for (i = 0; i < [subjects count]; i++) {
            NSString *subject = [subjects objectAtIndex:i];
            NSString *subjectLower = [subject lowercaseString];
            BOOL represented = NO;
            unsigned int j;

            for (j = 0; j < [pages count]; j++) {
                NSString *pageTitle = [[pages objectAtIndex:j] objectForKey:@"title"];
                if ([pageTitle isKindOfClass:[NSString class]]) {
                    NSString *pageLower = [pageTitle lowercaseString];
                    if ([pageLower isEqualToString:subjectLower] ||
                        [pageLower rangeOfString:subjectLower].location != NSNotFound ||
                        [subjectLower rangeOfString:pageLower].location != NSNotFound) {
                        represented = YES;
                        break;
                    }
                }
            }

            if (!represented) {
                NSArray *recoveredPages = [self wikiPagesForSearchSubject:subject
                                                                  headers:headers
                                                                    error:errorMessage];
                if (recoveredPages != nil) {
                    unsigned int k;
                    for (k = 0; k < [recoveredPages count]; k++) {
                        NSDictionary *recoveredPage = [recoveredPages objectAtIndex:k];
                        NSString *recoveredTitle = [recoveredPage objectForKey:@"title"];
                        BOOL duplicate = NO;
                        unsigned int existingIndex;
                        for (existingIndex = 0; existingIndex < [pages count]; existingIndex++) {
                            NSString *existingTitle = [[pages objectAtIndex:existingIndex] objectForKey:@"title"];
                            if ([existingTitle isKindOfClass:[NSString class]] &&
                                [recoveredTitle isKindOfClass:[NSString class]] &&
                                [existingTitle caseInsensitiveCompare:recoveredTitle] == NSOrderedSame) {
                                duplicate = YES;
                                break;
                            }
                        }
                        if (!duplicate) [pages addObject:recoveredPage];
                    }
                }
            }
        }
    } else {
        NSDictionary *cached = [gb1WikiSessionCache objectForKey:[query lowercaseString]];
        if (cached != nil) {
            [pages addObject:cached];
        } else {
            NSArray *fetched = [self wikiPagesForSearchSubject:query headers:headers error:errorMessage];
            if (fetched != nil) [pages addObjectsFromArray:fetched];
        }
    }

    if ([pages count] == 0) return nil;
    return [self wikiResultFromPages:pages originalQuery:query];
}

+ (NSArray *)wikiPagesForTitles:(NSArray *)titles headers:(NSDictionary *)headers error:(NSString **)errorMessage
{
    if ([titles count] == 0) return [NSArray array];
    NSString *joined = [titles componentsJoinedByString:@"|"];
    unsigned int extractLimit = (unsigned int)[titles count];
    if (extractLimit < 1U) extractLimit = 1U;
    if (extractLimit > 20U) extractLimit = 20U;

    /*
     * Set exlimit explicitly for multi-title requests. MediaWiki/TextExtracts
     * defaults have varied between versions and installations; specifying the
     * batch size removes that ambiguity without depending on server defaults.
     */
    NSString *path = [NSString stringWithFormat:@"/w/api.php?action=query&prop=extracts|info|revisions&inprop=url&rvprop=timestamp&explaintext=1&exintro=1&exlimit=%u&redirects=1&titles=%@&format=json&formatversion=2&utf8=1", extractLimit, [self encoded:joined]];
    int status = 0; NSString *networkError = nil;
    NSData *data = [GB1Network getFromHost:kGB1WikiHost port:kGB1KnowledgePort path:path headers:headers statusCode:&status error:&networkError];
    if (data == nil || status < 200 || status >= 300) {
        if (errorMessage != NULL) *errorMessage = (networkError != nil ? networkError : [NSString stringWithFormat:@"Wikipedia returned HTTP %d.", status]);
        return nil;
    }
    NSString *parseError = nil; id parsed = [GB1JSON parseJSONData:data error:&parseError];
    id queryObj = [parsed isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)parsed objectForKey:@"query"] : nil;
    id rawPages = [queryObj isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)queryObj objectForKey:@"pages"] : nil;
    if (![rawPages isKindOfClass:[NSArray class]]) return nil;

    NSMutableArray *valid = [NSMutableArray array];
    unsigned int i;
    for (i = 0; i < [rawPages count]; i++) {
        id page = [rawPages objectAtIndex:i];
        if (![page isKindOfClass:[NSDictionary class]]) continue;
        id missingValue = [page objectForKey:@"missing"];
        if ([missingValue respondsToSelector:@selector(boolValue)] && [missingValue boolValue]) continue;
        NSString *title = [page objectForKey:@"title"];
        NSString *extract = [page objectForKey:@"extract"];
        if (![title isKindOfClass:[NSString class]] || ![extract isKindOfClass:[NSString class]] || [extract length] < 120) continue;
        NSMutableDictionary *copy = [NSMutableDictionary dictionaryWithDictionary:page];
        id revisions = [page objectForKey:@"revisions"];
        if ([revisions isKindOfClass:[NSArray class]] && [revisions count] > 0) {
            id revision = [revisions objectAtIndex:0];
            NSString *timestamp = [revision isKindOfClass:[NSDictionary class]] ? [revision objectForKey:@"timestamp"] : nil;
            if ([timestamp isKindOfClass:[NSString class]]) [copy setObject:timestamp forKey:@"revisionTimestamp"];
        }
        [valid addObject:copy];
        [self cacheWikiPage:copy forKey:[title lowercaseString]];
        unsigned int j;
        for (j = 0; j < [titles count]; j++) {
            NSString *requestedTitle = [titles objectAtIndex:j];
            NSString *requestedLower = [requestedTitle lowercaseString];
            NSString *pageLower = [title lowercaseString];
            if ([requestedLower isEqualToString:pageLower] ||
                [requestedLower rangeOfString:pageLower].location != NSNotFound ||
                [pageLower rangeOfString:requestedLower].location != NSNotFound) {
                [self cacheWikiPage:copy forKey:requestedLower];
            }
        }
    }
    return valid;
}

+ (NSArray *)wikiPagesForSearchSubject:(NSString *)subject headers:(NSDictionary *)headers error:(NSString **)errorMessage
{
    NSString *path = [NSString stringWithFormat:@"/w/api.php?action=query&generator=search&gsrsearch=%@&gsrlimit=1&prop=extracts|info|revisions&inprop=url&rvprop=timestamp&explaintext=1&exintro=1&redirects=1&format=json&formatversion=2&utf8=1", [self encoded:subject]];
    int status = 0; NSString *networkError = nil;
    NSData *data = [GB1Network getFromHost:kGB1WikiHost port:kGB1KnowledgePort path:path headers:headers statusCode:&status error:&networkError];
    if (data == nil || status < 200 || status >= 300) {
        if (errorMessage != NULL) *errorMessage = (networkError != nil ? networkError : [NSString stringWithFormat:@"Wikipedia returned HTTP %d.", status]);
        return nil;
    }

    NSString *parseError = nil; id parsed = [GB1JSON parseJSONData:data error:&parseError];
    id queryObj = [parsed isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)parsed objectForKey:@"query"] : nil;
    id rawPages = [queryObj isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)queryObj objectForKey:@"pages"] : nil;
    if (![rawPages isKindOfClass:[NSArray class]]) return nil;

    NSMutableArray *valid = [NSMutableArray array];
    unsigned int i;
    for (i = 0; i < [rawPages count]; i++) {
        id page = [rawPages objectAtIndex:i];
        if (![page isKindOfClass:[NSDictionary class]]) continue;
        NSString *title = [page objectForKey:@"title"];
        NSString *extract = [page objectForKey:@"extract"];
        if (![title isKindOfClass:[NSString class]] || ![extract isKindOfClass:[NSString class]] || [extract length] < 120) continue;
        NSMutableDictionary *copy = [NSMutableDictionary dictionaryWithDictionary:page];
        id revisions = [page objectForKey:@"revisions"];
        if ([revisions isKindOfClass:[NSArray class]] && [revisions count] > 0) {
            id revision = [revisions objectAtIndex:0];
            NSString *timestamp = [revision isKindOfClass:[NSDictionary class]] ? [revision objectForKey:@"timestamp"] : nil;
            if ([timestamp isKindOfClass:[NSString class]]) [copy setObject:timestamp forKey:@"revisionTimestamp"];
        }
        [valid addObject:copy];
        [self cacheWikiPage:copy forKey:[title lowercaseString]];
        [self cacheWikiPage:copy forKey:[subject lowercaseString]];
    }
    return valid;
}

+ (void)cacheWikiPage:(NSDictionary *)page forKey:(NSString *)key
{
    if (page == nil || key == nil || [key length] == 0) return;
    if (gb1WikiSessionCache == nil) gb1WikiSessionCache = [[NSMutableDictionary alloc] init];
    if (gb1WikiSessionCacheOrder == nil) gb1WikiSessionCacheOrder = [[NSMutableArray alloc] init];

    if ([gb1WikiSessionCache objectForKey:key] == nil) {
        [gb1WikiSessionCacheOrder addObject:key];
    }
    [gb1WikiSessionCache setObject:page forKey:key];

    while ([gb1WikiSessionCacheOrder count] > kGB1WikiSessionCacheLimit) {
        NSString *oldestKey = [gb1WikiSessionCacheOrder objectAtIndex:0];
        [gb1WikiSessionCache removeObjectForKey:oldestKey];
        [gb1WikiSessionCacheOrder removeObjectAtIndex:0];
    }
}

+ (NSDictionary *)wikiResultFromPages:(NSArray *)pages originalQuery:(NSString *)query
{
    NSMutableString *context = [NSMutableString stringWithString:@"Wikipedia information retrieved through MediaWiki:\n"];
    NSMutableArray *sources = [NSMutableArray array];
    unsigned int i;
    for (i = 0; i < [pages count]; i++) {
        NSDictionary *page = [pages objectAtIndex:i];
        NSString *title = [page objectForKey:@"title"];
        NSString *extract = [page objectForKey:@"extract"];
        NSString *fullurl = [page objectForKey:@"fullurl"];
        NSString *timestamp = [page objectForKey:@"revisionTimestamp"];
        if (![title isKindOfClass:[NSString class]] || ![extract isKindOfClass:[NSString class]]) continue;
        [context appendFormat:@"\nArticle: %@\n", title];
        if ([timestamp isKindOfClass:[NSString class]]) [context appendFormat:@"Latest article revision: %@\n", timestamp];
        [context appendFormat:@"%@\n", extract];
        if ([fullurl isKindOfClass:[NSString class]]) {
            [context appendFormat:@"Source: %@\n", fullurl];
            [sources addObject:fullurl];
        }
    }
    if ([sources count] == 0 || [context length] < 160) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:[self trimContext:context], @"context", @"Wikipedia (MediaWiki)", @"provider", sources, @"sources", query, @"query", nil];
}

+ (NSArray *)comparisonSubjectsFromQuery:(NSString *)query
{
    if (query == nil || [query length] == 0) return [NSArray array];

    NSString *lower = [query lowercaseString];
    NSString *tail = query;
    NSString *tailLower = lower;
    BOOL comparisonIntent = NO;

    NSRange compareRange = [lower rangeOfString:@"compare "];
    NSRange comparedWithRange = [lower rangeOfString:@" compared with "];
    NSRange comparedToRange = [lower rangeOfString:@" compared to "];
    NSRange betweenRange = [lower rangeOfString:@"between "];

    if (compareRange.location != NSNotFound) {
        comparisonIntent = YES;
        tail = [query substringFromIndex:compareRange.location + compareRange.length];
        tailLower = [tail lowercaseString];
    } else if (betweenRange.location != NSNotFound) {
        comparisonIntent = YES;
        tail = [query substringFromIndex:betweenRange.location + betweenRange.length];
        tailLower = [tail lowercaseString];
    } else if ([lower rangeOfString:@" versus "].location != NSNotFound ||
               [lower rangeOfString:@" vs. "].location != NSNotFound ||
               [lower rangeOfString:@" vs "].location != NSNotFound ||
               comparedWithRange.location != NSNotFound ||
               comparedToRange.location != NSNotFound ||
               [lower rangeOfString:@"difference between "].location != NSNotFound ||
               [lower rangeOfString:@"differences between "].location != NSNotFound) {
        comparisonIntent = YES;
    }

    if (!comparisonIntent) return [NSArray array];

    NSArray *delimiters = [NSArray arrayWithObjects:
        @" compared with ", @" compared to ", @" versus ", @" vs. ", @" vs ",
        @" to ", @" and ", nil];
    unsigned int i;
    for (i = 0; i < [delimiters count]; i++) {
        NSString *delimiter = [delimiters objectAtIndex:i];
        NSRange r = [tailLower rangeOfString:delimiter];
        if (r.location != NSNotFound) {
            NSString *left = [self cleanSubject:[tail substringToIndex:r.location]];
            NSString *right = [self cleanSubject:[tail substringFromIndex:r.location + r.length]];
            if ([left length] > 0 && [right length] > 0) {
                return [NSArray arrayWithObjects:left, right, nil];
            }
        }
    }
    return [NSArray array];
}

+ (NSString *)cleanSubject:(NSString *)subject
{
    NSString *s = [subject stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    /*
     * Remove only leading request language. Avoid global deletion of words
     * such as "current" or "new", which may legitimately belong to a title.
     */
    NSArray *prefixes = [NSArray arrayWithObjects:
        @"look up latest data, ", @"look up latest data ",
        @"lookup latest data, ", @"lookup latest data ",
        @"check latest data, ", @"check latest data ",
        @"look up ", @"lookup ", @"search for ", @"search ",
        @"check wikipedia for ", @"check wiki for ", @"check wiki ",
        @"check ", @"verify ", @"tell me about ",
        @"information on ", @"info on ", @"details about ", nil];
    BOOL removedPrefix = YES;
    while (removedPrefix && [s length] > 0) {
        removedPrefix = NO;
        NSString *lower = [s lowercaseString];
        unsigned int prefixIndex;
        for (prefixIndex = 0; prefixIndex < [prefixes count]; prefixIndex++) {
            NSString *prefix = [prefixes objectAtIndex:prefixIndex];
            if ([lower hasPrefix:prefix]) {
                s = [[s substringFromIndex:[prefix length]]
                    stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                removedPrefix = YES;
                break;
            }
        }
    }

    NSCharacterSet *punct = [NSCharacterSet characterSetWithCharactersInString:@".,;:!?\"'()[]{}"];
    while ([s length] > 0 && [punct characterIsMember:[s characterAtIndex:[s length] - 1]]) s = [s substringToIndex:[s length] - 1];
    NSMutableString *normalised = [NSMutableString stringWithString:s];
    [normalised replaceOccurrencesOfString:@"Mac OS "
                                 withString:@"macOS "
                                    options:NSCaseInsensitiveSearch
                                      range:NSMakeRange(0, [normalised length])];
    return [normalised stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (NSDictionary *)duckDuckGoResultForQuery:(NSString *)query error:(NSString **)errorMessage
{
    NSString *path = [NSString stringWithFormat:@"/?q=%@&format=json&no_html=1&no_redirect=1&skip_disambig=1", [self encoded:query]];
    NSDictionary *headers = [NSDictionary dictionaryWithObject:@"GB1-PowerPC/2.0.4 (privacy-first Tiger desktop client)" forKey:@"User-Agent"];
    int status = 0; NSString *networkError = nil;
    NSData *data = [GB1Network getFromHost:kGB1DDGHost port:kGB1KnowledgePort path:path headers:headers statusCode:&status error:&networkError];
    if (data == nil || status < 200 || status >= 300) {
        if (errorMessage != NULL) *errorMessage = (networkError != nil ? networkError : [NSString stringWithFormat:@"DuckDuckGo returned HTTP %d.", status]);
        return nil;
    }
    NSString *parseError = nil; id parsed = [GB1JSON parseJSONData:data error:&parseError];
    if (![parsed isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary *d = (NSDictionary *)parsed;
    NSString *abstract = [d objectForKey:@"AbstractText"];
    NSString *answer = [d objectForKey:@"Answer"];
    NSString *definition = [d objectForKey:@"Definition"];
    NSString *source = [d objectForKey:@"AbstractSource"];
    NSString *url = [d objectForKey:@"AbstractURL"];
    NSMutableString *context = [NSMutableString stringWithString:@"DuckDuckGo Instant Answer:\n"];
    if ([answer isKindOfClass:[NSString class]] && [answer length] > 0) [context appendFormat:@"%@\n", answer];
    if ([abstract isKindOfClass:[NSString class]] && [abstract length] > 0) [context appendFormat:@"%@\n", abstract];
    if ([definition isKindOfClass:[NSString class]] && [definition length] > 0) [context appendFormat:@"%@\n", definition];
    if ([context length] < 60) return nil;
    if ([source isKindOfClass:[NSString class]] && [source length] > 0) [context appendFormat:@"Source: %@\n", source];
    if ([url isKindOfClass:[NSString class]] && [url length] > 0) [context appendFormat:@"URL: %@\n", url];
    NSArray *sources = ([url isKindOfClass:[NSString class]] && [url length] > 0) ? [NSArray arrayWithObject:url] : [NSArray array];
    return [NSDictionary dictionaryWithObjectsAndKeys:[self trimContext:context], @"context", @"DuckDuckGo Instant Answer", @"provider", sources, @"sources", query, @"query", nil];
}

+ (void)notifyTarget:(id)target selector:(SEL)selector text:(NSString *)text
{
    if (target == nil || selector == NULL || text == nil || ![target respondsToSelector:selector]) return;
    [target performSelectorOnMainThread:selector withObject:text waitUntilDone:NO];
}

+ (NSString *)encoded:(NSString *)value
{
    CFStringRef escaped = CFURLCreateStringByAddingPercentEscapes(kCFAllocatorDefault, (CFStringRef)value, NULL, CFSTR("!*'();:@&=+$,/?%#[]"), kCFStringEncodingUTF8);
    return [(NSString *)escaped autorelease];
}

+ (NSString *)trimContext:(NSString *)context
{
    if ([context length] <= kGB1MaximumExternalContextCharacters) return context;
    return [NSString stringWithFormat:@"%@\n[External material truncated by GB1.]", [context substringToIndex:kGB1MaximumExternalContextCharacters]];
}
@end
