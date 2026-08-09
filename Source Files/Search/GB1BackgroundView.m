//
//  GB1BackgroundView.m
//  GB1Chat
//

#import "GB1BackgroundView.h"

@implementation GB1BackgroundView

- (void)mouseDown:(NSEvent *)theEvent
{
    // -makeFirstResponder: with the window itself as the argument is
    // the standard way to voluntarily give up first-responder status
    // -- this is what actually triggers a currently-editing field's
    // "did end editing" notification when the click target itself
    // has no interest in becoming first responder.
    [[self window] makeFirstResponder:[self window]];
    [super mouseDown:theEvent];
}

@end
