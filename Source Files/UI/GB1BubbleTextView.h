//
//  GB1BubbleTextView.h
//  Pantheon
//
//  Tiger-compatible NSTextView subclass that draws lightweight Aqua-style
//  rounded message panels behind attributed message ranges. It deliberately
//  uses one text view and one layout manager rather than a child view per
//  message, keeping memory and scrolling costs low on PowerPC hardware.
//

#import <Cocoa/Cocoa.h>

extern NSString * const GB1BubbleRoleAttributeName;
extern NSString * const GB1BubbleColourAttributeName;

@interface GB1BubbleTextView : NSTextView
{
    NSClipView *observedClipView;
}
@end
