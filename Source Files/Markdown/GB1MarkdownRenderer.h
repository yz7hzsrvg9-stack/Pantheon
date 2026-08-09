#import <Cocoa/Cocoa.h>

// Small, deliberately bounded Markdown renderer for Mac OS X 10.4.
// Supports headings (# through ######), bold, italic, strikethrough,
// inline/fenced code, safe http/https links, blockquotes, horizontal
// rules, ordered/unordered lists and one additional nested list level.
// Unsupported or malformed syntax remains visible as literal text.
@interface GB1MarkdownRenderer : NSObject
{
    float baseFontSize;
    NSColor *backgroundColor;
}
- (id)initWithFontSize:(float)fontSize backgroundColor:(NSColor *)colour;
- (NSAttributedString *)attributedStringFromMarkdown:(NSString *)markdown;
@end
