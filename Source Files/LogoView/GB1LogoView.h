//
//  GB1LogoView.h
//  GB1Chat
//
//  A minimal custom NSView that draws a single image, scaled to fit
//  its bounds while preserving aspect ratio and centered.
//
//  Exists because plain NSImageView, on Tiger, doesn't reliably use
//  high-quality resampling when shrinking a large source image down
//  to a small frame -- the result is visibly blocky/pixelated on
//  real hardware. Drawing the image ourselves lets us explicitly set
//  NSGraphicsContext's imageInterpolation to NSImageInterpolationHigh
//  before compositing, which NSImageView doesn't expose control over.
//

#import <Cocoa/Cocoa.h>

@interface GB1LogoView : NSView
{
    NSImage *image;
}

- (void)setImage:(NSImage *)newImage;

@end
