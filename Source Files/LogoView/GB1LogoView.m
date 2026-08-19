//
//  GB1LogoView.m
//  GB1Chat
//

#import "GB1LogoView.h"

@implementation GB1LogoView

- (void)setImage:(NSImage *)newImage
{
    if (image != newImage) {
        [image release];
        image = [newImage retain];
        [self setNeedsDisplay:YES];
    }
}

- (void)drawRect:(NSRect)dirtyRect
{
    if (image == nil) {
        return;
    }

    // This is the actual fix -- explicitly requesting high-quality
    // interpolation before compositing, rather than trusting
    // NSImageView's default (and on Tiger, visibly poor) scaling
    // behavior.
    [[NSGraphicsContext currentContext] setImageInterpolation:NSImageInterpolationHigh];

    NSRect bounds = [self bounds];
    NSSize imageSize = [image size];

    if (imageSize.width <= 0.0 || imageSize.height <= 0.0) {
        return;
    }

    // Preserve aspect ratio, fit within bounds, center -- for a
    // square source image in a square frame this just scales down
    // uniformly, but this works for any source proportions.
    float scale = MIN(bounds.size.width / imageSize.width,
                       bounds.size.height / imageSize.height);
    NSSize drawSize = NSMakeSize(imageSize.width * scale, imageSize.height * scale);
    NSPoint drawOrigin = NSMakePoint(
        (bounds.size.width - drawSize.width) / 2.0,
        (bounds.size.height - drawSize.height) / 2.0
    );
    NSRect drawRect = NSMakeRect(drawOrigin.x, drawOrigin.y, drawSize.width, drawSize.height);

    // NSZeroRect as fromRect is the standard convention for "use the
    // entire source image".
    [image drawInRect:drawRect
              fromRect:NSZeroRect
             operation:NSCompositeSourceOver
              fraction:1.0];
}

- (void)dealloc
{
    [image release];
    [super dealloc];
}

@end
