//
//  GB1BubbleTextView.m
//  Pantheon
//

#import "GB1BubbleTextView.h"

NSString * const GB1BubbleRoleAttributeName = @"GB1BubbleRole";
NSString * const GB1BubbleColourAttributeName = @"GB1BubbleColour";

@interface GB1BubbleTextView (Private)
- (NSBezierPath *)gb1RoundedPathForRect:(NSRect)rect radius:(float)radius;
- (NSColor *)gb1ColourByMixingColour:(NSColor *)colour withWhite:(float)whiteAmount;
- (void)gb1DrawBubbleInRect:(NSRect)rect colour:(NSColor *)colour;
- (void)gb1InstallScrollObservation;
- (void)gb1ClipViewBoundsDidChange:(NSNotification *)notification;
@end

@implementation GB1BubbleTextView

- (id)initWithFrame:(NSRect)frameRect textContainer:(NSTextContainer *)aTextContainer
{
    self = [super initWithFrame:frameRect textContainer:aTextContainer];
    if (self != nil) {
        observedClipView = nil;
        [self setTextContainerInset:NSMakeSize(0.0, 16.0)];
    }
    return self;
}

- (id)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self != nil) {
        observedClipView = nil;
        [self setTextContainerInset:NSMakeSize(0.0, 16.0)];
    }
    return self;
}

- (void)viewDidMoveToSuperview
{
    [super viewDidMoveToSuperview];
    [self gb1InstallScrollObservation];
}

- (void)gb1InstallScrollObservation
{
    NSClipView *clipView = nil;

    if ([[self superview] isKindOfClass:[NSClipView class]]) {
        clipView = (NSClipView *)[self superview];
    }

    if (observedClipView == clipView) {
        return;
    }

    if (observedClipView != nil) {
        [[NSNotificationCenter defaultCenter]
            removeObserver:self
                      name:NSViewBoundsDidChangeNotification
                    object:observedClipView];
    }

    observedClipView = clipView;

    if (observedClipView != nil) {
        /*
         * Tiger normally scrolls an NSClipView by copying existing pixels and
         * redrawing only the newly exposed strip. That is unsuitable for our
         * custom backgrounds, which are calculated from complete message
         * ranges. Force real redraws and observe each bounds movement.
         */
        [observedClipView setCopiesOnScroll:NO];
        [observedClipView setPostsBoundsChangedNotifications:YES];

        [[NSNotificationCenter defaultCenter]
            addObserver:self
               selector:@selector(gb1ClipViewBoundsDidChange:)
                   name:NSViewBoundsDidChangeNotification
                 object:observedClipView];
    }
}

- (void)gb1ClipViewBoundsDidChange:(NSNotification *)notification
{
    NSLayoutManager *manager = [self layoutManager];
    NSTextContainer *container = [self textContainer];

    if (manager != nil && container != nil) {
        (void)[manager glyphRangeForTextContainer:container];
    }

    /*
     * Invalidate the whole viewport, not merely the thin strip exposed by
     * scrolling. Otherwise portions of a multi-paragraph bubble can retain
     * stale pixels until a window resize happens.
     */
    [self setNeedsDisplayInRect:[self visibleRect]];
}

- (BOOL)isOpaque
{
    return YES;
}

- (NSBezierPath *)gb1RoundedPathForRect:(NSRect)rect radius:(float)radius
{
    float minX = NSMinX(rect);
    float maxX = NSMaxX(rect);
    float minY = NSMinY(rect);
    float maxY = NSMaxY(rect);
    float control = radius * 0.55228475;

    if (radius > rect.size.width / 2.0) radius = rect.size.width / 2.0;
    if (radius > rect.size.height / 2.0) radius = rect.size.height / 2.0;
    control = radius * 0.55228475;

    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint:NSMakePoint(minX + radius, minY)];
    [path lineToPoint:NSMakePoint(maxX - radius, minY)];
    [path curveToPoint:NSMakePoint(maxX, minY + radius)
         controlPoint1:NSMakePoint(maxX - radius + control, minY)
         controlPoint2:NSMakePoint(maxX, minY + radius - control)];
    [path lineToPoint:NSMakePoint(maxX, maxY - radius)];
    [path curveToPoint:NSMakePoint(maxX - radius, maxY)
         controlPoint1:NSMakePoint(maxX, maxY - radius + control)
         controlPoint2:NSMakePoint(maxX - radius + control, maxY)];
    [path lineToPoint:NSMakePoint(minX + radius, maxY)];
    [path curveToPoint:NSMakePoint(minX, maxY - radius)
         controlPoint1:NSMakePoint(minX + radius - control, maxY)
         controlPoint2:NSMakePoint(minX, maxY - radius + control)];
    [path lineToPoint:NSMakePoint(minX, minY + radius)];
    [path curveToPoint:NSMakePoint(minX + radius, minY)
         controlPoint1:NSMakePoint(minX, minY + radius - control)
         controlPoint2:NSMakePoint(minX + radius - control, minY)];
    [path closePath];
    return path;
}

- (NSColor *)gb1ColourByMixingColour:(NSColor *)colour withWhite:(float)whiteAmount
{
    NSColor *rgb = [colour colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    float red = 1.0, green = 1.0, blue = 1.0, alpha = 1.0;
    if (rgb != nil) {
        [rgb getRed:&red green:&green blue:&blue alpha:&alpha];
    }

    if (whiteAmount >= 0.0) {
        red = red + ((1.0 - red) * whiteAmount);
        green = green + ((1.0 - green) * whiteAmount);
        blue = blue + ((1.0 - blue) * whiteAmount);
    } else {
        float darken = 1.0 + whiteAmount;
        red *= darken;
        green *= darken;
        blue *= darken;
    }

    return [NSColor colorWithCalibratedRed:red green:green blue:blue alpha:alpha];
}

- (void)gb1DrawBubbleInRect:(NSRect)rect colour:(NSColor *)colour
{
    if (rect.size.width < 4.0 || rect.size.height < 4.0) return;

    NSRect shadowRect = NSOffsetRect(rect, 0.0, 2.0);
    NSBezierPath *shadowPath = [self gb1RoundedPathForRect:shadowRect radius:11.0];
    [[NSColor colorWithCalibratedWhite:0.0 alpha:0.20] setFill];
    [shadowPath fill];

    NSBezierPath *bubblePath = [self gb1RoundedPathForRect:rect radius:11.0];
    [NSGraphicsContext saveGraphicsState];
    [bubblePath addClip];

    NSColor *topColour = [self gb1ColourByMixingColour:colour withWhite:0.34];
    NSColor *middleColour = [self gb1ColourByMixingColour:colour withWhite:0.10];
    NSColor *bottomColour = [self gb1ColourByMixingColour:colour withWhite:-0.08];

    int rows = (int)ceil(rect.size.height);
    int row;
    for (row = 0; row < rows; row++) {
        float fraction = (rows <= 1) ? 0.0 : ((float)row / (float)(rows - 1));
        NSColor *start = (fraction < 0.48) ? topColour : middleColour;
        NSColor *end = (fraction < 0.48) ? middleColour : bottomColour;
        float localFraction = (fraction < 0.48) ? (fraction / 0.48) : ((fraction - 0.48) / 0.52);
        NSColor *rowColour = [start blendedColorWithFraction:localFraction ofColor:end];
        [rowColour setFill];
        NSRectFill(NSMakeRect(rect.origin.x, rect.origin.y + row, rect.size.width, 1.0));
    }

    [NSGraphicsContext restoreGraphicsState];

    [[NSColor colorWithCalibratedWhite:0.0 alpha:0.72] setStroke];
    [bubblePath setLineWidth:1.0];
    [bubblePath stroke];

    NSBezierPath *highlight = [NSBezierPath bezierPath];
    float inset = 10.0;
    float highlightY = rect.origin.y + 2.0;
    [highlight moveToPoint:NSMakePoint(rect.origin.x + inset, highlightY)];
    [highlight lineToPoint:NSMakePoint(NSMaxX(rect) - inset, highlightY)];
    [[NSColor colorWithCalibratedWhite:1.0 alpha:0.58] setStroke];
    [highlight setLineWidth:1.0];
    [highlight stroke];
}

- (void)drawRect:(NSRect)dirtyRect
{
    [[NSColor whiteColor] setFill];
    NSRectFill(dirtyRect);

    NSTextStorage *storage = [self textStorage];
    NSLayoutManager *layoutManager = [self layoutManager];
    NSTextContainer *container = [self textContainer];

    if (layoutManager != nil && container != nil) {
        (void)[layoutManager glyphRangeForTextContainer:container];
    }

    /*
     * Do not assume that NSTextStorage will return one effective range for
     * an entire message. On the older Tiger/AppKit text system, paragraph
     * fixing can split a custom attribute into several adjacent runs.
     *
     * Build rectangles for every run, then coalesce adjacent runs having
     * the same message role. This makes a multi-paragraph assistant reply
     * draw as one continuous bubble rather than one bubble per paragraph.
     */
    if ([storage length] > 0 && layoutManager != nil && container != nil) {
        unsigned int location = 0;
        unsigned int storageLength = [storage length];

        BOOL hasPendingBubble = NO;
        NSRect pendingRect = NSZeroRect;
        NSString *pendingRole = nil;
        NSColor *pendingColour = nil;

        while (location < storageLength) {
            NSRange effectiveRange = NSMakeRange(0, 0);
            NSString *role = [storage attribute:GB1BubbleRoleAttributeName
                                        atIndex:location
                                 effectiveRange:&effectiveRange];

            if (effectiveRange.length == 0) {
                location++;
                continue;
            }

            if (role != nil) {
                NSColor *colour = [storage attribute:GB1BubbleColourAttributeName
                                               atIndex:location
                                         effectiveRange:NULL];
                if (![colour isKindOfClass:[NSColor class]]) {
                    colour = [NSColor whiteColor];
                }

                NSRange glyphRange =
                    [layoutManager glyphRangeForCharacterRange:effectiveRange
                                         actualCharacterRange:NULL];

                NSRect glyphRect =
                    [layoutManager boundingRectForGlyphRange:glyphRange
                                            inTextContainer:container];

                NSPoint textOrigin = [self textContainerOrigin];
                glyphRect.origin.x += textOrigin.x;
                glyphRect.origin.y += textOrigin.y;

                {
                    float leftInset = [role isEqualToString:@"user"] ? 34.0 : 10.0;
                    float rightInset = [role isEqualToString:@"user"] ? 10.0 : 34.0;

                    NSRect bubbleRect =
                        NSMakeRect(leftInset,
                                   glyphRect.origin.y - 6.0,
                                   [self bounds].size.width - leftInset - rightInset,
                                   glyphRect.size.height + 12.0);

                    if (hasPendingBubble &&
                        [pendingRole isEqualToString:role]) {
                        /*
                         * All adjacent tagged runs before the untagged
                         * message separator belong to the same message.
                         * Merge them irrespective of paragraph metrics.
                         */
                        pendingRect = NSUnionRect(pendingRect, bubbleRect);
                    } else {
                        if (hasPendingBubble &&
                            NSIntersectsRect(pendingRect, dirtyRect)) {
                            [self gb1DrawBubbleInRect:pendingRect
                                             colour:pendingColour];
                        }

                        pendingRect = bubbleRect;
                        pendingRole = role;
                        pendingColour = colour;
                        hasPendingBubble = YES;
                    }
                }
            } else {
                /*
                 * An untagged run is the separator between complete messages.
                 * Flush the current bubble here so two separate replies never
                 * become one panel merely because they share the same role.
                 */
                if (hasPendingBubble) {
                    if (NSIntersectsRect(pendingRect, dirtyRect)) {
                        [self gb1DrawBubbleInRect:pendingRect
                                         colour:pendingColour];
                    }
                    hasPendingBubble = NO;
                    pendingRect = NSZeroRect;
                    pendingRole = nil;
                    pendingColour = nil;
                }
            }

            location = NSMaxRange(effectiveRange);
        }

        if (hasPendingBubble &&
            NSIntersectsRect(pendingRect, dirtyRect)) {
            [self gb1DrawBubbleInRect:pendingRect colour:pendingColour];
        }
    }

    [super drawRect:dirtyRect];
}


- (void)dealloc
{
    if (observedClipView != nil) {
        [[NSNotificationCenter defaultCenter]
            removeObserver:self
                      name:NSViewBoundsDidChangeNotification
                    object:observedClipView];
        observedClipView = nil;
    }

    [super dealloc];
}


@end
