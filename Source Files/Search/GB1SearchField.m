//
//  GB1SearchField.m
//  GB1Chat
//

#import "GB1SearchField.h"

@implementation GB1SearchField

- (void)setPlaceholderString:(NSString *)newPlaceholder
{
    if (placeholderString != newPlaceholder) {
        [placeholderString release];
        placeholderString = [newPlaceholder copy];
    }

    if ([[self stringValue] length] == 0) {
        [self setTextColor:[NSColor grayColor]];
        [self setStringValue:placeholderString];
    }
}

- (NSString *)searchQuery
{
    if (placeholderString != nil && [[self stringValue] isEqualToString:placeholderString]) {
        return @"";
    }
    return [self stringValue];
}

// Called at the exact moment this field becomes the window's first
// responder -- i.e. exactly when the user clicks into it (or it's
// focused programmatically). Clearing the placeholder here, rather
// than in a "did begin editing" notification handler, is what
// actually works reliably.
- (BOOL)becomeFirstResponder
{
    BOOL result = [super becomeFirstResponder];

    if (result && placeholderString != nil &&
        [[self stringValue] isEqualToString:placeholderString]) {
        [self setStringValue:@""];
        [self setTextColor:[NSColor blackColor]];
    }

    return result;
}

// Called when focus leaves the field. If it was left empty, restore
// the placeholder rather than leaving it looking blank/broken.
- (BOOL)resignFirstResponder
{
    BOOL result = [super resignFirstResponder];

    if (result && placeholderString != nil && [[self stringValue] length] == 0) {
        [self setTextColor:[NSColor grayColor]];
        [self setStringValue:placeholderString];
    }

    return result;
}

- (void)dealloc
{
    [placeholderString release];
    [super dealloc];
}

@end
