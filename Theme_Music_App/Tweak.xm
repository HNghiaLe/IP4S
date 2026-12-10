// ClassicMusic6 v1.0.1 - Ultra-Light Stock-Faithful iOS 6.1.3 Music.app Enhancements
// Target: iPhone 4S (armv7, iOS 6.1.3, 320x480pt, 512MB RAM, 60fps) | com.apple.mobileipod | ARC
// Zero Obj-C literals | Zero subscripting | Zero iOS 7+ APIs | Zero layout loops | Zero KVC exceptions
//
// Features (preserving 100% stock iOS 6 form & colors):
//   1. Now Playing: Real-time synced Lyrics (LRC + smart weighted auto-sync + tap-line-to-sync),
//      moving the classic chrome scrubber, Repeat, and Shuffle down into a clean 3-row metallic deck.
//   2. Song List ("Bài hát"): Async 36x36pt album art thumbnails on the left of every song row.
//   3. Playlists ("DS bài hát"): 42x42pt 2x2 mosaic album covers, song count & total duration subtitle,
//      and classic beveled "+" icon for "Thêm DS bài hát...".

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <MediaPlayer/MediaPlayer.h>
#import <objc/runtime.h>
#import <math.h>

// ============================================================================
// Private iPodUI Selector Declarations (Compile-time safe, zero private linking)
// ============================================================================
@interface NSObject (CM6IPodUIPrivate)
- (id)configuration;
- (id)entity;
- (id)mediaItem;
- (id)playlist;
- (id)representedObject;
- (NSString *)title;
- (NSString *)stringForLabelAtIndex:(NSUInteger)index;
@end

// ============================================================================
// Localization & Time Helpers
// ============================================================================
static BOOL CM6IsVietnamese(void) {
    static int cached = -1;
    if (cached == -1) {
        NSArray *langs = [NSLocale preferredLanguages];
        NSString *first = (langs.count > 0) ? [langs objectAtIndex:0] : @"en";
        cached = [first hasPrefix:@"vi"] ? 1 : 0;
    }
    return (cached == 1);
}

static NSString *CM6FormatTime(double seconds, BOOL negative) {
    if (!isfinite(seconds) || seconds < 0.0) seconds = 0.0;
    NSInteger total = (NSInteger)floor(seconds + 0.5);
    NSInteger mins = total / 60;
    NSInteger secs = total % 60;
    if (mins >= 60) {
        NSInteger hrs = mins / 60;
        mins = mins % 60;
        return [NSString stringWithFormat:@"%s%ld:%02ld:%02ld",
                negative ? "-" : "", (long)hrs, (long)mins, (long)secs];
    }
    return [NSString stringWithFormat:@"%s%ld:%02ld",
            negative ? "-" : "", (long)mins, (long)secs];
}

static NSString *CM6FormatPlaylistSubtitle(NSUInteger count, double totalSeconds) {
    NSInteger totalMins = (NSInteger)floor(totalSeconds / 60.0 + 0.5);
    NSInteger hrs = totalMins / 60;
    NSInteger mins = totalMins % 60;
    if (CM6IsVietnamese()) {
        if (count == 0) return @"Tr\u1ed1ng";
        if (hrs > 0) {
            return [NSString stringWithFormat:@"%lu b\u00e0i h\u00e1t \u2022 %ldg %ldp",
                    (unsigned long)count, (long)hrs, (long)mins];
        }
        return [NSString stringWithFormat:@"%lu b\u00e0i h\u00e1t \u2022 %ld ph\u00fat",
                (unsigned long)count, (long)MAX(1, mins)];
    } else {
        if (count == 0) return @"Empty";
        NSString *unit = (count == 1) ? @"song" : @"songs";
        if (hrs > 0) {
            return [NSString stringWithFormat:@"%lu %@ \u2022 %ldh %ldm",
                    (unsigned long)count, unit, (long)hrs, (long)mins];
        }
        return [NSString stringWithFormat:@"%lu %@ \u2022 %ld min",
                (unsigned long)count, unit, (long)MAX(1, mins)];
    }
}

static void CM6FluidAnimate(NSTimeInterval duration,
                            void (^animations)(void),
                            void (^completion)(BOOL finished)) {
    [CATransaction begin];
    [CATransaction setAnimationTimingFunction:
        [CAMediaTimingFunction functionWithControlPoints:0.22f :0.94f :0.32f :1.0f]];
    [UIView animateWithDuration:duration
                          delay:0.0
                        options:(UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                     animations:animations
                     completion:completion];
    [CATransaction commit];
}

static void CM6EnsurePlaybackNotificationsStarted(void) {
    static BOOL started = NO;
    if (started) return;
    started = YES;
    @try {
        [[MPMusicPlayerController iPodMusicPlayer] beginGeneratingPlaybackNotifications];
    } @catch (NSException *e) {
    }
}

// ============================================================================
// Crisp Classic iOS 6 Vector Icons & Placeholders (Retina @2x CoreGraphics)
// ============================================================================
static UIImage *CM6PlayIconImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(24.0f, 26.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0.93f alpha:1.0f].CGColor);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:0.93f alpha:1.0f].CGColor);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 1.8f);

    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, 5.0f, 3.0f);
    CGPathAddLineToPoint(path, NULL, 21.0f, 13.0f);
    CGPathAddLineToPoint(path, NULL, 5.0f, 23.0f);
    CGPathCloseSubpath(path);
    CGContextAddPath(ctx, path);
    CGContextDrawPath(ctx, kCGPathFillStroke);
    CGPathRelease(path);

    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *CM6PauseIconImage(void) {
    static UIImage *img = nil;
    if (img) return img;
    CGSize sz = CGSizeMake(24.0f, 26.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    [[UIColor colorWithWhite:0.93f alpha:1.0f] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(4.0f, 3.0f, 5.8f, 20.0f) cornerRadius:1.6f] fill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(14.2f, 3.0f, 5.8f, 20.0f) cornerRadius:1.6f] fill];
    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *CM6DoubleTriangleIcon(BOOL forward) {
    CGSize sz = CGSizeMake(28.0f, 18.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0.90f alpha:1.0f].CGColor);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:0.90f alpha:1.0f].CGColor);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 1.5f);

    if (forward) {
        CGMutablePathRef p1 = CGPathCreateMutable();
        CGPathMoveToPoint(p1, NULL, 3.0f, 2.5f);
        CGPathAddLineToPoint(p1, NULL, 13.5f, 9.0f);
        CGPathAddLineToPoint(p1, NULL, 3.0f, 15.5f);
        CGPathCloseSubpath(p1);
        CGContextAddPath(ctx, p1);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p1);

        CGMutablePathRef p2 = CGPathCreateMutable();
        CGPathMoveToPoint(p2, NULL, 14.5f, 2.5f);
        CGPathAddLineToPoint(p2, NULL, 25.0f, 9.0f);
        CGPathAddLineToPoint(p2, NULL, 14.5f, 15.5f);
        CGPathCloseSubpath(p2);
        CGContextAddPath(ctx, p2);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p2);
    } else {
        CGMutablePathRef p1 = CGPathCreateMutable();
        CGPathMoveToPoint(p1, NULL, 13.5f, 2.5f);
        CGPathAddLineToPoint(p1, NULL, 3.0f, 9.0f);
        CGPathAddLineToPoint(p1, NULL, 13.5f, 15.5f);
        CGPathCloseSubpath(p1);
        CGContextAddPath(ctx, p1);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p1);

        CGMutablePathRef p2 = CGPathCreateMutable();
        CGPathMoveToPoint(p2, NULL, 25.0f, 2.5f);
        CGPathAddLineToPoint(p2, NULL, 14.5f, 9.0f);
        CGPathAddLineToPoint(p2, NULL, 25.0f, 15.5f);
        CGPathCloseSubpath(p2);
        CGContextAddPath(ctx, p2);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p2);
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *CM6PrevIconImage(void) {
    static UIImage *img = nil;
    if (!img) img = CM6DoubleTriangleIcon(NO);
    return img;
}

static UIImage *CM6NextIconImage(void) {
    static UIImage *img = nil;
    if (!img) img = CM6DoubleTriangleIcon(YES);
    return img;
}

static UIImage *CM6ShuffleIconImage(BOOL active) {
    static UIImage *imgOff = nil;
    static UIImage *imgOn = nil;
    if (active && imgOn) return imgOn;
    if (!active && imgOff) return imgOff;

    UIColor *c = active
        ? [UIColor colorWithRed:0.32f green:0.74f blue:1.0f alpha:1.0f]
        : [UIColor colorWithWhite:0.84f alpha:0.62f];
    CGSize sz = CGSizeMake(22.0f, 18.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, c.CGColor);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 1.75f);

    if (active) {
        CGContextSetShadowWithColor(ctx, CGSizeZero, 4.0f, [UIColor colorWithRed:0.20f green:0.65f blue:1.0f alpha:0.75f].CGColor);
    }

    CGMutablePathRef p1 = CGPathCreateMutable();
    CGPathMoveToPoint(p1, NULL, 2.5f, 13.0f);
    CGPathAddLineToPoint(p1, NULL, 5.8f, 13.0f);
    CGPathAddCurveToPoint(p1, NULL, 9.2f, 13.0f, 10.2f, 5.0f, 13.8f, 5.0f);
    CGPathAddLineToPoint(p1, NULL, 18.4f, 5.0f);
    CGContextAddPath(ctx, p1);
    CGContextStrokePath(ctx);
    CGPathRelease(p1);

    CGMutablePathRef a1 = CGPathCreateMutable();
    CGPathMoveToPoint(a1, NULL, 15.6f, 2.5f);
    CGPathAddLineToPoint(a1, NULL, 18.8f, 5.0f);
    CGPathAddLineToPoint(a1, NULL, 15.6f, 7.5f);
    CGContextAddPath(ctx, a1);
    CGContextStrokePath(ctx);
    CGPathRelease(a1);

    CGMutablePathRef p2 = CGPathCreateMutable();
    CGPathMoveToPoint(p2, NULL, 2.5f, 5.0f);
    CGPathAddLineToPoint(p2, NULL, 5.8f, 5.0f);
    CGPathAddCurveToPoint(p2, NULL, 9.2f, 5.0f, 10.2f, 13.0f, 13.8f, 13.0f);
    CGPathAddLineToPoint(p2, NULL, 18.4f, 13.0f);
    CGContextAddPath(ctx, p2);
    CGContextStrokePath(ctx);
    CGPathRelease(p2);

    CGMutablePathRef a2 = CGPathCreateMutable();
    CGPathMoveToPoint(a2, NULL, 15.6f, 10.5f);
    CGPathAddLineToPoint(a2, NULL, 18.8f, 13.0f);
    CGPathAddLineToPoint(a2, NULL, 15.6f, 15.5f);
    CGContextAddPath(ctx, a2);
    CGContextStrokePath(ctx);
    CGPathRelease(a2);

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (active) imgOn = img; else imgOff = img;
    return img;
}

static UIImage *CM6RepeatIconImage(MPMusicRepeatMode mode) {
    static UIImage *imgOff = nil;
    static UIImage *imgAll = nil;
    static UIImage *imgOne = nil;
    BOOL isOne = (mode == MPMusicRepeatModeOne);
    BOOL isOn = (mode == MPMusicRepeatModeAll || mode == MPMusicRepeatModeOne);
    if (isOne && imgOne) return imgOne;
    if (isOn && !isOne && imgAll) return imgAll;
    if (!isOn && imgOff) return imgOff;

    UIColor *c = isOn
        ? [UIColor colorWithRed:0.32f green:0.74f blue:1.0f alpha:1.0f]
        : [UIColor colorWithWhite:0.84f alpha:0.62f];
    CGSize sz = CGSizeMake(22.0f, 18.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(ctx, c.CGColor);
    CGContextSetFillColorWithColor(ctx, c.CGColor);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 1.75f);

    if (isOn) {
        CGContextSetShadowWithColor(ctx, CGSizeZero, 4.0f, [UIColor colorWithRed:0.20f green:0.65f blue:1.0f alpha:0.75f].CGColor);
    }

    CGMutablePathRef top = CGPathCreateMutable();
    CGPathMoveToPoint(top, NULL, 3.0f, 8.8f);
    CGPathAddLineToPoint(top, NULL, 3.0f, 6.8f);
    CGPathAddArc(top, NULL, 5.5f, 6.8f, 2.5f, (CGFloat)M_PI, (CGFloat)(M_PI * 1.5), false);
    CGPathAddLineToPoint(top, NULL, 17.8f, 4.3f);
    CGContextAddPath(ctx, top);
    CGContextStrokePath(ctx);
    CGPathRelease(top);

    CGMutablePathRef ta = CGPathCreateMutable();
    CGPathMoveToPoint(ta, NULL, 15.2f, 2.0f);
    CGPathAddLineToPoint(ta, NULL, 18.4f, 4.3f);
    CGPathAddLineToPoint(ta, NULL, 15.2f, 6.6f);
    CGContextAddPath(ctx, ta);
    CGContextStrokePath(ctx);
    CGPathRelease(ta);

    CGMutablePathRef bot = CGPathCreateMutable();
    CGPathMoveToPoint(bot, NULL, 19.0f, 9.2f);
    CGPathAddLineToPoint(bot, NULL, 19.0f, 11.2f);
    CGPathAddArc(bot, NULL, 16.5f, 11.2f, 2.5f, 0.0f, (CGFloat)(M_PI * 0.5), false);
    CGPathAddLineToPoint(bot, NULL, 4.2f, 13.7f);
    CGContextAddPath(ctx, bot);
    CGContextStrokePath(ctx);
    CGPathRelease(bot);

    CGMutablePathRef ba = CGPathCreateMutable();
    CGPathMoveToPoint(ba, NULL, 6.8f, 11.4f);
    CGPathAddLineToPoint(ba, NULL, 3.6f, 13.7f);
    CGPathAddLineToPoint(ba, NULL, 6.8f, 16.0f);
    CGContextAddPath(ctx, ba);
    CGContextStrokePath(ctx);
    CGPathRelease(ba);

    if (isOne) {
        UIFont *f = [UIFont boldSystemFontOfSize:8.5f];
        NSString *one = @"1";
        CGSize ts = [one sizeWithFont:f];
        [one drawAtPoint:CGPointMake(floorf((float)((sz.width - ts.width) * 0.5f)),
                                     floorf((float)((sz.height - ts.height) * 0.5f)))
                withFont:f];
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (isOne) imgOne = img;
    else if (isOn) imgAll = img;
    else imgOff = img;
    return img;
}

static UIImage *CM6ClassicChromeKnobImage(CGFloat diameter) {
    static UIImage *cachedKnob = nil;
    if (cachedKnob) return cachedKnob;
    CGSize sz = CGSizeMake(diameter, diameter);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect circle = CGRectInset(CGRectMake(0.0f, 0.0f, diameter, diameter), 1.0f, 1.0f);

    CGContextSaveGState(ctx);
    CGContextAddEllipseInRect(ctx, circle);
    CGContextClip(ctx);

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[12] = {
        0.98f, 0.99f, 1.00f, 1.0f,
        0.82f, 0.84f, 0.87f, 1.0f,
        0.58f, 0.61f, 0.65f, 1.0f
    };
    CGFloat locs[3] = { 0.0f, 0.48f, 1.0f };
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, locs, 3);
    CGContextDrawLinearGradient(ctx, grad,
                                CGPointMake(circle.origin.x, circle.origin.y),
                                CGPointMake(circle.origin.x, CGRectGetMaxY(circle)), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(ctx);

    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:0.0f alpha:0.55f].CGColor);
    CGContextSetLineWidth(ctx, 0.8f);
    CGContextStrokeEllipseInRect(ctx, circle);

    cachedKnob = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return cachedKnob;
}

static UIImage *CM6SongPlaceholderImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(36.0f, 36.0f);
        UIGraphicsBeginImageContextWithOptions(sz, YES, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = { 0.90f, 0.91f, 0.93f, 1.0f, 0.78f, 0.80f, 0.84f, 1.0f };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        [[UIColor colorWithWhite:0.48f alpha:0.85f] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9.0f, 22.0f, 6.5f, 5.0f)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(19.5f, 20.0f, 6.5f, 5.0f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(14.0f, 10.5f, 1.6f, 13.5f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(24.5f, 8.5f, 1.6f, 13.5f)] fill];
        CGMutablePathRef beam = CGPathCreateMutable();
        CGPathMoveToPoint(beam, NULL, 14.0f, 10.5f);
        CGPathAddLineToPoint(beam, NULL, 26.1f, 8.2f);
        CGPathAddLineToPoint(beam, NULL, 26.1f, 11.2f);
        CGPathAddLineToPoint(beam, NULL, 14.0f, 13.5f);
        CGPathCloseSubpath(beam);
        CGContextAddPath(ctx, beam);
        CGContextFillPath(ctx);
        CGPathRelease(beam);

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static UIImage *CM6AddPlaylistIconImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(40.0f, 40.0f);
        UIGraphicsBeginImageContextWithOptions(sz, YES, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = { 0.96f, 0.97f, 0.98f, 1.0f, 0.84f, 0.86f, 0.90f, 1.0f };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        [[UIColor colorWithRed:0.20f green:0.46f blue:0.82f alpha:1.0f] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(18.5f, 10.5f, 3.0f, 19.0f) cornerRadius:1.4f] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(10.5f, 18.5f, 19.0f, 3.0f) cornerRadius:1.4f] fill];

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static UIImage *CM6PlaylistMosaicImage(NSArray *images) {
    CGSize sz = CGSizeMake(42.0f, 42.0f);
    UIGraphicsBeginImageContextWithOptions(sz, YES, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor colorWithWhite:0.85f alpha:1.0f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, sz.width, sz.height));

    NSUInteger cnt = images ? images.count : 0;
    if (cnt == 0) {
        [CM6SongPlaceholderImage() drawInRect:CGRectMake(0.0f, 0.0f, sz.width, sz.height)];
    } else if (cnt == 1) {
        UIImage *im = [images objectAtIndex:0];
        [im drawInRect:CGRectMake(0.0f, 0.0f, sz.width, sz.height)];
    } else {
        CGFloat half = 21.0f;
        CGRect quads[4];
        quads[0] = CGRectMake(0.0f, 0.0f, half, half);
        quads[1] = CGRectMake(half, 0.0f, half, half);
        quads[2] = CGRectMake(0.0f, half, half, half);
        quads[3] = CGRectMake(half, half, half, half);
        for (NSUInteger i = 0; i < 4; i++) {
            NSUInteger pick = i;
            while (pick >= cnt) pick -= cnt;
            UIImage *im = [images objectAtIndex:pick];
            [im drawInRect:quads[i]];
        }
        [[UIColor colorWithWhite:1.0f alpha:0.35f] setFill];
        CGContextFillRect(ctx, CGRectMake(half - 0.25f, 0.0f, 0.5f, sz.height));
        CGContextFillRect(ctx, CGRectMake(0.0f, half - 0.25f, sz.width, 0.5f));
    }

    UIImage *res = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return res;
}

static UIImage *CM6LargePlaceholderArtworkImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(160.0f, 160.0f);
        UIGraphicsBeginImageContextWithOptions(sz, YES, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = { 0.20f, 0.21f, 0.25f, 1.0f, 0.09f, 0.10f, 0.12f, 1.0f };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        [[UIColor colorWithWhite:1.0f alpha:0.35f] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(42.0f, 98.0f, 26.0f, 19.0f)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(84.0f, 90.0f, 26.0f, 19.0f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(63.0f, 46.0f, 5.5f, 58.0f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(105.0f, 38.0f, 5.5f, 58.0f)] fill];
        CGMutablePathRef beam = CGPathCreateMutable();
        CGPathMoveToPoint(beam, NULL, 63.0f, 46.0f);
        CGPathAddLineToPoint(beam, NULL, 110.5f, 37.0f);
        CGPathAddLineToPoint(beam, NULL, 110.5f, 49.0f);
        CGPathAddLineToPoint(beam, NULL, 63.0f, 58.0f);
        CGPathCloseSubpath(beam);
        CGContextAddPath(ctx, beam);
        CGContextFillPath(ctx);
        CGPathRelease(beam);

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static void CM6RefreshVisibleTableCellsInView(UIView *view) {
    if (!view) return;
    if ([view isKindOfClass:[UITableView class]]) {
        UITableView *tv = (UITableView *)view;
        for (UITableViewCell *cell in [tv visibleCells]) {
            [cell setNeedsLayout];
        }
        return;
    }
    for (UIView *sub in view.subviews) {
        CM6RefreshVisibleTableCellsInView(sub);
    }
}

// ============================================================================
// Ultra-Light Async Media Cache (Separate Song & Playlist Queues, Low RAM)
// ============================================================================
@interface CM6MediaCache : NSObject
@property (nonatomic, strong) NSCache *songArtCache;
@property (nonatomic, strong) NSCache *playlistMosaicCache;
@property (nonatomic, strong) NSCache *playlistSubtitleCache;
@property (nonatomic, strong) NSMutableDictionary *songByTitleMap;
@property (nonatomic, strong) NSMutableDictionary *playlistByNameMap;
@property (nonatomic, assign) BOOL indexBuilt;
@property (nonatomic, assign) BOOL indexBuilding;
@property (nonatomic, strong) dispatch_queue_t songArtQueue;
@property (nonatomic, strong) dispatch_queue_t playlistMetaQueue;
+ (CM6MediaCache *)sharedCache;
- (void)ensureIndexBuiltAsync;
- (MPMediaItem *)songForTitle:(NSString *)title;
- (MPMediaPlaylist *)playlistForName:(NSString *)name;
- (UIImage *)cachedArtForSong:(MPMediaItem *)item;
- (void)loadArtForSong:(MPMediaItem *)item completion:(void (^)(UIImage *img))completion;
- (void)loadLargeArtForSong:(MPMediaItem *)item completion:(void (^)(UIImage *img))completion;
- (void)loadPlaylistMeta:(MPMediaPlaylist *)playlist completion:(void (^)(UIImage *mosaic, NSString *subtitle))completion;
@end

@implementation CM6MediaCache

+ (CM6MediaCache *)sharedCache {
    static CM6MediaCache *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[CM6MediaCache alloc] init];
    });
    return shared;
}

- (id)init {
    self = [super init];
    if (self) {
        self.songArtCache = [[NSCache alloc] init];
        self.songArtCache.countLimit = 80;
        self.playlistMosaicCache = [[NSCache alloc] init];
        self.playlistMosaicCache.countLimit = 40;
        self.playlistSubtitleCache = [[NSCache alloc] init];
        self.playlistSubtitleCache.countLimit = 60;
        self.songArtQueue = dispatch_queue_create("com.solidglass.classicmusic6.songart", DISPATCH_QUEUE_SERIAL);
        self.playlistMetaQueue = dispatch_queue_create("com.solidglass.classicmusic6.plmeta", DISPATCH_QUEUE_SERIAL);

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onLibraryChanged:) name:MPMediaLibraryDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(onMemoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)onLibraryChanged:(NSNotification *)note {
    self.indexBuilt = NO;
    [self.playlistMosaicCache removeAllObjects];
    [self.playlistSubtitleCache removeAllObjects];
}

- (void)onMemoryWarning:(NSNotification *)note {
    [self.songArtCache removeAllObjects];
    [self.playlistMosaicCache removeAllObjects];
}

- (void)ensureIndexBuiltAsync {
    if (self.indexBuilt || self.indexBuilding) return;
    self.indexBuilding = YES;
    dispatch_async(self.playlistMetaQueue, ^{
        @autoreleasepool {
            NSMutableDictionary *sMap = [NSMutableDictionary dictionary];
            NSMutableDictionary *pMap = [NSMutableDictionary dictionary];
            @try {
                MPMediaQuery *sq = [MPMediaQuery songsQuery];
                NSArray *items = sq.items;
                for (MPMediaItem *item in items) {
                    id tObj = [item valueForProperty:MPMediaItemPropertyTitle];
                    if ([tObj isKindOfClass:[NSString class]]) {
                        NSString *t = (NSString *)tObj;
                        if (t.length > 0 && ![sMap objectForKey:t]) {
                            [sMap setObject:item forKey:t];
                        }
                    }
                }
            } @catch (NSException *e) {
            }
            @try {
                MPMediaQuery *pq = [MPMediaQuery playlistsQuery];
                NSArray *pls = pq.collections;
                for (MPMediaPlaylist *pl in pls) {
                    id nObj = [pl valueForProperty:MPMediaPlaylistPropertyName];
                    if ([nObj isKindOfClass:[NSString class]]) {
                        NSString *n = (NSString *)nObj;
                        if (n.length > 0 && ![pMap objectForKey:n]) {
                            [pMap setObject:pl forKey:n];
                        }
                    }
                }
            } @catch (NSException *e) {
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                self.songByTitleMap = sMap;
                self.playlistByNameMap = pMap;
                self.indexBuilt = YES;
                self.indexBuilding = NO;
                UIWindow *kw = [[UIApplication sharedApplication] keyWindow];
                if (kw) CM6RefreshVisibleTableCellsInView(kw);
            });
        }
    });
}

- (MPMediaItem *)songForTitle:(NSString *)title {
    if (title.length == 0) return nil;
    if (!self.indexBuilt) {
        [self ensureIndexBuiltAsync];
        return nil;
    }
    return [self.songByTitleMap objectForKey:title];
}

- (MPMediaPlaylist *)playlistForName:(NSString *)name {
    if (name.length == 0) return nil;
    if (!self.indexBuilt) {
        [self ensureIndexBuiltAsync];
        return nil;
    }
    return [self.playlistByNameMap objectForKey:name];
}

- (id)cacheKeyForSong:(MPMediaItem *)item {
    if (!item) return nil;
    id albumID = [item valueForProperty:MPMediaItemPropertyAlbumPersistentID];
    if ([albumID isKindOfClass:[NSNumber class]] && [(NSNumber *)albumID unsignedLongLongValue] != 0) {
        return albumID;
    }
    id pid = [item valueForProperty:MPMediaItemPropertyPersistentID];
    if (pid) return pid;
    return [NSString stringWithFormat:@"%p", item];
}

- (UIImage *)cachedArtForSong:(MPMediaItem *)item {
    id key = [self cacheKeyForSong:item];
    if (!key) return nil;
    id cached = [self.songArtCache objectForKey:key];
    if ([cached isKindOfClass:[UIImage class]]) return (UIImage *)cached;
    return nil;
}

- (void)loadArtForSong:(MPMediaItem *)item completion:(void (^)(UIImage *img))completion {
    if (!item || !completion) return;
    id key = [self cacheKeyForSong:item];
    if (!key) {
        completion(CM6SongPlaceholderImage());
        return;
    }
    id cached = [self.songArtCache objectForKey:key];
    if (cached) {
        completion([cached isKindOfClass:[UIImage class]] ? (UIImage *)cached : CM6SongPlaceholderImage());
        return;
    }

    dispatch_async(self.songArtQueue, ^{
        @autoreleasepool {
            id existing = [self.songArtCache objectForKey:key];
            if (existing) {
                UIImage *hitImg = [existing isKindOfClass:[UIImage class]] ? (UIImage *)existing : CM6SongPlaceholderImage();
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(hitImg);
                });
                return;
            }
            UIImage *decoded = nil;
            @try {
                MPMediaItemArtwork *art = [item valueForProperty:MPMediaItemPropertyArtwork];
                if (art) {
                    decoded = [art imageWithSize:CGSizeMake(36.0f, 36.0f)];
                }
            } @catch (NSException *e) {
            }
            if (decoded) {
                [self.songArtCache setObject:decoded forKey:key];
            } else {
                [self.songArtCache setObject:[NSNull null] forKey:key];
            }
            UIImage *finalImg = decoded ? decoded : CM6SongPlaceholderImage();
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(finalImg);
            });
        }
    });
}

- (void)loadLargeArtForSong:(MPMediaItem *)item completion:(void (^)(UIImage *img))completion {
    if (!item || !completion) return;
    dispatch_async(self.songArtQueue, ^{
        @autoreleasepool {
            UIImage *artImg = nil;
            @try {
                MPMediaItemArtwork *art = [item valueForProperty:MPMediaItemPropertyArtwork];
                if (art) artImg = [art imageWithSize:CGSizeMake(320.0f, 320.0f)];
            } @catch (NSException *e) {
            }
            UIImage *finalImg = artImg ? artImg : CM6LargePlaceholderArtworkImage();
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(finalImg);
            });
        }
    });
}

- (void)loadPlaylistMeta:(MPMediaPlaylist *)playlist completion:(void (^)(UIImage *mosaic, NSString *subtitle))completion {
    if (!playlist || !completion) return;
    id key = [playlist valueForProperty:MPMediaPlaylistPropertyPersistentID];
    if (!key) key = [NSString stringWithFormat:@"%p", playlist];

    UIImage *cachedImg = [self.playlistMosaicCache objectForKey:key];
    NSString *cachedSub = [self.playlistSubtitleCache objectForKey:key];
    if (cachedImg && cachedSub) {
        completion(cachedImg, cachedSub);
        return;
    }

    dispatch_async(self.playlistMetaQueue, ^{
        @autoreleasepool {
            UIImage *hitImg = [self.playlistMosaicCache objectForKey:key];
            NSString *hitSub = [self.playlistSubtitleCache objectForKey:key];
            if (hitImg && hitSub) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(hitImg, hitSub);
                });
                return;
            }

            NSArray *items = nil;
            @try {
                items = playlist.items;
            } @catch (NSException *e) {
            }
            NSUInteger cnt = items ? items.count : 0;
            double totalDur = 0.0;
            NSMutableArray *pickedArt = [NSMutableArray arrayWithCapacity:4];
            NSMutableSet *seenAlbums = [NSMutableSet set];

            for (MPMediaItem *it in items) {
                id dObj = [it valueForProperty:MPMediaItemPropertyPlaybackDuration];
                if ([dObj isKindOfClass:[NSNumber class]]) {
                    double d = [(NSNumber *)dObj doubleValue];
                    if (isfinite(d) && d > 0.0) totalDur += d;
                }
                if (pickedArt.count < 4) {
                    id albID = [it valueForProperty:MPMediaItemPropertyAlbumPersistentID];
                    BOOL alreadySeen = (albID != nil && [seenAlbums containsObject:albID]);
                    if (!alreadySeen) {
                        @try {
                            MPMediaItemArtwork *art = [it valueForProperty:MPMediaItemPropertyArtwork];
                            if (art) {
                                UIImage *im = [art imageWithSize:CGSizeMake(42.0f, 42.0f)];
                                if (im) {
                                    [pickedArt addObject:im];
                                    if (albID) [seenAlbums addObject:albID];
                                }
                            }
                        } @catch (NSException *e) {
                        }
                    }
                }
            }

            NSString *sub = CM6FormatPlaylistSubtitle(cnt, totalDur);
            UIImage *mosaic = CM6PlaylistMosaicImage(pickedArt);
            if (mosaic) [self.playlistMosaicCache setObject:mosaic forKey:key];
            if (sub) [self.playlistSubtitleCache setObject:sub forKey:key];

            dispatch_async(dispatch_get_main_queue(), ^{
                completion(mosaic, sub);
            });
        }
    });
}

@end

// ============================================================================
// Classic iOS 6 Recessed Chrome-Knob Scrubber (Single-Shot Smooth Seek)
// ============================================================================
@interface CM6ClassicScrubber : UIControl
@property (nonatomic, assign) float value;
@property (nonatomic, assign) BOOL isDragging;
@property (nonatomic, strong) UIView *trackView;
@property (nonatomic, strong) UIView *fillView;
@property (nonatomic, strong) UIImageView *knobView;
@property (nonatomic, copy) void (^onValueCommitted)(float value);
- (void)setValue:(float)value animated:(BOOL)animated;
@end

@implementation CM6ClassicScrubber

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.exclusiveTouch = YES;
        self.clipsToBounds = NO;

        self.trackView = [[UIView alloc] initWithFrame:CGRectZero];
        self.trackView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.55f];
        self.trackView.layer.borderWidth = 0.5f;
        self.trackView.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.22f].CGColor;
        self.trackView.clipsToBounds = YES;
        self.trackView.userInteractionEnabled = NO;
        [self addSubview:self.trackView];

        self.fillView = [[UIView alloc] initWithFrame:CGRectZero];
        self.fillView.backgroundColor = [UIColor colorWithWhite:0.86f alpha:0.90f];
        self.fillView.userInteractionEnabled = NO;
        [self.trackView addSubview:self.fillView];

        self.knobView = [[UIImageView alloc] initWithImage:CM6ClassicChromeKnobImage(18.0f)];
        self.knobView.userInteractionEnabled = NO;
        self.knobView.layer.shadowColor = [UIColor blackColor].CGColor;
        self.knobView.layer.shadowOpacity = 0.60f;
        self.knobView.layer.shadowRadius = 2.0f;
        self.knobView.layer.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.knobView.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0.0f, 0.0f, 18.0f, 18.0f)].CGPath;
        [self addSubview:self.knobView];
    }
    return self;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -6.0f, -6.0f), point);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateGeometry];
}

- (void)updateGeometry {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat knobD = 18.0f;
    CGFloat trackH = 7.0f;
    CGFloat pad = knobD * 0.5f;
    CGFloat usableW = MAX(1.0f, w - knobD);

    self.trackView.frame = CGRectMake(pad, floorf((float)((h - trackH) * 0.5f)), usableW, trackH);
    self.trackView.layer.cornerRadius = trackH * 0.5f;

    CGFloat clamped = MAX(0.0f, MIN(1.0f, self.value));
    CGFloat fillW = usableW * clamped;
    self.fillView.frame = CGRectMake(0.0f, 0.0f, fillW, trackH);

    CGFloat knobX = pad + fillW - knobD * 0.5f;
    CGFloat knobY = floorf((float)((h - knobD) * 0.5f));
    self.knobView.frame = CGRectMake(knobX, knobY, knobD, knobD);
}

- (void)setValue:(float)value {
    [self setValue:value animated:NO];
}

- (void)setValue:(float)value animated:(BOOL)animated {
    _value = MAX(0.0f, MIN(1.0f, value));
    if (animated) {
        [UIView animateWithDuration:0.12 animations:^{
            [self updateGeometry];
        }];
    } else {
        [self updateGeometry];
    }
}

- (void)updateFromTouch:(UITouch *)touch {
    CGFloat knobD = 18.0f;
    CGFloat pad = knobD * 0.5f;
    CGFloat usableW = MAX(1.0f, self.bounds.size.width - knobD);
    CGPoint pt = [touch locationInView:self];
    _value = MAX(0.0f, MIN(1.0f, (float)((pt.x - pad) / usableW)));
    [self updateGeometry];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    self.isDragging = YES;
    [UIView animateWithDuration:0.10 animations:^{
        self.knobView.transform = CGAffineTransformMakeScale(1.16f, 1.16f);
    }];
    [self updateFromTouch:touch];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self updateFromTouch:touch];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (touch) [self updateFromTouch:touch];
    self.isDragging = NO;
    [UIView animateWithDuration:0.14 animations:^{
        self.knobView.transform = CGAffineTransformIdentity;
    }];
    if (self.onValueCommitted) {
        self.onValueCommitted(self.value);
    }
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    self.isDragging = NO;
    [UIView animateWithDuration:0.14 animations:^{
        self.knobView.transform = CGAffineTransformIdentity;
    }];
}

@end

// ============================================================================
// Real-Time Synced Lyrics Engine (LRC Exact Sync + Smart Weighted Auto-Sync)
// ============================================================================
@interface CM6LyricLine : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) double timeSeconds;
@property (nonatomic, assign) double weight;
@property (nonatomic, assign) CGFloat cachedHeight;
@end

@implementation CM6LyricLine
@end

static NSString *const kCM6LyricSyncPrefsPath = @"/var/mobile/Library/Preferences/com.solidglass.classicmusic6.lyricsync.plist";

static double CM6SavedSyncOffsetForTrackKey(NSString *trackKey) {
    if (trackKey.length == 0) return 0.0;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kCM6LyricSyncPrefsPath];
    id val = [d objectForKey:trackKey];
    if ([val isKindOfClass:[NSNumber class]]) {
        double v = [(NSNumber *)val doubleValue];
        if (isfinite(v) && fabs(v) < 600.0) return v;
    }
    return 0.0;
}

static void CM6SaveSyncOffsetForTrackKey(NSString *trackKey, double offset) {
    if (trackKey.length == 0 || !isfinite(offset)) return;
    NSDictionary *cur = [NSDictionary dictionaryWithContentsOfFile:kCM6LyricSyncPrefsPath];
    NSMutableDictionary *d = cur ? [cur mutableCopy] : [NSMutableDictionary dictionary];
    [d setObject:[NSNumber numberWithDouble:offset] forKey:trackKey];
    [d writeToFile:kCM6LyricSyncPrefsPath atomically:YES];
}

static NSString *CM6TryLoadExternalLRC(NSString *title, NSString *artist) {
    if (title.length == 0) return nil;
    NSString *dir = @"/var/mobile/Media/Lyrics";
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:dir]) return nil;

    NSMutableArray *candidates = [NSMutableArray array];
    if (artist.length > 0) {
        [candidates addObject:[NSString stringWithFormat:@"%@/%@ - %@.lrc", dir, artist, title]];
        [candidates addObject:[NSString stringWithFormat:@"%@/%@-%@.lrc", dir, artist, title]];
    }
    [candidates addObject:[NSString stringWithFormat:@"%@/%@.lrc", dir, title]];

    for (NSString *path in candidates) {
        if ([fm fileExistsAtPath:path]) {
            NSError *err = nil;
            NSString *txt = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:&err];
            if (txt.length > 0) return txt;
        }
    }
    return nil;
}

static NSArray *CM6ParseLyrics(NSString *rawText, double duration, BOOL *outIsExactLRC) {
    if (outIsExactLRC) *outIsExactLRC = NO;
    if (rawText.length == 0) return nil;

    NSString *normalized = [rawText stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    normalized = [normalized stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
    NSArray *rawLines = [normalized componentsSeparatedByString:@"\n"];

    // 1. Exact LRC timestamps: [mm:ss.xx] or [mm:ss]
    NSMutableArray *lrcEntries = [NSMutableArray array];
    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSString *line in rawLines) {
        NSString *s = [line stringByTrimmingCharactersInSet:ws];
        if (s.length == 0) continue;

        NSMutableArray *times = [NSMutableArray array];
        NSUInteger pos = 0;
        while (pos < s.length && [s characterAtIndex:pos] == '[') {
            NSRange closeR = [s rangeOfString:@"]" options:0 range:NSMakeRange(pos, s.length - pos)];
            if (closeR.location == NSNotFound) break;
            NSString *tag = [s substringWithRange:NSMakeRange(pos + 1, closeR.location - pos - 1)];
            NSRange colonR = [tag rangeOfString:@":"];
            if (colonR.location != NSNotFound && colonR.location > 0) {
                NSString *mStr = [tag substringToIndex:colonR.location];
                NSString *sStr = [tag substringFromIndex:(colonR.location + 1)];
                unichar c0 = [mStr characterAtIndex:0];
                if (c0 >= '0' && c0 <= '9') {
                    double mins = [mStr doubleValue];
                    double secs = [sStr doubleValue];
                    if (isfinite(mins) && isfinite(secs) && mins >= 0.0 && secs >= 0.0 && secs < 60.0) {
                        [times addObject:[NSNumber numberWithDouble:(mins * 60.0 + secs)]];
                    }
                }
            }
            pos = closeR.location + 1;
        }

        if (times.count > 0) {
            NSString *lyricText = [[s substringFromIndex:pos] stringByTrimmingCharactersInSet:ws];
            if (lyricText.length > 0) {
                for (NSNumber *tNum in times) {
                    CM6LyricLine *entry = [[CM6LyricLine alloc] init];
                    entry.text = lyricText;
                    entry.timeSeconds = [tNum doubleValue];
                    entry.weight = 1.0;
                    [lrcEntries addObject:entry];
                }
            }
        }
    }

    if (lrcEntries.count >= 2) {
        [lrcEntries sortUsingComparator:^NSComparisonResult(CM6LyricLine *a, CM6LyricLine *b) {
            if (a.timeSeconds < b.timeSeconds) return NSOrderedAscending;
            if (a.timeSeconds > b.timeSeconds) return NSOrderedDescending;
            return NSOrderedSame;
        }];
        if (outIsExactLRC) *outIsExactLRC = YES;
        return lrcEntries;
    }

    // 2. Plain lyrics -> Smart weighted karaoke timing (intro + word/char weights + stanza breaks)
    NSMutableArray *plainEntries = [NSMutableArray array];
    NSMutableArray *gapsBefore = [NSMutableArray array];
    double pendingGap = 0.0;
    double totalWeight = 0.0;

    for (NSString *line in rawLines) {
        NSString *s = [line stringByTrimmingCharactersInSet:ws];
        if (s.length == 0) {
            if (plainEntries.count > 0) {
                pendingGap += 1.65;
            }
            continue;
        }
        NSArray *words = [s componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSUInteger wordCount = 0;
        for (NSString *w in words) {
            if (w.length > 0) wordCount++;
        }
        double wgt = 1.8 + 0.42 * (double)wordCount + 0.035 * (double)s.length;
        if (wgt < 2.2) wgt = 2.2;
        if (wgt > 10.5) wgt = 10.5;

        CM6LyricLine *entry = [[CM6LyricLine alloc] init];
        entry.text = s;
        entry.weight = wgt;
        [plainEntries addObject:entry];
        [gapsBefore addObject:[NSNumber numberWithDouble:pendingGap]];
        totalWeight += pendingGap + wgt;
        pendingGap = 0.0;
    }

    if (plainEntries.count == 0) return nil;

    double dur = (duration > 10.0) ? duration : (double)plainEntries.count * 3.5;
    double intro = MIN(12.0, dur * 0.07);
    double outro = MIN(10.0, dur * 0.06);
    double vocalSpan = MAX(10.0, dur - intro - outro);
    double cursor = 0.0;

    for (NSUInteger i = 0; i < plainEntries.count; i++) {
        CM6LyricLine *entry = [plainEntries objectAtIndex:i];
        double gap = [[gapsBefore objectAtIndex:i] doubleValue];
        cursor += gap;
        entry.timeSeconds = intro + (totalWeight > 0.0 ? (cursor / totalWeight) * vocalSpan : 0.0);
        cursor += entry.weight;
    }

    return plainEntries;
}

// ============================================================================
// Real-Time Scrolling Lyrics View
// ============================================================================
@protocol CM6LyricsViewDelegate <NSObject>
- (void)lyricsViewDidRequestSeekToTime:(double)seconds;
@end

@interface CM6LyricsView : UIView <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, weak) id<CM6LyricsViewDelegate> delegate;
@property (nonatomic, strong) UIView *dimBackdrop;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIButton *nudgeEarlierBtn;
@property (nonatomic, strong) UIButton *nudgeLaterBtn;
@property (nonatomic, strong) UILabel *toastLabel;
@property (nonatomic, strong) UIFont *activeLineFont;
@property (nonatomic, strong) UIFont *inactiveLineFont;
@property (nonatomic, assign) CGFloat cachedHeightWidth;
@property (nonatomic, strong) NSArray *lines;
@property (nonatomic, copy) NSString *trackKey;
@property (nonatomic, assign) BOOL isExactLRC;
@property (nonatomic, assign) double userSyncOffset;
@property (nonatomic, assign) double lastPlaybackElapsed;
@property (nonatomic, assign) NSInteger activeIndex;
@property (nonatomic, assign) CFAbsoluteTime userScrollHoldUntil;
- (void)loadLyrics:(NSString *)rawLyrics duration:(double)duration trackKey:(NSString *)trackKey title:(NSString *)title artist:(NSString *)artist;
- (void)updatePlaybackElapsed:(double)elapsed animated:(BOOL)animated;
- (BOOL)hasLyrics;
@end

@implementation CM6LyricsView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.activeIndex = -1;
        self.activeLineFont = [UIFont fontWithName:@"HelveticaNeue-Bold" size:16.0f];
        if (!self.activeLineFont) self.activeLineFont = [UIFont boldSystemFontOfSize:16.0f];
        self.inactiveLineFont = [UIFont fontWithName:@"HelveticaNeue-Medium" size:14.0f];
        if (!self.inactiveLineFont) self.inactiveLineFont = [UIFont systemFontOfSize:14.0f];

        self.dimBackdrop = [[UIView alloc] initWithFrame:self.bounds];
        self.dimBackdrop.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.54f];
        self.dimBackdrop.userInteractionEnabled = NO;
        [self addSubview:self.dimBackdrop];

        self.tableView = [[UITableView alloc] initWithFrame:self.bounds style:UITableViewStylePlain];
        self.tableView.backgroundColor = [UIColor clearColor];
        self.tableView.opaque = NO;
        self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        self.tableView.showsVerticalScrollIndicator = NO;
        self.tableView.showsHorizontalScrollIndicator = NO;
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        [self addSubview:self.tableView];

        self.nudgeEarlierBtn = [self makeNudgeButton:@"-0.5s" action:@selector(onNudgeEarlier)];
        [self addSubview:self.nudgeEarlierBtn];

        self.nudgeLaterBtn = [self makeNudgeButton:@"+0.5s" action:@selector(onNudgeLater)];
        [self addSubview:self.nudgeLaterBtn];

        self.toastLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.toastLabel.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.74f];
        self.toastLabel.textColor = [UIColor whiteColor];
        self.toastLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:11.0f];
        if (!self.toastLabel.font) self.toastLabel.font = [UIFont boldSystemFontOfSize:11.0f];
        self.toastLabel.textAlignment = NSTextAlignmentCenter;
        self.toastLabel.layer.cornerRadius = 10.0f;
        self.toastLabel.clipsToBounds = YES;
        self.toastLabel.alpha = 0.0f;
        self.toastLabel.userInteractionEnabled = NO;
        [self addSubview:self.toastLabel];
    }
    return self;
}

- (UIButton *)makeNudgeButton:(NSString *)title action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.42f];
    b.layer.cornerRadius = 10.0f;
    b.layer.borderWidth = 0.5f;
    b.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.22f].CGColor;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.78f] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:10.0f];
    if (!b.titleLabel.font) b.titleLabel.font = [UIFont boldSystemFontOfSize:10.0f];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.dimBackdrop.frame = self.bounds;
    self.tableView.frame = self.bounds;
    CGFloat padV = floorf((float)(h * 0.36f));
    if (fabsf((float)(self.tableView.contentInset.top - padV)) > 1.0f) {
        self.tableView.contentInset = UIEdgeInsetsMake(padV, 0.0f, padV, 0.0f);
    }

    self.nudgeLaterBtn.frame = CGRectMake(w - 8.0f - 40.0f, h - 26.0f, 40.0f, 20.0f);
    self.nudgeEarlierBtn.frame = CGRectMake(w - 8.0f - 40.0f - 4.0f - 40.0f, h - 26.0f, 40.0f, 20.0f);
    self.toastLabel.frame = CGRectMake(floorf((float)((w - 170.0f) * 0.5f)), 10.0f, 170.0f, 22.0f);
}

- (BOOL)hasLyrics {
    return (self.lines && self.lines.count > 0);
}

- (void)showToast:(NSString *)msg {
    self.toastLabel.text = msg;
    [UIView animateWithDuration:0.18 animations:^{
        self.toastLabel.alpha = 1.0f;
    } completion:^(BOOL finished) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.25 animations:^{
                self.toastLabel.alpha = 0.0f;
            }];
        });
    }];
}

- (void)onNudgeEarlier {
    self.userSyncOffset += 0.5;
    CM6SaveSyncOffsetForTrackKey(self.trackKey, self.userSyncOffset);
    [self updatePlaybackElapsed:self.lastPlaybackElapsed animated:YES];
    [self showToast:[NSString stringWithFormat:@"Sync %+.1fs", self.userSyncOffset]];
}

- (void)onNudgeLater {
    self.userSyncOffset -= 0.5;
    CM6SaveSyncOffsetForTrackKey(self.trackKey, self.userSyncOffset);
    [self updatePlaybackElapsed:self.lastPlaybackElapsed animated:YES];
    [self showToast:[NSString stringWithFormat:@"Sync %+.1fs", self.userSyncOffset]];
}

- (void)loadLyrics:(NSString *)rawLyrics duration:(double)duration trackKey:(NSString *)trackKey title:(NSString *)title artist:(NSString *)artist {
    self.trackKey = trackKey;
    self.activeIndex = -1;
    self.userScrollHoldUntil = 0.0;
    self.cachedHeightWidth = 0.0f;

    NSString *source = CM6TryLoadExternalLRC(title, artist);
    if (source.length == 0) source = rawLyrics;

    BOOL exact = NO;
    self.lines = CM6ParseLyrics(source, duration, &exact);
    self.isExactLRC = exact;
    self.userSyncOffset = CM6SavedSyncOffsetForTrackKey(trackKey);

    BOOL has = (self.lines && self.lines.count > 0);
    self.nudgeEarlierBtn.hidden = !has;
    self.nudgeLaterBtn.hidden = !has;
    [self.tableView reloadData];
    if (has) {
        [self.tableView setContentOffset:CGPointMake(0.0f, -self.tableView.contentInset.top) animated:NO];
    }
}

- (void)updatePlaybackElapsed:(double)elapsed animated:(BOOL)animated {
    self.lastPlaybackElapsed = elapsed;
    if (!self.lines || self.lines.count == 0) return;

    double effectiveTime = elapsed + self.userSyncOffset;
    NSInteger found = 0;
    for (NSInteger i = (NSInteger)self.lines.count - 1; i >= 0; i--) {
        CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)i];
        if (effectiveTime >= ln.timeSeconds - 0.12) {
            found = i;
            break;
        }
    }

    if (found != self.activeIndex) {
        self.activeIndex = found;
        NSArray *visible = [self.tableView indexPathsForVisibleRows];
        [UIView animateWithDuration:0.22 animations:^{
            for (NSIndexPath *ip in visible) {
                UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
                [self applyStyleToCell:cell isActive:(ip.row == found)];
            }
        }];
        if (CFAbsoluteTimeGetCurrent() >= self.userScrollHoldUntil) {
            NSIndexPath *ip = [NSIndexPath indexPathForRow:found inSection:0];
            @try {
                [self.tableView scrollToRowAtIndexPath:ip
                                      atScrollPosition:UITableViewScrollPositionMiddle
                                              animated:animated];
            } @catch (NSException *e) {
            }
        }
    }
}

- (void)applyStyleToCell:(UITableViewCell *)cell isActive:(BOOL)isActive {
    if (!cell) return;
    UILabel *lbl = (UILabel *)[cell.contentView viewWithTag:701];
    if (!lbl) return;
    if (isActive) {
        lbl.font = self.activeLineFont;
        lbl.textColor = [UIColor whiteColor];
        lbl.alpha = 1.0f;
    } else {
        lbl.font = self.inactiveLineFont;
        lbl.textColor = [UIColor colorWithWhite:1.0f alpha:0.88f];
        lbl.alpha = 0.42f;
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.lines ? (NSInteger)self.lines.count : 0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.lines || indexPath.row >= (NSInteger)self.lines.count) return 30.0f;
    CGFloat maxW = MAX(180.0f, tableView.bounds.size.width - 36.0f);
    if (fabsf((float)(self.cachedHeightWidth - maxW)) > 1.0f) {
        self.cachedHeightWidth = maxW;
        for (CM6LyricLine *item in self.lines) {
            item.cachedHeight = 0.0f;
        }
    }
    CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)indexPath.row];
    if (ln.cachedHeight > 1.0f) return ln.cachedHeight;
    CGSize sz = [ln.text sizeWithFont:self.activeLineFont constrainedToSize:CGSizeMake(maxW, 120.0f) lineBreakMode:NSLineBreakByWordWrapping];
    ln.cachedHeight = MAX(28.0f, ceilf((float)sz.height) + 12.0f);
    return ln.cachedHeight;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *const kReuse = @"CM6LyricCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kReuse];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kReuse];
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectZero];
        lbl.tag = 701;
        lbl.backgroundColor = [UIColor clearColor];
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.numberOfLines = 0;
        lbl.lineBreakMode = NSLineBreakByWordWrapping;
        lbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.85f];
        lbl.shadowOffset = CGSizeMake(0.0f, 1.0f);
        lbl.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        [cell.contentView addSubview:lbl];
    }

    UILabel *lbl = (UILabel *)[cell.contentView viewWithTag:701];
    lbl.frame = CGRectInset(cell.contentView.bounds, 18.0f, 4.0f);
    if (self.lines && indexPath.row < (NSInteger)self.lines.count) {
        CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)indexPath.row];
        lbl.text = ln.text;
    }
    [self applyStyleToCell:cell isActive:(indexPath.row == self.activeIndex)];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.lines || indexPath.row >= (NSInteger)self.lines.count) return;
    CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)indexPath.row];
    self.userScrollHoldUntil = 0.0;

    if (self.isExactLRC) {
        if (self.delegate) {
            [self.delegate lyricsViewDidRequestSeekToTime:MAX(0.0, ln.timeSeconds - self.userSyncOffset)];
        }
    } else {
        double newOffset = ln.timeSeconds - self.lastPlaybackElapsed;
        self.userSyncOffset = newOffset;
        CM6SaveSyncOffsetForTrackKey(self.trackKey, newOffset);
        [self updatePlaybackElapsed:self.lastPlaybackElapsed animated:YES];
        [self showToast:(CM6IsVietnamese() ? @"\u0110\u00e3 kh\u1edbp l\u1eddi b\u00e0i h\u00e1t" : @"Lyrics Synced")];
    }
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    self.userScrollHoldUntil = CFAbsoluteTimeGetCurrent() + 3.5;
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    self.userScrollHoldUntil = CFAbsoluteTimeGetCurrent() + 3.0;
}

@end

// ============================================================================
// Refined Stock iOS 6 Now Playing Overlay (Zero Layout Loops, Low CPU)
// ============================================================================
@interface CM6NowPlayingOverlayView : UIView <CM6LyricsViewDelegate>
@property (nonatomic, strong) UIImageView *artworkView;
@property (nonatomic, strong) CM6LyricsView *lyricsView;
@property (nonatomic, strong) UIButton *lyricsTogglePill;
@property (nonatomic, strong) UIView *bottomDeck;
@property (nonatomic, strong) CAGradientLayer *deckGradient;
@property (nonatomic, strong) UIView *deckTopHighlight;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *remainingLabel;
@property (nonatomic, strong) CM6ClassicScrubber *scrubber;
@property (nonatomic, strong) UIButton *repeatButton;
@property (nonatomic, strong) UIButton *prevButton;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UIButton *nextButton;
@property (nonatomic, strong) UIButton *shuffleButton;
@property (nonatomic, strong) MPVolumeView *volumeView;
@property (nonatomic, strong) NSTimer *progressTimer;
@property (nonatomic, copy) NSString *lastTrackKey;
@property (nonatomic, assign) double trackDuration;
@property (nonatomic, assign) BOOL showingLyrics;
@property (nonatomic, assign) BOOL userExplicitlyHidLyrics;
// Smooth time anchor & seek lock
@property (nonatomic, assign) BOOL hasTimeAnchor;
@property (nonatomic, assign) double lastAnchorElapsed;
@property (nonatomic, assign) CFAbsoluteTime lastAnchorMonoTime;
@property (nonatomic, assign) double lastReportedElapsed;
@property (nonatomic, assign) BOOL lastKnownPlaying;
@property (nonatomic, assign) NSInteger lastDisplayedElapsedSec;
@property (nonatomic, assign) NSInteger lastDisplayedRemainingSec;
@property (nonatomic, assign) NSInteger lastAppliedPlayState;
@property (nonatomic, assign) NSInteger lastAppliedShuffleState;
@property (nonatomic, assign) NSInteger lastAppliedRepeatState;
@property (nonatomic, assign) CFAbsoluteTime seekLockUntil;
@property (nonatomic, assign) double seekLockTarget;
@property (nonatomic, assign) CFAbsoluteTime seekLockStartTime;
- (void)startTracking;
- (void)stopTracking;
- (void)refreshNowPlaying;
@end

@implementation CM6NowPlayingOverlayView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor blackColor];
        self.clipsToBounds = YES;
        self.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);

        self.artworkView = [[UIImageView alloc] initWithFrame:CGRectZero];
        self.artworkView.contentMode = UIViewContentModeScaleAspectFill;
        self.artworkView.clipsToBounds = YES;
        self.artworkView.userInteractionEnabled = YES;
        self.artworkView.image = CM6LargePlaceholderArtworkImage();
        [self addSubview:self.artworkView];

        UITapGestureRecognizer *artTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onArtworkTapped)];
        [self.artworkView addGestureRecognizer:artTap];

        self.lyricsView = [[CM6LyricsView alloc] initWithFrame:CGRectZero];
        self.lyricsView.delegate = self;
        self.lyricsView.alpha = 0.0f;
        self.lyricsView.hidden = YES;
        [self addSubview:self.lyricsView];

        self.lyricsTogglePill = [UIButton buttonWithType:UIButtonTypeCustom];
        self.lyricsTogglePill.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.46f];
        self.lyricsTogglePill.layer.cornerRadius = 10.0f;
        self.lyricsTogglePill.layer.borderWidth = 0.5f;
        self.lyricsTogglePill.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.24f].CGColor;
        [self.lyricsTogglePill setTitle:@"Lyrics" forState:UIControlStateNormal];
        [self.lyricsTogglePill setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.88f] forState:UIControlStateNormal];
        self.lyricsTogglePill.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:10.5f];
        if (!self.lyricsTogglePill.titleLabel.font) self.lyricsTogglePill.titleLabel.font = [UIFont boldSystemFontOfSize:10.5f];
        [self.lyricsTogglePill addTarget:self action:@selector(onArtworkTapped) forControlEvents:UIControlEventTouchUpInside];
        self.lyricsTogglePill.hidden = YES;
        [self addSubview:self.lyricsTogglePill];

        self.bottomDeck = [[UIView alloc] initWithFrame:CGRectZero];
        self.bottomDeck.backgroundColor = [UIColor colorWithRed:0.08f green:0.09f blue:0.10f alpha:1.0f];
        self.bottomDeck.clipsToBounds = YES;
        [self addSubview:self.bottomDeck];

        self.deckGradient = [CAGradientLayer layer];
        self.deckGradient.colors = [NSArray arrayWithObjects:
            (id)[UIColor colorWithRed:0.18f green:0.19f blue:0.21f alpha:1.0f].CGColor,
            (id)[UIColor colorWithRed:0.10f green:0.11f blue:0.13f alpha:1.0f].CGColor,
            (id)[UIColor colorWithRed:0.05f green:0.06f blue:0.07f alpha:1.0f].CGColor,
            nil];
        self.deckGradient.locations = [NSArray arrayWithObjects:
            [NSNumber numberWithFloat:0.0f],
            [NSNumber numberWithFloat:0.45f],
            [NSNumber numberWithFloat:1.0f],
            nil];
        [self.bottomDeck.layer insertSublayer:self.deckGradient atIndex:0];

        self.deckTopHighlight = [[UIView alloc] initWithFrame:CGRectZero];
        self.deckTopHighlight.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.22f];
        self.deckTopHighlight.userInteractionEnabled = NO;
        [self.bottomDeck addSubview:self.deckTopHighlight];

        UIFont *tFont = [UIFont fontWithName:@"HelveticaNeue-Bold" size:11.0f];
        if (!tFont) tFont = [UIFont boldSystemFontOfSize:11.0f];

        self.elapsedLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.elapsedLabel.backgroundColor = [UIColor clearColor];
        self.elapsedLabel.textColor = [UIColor colorWithWhite:0.86f alpha:1.0f];
        self.elapsedLabel.font = tFont;
        self.elapsedLabel.textAlignment = NSTextAlignmentLeft;
        self.elapsedLabel.text = @"0:00";
        [self.bottomDeck addSubview:self.elapsedLabel];

        self.remainingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.remainingLabel.backgroundColor = [UIColor clearColor];
        self.remainingLabel.textColor = [UIColor colorWithWhite:0.86f alpha:1.0f];
        self.remainingLabel.font = tFont;
        self.remainingLabel.textAlignment = NSTextAlignmentRight;
        self.remainingLabel.text = @"-0:00";
        [self.bottomDeck addSubview:self.remainingLabel];

        __weak CM6NowPlayingOverlayView *weakSelf = self;
        self.scrubber = [[CM6ClassicScrubber alloc] initWithFrame:CGRectZero];
        [self.scrubber addTarget:self action:@selector(onScrubberChanged:) forControlEvents:UIControlEventValueChanged];
        self.scrubber.onValueCommitted = ^(float val) {
            CM6NowPlayingOverlayView *ss = weakSelf;
            if (ss) [ss commitSeekFraction:val];
        };
        [self.bottomDeck addSubview:self.scrubber];

        self.repeatButton = [self makeButtonWithImage:CM6RepeatIconImage(MPMusicRepeatModeNone) action:@selector(onRepeatTapped:)];
        [self.bottomDeck addSubview:self.repeatButton];

        self.prevButton = [self makeButtonWithImage:CM6PrevIconImage() action:@selector(onPrevTapped:)];
        [self.bottomDeck addSubview:self.prevButton];

        self.playPauseButton = [self makeButtonWithImage:CM6PlayIconImage() action:@selector(onPlayPauseTapped:)];
        [self.bottomDeck addSubview:self.playPauseButton];

        self.nextButton = [self makeButtonWithImage:CM6NextIconImage() action:@selector(onNextTapped:)];
        [self.bottomDeck addSubview:self.nextButton];

        self.shuffleButton = [self makeButtonWithImage:CM6ShuffleIconImage(NO) action:@selector(onShuffleTapped:)];
        [self.bottomDeck addSubview:self.shuffleButton];

        self.volumeView = [[MPVolumeView alloc] initWithFrame:CGRectZero];
        self.volumeView.showsVolumeSlider = YES;
        self.volumeView.showsRouteButton = YES;
        [self.bottomDeck addSubview:self.volumeView];

        self.lastDisplayedElapsedSec = -1;
        self.lastDisplayedRemainingSec = -1;
        self.lastAppliedPlayState = -1;
        self.lastAppliedShuffleState = -1;
        self.lastAppliedRepeatState = -1;

        CM6EnsurePlaybackNotificationsStarted();
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onPlayerNotification:) name:MPMusicPlayerControllerNowPlayingItemDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(onPlayerNotification:) name:MPMusicPlayerControllerPlaybackStateDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(onAppDidEnterBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [nc addObserver:self selector:@selector(onAppWillEnterForeground:) name:UIApplicationWillEnterForegroundNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopTracking];
}

- (UIButton *)makeButtonWithImage:(UIImage *)img action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = [UIColor clearColor];
    b.showsTouchWhenHighlighted = NO;
    b.adjustsImageWhenHighlighted = NO;
    [b setImage:img forState:UIControlStateNormal];
    [b addTarget:self action:@selector(onBtnDown:) forControlEvents:UIControlEventTouchDown];
    [b addTarget:self action:@selector(onBtnUp:) forControlEvents:(UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat deckH = 136.0f;
    CGFloat stageH = MAX(140.0f, h - deckH);

    self.artworkView.frame = CGRectMake(0.0f, 0.0f, w, stageH);
    self.lyricsView.frame = CGRectMake(0.0f, 0.0f, w, stageH);
    self.lyricsTogglePill.frame = CGRectMake(8.0f, stageH - 26.0f, 48.0f, 20.0f);

    self.bottomDeck.frame = CGRectMake(0.0f, stageH, w, deckH);
    self.deckGradient.frame = self.bottomDeck.bounds;
    self.deckTopHighlight.frame = CGRectMake(0.0f, 0.0f, w, 0.5f);

    CGFloat scrubY = 7.0f;
    self.elapsedLabel.frame = CGRectMake(12.0f, scrubY + 6.0f, 36.0f, 14.0f);
    self.remainingLabel.frame = CGRectMake(w - 12.0f - 40.0f, scrubY + 6.0f, 40.0f, 14.0f);
    self.scrubber.frame = CGRectMake(50.0f, scrubY, MAX(80.0f, w - 104.0f), 26.0f);

    CGFloat ctrlY = 39.0f;
    CGFloat ctrlH = 44.0f;
    CGFloat midX = w * 0.5f;
    self.repeatButton.frame    = CGRectMake(10.0f,                ctrlY, 38.0f, ctrlH);
    self.prevButton.frame      = CGRectMake(midX - 56.0f - 24.0f, ctrlY, 48.0f, ctrlH);
    self.playPauseButton.frame = CGRectMake(midX - 24.0f,         ctrlY, 48.0f, ctrlH);
    self.nextButton.frame      = CGRectMake(midX + 56.0f - 24.0f, ctrlY, 48.0f, ctrlH);
    self.shuffleButton.frame   = CGRectMake(w - 10.0f - 38.0f,    ctrlY, 38.0f, ctrlH);

    self.volumeView.frame = CGRectMake(20.0f, 94.0f, w - 40.0f, 30.0f);
}

- (void)startTracking {
    [self refreshNowPlaying];
    if (!self.progressTimer) {
        self.progressTimer = [NSTimer timerWithTimeInterval:0.20
                                                     target:self
                                                   selector:@selector(onTick)
                                                   userInfo:nil
                                                    repeats:YES];
        [[NSRunLoop mainRunLoop] addTimer:self.progressTimer forMode:NSRunLoopCommonModes];
    }
}

- (void)stopTracking {
    [self.progressTimer invalidate];
    self.progressTimer = nil;
}

- (void)onAppDidEnterBackground:(NSNotification *)note {
    [self stopTracking];
}

- (void)onAppWillEnterForeground:(NSNotification *)note {
    if (!self.hidden && self.window) {
        self.hasTimeAnchor = NO;
        self.seekLockUntil = 0.0;
        [self startTracking];
    }
}

- (void)onPlayerNotification:(NSNotification *)note {
    if (!self.hidden && self.window) {
        [self refreshNowPlaying];
    }
}

- (void)onTick {
    if (self.hidden || !self.window) return;
    [self refreshNowPlaying];
}

- (void)setLyricsVisible:(BOOL)visible animated:(BOOL)animated {
    self.showingLyrics = visible;
    if (visible) {
        self.lyricsView.hidden = NO;
        [self.lyricsTogglePill setTitleColor:[UIColor colorWithRed:0.35f green:0.76f blue:1.0f alpha:1.0f] forState:UIControlStateNormal];
    } else {
        [self.lyricsTogglePill setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.86f] forState:UIControlStateNormal];
    }
    if (!animated) {
        self.lyricsView.alpha = visible ? 1.0f : 0.0f;
        self.lyricsView.hidden = !visible;
        return;
    }
    CM6FluidAnimate(0.24, ^{
        self.lyricsView.alpha = visible ? 1.0f : 0.0f;
    }, ^(BOOL finished) {
        if (!self.showingLyrics) self.lyricsView.hidden = YES;
    });
}

- (void)onArtworkTapped {
    if (![self.lyricsView hasLyrics]) return;
    BOOL nextVis = !self.showingLyrics;
    self.userExplicitlyHidLyrics = !nextVis;
    [self setLyricsVisible:nextVis animated:YES];
}

- (void)refreshNowPlaying {
    MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
    MPMediaItem *item = ipod ? ipod.nowPlayingItem : nil;
    if (!item) return;

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    BOOL isPlaying = (ipod.playbackState == MPMusicPlaybackStatePlaying);

    id pidObj = [item valueForProperty:MPMediaItemPropertyPersistentID];
    NSString *trackKey = pidObj ? [NSString stringWithFormat:@"%@", pidObj] : [NSString stringWithFormat:@"%p", item];

    if (![trackKey isEqualToString:self.lastTrackKey]) {
        self.lastTrackKey = trackKey;
        self.hasTimeAnchor = NO;
        self.seekLockUntil = 0.0;
        self.lastDisplayedElapsedSec = -1;
        self.lastDisplayedRemainingSec = -1;

        NSString *title = nil;
        NSString *artist = nil;
        double duration = 0.0;
        id tObj = [item valueForProperty:MPMediaItemPropertyTitle];
        if ([tObj isKindOfClass:[NSString class]]) title = (NSString *)tObj;
        id aObj = [item valueForProperty:MPMediaItemPropertyArtist];
        if ([aObj isKindOfClass:[NSString class]]) artist = (NSString *)aObj;
        id dObj = [item valueForProperty:MPMediaItemPropertyPlaybackDuration];
        if ([dObj isKindOfClass:[NSNumber class]]) duration = [(NSNumber *)dObj doubleValue];
        if (!isfinite(duration) || duration < 0.0) duration = 0.0;
        self.trackDuration = duration;

        // Decode large album artwork asynchronously so track switching is 0ms on main thread
        __weak CM6NowPlayingOverlayView *weakSelf = self;
        NSString *expectedKey = [trackKey copy];
        [[CM6MediaCache sharedCache] loadLargeArtForSong:item completion:^(UIImage *img) {
            CM6NowPlayingOverlayView *ss = weakSelf;
            if (ss && [expectedKey isEqualToString:ss.lastTrackKey] && img) {
                ss.artworkView.image = img;
            }
        }];

        NSString *lyricsText = nil;
        @try {
            id lObj = [item valueForProperty:MPMediaItemPropertyLyrics];
            if ([lObj isKindOfClass:[NSString class]]) lyricsText = (NSString *)lObj;
        } @catch (NSException *e) {
        }

        [self.lyricsView loadLyrics:lyricsText duration:duration trackKey:trackKey title:title artist:artist];
        BOOL hasLyr = [self.lyricsView hasLyrics];
        self.lyricsTogglePill.hidden = !hasLyr;
        [self setLyricsVisible:(hasLyr && !self.userExplicitlyHidLyrics) animated:NO];
    }

    double duration = self.trackDuration;

    if (self.hasTimeAnchor) {
        if (self.lastKnownPlaying && !isPlaying) {
            self.lastAnchorElapsed = self.lastAnchorElapsed + MAX(0.0, now - self.lastAnchorMonoTime);
            self.lastAnchorMonoTime = now;
        } else if (!self.lastKnownPlaying && isPlaying) {
            self.lastAnchorMonoTime = now;
        }
    }

    NSTimeInterval rawCur = ipod.currentPlaybackTime;
    BOOL rawValid = (isfinite(rawCur) && rawCur >= 0.0);
    double elapsed = 0.0;

    if (now < self.seekLockUntil) {
        double expected = self.seekLockTarget + (isPlaying ? MAX(0.0, now - self.seekLockStartTime) : 0.0);
        if (rawValid && (now - self.seekLockStartTime) >= 0.25 && fabs(rawCur - expected) <= 1.0) {
            self.seekLockUntil = 0.0;
            elapsed = rawCur;
            self.lastReportedElapsed = rawCur;
            self.lastAnchorElapsed = rawCur;
            self.lastAnchorMonoTime = now;
            self.hasTimeAnchor = YES;
        } else {
            elapsed = expected;
        }
    } else if (rawValid) {
        if (!self.hasTimeAnchor || fabs(rawCur - self.lastReportedElapsed) > 0.04) {
            self.lastReportedElapsed = rawCur;
            self.lastAnchorElapsed = rawCur;
            self.lastAnchorMonoTime = now;
            self.hasTimeAnchor = YES;
            elapsed = rawCur;
        } else if (isPlaying) {
            elapsed = self.lastAnchorElapsed + MAX(0.0, now - self.lastAnchorMonoTime);
        } else {
            elapsed = rawCur;
            self.lastAnchorElapsed = rawCur;
            self.lastAnchorMonoTime = now;
        }
    } else if (self.hasTimeAnchor) {
        elapsed = isPlaying ? (self.lastAnchorElapsed + MAX(0.0, now - self.lastAnchorMonoTime)) : self.lastAnchorElapsed;
    }

    if (duration > 0.0 && elapsed > duration) elapsed = duration;
    if (elapsed < 0.0 || !isfinite(elapsed)) elapsed = 0.0;
    self.lastKnownPlaying = isPlaying;

    if (!self.scrubber.isDragging) {
        float frac = (duration > 0.5) ? (float)(elapsed / duration) : 0.0f;
        [self.scrubber setValue:frac animated:NO];
        NSInteger eSec = (NSInteger)floor(elapsed + 0.5);
        NSInteger rSec = (NSInteger)floor(MAX(0.0, duration - elapsed) + 0.5);
        if (eSec != self.lastDisplayedElapsedSec) {
            self.lastDisplayedElapsedSec = eSec;
            self.elapsedLabel.text = CM6FormatTime((double)eSec, NO);
        }
        if (rSec != self.lastDisplayedRemainingSec) {
            self.lastDisplayedRemainingSec = rSec;
            self.remainingLabel.text = CM6FormatTime((double)rSec, YES);
        }
    }

    NSInteger playState = isPlaying ? 1 : 0;
    if (playState != self.lastAppliedPlayState) {
        self.lastAppliedPlayState = playState;
        [self.playPauseButton setImage:(isPlaying ? CM6PauseIconImage() : CM6PlayIconImage()) forState:UIControlStateNormal];
    }

    MPMusicShuffleMode sm = ipod.shuffleMode;
    NSInteger shufState = (sm == MPMusicShuffleModeSongs || sm == MPMusicShuffleModeAlbums) ? 1 : 0;
    if (shufState != self.lastAppliedShuffleState) {
        self.lastAppliedShuffleState = shufState;
        [self.shuffleButton setImage:CM6ShuffleIconImage(shufState == 1) forState:UIControlStateNormal];
    }

    MPMusicRepeatMode rm = ipod.repeatMode;
    if ((NSInteger)rm != self.lastAppliedRepeatState) {
        self.lastAppliedRepeatState = (NSInteger)rm;
        [self.repeatButton setImage:CM6RepeatIconImage(rm) forState:UIControlStateNormal];
    }

    if (self.showingLyrics && [self.lyricsView hasLyrics]) {
        [self.lyricsView updatePlaybackElapsed:elapsed animated:YES];
    }
}

- (void)commitSeekToSeconds:(double)target {
    if (self.trackDuration <= 0.5) return;
    double clamped = MAX(0.0, MIN(self.trackDuration - 0.25, target));
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();

    self.seekLockStartTime = now;
    self.seekLockTarget = clamped;
    self.seekLockUntil = now + 0.85;
    self.lastAnchorElapsed = clamped;
    self.lastAnchorMonoTime = now;
    self.lastReportedElapsed = clamped;
    self.hasTimeAnchor = YES;

    float frac = (float)(clamped / self.trackDuration);
    [self.scrubber setValue:frac animated:NO];
    self.lastDisplayedElapsedSec = (NSInteger)floor(clamped + 0.5);
    self.lastDisplayedRemainingSec = (NSInteger)floor(MAX(0.0, self.trackDuration - clamped) + 0.5);
    self.elapsedLabel.text = CM6FormatTime((double)self.lastDisplayedElapsedSec, NO);
    self.remainingLabel.text = CM6FormatTime((double)self.lastDisplayedRemainingSec, YES);
    if (self.showingLyrics && [self.lyricsView hasLyrics]) {
        [self.lyricsView updatePlaybackElapsed:clamped animated:YES];
    }

    MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
    if (ipod) ipod.currentPlaybackTime = clamped;
}

- (void)commitSeekFraction:(float)fraction {
    if (self.trackDuration <= 0.5) return;
    [self commitSeekToSeconds:((double)fraction * self.trackDuration)];
}

- (void)onScrubberChanged:(CM6ClassicScrubber *)slider {
    if (self.trackDuration > 0.5) {
        double target = (double)slider.value * self.trackDuration;
        self.elapsedLabel.text = CM6FormatTime(target, NO);
        self.remainingLabel.text = CM6FormatTime(MAX(0.0, self.trackDuration - target), YES);
    }
}

#pragma mark - CM6LyricsViewDelegate

- (void)lyricsViewDidRequestSeekToTime:(double)seconds {
    [self commitSeekToSeconds:seconds];
}

#pragma mark - Transport Actions

- (void)onBtnDown:(UIButton *)btn {
    [UIView animateWithDuration:0.08 animations:^{
        btn.transform = CGAffineTransformMakeScale(0.86f, 0.86f);
    }];
}

- (void)onBtnUp:(UIButton *)btn {
    CM6FluidAnimate(0.20, ^{
        btn.transform = CGAffineTransformIdentity;
    }, nil);
}

- (void)onPrevTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    self.seekLockUntil = 0.0;
    self.hasTimeAnchor = NO;
    [[MPMusicPlayerController iPodMusicPlayer] skipToPreviousItem];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.14 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
    });
}

- (void)onPlayPauseTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    self.seekLockUntil = 0.0;
    MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
    if (ipod.playbackState == MPMusicPlaybackStatePlaying) {
        [ipod pause];
    } else {
        [ipod play];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
    });
}

- (void)onNextTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    self.seekLockUntil = 0.0;
    self.hasTimeAnchor = NO;
    [[MPMusicPlayerController iPodMusicPlayer] skipToNextItem];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.14 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
    });
}

- (void)onShuffleTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
    MPMusicShuffleMode cur = ipod.shuffleMode;
    BOOL isOn = (cur == MPMusicShuffleModeSongs || cur == MPMusicShuffleModeAlbums);
    ipod.shuffleMode = isOn ? MPMusicShuffleModeOff : MPMusicShuffleModeSongs;
    self.lastAppliedShuffleState = isOn ? 0 : 1;
    [self.shuffleButton setImage:CM6ShuffleIconImage(!isOn) forState:UIControlStateNormal];
}

- (void)onRepeatTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    MPMusicPlayerController *ipod = [MPMusicPlayerController iPodMusicPlayer];
    MPMusicRepeatMode cur = ipod.repeatMode;
    MPMusicRepeatMode next = MPMusicRepeatModeAll;
    if (cur == MPMusicRepeatModeAll) {
        next = MPMusicRepeatModeOne;
    } else if (cur == MPMusicRepeatModeOne) {
        next = MPMusicRepeatModeNone;
    }
    ipod.repeatMode = next;
    self.lastAppliedRepeatState = (NSInteger)next;
    [self.repeatButton setImage:CM6RepeatIconImage(next) forState:UIControlStateNormal];
}

@end

// ============================================================================
// Zero-Exception, Zero-Loop Cell Enhancement (Songs Thumbnails + Playlists)
// ============================================================================
static const NSInteger kCM6ThumbTag = 61061;
static const NSInteger kCM6PlaylistSubTag = 61062;
static char kCM6CellBindKey;
static BOOL gCM6InCellLayout = NO;

static id CM6SafeObjectIvar(id obj, const char *ivarName) {
    if (!obj || !ivarName) return nil;
    Ivar iv = class_getInstanceVariable([obj class], ivarName);
    if (iv == NULL) return nil;
    const char *enc = ivar_getTypeEncoding(iv);
    if (!enc || enc[0] != '@') return nil;
    return object_getIvar(obj, iv);
}

static id CM6GetConfiguration(id obj) {
    if (!obj) return nil;
    if ([obj respondsToSelector:@selector(configuration)]) {
        @try {
            return [obj configuration];
        } @catch (NSException *e) {
        }
    }
    return CM6SafeObjectIvar(obj, "_configuration");
}

static id CM6GetEntityFromConfig(id cfg) {
    if (!cfg) return nil;
    if ([cfg respondsToSelector:@selector(entity)]) {
        @try {
            id e = [cfg entity];
            if (e) return e;
        } @catch (NSException *e) {
        }
    }
    id iv = CM6SafeObjectIvar(cfg, "_entity");
    if (iv) return iv;
    iv = CM6SafeObjectIvar(cfg, "_mediaEntity");
    if (iv) return iv;
    if ([cfg respondsToSelector:@selector(mediaItem)]) {
        @try {
            id m = [cfg mediaItem];
            if (m) return m;
        } @catch (NSException *e) {
        }
    }
    iv = CM6SafeObjectIvar(cfg, "_mediaItem");
    if (iv) return iv;
    if ([cfg respondsToSelector:@selector(playlist)]) {
        @try {
            id p = [cfg playlist];
            if (p) return p;
        } @catch (NSException *e) {
        }
    }
    iv = CM6SafeObjectIvar(cfg, "_playlist");
    if (iv) return iv;
    if ([cfg respondsToSelector:@selector(representedObject)]) {
        @try {
            id r = [cfg representedObject];
            if (r) return r;
        } @catch (NSException *e) {
        }
    }
    return CM6SafeObjectIvar(cfg, "_representedObject");
}

static NSString *CM6GetTitleFromConfig(id cfg) {
    if (!cfg) return nil;
    if ([cfg respondsToSelector:@selector(title)]) {
        @try {
            id t = [cfg title];
            if ([t isKindOfClass:[NSString class]] && [(NSString *)t length] > 0) return (NSString *)t;
        } @catch (NSException *e) {
        }
    }
    if ([cfg respondsToSelector:@selector(stringForLabelAtIndex:)]) {
        @try {
            id s = [cfg stringForLabelAtIndex:0];
            if ([s isKindOfClass:[NSString class]] && [(NSString *)s length] > 0) return (NSString *)s;
        } @catch (NSException *e) {
        }
    }
    id iv = CM6SafeObjectIvar(cfg, "_title");
    if ([iv isKindOfClass:[NSString class]] && [(NSString *)iv length] > 0) return (NSString *)iv;
    return nil;
}

static id CM6FindConfigurationForCell(UITableViewCell *cell, UIView **outDrawView) {
    id cfg = CM6GetConfiguration(cell);
    UIView *drawView = nil;
    UIView *fallbackDraw = nil;

    // 1. Prefer the actual iPodUI configuration/drawing subview inside cell.contentView
    for (UIView *sub in cell.contentView.subviews) {
        if (sub.tag == kCM6ThumbTag || sub.tag == kCM6PlaylistSubTag) continue;
        id subCfg = CM6GetConfiguration(sub);
        if (subCfg) {
            if (!cfg) cfg = subCfg;
            if (!drawView) drawView = sub;
        } else {
            NSString *cls = NSStringFromClass([sub class]);
            if (cls && ([cls rangeOfString:@"Configuration" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                        [cls rangeOfString:@"CellContent" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
                if (!drawView) drawView = sub;
            } else if (!fallbackDraw && sub.frame.size.width > 100.0f && ![sub isKindOfClass:[UIControl class]]) {
                fallbackDraw = sub;
            }
        }
    }
    // 2. Also check direct cell subviews (some iOS 6 IUTableCell builds host configurationView on cell directly)
    if (!cfg || !drawView) {
        for (UIView *sub in cell.subviews) {
            if (sub == cell.contentView || sub.tag == kCM6ThumbTag || sub.tag == kCM6PlaylistSubTag) continue;
            id subCfg = CM6GetConfiguration(sub);
            NSString *cls = NSStringFromClass([sub class]);
            BOOL isCfgView = (subCfg != nil) ||
                (cls && ([cls rangeOfString:@"Configuration" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                         [cls rangeOfString:@"CellContent" options:NSCaseInsensitiveSearch].location != NSNotFound));
            if (isCfgView) {
                if (!cfg && subCfg) cfg = subCfg;
                if (!drawView) drawView = sub;
            }
        }
    }
    if (!drawView) drawView = fallbackDraw;
    if (outDrawView) *outDrawView = drawView;
    return cfg;
}

static UIImageView *CM6EnsureThumbInHost(UIView *host, CGFloat cellH, CGFloat size, CGFloat cornerRadius) {
    if (!host) return nil;
    UIImageView *iv = (UIImageView *)[host viewWithTag:kCM6ThumbTag];
    if (!iv) {
        iv = [[UIImageView alloc] initWithFrame:CGRectZero];
        iv.tag = kCM6ThumbTag;
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES;
        iv.layer.borderWidth = 0.5f;
        iv.layer.borderColor = [UIColor colorWithWhite:0.0f alpha:0.20f].CGColor;
        iv.layer.zPosition = 5.0f;
        [host addSubview:iv];
    }
    CGRect target = CGRectMake(8.0f, floorf((float)((cellH - size) * 0.5f)), size, size);
    if (!CGRectEqualToRect(iv.frame, target)) {
        iv.frame = target;
    }
    if (iv.layer.cornerRadius != cornerRadius) {
        iv.layer.cornerRadius = cornerRadius;
    }
    if (iv.hidden) iv.hidden = NO;
    return iv;
}

static UILabel *CM6EnsurePlaylistSubInHost(UIView *host, CGFloat leftX, CGFloat cellW, CGFloat cellH) {
    if (!host) return nil;
    UILabel *lbl = (UILabel *)[host viewWithTag:kCM6PlaylistSubTag];
    if (!lbl) {
        lbl = [[UILabel alloc] initWithFrame:CGRectZero];
        lbl.tag = kCM6PlaylistSubTag;
        lbl.backgroundColor = [UIColor clearColor];
        lbl.textColor = [UIColor colorWithRed:0.48f green:0.51f blue:0.55f alpha:1.0f];
        lbl.highlightedTextColor = [UIColor colorWithWhite:1.0f alpha:0.88f];
        lbl.font = [UIFont fontWithName:@"HelveticaNeue" size:12.0f];
        if (!lbl.font) lbl.font = [UIFont systemFontOfSize:12.0f];
        lbl.lineBreakMode = NSLineBreakByTruncatingTail;
        lbl.layer.zPosition = 6.0f;
        [host addSubview:lbl];
    }
    CGRect target = CGRectMake(leftX, floorf((float)(cellH * 0.5f + 2.0f)), MAX(80.0f, cellW - leftX - 22.0f), 16.0f);
    if (!CGRectEqualToRect(lbl.frame, target)) {
        lbl.frame = target;
    }
    if (lbl.hidden) lbl.hidden = NO;
    return lbl;
}

static void CM6EnhanceMediaCell(UITableViewCell *cell) {
    if (!cell || gCM6InCellLayout) return;
    NSString *cellCls = NSStringFromClass([cell class]);
    if (!cellCls) return;
    if (![cellCls hasPrefix:@"IU"] && ![cellCls hasPrefix:@"MP"]) return;

    UIView *drawView = nil;
    id cfg = CM6FindConfigurationForCell(cell, &drawView);
    if (!cfg) return;

    NSString *cfgCls = NSStringFromClass([cfg class]);
    if (!cfgCls) return;

    // Skip rows that already have artwork or belong to Artists/Albums/Genres/More/Shuffle
    if ([cfgCls rangeOfString:@"Artist" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [cfgCls rangeOfString:@"Genre" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [cfgCls rangeOfString:@"Composer" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [cfgCls rangeOfString:@"Shuffle" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [cfgCls rangeOfString:@"Podcast" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [cfgCls rangeOfString:@"Video" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [cfgCls rangeOfString:@"More" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return;
    }
    if ([cfgCls rangeOfString:@"Album" options:NSCaseInsensitiveSearch].location != NSNotFound &&
        [cfgCls rangeOfString:@"Track" options:NSCaseInsensitiveSearch].location == NSNotFound &&
        [cfgCls rangeOfString:@"Song" options:NSCaseInsensitiveSearch].location == NSNotFound) {
        return;
    }

    id entity = CM6GetEntityFromConfig(cfg);
    NSString *cfgTitle = CM6GetTitleFromConfig(cfg);
    if (cfgTitle.length == 0 && cell.textLabel.text.length > 0) cfgTitle = cell.textLabel.text;

    UIView *host = (drawView && drawView.superview) ? drawView.superview : cell.contentView;
    CGFloat contentW = host.bounds.size.width;
    CGFloat contentH = host.bounds.size.height;
    if (contentW < 100.0f) contentW = cell.bounds.size.width;
    if (contentH < 20.0f) contentH = cell.bounds.size.height;

    gCM6InCellLayout = YES;

    // ---- CASE A: "Add Playlist..." row ("Thêm DS bài hát...") ----
    BOOL isAddPlaylistRow = ([cfgCls rangeOfString:@"AddPlaylist" options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                            (!entity && cfgTitle.length > 0 &&
                             ([cfgTitle rangeOfString:@"Th\u00eam DS" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                              [cfgTitle rangeOfString:@"Add Playlist" options:NSCaseInsensitiveSearch].location != NSNotFound));
    if (isAddPlaylistRow) {
        UIImageView *iv = CM6EnsureThumbInHost(host, contentH, 40.0f, 6.0f);
        if (iv.image != CM6AddPlaylistIconImage()) iv.image = CM6AddPlaylistIconImage();
        UILabel *sub = (UILabel *)[host viewWithTag:kCM6PlaylistSubTag];
        if (sub) sub.hidden = YES;
        if (drawView) {
            CGRect nf = CGRectMake(50.0f, 0.0f, MAX(80.0f, contentW - 50.0f), contentH);
            if (fabsf((float)(drawView.frame.origin.x - nf.origin.x)) > 0.5f ||
                fabsf((float)(drawView.frame.size.width - nf.size.width)) > 0.5f) {
                drawView.frame = nf;
                [drawView setNeedsDisplay];
            }
        }
        gCM6InCellLayout = NO;
        return;
    }

    // ---- CASE B: Playlist row ("DS bài hát") ----
    BOOL isPlaylistCfg = ([cfgCls rangeOfString:@"Playlist" options:NSCaseInsensitiveSearch].location != NSNotFound &&
                          [cfgCls rangeOfString:@"Track" options:NSCaseInsensitiveSearch].location == NSNotFound);
    MPMediaPlaylist *playlist = [entity isKindOfClass:[MPMediaPlaylist class]] ? (MPMediaPlaylist *)entity : nil;
    if (!playlist && isPlaylistCfg && cfgTitle.length > 0) {
        playlist = [[CM6MediaCache sharedCache] playlistForName:cfgTitle];
    }

    if (playlist) {
        CGFloat plThumbSz = (contentH >= 50.0f) ? 42.0f : 36.0f;
        CGFloat plShiftX = plThumbSz + 10.0f;
        UIImageView *iv = CM6EnsureThumbInHost(host, contentH, plThumbSz, 6.0f);
        UILabel *subLbl = CM6EnsurePlaylistSubInHost(host, plShiftX + 8.0f, contentW, contentH);
        if (drawView) {
            CGRect nf = CGRectMake(plShiftX, -8.0f, MAX(80.0f, contentW - plShiftX), contentH);
            if (fabsf((float)(drawView.frame.origin.x - nf.origin.x)) > 0.5f ||
                fabsf((float)(drawView.frame.origin.y - nf.origin.y)) > 0.5f ||
                fabsf((float)(drawView.frame.size.width - nf.size.width)) > 0.5f) {
                drawView.frame = nf;
                [drawView setNeedsDisplay];
            }
        }

        id pidObj = [playlist valueForProperty:MPMediaPlaylistPropertyPersistentID];
        NSString *bindKey = [NSString stringWithFormat:@"pl_%@", pidObj ? pidObj : [NSString stringWithFormat:@"%p", playlist]];
        NSString *prevKey = objc_getAssociatedObject(cell, &kCM6CellBindKey);
        if (![bindKey isEqualToString:prevKey] || !iv.image) {
            objc_setAssociatedObject(cell, &kCM6CellBindKey, bindKey, OBJC_ASSOCIATION_COPY_NONATOMIC);
            iv.image = CM6SongPlaceholderImage();
            subLbl.text = @"";
            __weak UITableViewCell *weakCell = cell;
            __weak UIView *weakHost = host;
            [[CM6MediaCache sharedCache] loadPlaylistMeta:playlist completion:^(UIImage *mosaic, NSString *subtitle) {
                UITableViewCell *sc = weakCell;
                UIView *sh = weakHost;
                if (!sc || !sh) return;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                if (![bindKey isEqualToString:curKey]) return;
                UIImageView *curIV = (UIImageView *)[sh viewWithTag:kCM6ThumbTag];
                UILabel *curSub = (UILabel *)[sh viewWithTag:kCM6PlaylistSubTag];
                if (curIV && mosaic) curIV.image = mosaic;
                if (curSub && subtitle) curSub.text = subtitle;
            }];
        }
        gCM6InCellLayout = NO;
        return;
    }

    // ---- CASE C: Song row ("Bài hát" & Playlist song lists) ----
    MPMediaItem *song = [entity isKindOfClass:[MPMediaItem class]] ? (MPMediaItem *)entity : nil;
    if (!song && cfgTitle.length > 0 &&
        ([cfgCls rangeOfString:@"Song" options:NSCaseInsensitiveSearch].location != NSNotFound ||
         [cfgCls rangeOfString:@"Track" options:NSCaseInsensitiveSearch].location != NSNotFound ||
         [cfgCls rangeOfString:@"MediaItem" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
        song = [[CM6MediaCache sharedCache] songForTitle:cfgTitle];
    }

    if (song) {
        UIImageView *iv = CM6EnsureThumbInHost(host, contentH, 36.0f, 5.0f);
        UILabel *sub = (UILabel *)[host viewWithTag:kCM6PlaylistSubTag];
        if (sub) sub.hidden = YES;

        if (drawView) {
            CGRect nf = CGRectMake(44.0f, 0.0f, MAX(80.0f, contentW - 44.0f), contentH);
            if (fabsf((float)(drawView.frame.origin.x - nf.origin.x)) > 0.5f ||
                fabsf((float)(drawView.frame.size.width - nf.size.width)) > 0.5f) {
                drawView.frame = nf;
                [drawView setNeedsDisplay];
            }
        }

        id pidObj = [song valueForProperty:MPMediaItemPropertyPersistentID];
        NSString *bindKey = [NSString stringWithFormat:@"sg_%@", pidObj ? pidObj : [NSString stringWithFormat:@"%p", song]];
        NSString *prevKey = objc_getAssociatedObject(cell, &kCM6CellBindKey);
        if (![bindKey isEqualToString:prevKey] || !iv.image) {
            objc_setAssociatedObject(cell, &kCM6CellBindKey, bindKey, OBJC_ASSOCIATION_COPY_NONATOMIC);
            UIImage *cached = [[CM6MediaCache sharedCache] cachedArtForSong:song];
            if (cached) {
                iv.image = cached;
            } else {
                iv.image = CM6SongPlaceholderImage();
                __weak UITableViewCell *weakCell = cell;
                __weak UIView *weakHost = host;
                [[CM6MediaCache sharedCache] loadArtForSong:song completion:^(UIImage *img) {
                    UITableViewCell *sc = weakCell;
                    UIView *sh = weakHost;
                    if (!sc || !sh) return;
                    NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                    if (![bindKey isEqualToString:curKey]) return;
                    UIImageView *curIV = (UIImageView *)[sh viewWithTag:kCM6ThumbTag];
                    if (curIV && img) curIV.image = img;
                }];
            }
        }
    }

    gCM6InCellLayout = NO;
}

// ============================================================================
// Now Playing Attachment (Zero viewDidLayoutSubviews Loop!)
// ============================================================================
static char kCM6NowPlayingOverlayKey;
static __weak CM6NowPlayingOverlayView *gCM6ActiveNowPlayingOverlay = nil;

static BOOL CM6IsNowPlayingFrontController(UIViewController *vc) {
    if (!vc) return NO;
    NSString *cls = NSStringFromClass([vc class]);
    if (!cls) return NO;
    if ([cls rangeOfString:@"Back" options:NSCaseInsensitiveSearch].location != NSNotFound) return NO;
    return ([cls rangeOfString:@"NowPlayingPortrait" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [cls rangeOfString:@"IUNowPlayingViewController" options:NSCaseInsensitiveSearch].location != NSNotFound);
}

static BOOL CM6IsNowPlayingBackController(UIViewController *vc) {
    if (!vc) return NO;
    NSString *cls = NSStringFromClass([vc class]);
    if (!cls) return NO;
    return ([cls rangeOfString:@"NowPlaying" options:NSCaseInsensitiveSearch].location != NSNotFound &&
            [cls rangeOfString:@"Back" options:NSCaseInsensitiveSearch].location != NSNotFound);
}

static void CM6AttachNowPlayingOverlay(UIViewController *vc, BOOL startTimer) {
    if (!CM6IsNowPlayingFrontController(vc) || !vc.view) return;

    CM6NowPlayingOverlayView *ov = objc_getAssociatedObject(vc, &kCM6NowPlayingOverlayKey);
    if (!ov) {
        ov = [[CM6NowPlayingOverlayView alloc] initWithFrame:vc.view.bounds];
        objc_setAssociatedObject(vc, &kCM6NowPlayingOverlayKey, ov, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    if (ov.superview != vc.view) {
        [vc.view addSubview:ov];
    }

    CGFloat topInset = 0.0f;
    UINavigationBar *nb = vc.navigationController ? vc.navigationController.navigationBar : nil;
    if (nb && !nb.hidden && nb.superview) {
        CGRect nbRect = [vc.view convertRect:nb.frame fromView:nb.superview];
        CGFloat nbBottom = CGRectGetMaxY(nbRect);
        if (nbBottom > 20.0f && nbBottom < 110.0f) {
            topInset = nbBottom;
        }
    }

    CGRect vb = vc.view.bounds;
    CGRect targetFrame = CGRectMake(0.0f, topInset, vb.size.width, MAX(200.0f, vb.size.height - topInset));
    if (!CGRectEqualToRect(ov.frame, targetFrame)) {
        ov.frame = targetFrame;
    }

    ov.hidden = NO;
    if ([vc.view.subviews lastObject] != ov) {
        [vc.view bringSubviewToFront:ov];
    }
    gCM6ActiveNowPlayingOverlay = ov;
    if (startTimer) {
        [ov startTracking];
    }
}

// ============================================================================
// UIKit Hooks (Zero Layout Loops, Zero Private Link Dependencies)
// ============================================================================

%hook UIViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (CM6IsNowPlayingFrontController(self)) {
        CM6AttachNowPlayingOverlay(self, NO);
    } else if (CM6IsNowPlayingBackController(self)) {
        CM6NowPlayingOverlayView *ov = gCM6ActiveNowPlayingOverlay;
        if (ov) {
            ov.hidden = YES;
            [ov stopTracking];
        }
    }
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (CM6IsNowPlayingFrontController(self)) {
        CM6AttachNowPlayingOverlay(self, YES);
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    if (CM6IsNowPlayingFrontController(self)) {
        CM6NowPlayingOverlayView *ov = objc_getAssociatedObject(self, &kCM6NowPlayingOverlayKey);
        if (ov) [ov stopTracking];
    } else if (CM6IsNowPlayingBackController(self)) {
        CM6NowPlayingOverlayView *ov = gCM6ActiveNowPlayingOverlay;
        if (ov) {
            ov.hidden = NO;
            [ov startTracking];
        }
    }
}

%end

%hook UITableViewCell

- (void)layoutSubviews {
    %orig;
    CM6EnhanceMediaCell(self);
}

- (void)prepareForReuse {
    %orig;
    UIView *iv = [self.contentView viewWithTag:kCM6ThumbTag];
    if (!iv) iv = [self viewWithTag:kCM6ThumbTag];
    if ([iv isKindOfClass:[UIImageView class]]) {
        iv.hidden = YES;
        [(UIImageView *)iv setImage:nil];
    }
    UIView *sub = [self.contentView viewWithTag:kCM6PlaylistSubTag];
    if (!sub) sub = [self viewWithTag:kCM6PlaylistSubTag];
    if ([sub isKindOfClass:[UILabel class]]) {
        sub.hidden = YES;
        [(UILabel *)sub setText:@""];
    }
    objc_setAssociatedObject(self, &kCM6CellBindKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

%end
