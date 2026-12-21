/*
 * make-icns: builds Minerva.icns from one square PNG with transparency, in the icon types Leopard reads:
 *   16, 32, 48 and 128 pixels as run-length RGB with 8-bit transparency masks (is32/s8mk, il32/l8mk,
 *   ih32/h8mk, it32/t8mk), and 256 and 512 pixels as JPEG 2000 with transparency (ic08, ic09).
 * The same types as the icon it replaces. Runs on a current Mac (ImageIO); the result is copied into the
 * app by the Leopard build.
 *
 *   clang -fobjc-arc -framework Foundation -framework ImageIO -framework CoreGraphics \
 *         -o make-icns Tools/make-icns.m
 *   ./make-icns Resources/Artwork/Minerva-Icon.png Resources/Minerva.icns
 */
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <CoreGraphics/CoreGraphics.h>

static CGImageRef load(const char *path)
{
    NSURL *u = [NSURL fileURLWithPath:[NSString stringWithUTF8String:path]];
    CGImageSourceRef s = CGImageSourceCreateWithURL((__bridge CFURLRef)u, NULL);
    if (!s) return NULL;
    CGImageRef im = CGImageSourceCreateImageAtIndex(s, 0, NULL);
    CFRelease(s);
    return im;
}

/* Scaled to n x n, premultiplied RGBA in sRGB. */
static CGImageRef scaled(CGImageRef src, int n, unsigned char **pixels)
{
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    unsigned char *buf = calloc((size_t)n * n, 4);
    CGContextRef c = CGBitmapContextCreate(buf, n, n, 8, n * 4, cs, kCGImageAlphaPremultipliedLast);
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    CGContextDrawImage(c, CGRectMake(0, 0, n, n), src);
    CGImageRef out = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    CGColorSpaceRelease(cs);
    *pixels = buf;
    return out;
}

static void put_tag(NSMutableData *d, const char *type, NSData *body)
{
    uint32_t len = CFSwapInt32HostToBig((uint32_t)body.length + 8);
    [d appendBytes:type length:4];
    [d appendBytes:&len length:4];
    [d appendData:body];
}

/* The icns run-length code: 0..127 = that many plus one literal bytes; 128..255 = the next byte
 * repeated (n - 125) times, 3 to 130. */
static void rle(NSMutableData *out, const unsigned char *v, int count)
{
    int i = 0;
    while (i < count) {
        int run = 1;
        while (i + run < count && run < 130 && v[i + run] == v[i]) run++;
        if (run >= 3) {
            unsigned char h = (unsigned char)(run + 125);
            [out appendBytes:&h length:1];
            [out appendBytes:&v[i] length:1];
            i += run;
        } else {
            int start = i, lit = 0;
            while (i < count && lit < 128) {
                int r = 1;
                while (i + r < count && r < 3 && v[i + r] == v[i]) r++;
                if (r >= 3) break;
                i++;
                lit++;
            }
            unsigned char h = (unsigned char)(lit - 1);
            [out appendBytes:&h length:1];
            [out appendBytes:&v[start] length:lit];
        }
    }
}

static void legacy(NSMutableData *icns, CGImageRef src, int n, const char *rgbType, const char *maskType)
{
    unsigned char *px;
    CGImageRef im = scaled(src, n, &px);
    int count = n * n;
    unsigned char *ch = malloc((size_t)count), *mask = malloc((size_t)count);
    NSMutableData *rgb = [NSMutableData data];
    if (n == 128) { uint32_t z = 0; [rgb appendBytes:&z length:4]; }
    for (int c = 0; c < 3; c++) {
        for (int i = 0; i < count; i++) {
            unsigned a = px[i * 4 + 3], v = px[i * 4 + c];
            ch[i] = (unsigned char)(a ? (v * 255 + a / 2) / a : 0); /* un-premultiply */
        }
        rle(rgb, ch, count);
    }
    for (int i = 0; i < count; i++) mask[i] = px[i * 4 + 3];
    put_tag(icns, rgbType, rgb);
    put_tag(icns, maskType, [NSData dataWithBytes:mask length:(NSUInteger)count]);
    free(ch); free(mask); free(px);
    CGImageRelease(im);
}

static void jp2(NSMutableData *icns, CGImageRef src, int n, const char *type)
{
    unsigned char *px;
    CGImageRef im = scaled(src, n, &px);
    NSMutableData *body = [NSMutableData data];
    CGImageDestinationRef d = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)body,
                                                               CFSTR("public.jpeg-2000"), 1, NULL);
    NSDictionary *opt = @{ (__bridge id)kCGImageDestinationLossyCompressionQuality : @0.92 };
    CGImageDestinationAddImage(d, im, (__bridge CFDictionaryRef)opt);
    if (!CGImageDestinationFinalize(d)) { fprintf(stderr, "make-icns: JPEG 2000 failed at %d\n", n); exit(1); }
    CFRelease(d);
    put_tag(icns, type, body);
    free(px);
    CGImageRelease(im);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc != 3) { fprintf(stderr, "usage: make-icns icon.png out.icns\n"); return 2; }
        CGImageRef src = load(argv[1]);
        if (!src) { fprintf(stderr, "make-icns: cannot read %s\n", argv[1]); return 1; }
        if (CGImageGetWidth(src) != CGImageGetHeight(src)) { fprintf(stderr, "make-icns: image is not square\n"); return 1; }
        NSMutableData *body = [NSMutableData data];
        legacy(body, src, 16, "is32", "s8mk");
        legacy(body, src, 32, "il32", "l8mk");
        legacy(body, src, 48, "ih32", "h8mk");
        legacy(body, src, 128, "it32", "t8mk");
        jp2(body, src, 256, "ic08");
        jp2(body, src, 512, "ic09");
        NSMutableData *icns = [NSMutableData data];
        put_tag(icns, "icns", body);
        if (![icns writeToFile:[NSString stringWithUTF8String:argv[2]] atomically:YES]) return 1;
        printf("wrote %s (%lu bytes)\n", argv[2], (unsigned long)icns.length);
        CGImageRelease(src);
    }
    return 0;
}
