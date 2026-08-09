#import "GB1MarkdownRenderer.h"

@interface GB1MarkdownRenderer (Private)
- (NSFont *)verdanaWithSize:(float)size bold:(BOOL)bold italic:(BOOL)italic;
- (NSDictionary *)baseAttributesWithFont:(NSFont *)font;
- (NSAttributedString *)inlineStringFromMarkdown:(NSString *)text font:(NSFont *)font;
- (void)appendInlineMarkdown:(NSString *)text font:(NSFont *)font to:(NSMutableAttributedString *)result;
- (BOOL)isSafeURLString:(NSString *)urlString;
@end

@implementation GB1MarkdownRenderer

- (id)initWithFontSize:(float)fontSize backgroundColor:(NSColor *)colour
{
    self = [super init];
    if (self != nil) {
        baseFontSize = fontSize;
        backgroundColor = [colour retain];
    }
    return self;
}

- (void)dealloc
{
    [backgroundColor release];
    [super dealloc];
}

- (NSFont *)verdanaWithSize:(float)size bold:(BOOL)bold italic:(BOOL)italic
{
    NSString *name = @"Verdana";
    if (bold && italic) name = @"Verdana-BoldItalic";
    else if (bold) name = @"Verdana-Bold";
    else if (italic) name = @"Verdana-Italic";
    NSFont *font = [NSFont fontWithName:name size:size];
    if (font == nil) {
        NSFontManager *manager = [NSFontManager sharedFontManager];
        font = [NSFont systemFontOfSize:size];
        if (bold) font = [manager convertFont:font toHaveTrait:NSBoldFontMask];
        if (italic) font = [manager convertFont:font toHaveTrait:NSItalicFontMask];
    }
    return font;
}

- (NSDictionary *)baseAttributesWithFont:(NSFont *)font
{
    NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
    [style setLineSpacing:2.0];
    return [NSDictionary dictionaryWithObjectsAndKeys:
        font, NSFontAttributeName,
        [NSColor blackColor], NSForegroundColorAttributeName,
        style, NSParagraphStyleAttributeName,
        nil];
}

- (BOOL)isSafeURLString:(NSString *)urlString
{
    NSString *lower = [urlString lowercaseString];
    return [lower hasPrefix:@"http://"] || [lower hasPrefix:@"https://"];
}

- (NSAttributedString *)inlineStringFromMarkdown:(NSString *)text font:(NSFont *)font
{
    NSMutableAttributedString *result = [[[NSMutableAttributedString alloc] init] autorelease];
    [self appendInlineMarkdown:text font:font to:result];
    return result;
}

- (void)appendInlineMarkdown:(NSString *)text font:(NSFont *)font to:(NSMutableAttributedString *)result
{
    unsigned int length = [text length];
    unsigned int cursor = 0;
    NSDictionary *base = [self baseAttributesWithFont:font];

    while (cursor < length) {
        NSRange remaining = NSMakeRange(cursor, length - cursor);
        NSRange codeOpen = [text rangeOfString:@"`" options:0 range:remaining];
        NSRange boldOpen = [text rangeOfString:@"**" options:0 range:remaining];
        NSRange italicOpen = [text rangeOfString:@"*" options:0 range:remaining];
        NSRange strikeOpen = [text rangeOfString:@"~~" options:0 range:remaining];
        NSRange linkOpen = [text rangeOfString:@"[" options:0 range:remaining];
        unsigned int next = length;
        int kind = 0;
        if (codeOpen.location != NSNotFound && codeOpen.location < next) { next = codeOpen.location; kind = 1; }
        if (boldOpen.location != NSNotFound && boldOpen.location < next) { next = boldOpen.location; kind = 2; }
        if (italicOpen.location != NSNotFound && italicOpen.location < next) { next = italicOpen.location; kind = 3; }
        if (strikeOpen.location != NSNotFound && strikeOpen.location < next) { next = strikeOpen.location; kind = 5; }
        if (linkOpen.location != NSNotFound && linkOpen.location < next) { next = linkOpen.location; kind = 4; }

        if (next > cursor) {
            NSString *plain = [text substringWithRange:NSMakeRange(cursor, next - cursor)];
            NSAttributedString *part = [[[NSAttributedString alloc] initWithString:plain attributes:base] autorelease];
            [result appendAttributedString:part];
            cursor = next;
        }
        if (cursor >= length) break;

        if (kind == 1) {
            NSRange close = [text rangeOfString:@"`" options:0 range:NSMakeRange(cursor + 1, length - cursor - 1)];
            if (close.location != NSNotFound) {
                NSString *content = [text substringWithRange:NSMakeRange(cursor + 1, close.location - cursor - 1)];
                NSFont *mono = [NSFont fontWithName:@"Monaco" size:baseFontSize];
                if (mono == nil) mono = [NSFont userFixedPitchFontOfSize:baseFontSize];
                NSMutableDictionary *attrs = [NSMutableDictionary dictionaryWithDictionary:[self baseAttributesWithFont:mono]];
                [attrs setObject:[NSColor whiteColor] forKey:NSBackgroundColorAttributeName];
                NSAttributedString *part = [[[NSAttributedString alloc] initWithString:content attributes:attrs] autorelease];
                [result appendAttributedString:part];
                cursor = close.location + 1;
                continue;
            }
        } else if (kind == 2) {
            NSRange close = [text rangeOfString:@"**" options:0 range:NSMakeRange(cursor + 2, length - cursor - 2)];
            if (close.location != NSNotFound) {
                NSString *content = [text substringWithRange:NSMakeRange(cursor + 2, close.location - cursor - 2)];
                [self appendInlineMarkdown:content font:[self verdanaWithSize:baseFontSize bold:YES italic:NO] to:result];
                cursor = close.location + 2;
                continue;
            }
        } else if (kind == 3) {
            NSRange close = [text rangeOfString:@"*" options:0 range:NSMakeRange(cursor + 1, length - cursor - 1)];
            if (close.location != NSNotFound) {
                NSString *content = [text substringWithRange:NSMakeRange(cursor + 1, close.location - cursor - 1)];
                [self appendInlineMarkdown:content font:[self verdanaWithSize:baseFontSize bold:NO italic:YES] to:result];
                cursor = close.location + 1;
                continue;
            }
        } else if (kind == 5) {
            NSRange close = [text rangeOfString:@"~~" options:0 range:NSMakeRange(cursor + 2, length - cursor - 2)];
            if (close.location != NSNotFound) {
                NSString *content = [text substringWithRange:NSMakeRange(cursor + 2, close.location - cursor - 2)];
                NSMutableAttributedString *struck =
                    [[[NSMutableAttributedString alloc] initWithAttributedString:
                        [self inlineStringFromMarkdown:content font:font]] autorelease];
                if ([struck length] > 0) {
                    [struck addAttribute:NSStrikethroughStyleAttributeName
                                  value:[NSNumber numberWithInt:NSSingleUnderlineStyle]
                                  range:NSMakeRange(0, [struck length])];
                }
                [result appendAttributedString:struck];
                cursor = close.location + 2;
                continue;
            }
        } else if (kind == 4) {
            NSRange closeLabel = [text rangeOfString:@"](" options:0 range:NSMakeRange(cursor + 1, length - cursor - 1)];
            if (closeLabel.location != NSNotFound) {
                NSRange closeURL = [text rangeOfString:@")" options:0 range:NSMakeRange(closeLabel.location + 2, length - closeLabel.location - 2)];
                if (closeURL.location != NSNotFound) {
                    NSString *label = [text substringWithRange:NSMakeRange(cursor + 1, closeLabel.location - cursor - 1)];
                    NSString *urlString = [text substringWithRange:NSMakeRange(closeLabel.location + 2, closeURL.location - closeLabel.location - 2)];
                    if ([self isSafeURLString:urlString]) {
                        NSMutableDictionary *attrs = [NSMutableDictionary dictionaryWithDictionary:base];
                        [attrs setObject:[NSNumber numberWithInt:NSSingleUnderlineStyle] forKey:NSUnderlineStyleAttributeName];
                        [attrs setObject:[NSURL URLWithString:urlString] forKey:NSLinkAttributeName];
                        NSAttributedString *part = [[[NSAttributedString alloc] initWithString:label attributes:attrs] autorelease];
                        [result appendAttributedString:part];
                        cursor = closeURL.location + 1;
                        continue;
                    }
                }
            }
        }

        NSString *literal = [text substringWithRange:NSMakeRange(cursor, 1)];
        NSAttributedString *part = [[[NSAttributedString alloc] initWithString:literal attributes:base] autorelease];
        [result appendAttributedString:part];
        cursor++;
    }
}

- (NSAttributedString *)attributedStringFromMarkdown:(NSString *)markdown
{
    NSMutableAttributedString *result = [[[NSMutableAttributedString alloc] init] autorelease];
    NSArray *lines = [markdown componentsSeparatedByString:@"\n"];
    BOOL inCode = NO;
    NSMutableString *code = [NSMutableString string];
    NSString *codeLanguage = nil;
    unsigned int i;

    for (i = 0; i < [lines count]; i++) {
        NSString *line = [lines objectAtIndex:i];

        if ([line hasPrefix:@"```"]) {
            if (inCode) {
                NSFont *mono = [NSFont fontWithName:@"Monaco" size:baseFontSize];
                if (mono == nil) mono = [NSFont userFixedPitchFontOfSize:baseFontSize];

                NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
                [style setHeadIndent:18.0];
                [style setFirstLineHeadIndent:18.0];
                [style setTailIndent:-12.0];

                if (codeLanguage != nil && [codeLanguage length] > 0) {
                    NSFont *labelFont = [self verdanaWithSize:(baseFontSize > 9.0 ? baseFontSize - 1.0 : baseFontSize)
                                                        bold:NO italic:YES];
                    NSMutableParagraphStyle *labelStyle = [[[NSMutableParagraphStyle alloc] init] autorelease];
                    [labelStyle setHeadIndent:18.0];
                    [labelStyle setFirstLineHeadIndent:18.0];
                    NSDictionary *labelAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
                        labelFont, NSFontAttributeName,
                        [NSColor darkGrayColor], NSForegroundColorAttributeName,
                        labelStyle, NSParagraphStyleAttributeName,
                        nil];
                    NSString *label = [NSString stringWithFormat:@"%@\n", codeLanguage];
                    [result appendAttributedString:
                        [[[NSAttributedString alloc] initWithString:label attributes:labelAttrs] autorelease]];
                }

                NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
                    mono, NSFontAttributeName,
                    [NSColor blackColor], NSForegroundColorAttributeName,
                    [NSColor whiteColor], NSBackgroundColorAttributeName,
                    style, NSParagraphStyleAttributeName,
                    nil];
                NSAttributedString *part =
                    [[[NSAttributedString alloc] initWithString:code attributes:attrs] autorelease];
                [result appendAttributedString:part];
                [result appendAttributedString:
                    [[[NSAttributedString alloc] initWithString:@"\n"
                                                    attributes:[self baseAttributesWithFont:
                                                        [self verdanaWithSize:baseFontSize bold:NO italic:NO]]] autorelease]];
                [code setString:@""];
                [codeLanguage release];
                codeLanguage = nil;
                inCode = NO;
            } else {
                NSString *language = [line substringFromIndex:3];
                language = [language stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                codeLanguage = ([language length] > 0 ? [language copy] : nil);
                inCode = YES;
            }
            continue;
        }

        if (inCode) {
            [code appendString:line];
            [code appendString:@"\n"];
            continue;
        }

        NSString *content = line;
        NSFont *font = [self verdanaWithSize:baseFontSize bold:NO italic:NO];
        NSString *prefix = @"";
        BOOL blockQuote = NO;
        BOOL nestedList = NO;

        if ([line hasPrefix:@"###### "]) {
            content = [line substringFromIndex:7];
            font = [self verdanaWithSize:baseFontSize + 0.5 bold:YES italic:NO];
        } else if ([line hasPrefix:@"##### "]) {
            content = [line substringFromIndex:6];
            font = [self verdanaWithSize:baseFontSize + 1.0 bold:YES italic:NO];
        } else if ([line hasPrefix:@"#### "]) {
            content = [line substringFromIndex:5];
            font = [self verdanaWithSize:baseFontSize + 1.5 bold:YES italic:NO];
        } else if ([line hasPrefix:@"### "]) {
            content = [line substringFromIndex:4];
            font = [self verdanaWithSize:baseFontSize + 2.0 bold:YES italic:NO];
        } else if ([line hasPrefix:@"## "]) {
            content = [line substringFromIndex:3];
            font = [self verdanaWithSize:baseFontSize + 3.0 bold:YES italic:NO];
        } else if ([line hasPrefix:@"# "]) {
            content = [line substringFromIndex:2];
            font = [self verdanaWithSize:baseFontSize + 4.0 bold:YES italic:NO];
        } else if ([line hasPrefix:@"> "]) {
            content = [line substringFromIndex:2];
            prefix = @"│ ";
            blockQuote = YES;
        } else if ([line hasPrefix:@"  - "] || [line hasPrefix:@"  * "] ||
                   [line hasPrefix:@"  + "] || [line hasPrefix:@"	- "] ||
                   [line hasPrefix:@"	* "] || [line hasPrefix:@"	+ "]) {
            unsigned int marker = ([line hasPrefix:@"	"] ? 1 : 2);
            content = [line substringFromIndex:marker + 2];
            prefix = @"◦ ";
            nestedList = YES;
        } else if ([line hasPrefix:@"- "] || [line hasPrefix:@"* "] ||
                   [line hasPrefix:@"+ "]) {
            content = [line substringFromIndex:2];
            prefix = @"• ";
        } else if ([line isEqualToString:@"---"] || [line isEqualToString:@"***"] ||
                   [line isEqualToString:@"___"]) {
            content = @"────────────────────";
        } else {
            NSScanner *scanner = [NSScanner scannerWithString:line];
            int number = 0;
            NSString *dot = nil;
            if ([scanner scanInt:&number] &&
                [scanner scanString:@"." intoString:&dot] &&
                [scanner scanString:@" " intoString:NULL]) {
                unsigned int location = [scanner scanLocation];
                content = [line substringFromIndex:location];
                prefix = [NSString stringWithFormat:@"%d. ", number];
            } else {
                NSString *trimmed = nil;
                if ([line hasPrefix:@"  "] || [line hasPrefix:@"	"]) {
                    unsigned int indentLength = [line hasPrefix:@"	"] ? 1 : 2;
                    trimmed = [line substringFromIndex:indentLength];
                    NSScanner *nestedScanner = [NSScanner scannerWithString:trimmed];
                    int nestedNumber = 0;
                    NSString *nestedDot = nil;
                    if ([nestedScanner scanInt:&nestedNumber] &&
                        [nestedScanner scanString:@"." intoString:&nestedDot] &&
                        [nestedScanner scanString:@" " intoString:NULL]) {
                        content = [trimmed substringFromIndex:[nestedScanner scanLocation]];
                        prefix = [NSString stringWithFormat:@"%d. ", nestedNumber];
                        nestedList = YES;
                    }
                }
            }
        }

        unsigned int lineStart = [result length];

        if ([prefix length] > 0) {
            NSAttributedString *p =
                [[[NSAttributedString alloc] initWithString:prefix
                                                 attributes:[self baseAttributesWithFont:font]] autorelease];
            [result appendAttributedString:p];
        }
        [result appendAttributedString:[self inlineStringFromMarkdown:content font:font]];
        [result appendAttributedString:
            [[[NSAttributedString alloc] initWithString:@"\n"
                                             attributes:[self baseAttributesWithFont:font]] autorelease]];

        if (blockQuote || nestedList) {
            unsigned int lineLength = [result length] - lineStart;
            NSMutableParagraphStyle *style = [[[NSMutableParagraphStyle alloc] init] autorelease];
            [style setLineSpacing:2.0];
            [style setHeadIndent:(blockQuote ? 24.0 : 30.0)];
            [style setFirstLineHeadIndent:(blockQuote ? 12.0 : 18.0)];
            [result addAttribute:NSParagraphStyleAttributeName
                          value:style
                          range:NSMakeRange(lineStart, lineLength)];
        }
    }

    if (inCode && [code length] > 0) {
        NSFont *mono = [NSFont fontWithName:@"Monaco" size:baseFontSize];
        if (mono == nil) mono = [NSFont userFixedPitchFontOfSize:baseFontSize];
        NSAttributedString *part =
            [[[NSAttributedString alloc] initWithString:code
                                             attributes:[self baseAttributesWithFont:mono]] autorelease];
        [result appendAttributedString:part];
    }
    [codeLanguage release];
    return result;
}
@end
