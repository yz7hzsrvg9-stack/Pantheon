//
//  GB1JSON.m
//  Pantheon
//

#import "GB1JSON.h"
#import <stdlib.h>

// ---------------------------------------------------------------
// Encoding (Foundation object graph -> JSON NSString)
// ---------------------------------------------------------------

@interface GB1JSON (Private)
+ (void)appendObject:(id)object toString:(NSMutableString *)output;
+ (void)appendEscapedString:(NSString *)string toString:(NSMutableString *)output;
+ (BOOL)number:(NSNumber *)number isBoolean:(BOOL *)outBoolValue;

+ (id)parseValueFromString:(NSString *)source
                     cursor:(unsigned int *)cursor
                     length:(unsigned int)length
                      error:(NSString **)errorMessage;
+ (void)skipWhitespaceInString:(NSString *)source
                         cursor:(unsigned int *)cursor
                         length:(unsigned int)length;
+ (id)parseObjectFromString:(NSString *)source
                      cursor:(unsigned int *)cursor
                      length:(unsigned int)length
                       error:(NSString **)errorMessage;
+ (id)parseArrayFromString:(NSString *)source
                     cursor:(unsigned int *)cursor
                     length:(unsigned int)length
                      error:(NSString **)errorMessage;
+ (NSString *)parseStringFromString:(NSString *)source
                              cursor:(unsigned int *)cursor
                              length:(unsigned int)length
                               error:(NSString **)errorMessage;
+ (NSNumber *)parseNumberFromString:(NSString *)source
                              cursor:(unsigned int *)cursor
                              length:(unsigned int)length
                               error:(NSString **)errorMessage;
+ (id)parseLiteralFromString:(NSString *)source
                       cursor:(unsigned int *)cursor
                       length:(unsigned int)length
                        error:(NSString **)errorMessage;
@end

@implementation GB1JSON

// -----------------------------------------------------------------
// Public: stringify
// -----------------------------------------------------------------

+ (NSString *)stringify:(id)object
{
    NSMutableString *output = [NSMutableString string];
    [self appendObject:object toString:output];
    return output;
}

// Distinguishes an NSNumber created via +numberWithBool: from other
// NSNumbers, by inspecting its Objective-C type encoding. BOOL is a
// signed char on this platform, so +numberWithBool: produces a
// number whose -objCType is "c". This is a convention, not a
// language guarantee -- see the header comment for why it's safe in
// this codebase.
+ (BOOL)number:(NSNumber *)number isBoolean:(BOOL *)outBoolValue
{
    const char *type = [number objCType];
    if (type != NULL && type[0] == 'c' && type[1] == '\0') {
        if (outBoolValue != NULL) {
            *outBoolValue = [number boolValue];
        }
        return YES;
    }
    return NO;
}

+ (void)appendObject:(id)object toString:(NSMutableString *)output
{
    if (object == nil || object == [NSNull null]) {
        [output appendString:@"null"];
        return;
    }

    if ([object isKindOfClass:[NSString class]]) {
        [self appendEscapedString:(NSString *)object toString:output];
        return;
    }

    if ([object isKindOfClass:[NSNumber class]]) {
        NSNumber *number = (NSNumber *)object;
        BOOL boolValue = NO;
        if ([self number:number isBoolean:&boolValue]) {
            [output appendString:(boolValue ? @"true" : @"false")];
        } else {
            // NSNumber's -stringValue produces a locale-independent
            // decimal representation, which is what JSON requires.
            [output appendString:[number stringValue]];
        }
        return;
    }

    if ([object isKindOfClass:[NSArray class]]) {
        NSArray *array = (NSArray *)object;
        unsigned int count = [array count];
        unsigned int i;
        [output appendString:@"["];
        for (i = 0; i < count; i++) {
            if (i > 0) {
                [output appendString:@","];
            }
            [self appendObject:[array objectAtIndex:i] toString:output];
        }
        [output appendString:@"]"];
        return;
    }

    if ([object isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)object;
        NSEnumerator *keyEnumerator = [dict keyEnumerator];
        id key;
        BOOL first = YES;
        [output appendString:@"{"];
        while ((key = [keyEnumerator nextObject]) != nil) {
            if (!first) {
                [output appendString:@","];
            }
            first = NO;
            // JSON object keys must be strings; if a caller hands us
            // a non-string key, coerce via -description rather than
            // fail the whole encode.
            NSString *keyString = [key isKindOfClass:[NSString class]]
                ? (NSString *)key
                : [key description];
            [self appendEscapedString:keyString toString:output];
            [output appendString:@":"];
            [self appendObject:[dict objectForKey:key] toString:output];
        }
        [output appendString:@"}"];
        return;
    }

    // Unsupported type -- log it, but still emit `null` so the
    // overall document stays syntactically valid rather than
    // silently truncating.
    NSLog(@"GB1JSON: cannot encode object of class %@, emitting null", [object class]);
    [output appendString:@"null"];
}

+ (void)appendEscapedString:(NSString *)string toString:(NSMutableString *)output
{
    unsigned int length = [string length];
    unsigned int i;

    [output appendString:@"\""];

    for (i = 0; i < length; i++) {
        unichar c = [string characterAtIndex:i];

        switch (c) {
            case '"':  [output appendString:@"\\\""]; break;
            case '\\': [output appendString:@"\\\\"]; break;
            case '\b': [output appendString:@"\\b"];  break;
            case '\f': [output appendString:@"\\f"];  break;
            case '\n': [output appendString:@"\\n"];  break;
            case '\r': [output appendString:@"\\r"];  break;
            case '\t': [output appendString:@"\\t"];  break;
            default:
                if (c < 0x20) {
                    [output appendFormat:@"\\u%04x", c];
                } else {
                    // Everything else, including multi-byte UTF-8
                    // characters and characters outside the BMP
                    // (represented as UTF-16 surrogate pairs), is
                    // passed straight through -- valid JSON permits
                    // literal UTF-8 in string content, only the
                    // handful of characters above require escaping.
                    [output appendFormat:@"%C", c];
                }
                break;
        }
    }

    [output appendString:@"\""];
}

// -----------------------------------------------------------------
// Public: parsing
// -----------------------------------------------------------------

+ (id)parseJSONData:(NSData *)jsonData error:(NSString **)errorMessage
{
    if (jsonData == nil) {
        if (errorMessage != NULL) {
            *errorMessage = @"No data provided";
        }
        return nil;
    }

    NSString *source = [[[NSString alloc] initWithData:jsonData
                                                encoding:NSUTF8StringEncoding] autorelease];
    if (source == nil) {
        if (errorMessage != NULL) {
            *errorMessage = @"Data is not valid UTF-8";
        }
        return nil;
    }

    return [self parseJSONString:source error:errorMessage];
}

+ (id)parseJSONString:(NSString *)jsonString error:(NSString **)errorMessage
{
    if (jsonString == nil) {
        if (errorMessage != NULL) {
            *errorMessage = @"No string provided";
        }
        return nil;
    }

    unsigned int length = [jsonString length];
    unsigned int cursor = 0;

    [self skipWhitespaceInString:jsonString cursor:&cursor length:length];
    id result = [self parseValueFromString:jsonString cursor:&cursor length:length error:errorMessage];
    if (result == nil) {
        return nil;
    }

    [self skipWhitespaceInString:jsonString cursor:&cursor length:length];
    if (cursor != length) {
        if (errorMessage != NULL) {
            *errorMessage = [NSString stringWithFormat:
                @"Unexpected trailing content at character %u", cursor];
        }
        return nil;
    }

    return result;
}

+ (void)skipWhitespaceInString:(NSString *)source
                         cursor:(unsigned int *)cursor
                         length:(unsigned int)length
{
    while (*cursor < length) {
        unichar c = [source characterAtIndex:*cursor];
        if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
            (*cursor)++;
        } else {
            break;
        }
    }
}

+ (id)parseValueFromString:(NSString *)source
                     cursor:(unsigned int *)cursor
                     length:(unsigned int)length
                      error:(NSString **)errorMessage
{
    [self skipWhitespaceInString:source cursor:cursor length:length];

    if (*cursor >= length) {
        if (errorMessage != NULL) {
            *errorMessage = @"Unexpected end of JSON while expecting a value";
        }
        return nil;
    }

    unichar c = [source characterAtIndex:*cursor];

    if (c == '{') {
        return [self parseObjectFromString:source cursor:cursor length:length error:errorMessage];
    }
    if (c == '[') {
        return [self parseArrayFromString:source cursor:cursor length:length error:errorMessage];
    }
    if (c == '"') {
        return [self parseStringFromString:source cursor:cursor length:length error:errorMessage];
    }
    if (c == 't' || c == 'f' || c == 'n') {
        return [self parseLiteralFromString:source cursor:cursor length:length error:errorMessage];
    }
    if (c == '-' || (c >= '0' && c <= '9')) {
        return [self parseNumberFromString:source cursor:cursor length:length error:errorMessage];
    }

    if (errorMessage != NULL) {
        *errorMessage = [NSString stringWithFormat:
            @"Unexpected character '%C' at position %u", c, *cursor];
    }
    return nil;
}

+ (id)parseObjectFromString:(NSString *)source
                      cursor:(unsigned int *)cursor
                      length:(unsigned int)length
                       error:(NSString **)errorMessage
{
    // Consume '{'
    (*cursor)++;

    NSMutableDictionary *result = [NSMutableDictionary dictionary];

    [self skipWhitespaceInString:source cursor:cursor length:length];
    if (*cursor < length && [source characterAtIndex:*cursor] == '}') {
        (*cursor)++;
        return result;
    }

    while (YES) {
        [self skipWhitespaceInString:source cursor:cursor length:length];

        if (*cursor >= length || [source characterAtIndex:*cursor] != '"') {
            if (errorMessage != NULL) {
                *errorMessage = [NSString stringWithFormat:
                    @"Expected string key at position %u", *cursor];
            }
            return nil;
        }

        NSString *key = [self parseStringFromString:source cursor:cursor length:length error:errorMessage];
        if (key == nil) {
            return nil;
        }

        [self skipWhitespaceInString:source cursor:cursor length:length];
        if (*cursor >= length || [source characterAtIndex:*cursor] != ':') {
            if (errorMessage != NULL) {
                *errorMessage = [NSString stringWithFormat:
                    @"Expected ':' after key at position %u", *cursor];
            }
            return nil;
        }
        (*cursor)++; // consume ':'

        id value = [self parseValueFromString:source cursor:cursor length:length error:errorMessage];
        if (value == nil) {
            return nil;
        }

        [result setObject:value forKey:key];

        [self skipWhitespaceInString:source cursor:cursor length:length];
        if (*cursor >= length) {
            if (errorMessage != NULL) {
                *errorMessage = @"Unterminated object";
            }
            return nil;
        }

        unichar next = [source characterAtIndex:*cursor];
        if (next == ',') {
            (*cursor)++;
            continue;
        }
        if (next == '}') {
            (*cursor)++;
            break;
        }

        if (errorMessage != NULL) {
            *errorMessage = [NSString stringWithFormat:
                @"Expected ',' or '}' at position %u", *cursor];
        }
        return nil;
    }

    return result;
}

+ (id)parseArrayFromString:(NSString *)source
                     cursor:(unsigned int *)cursor
                     length:(unsigned int)length
                      error:(NSString **)errorMessage
{
    // Consume '['
    (*cursor)++;

    NSMutableArray *result = [NSMutableArray array];

    [self skipWhitespaceInString:source cursor:cursor length:length];
    if (*cursor < length && [source characterAtIndex:*cursor] == ']') {
        (*cursor)++;
        return result;
    }

    while (YES) {
        id value = [self parseValueFromString:source cursor:cursor length:length error:errorMessage];
        if (value == nil) {
            return nil;
        }
        [result addObject:value];

        [self skipWhitespaceInString:source cursor:cursor length:length];
        if (*cursor >= length) {
            if (errorMessage != NULL) {
                *errorMessage = @"Unterminated array";
            }
            return nil;
        }

        unichar next = [source characterAtIndex:*cursor];
        if (next == ',') {
            (*cursor)++;
            continue;
        }
        if (next == ']') {
            (*cursor)++;
            break;
        }

        if (errorMessage != NULL) {
            *errorMessage = [NSString stringWithFormat:
                @"Expected ',' or ']' at position %u", *cursor];
        }
        return nil;
    }

    return result;
}

+ (NSString *)parseStringFromString:(NSString *)source
                              cursor:(unsigned int *)cursor
                              length:(unsigned int)length
                               error:(NSString **)errorMessage
{
    // Consume opening quote
    (*cursor)++;

    NSMutableString *result = [NSMutableString string];

    while (YES) {
        if (*cursor >= length) {
            if (errorMessage != NULL) {
                *errorMessage = @"Unterminated string";
            }
            return nil;
        }

        unichar c = [source characterAtIndex:*cursor];

        if (c == '"') {
            (*cursor)++; // consume closing quote
            break;
        }

        if (c == '\\') {
            (*cursor)++;
            if (*cursor >= length) {
                if (errorMessage != NULL) {
                    *errorMessage = @"Unterminated escape sequence";
                }
                return nil;
            }

            unichar escaped = [source characterAtIndex:*cursor];
            switch (escaped) {
                case '"':  [result appendString:@"\""]; (*cursor)++; break;
                case '\\': [result appendString:@"\\"]; (*cursor)++; break;
                case '/':  [result appendString:@"/"];  (*cursor)++; break;
                case 'b':  [result appendString:@"\b"]; (*cursor)++; break;
                case 'f':  [result appendString:@"\f"]; (*cursor)++; break;
                case 'n':  [result appendString:@"\n"]; (*cursor)++; break;
                case 'r':  [result appendString:@"\r"]; (*cursor)++; break;
                case 't':  [result appendString:@"\t"]; (*cursor)++; break;
                case 'u': {
                    (*cursor)++; // move past 'u'
                    if (*cursor + 4 > length) {
                        if (errorMessage != NULL) {
                            *errorMessage = @"Truncated \\u escape";
                        }
                        return nil;
                    }

                    // Parse the 4 hex digits by hand rather than via
                    // NSScanner, to avoid depending on a Foundation
                    // method whose exact OS X version availability
                    // isn't clearly documented -- this needs nothing
                    // beyond basic character comparisons.
                    unsigned int codeUnit = 0;
                    unsigned int hexIndex;
                    BOOL validHex = YES;
                    for (hexIndex = 0; hexIndex < 4; hexIndex++) {
                        unichar hexChar = [source characterAtIndex:(*cursor + hexIndex)];
                        unsigned int digitValue;
                        if (hexChar >= '0' && hexChar <= '9') {
                            digitValue = hexChar - '0';
                        } else if (hexChar >= 'a' && hexChar <= 'f') {
                            digitValue = 10 + (hexChar - 'a');
                        } else if (hexChar >= 'A' && hexChar <= 'F') {
                            digitValue = 10 + (hexChar - 'A');
                        } else {
                            validHex = NO;
                            break;
                        }
                        codeUnit = (codeUnit << 4) | digitValue;
                    }

                    if (!validHex) {
                        if (errorMessage != NULL) {
                            *errorMessage = [NSString stringWithFormat:
                                @"Invalid \\u escape at position %u", *cursor];
                        }
                        return nil;
                    }

                    unichar unit = (unichar)codeUnit;
                    // Append as-is; NSString/NSMutableString handle
                    // UTF-16 surrogate pairs transparently when two
                    // consecutive \u escapes form one, since we're
                    // just appending UTF-16 code units in sequence.
                    [result appendFormat:@"%C", unit];
                    *cursor += 4;
                    break;
                }
                default:
                    if (errorMessage != NULL) {
                        *errorMessage = [NSString stringWithFormat:
                            @"Invalid escape character '%C'", escaped];
                    }
                    return nil;
            }
        } else {
            [result appendFormat:@"%C", c];
            (*cursor)++;
        }
    }

    return result;
}

+ (NSNumber *)parseNumberFromString:(NSString *)source
                              cursor:(unsigned int *)cursor
                              length:(unsigned int)length
                               error:(NSString **)errorMessage
{
    unsigned int start = *cursor;
    BOOL isFloatingPoint = NO;

    if (*cursor < length && [source characterAtIndex:*cursor] == '-') {
        (*cursor)++;
    }

    while (*cursor < length) {
        unichar c = [source characterAtIndex:*cursor];
        if (c >= '0' && c <= '9') {
            (*cursor)++;
        } else {
            break;
        }
    }

    if (*cursor < length && [source characterAtIndex:*cursor] == '.') {
        isFloatingPoint = YES;
        (*cursor)++;
        while (*cursor < length) {
            unichar c = [source characterAtIndex:*cursor];
            if (c >= '0' && c <= '9') {
                (*cursor)++;
            } else {
                break;
            }
        }
    }

    if (*cursor < length &&
        ([source characterAtIndex:*cursor] == 'e' || [source characterAtIndex:*cursor] == 'E')) {
        isFloatingPoint = YES;
        (*cursor)++;
        if (*cursor < length &&
            ([source characterAtIndex:*cursor] == '+' || [source characterAtIndex:*cursor] == '-')) {
            (*cursor)++;
        }
        while (*cursor < length) {
            unichar c = [source characterAtIndex:*cursor];
            if (c >= '0' && c <= '9') {
                (*cursor)++;
            } else {
                break;
            }
        }
    }

    if (*cursor == start) {
        if (errorMessage != NULL) {
            *errorMessage = [NSString stringWithFormat:
                @"Invalid number at position %u", start];
        }
        return nil;
    }

    NSString *numberString = [source substringWithRange:NSMakeRange(start, *cursor - start)];

    if (isFloatingPoint) {
        return [NSNumber numberWithDouble:[numberString doubleValue]];
    } else {
        // NSString's -longLongValue is Leopard-only (10.5+); Tiger's
        // Foundation doesn't have it. strtoll() from stdlib.h has
        // been available all along and does the same job.
        long long llValue = strtoll([numberString UTF8String], NULL, 10);
        return [NSNumber numberWithLongLong:llValue];
    }
}

+ (id)parseLiteralFromString:(NSString *)source
                       cursor:(unsigned int *)cursor
                       length:(unsigned int)length
                        error:(NSString **)errorMessage
{
    struct { const char *word; unsigned int wordLength; } literals[3] = {
        { "true", 4 },
        { "false", 5 },
        { "null", 4 }
    };

    unsigned int i;
    for (i = 0; i < 3; i++) {
        unsigned int wordLength = literals[i].wordLength;
        if (*cursor + wordLength > length) {
            continue;
        }

        NSString *candidate = [source substringWithRange:NSMakeRange(*cursor, wordLength)];
        NSString *expected = [NSString stringWithUTF8String:literals[i].word];

        if ([candidate isEqualToString:expected]) {
            *cursor += wordLength;
            if (i == 0) {
                return [NSNumber numberWithBool:YES];
            } else if (i == 1) {
                return [NSNumber numberWithBool:NO];
            } else {
                return [NSNull null];
            }
        }
    }

    if (errorMessage != NULL) {
        *errorMessage = [NSString stringWithFormat:
            @"Unrecognized literal at position %u", *cursor];
    }
    return nil;
}

@end
