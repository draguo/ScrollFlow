// M2 Glide. All artwork is rasterized at build time in a 256-point SVG space.
#import <AppKit/AppKit.h>

static NSColor *rgb(unsigned hex, CGFloat alpha) {
    return [NSColor colorWithSRGBRed:(hex >> 16)/255.0 green:((hex >> 8)&255)/255.0
                              blue:(hex&255)/255.0 alpha:alpha];
}

static NSBezierPath *rect(CGFloat x, CGFloat y, CGFloat w, CGFloat h, CGFloat r) {
    return [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x,y,w,h) xRadius:r yRadius:r];
}

static void gradient(NSBezierPath *shape, unsigned start, unsigned end, CGFloat dx) {
    [NSGraphicsContext saveGraphicsState];
    [shape addClip];
    NSRect box = shape.bounds;
    // SVG objectBoundingBox gradients scale independently along each axis.
    CGContextRef c = NSGraphicsContext.currentContext.CGContext;
    CGContextTranslateCTM(c,box.origin.x,box.origin.y);
    CGContextScaleCTM(c,box.size.width,box.size.height);
    NSGradient *g = [[NSGradient alloc] initWithColors:@[rgb(start,1),rgb(end,1)]
                                          atLocations:NULL colorSpace:NSColorSpace.sRGBColorSpace];
    [g drawFromPoint:NSZeroPoint toPoint:NSMakePoint(dx,1) options:NSGradientDrawsAfterEndingLocation];
    [NSGraphicsContext restoreGraphicsState];
}

static void draw(NSString *path, int size) {
    NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:size pixelsHigh:size
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    rep = [rep bitmapImageRepByRetaggingWithColorSpace:NSColorSpace.sRGBColorSpace];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    CGContextRef c=NSGraphicsContext.currentContext.CGContext;
    CGContextTranslateCTM(c,0,size);
    CGContextScaleCTM(c,size/256.,-size/256.);
    [rgb(0x0F1C15,.12) setFill]; [rect(16,18,224,224,52) fill];
    NSBezierPath *tile=rect(16,15,224,224,52);
    gradient(tile,0xD9F9EC,0xAAE7CD,.8);
    [rgb(0xB3E0CB,1) setStroke]; tile.lineWidth=1; [tile stroke];
    NSBezierPath *rail=rect(78,43,100,170,50);
    [rgb(0x5CA58C,.58) setStroke]; rail.lineWidth=2.5; [rail stroke];
    [rgb(0x285F4D,.16) setFill]; [rect(94,138,68,59,29.5) fill];
    [rgb(0x285F4D,.29) setFill]; [rect(86,110,84,73,36.5) fill];
    gradient(rect(80,48,96,116,48),0x174B3A,0x0E352C,.7);
    CGContextSetLineJoin(c,kCGLineJoinRound);
    CGContextSetLineCap(c,kCGLineCapRound);
    CGContextSetLineWidth(c,11);
    [rgb(0xDAFFED,1) setStroke];
    CGContextMoveToPoint(c,109,87); CGContextAddLineToPoint(c,128,68); CGContextAddLineToPoint(c,147,87);
    CGContextMoveToPoint(c,109,125); CGContextAddLineToPoint(c,128,144); CGContextAddLineToPoint(c,147,125);
    CGContextStrokePath(c);
    [rgb(0x77C8AB,1) setStroke]; CGContextSetLineWidth(c,5);
    CGContextMoveToPoint(c,116,106); CGContextAddLineToPoint(c,140,106); CGContextStrokePath(c);
    [NSGraphicsContext restoreGraphicsState];
    if(![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES])exit(1);
}

int main(void){@autoreleasepool{
    draw(@"Mark.png",64); draw(@"Mark@2x.png",128);
    for(int n=16;n<=512;n*=2){
        if(n==64)continue;
        draw([NSString stringWithFormat:@"ScrollFlow.iconset/icon_%dx%d.png",n,n],n);
        draw([NSString stringWithFormat:@"ScrollFlow.iconset/icon_%dx%d@2x.png",n,n],n*2);
    }
}return 0;}
