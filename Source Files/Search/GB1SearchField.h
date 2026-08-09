//
//  GB1SearchField.h
//  GB1Chat
//
//  Tiger's NSTextField has no built-in placeholder-text support
//  (that's a much later AppKit addition), so this fakes one by hand.
//
//  This uses -becomeFirstResponder/-resignFirstResponder rather than
//  the NSControl "did begin/end editing" delegate notifications --
//  those didn't reliably clear the placeholder on click in practice,
//  whereas becomeFirstResponder/resignFirstResponder are called at
//  the exact, unambiguous moment focus arrives at or leaves the
//  field, which is the classic, well-established technique for this
//  on pre-Leopard AppKit.
//

#import <Cocoa/Cocoa.h>

@interface GB1SearchField : NSTextField
{
    NSString *placeholderString;
}

// Sets the placeholder text. If the field is currently empty, it's
// shown immediately (gray); if the field already has real content,
// the placeholder just becomes what reappears if the field is later
// cleared.
- (void)setPlaceholderString:(NSString *)newPlaceholder;

// The field's actual search query -- returns "" if the field is
// currently just showing its placeholder, so callers never need to
// know or check the placeholder string themselves.
- (NSString *)searchQuery;

@end
