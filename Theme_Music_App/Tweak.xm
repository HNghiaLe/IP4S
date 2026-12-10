// ClassicMusic6 v1.1.0 - Rock-Solid Stock-Faithful iOS 6.1.3 Music.app Enhancements
// Target: iPhone 4S (armv7, iOS 6.1.3, 320x480pt, 512MB RAM, 60fps) | com.apple.mobileipod | ARC
// Zero Obj-C literals | Zero subscripting | Zero iOS 7+ APIs | Zero iPodMusicPlayer IPC deadlocks
//
// Features (preserving 100% stock iOS 6 form & colors):
//   1. Mini Player Overview Bar: Classic brushed-metal bar docked above UITabBar so you can see
//      artwork, title, artist, thin progress line, and Play/Pause + Next right from outside.
//   2. Now Playing (Overview-first + Synced Lyrics + Moved Bottom Deck): Opens cleanly on album art
//      overview, 1-tap toggle to real-time synced Lyrics (LRC + smart auto-sync + tap-line-to-sync),
//      with chrome scrubber + Repeat/Shuffle moved down into a clean 3-row metallic bottom deck.
//   3. Song List ("Bài hát"): Async 36x36pt album art thumbnails hooked directly on IUMediaTableCell.
//   4. Playlists ("DS bài hát"): 2x2 mosaic album art, song count & duration subtitle, beveled "+" icon.

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <MediaPlayer/MediaPlayer.h>
#import <objc/runtime.h>
#import <math.h>

// ============================================================================
// Private iPodUI & MediaPlayer In-Process Selector Declarations (Zero private linking)
// ============================================================================
@interface IUMediaTableCell : UITableViewCell
@end
@interface IUTableCell : UITableViewCell
@end
@interface MPAVController : NSObject
@end

@interface NSObject (CM6InProcessPrivate)
// IUMediaTableCell / IUTableCellConfiguration
- (id)configuration;
- (id)entity;
- (id)mediaEntity;
- (id)mediaItem;
- (id)playlist;
- (id)representedObject;
- (NSString *)title;
- (NSString *)stringForLabelAtIndex:(NSUInteger)index;
// MPAVController / MPAVItem (100% in-process, zero Mach IPC deadlock!)
+ (id)sharedInstance;
- (id)player;
- (id)currentItem;
- (NSString *)mainTitle;
- (NSString *)artist;
- (NSString *)lyrics;
- (double)durationFromExternalMetadata;
- (double)playableDuration;
- (double)currentTime;
- (void)setCurrentTime:(double)time;
- (BOOL)isPlaying;
- (void)play;
- (void)pause;
- (void)togglePlayback;
- (void)changePlaybackIndexBy:(int)delta;
- (unsigned int)shuffleType;
- (void)setShuffleType:(unsigned int)type;
- (unsigned int)repeatType;
- (void)setRepeatType:(unsigned int)type;
// Navigation helpers
- (void)showNowPlayingViewController;
@end

// ============================================================================
// Localization & Time Formatting Helpers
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

// ============================================================================
// In-Process MPAVController Bridge (100% Zero Mach IPC Deadlock!)
// ============================================================================
static __weak id gCM6AVController = nil;

static void CM6CapturePlayer(id player) {
    if (!player) return;
    NSString *cls = NSStringFromClass([player class]);
    if (cls && [cls rangeOfString:@"AVController" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        gCM6AVController = player;
    }
}

static id CM6ActivePlayer(void) {
    id p = gCM6AVController;
    if (p) return p;
    Class avCls = NSClassFromString(@"MPAVController");
    if (avCls && [avCls respondsToSelector:@selector(sharedInstance)]) {
        @try {
            p = [avCls sharedInstance];
            if (p) gCM6AVController = p;
        } @catch (NSException *e) {
        }
    }
    return p;
}

static id CM6CurrentAVItem(void) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(currentItem)]) return nil;
    @try {
        return [p currentItem];
    } @catch (NSException *e) {
        return nil;
    }
}

static MPMediaItem *CM6CurrentMediaItem(void) {
    id avItem = CM6CurrentAVItem();
    if (!avItem) return nil;
    if ([avItem isKindOfClass:[MPMediaItem class]]) return (MPMediaItem *)avItem;
    if ([avItem respondsToSelector:@selector(mediaItem)]) {
        @try {
            id mi = [avItem mediaItem];
            if ([mi isKindOfClass:[MPMediaItem class]]) return (MPMediaItem *)mi;
        } @catch (NSException *e) {
        }
    }
    return nil;
}

static BOOL CM6PlayerIsPlaying(void) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(isPlaying)]) return NO;
    @try {
        return [p isPlaying];
    } @catch (NSException *e) {
        return NO;
    }
}

static double CM6PlayerCurrentTime(void) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(currentTime)]) return -1.0;
    @try {
        double t = [p currentTime];
        return isfinite(t) ? t : -1.0;
    } @catch (NSException *e) {
        return -1.0;
    }
}

static void CM6PlayerSeekToTime(double seconds) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(setCurrentTime:)]) return;
    @try {
        [p setCurrentTime:seconds];
    } @catch (NSException *e) {
    }
}

static void CM6PlayerTogglePlayPause(void) {
    id p = CM6ActivePlayer();
    if (!p) return;
    @try {
        if ([p respondsToSelector:@selector(togglePlayback)]) {
            [p togglePlayback];
        } else if (CM6PlayerIsPlaying()) {
            if ([p respondsToSelector:@selector(pause)]) [p pause];
        } else {
            if ([p respondsToSelector:@selector(play)]) [p play];
        }
    } @catch (NSException *e) {
    }
}

static void CM6PlayerSkipBy(int delta) {
    id p = CM6ActivePlayer();
    if (!p) return;
    @try {
        if (delta < 0 && CM6PlayerCurrentTime() > 3.5 && [p respondsToSelector:@selector(setCurrentTime:)]) {
            [p setCurrentTime:0.0];
            return;
        }
        if ([p respondsToSelector:@selector(changePlaybackIndexBy:)]) {
            [p changePlaybackIndexBy:delta];
        }
    } @catch (NSException *e) {
    }
}

static unsigned int CM6PlayerShuffleType(void) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(shuffleType)]) return 0;
    @try {
        return [p shuffleType];
    } @catch (NSException *e) {
        return 0;
    }
}

static void CM6PlayerSetShuffleType(unsigned int st) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(setShuffleType:)]) return;
    @try {
        [p setShuffleType:st];
    } @catch (NSException *e) {
    }
}

static unsigned int CM6PlayerRepeatType(void) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(repeatType)]) return 0;
    @try {
        return [p repeatType];
    } @catch (NSException *e) {
        return 0;
    }
}

static void CM6PlayerSetRepeatType(unsigned int rt) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(setRepeatType:)]) return;
    @try {
        [p setRepeatType:rt];
    } @catch (NSException *e) {
    }
}

static void CM6ReadCurrentTrackInfo(NSString **outKey,
                                    NSString **outTitle,
                                    NSString **outArtist,
                                    NSString **outLyrics,
                                    double *outDuration,
                                    MPMediaItem **outMediaItem) {
    id avItem = CM6CurrentAVItem();
    MPMediaItem *mi = CM6CurrentMediaItem();
    NSString *title = nil;
    NSString *artist = nil;
    NSString *lyrics = nil;
    double dur = 0.0;

    if (avItem) {
        if ([avItem respondsToSelector:@selector(mainTitle)]) {
            @try { title = [avItem mainTitle]; } @catch (NSException *e) {}
        }
        if ([avItem respondsToSelector:@selector(artist)]) {
            @try { artist = [avItem artist]; } @catch (NSException *e) {}
        }
        if ([avItem respondsToSelector:@selector(lyrics)]) {
            @try { lyrics = [avItem lyrics]; } @catch (NSException *e) {}
        }
        if ([avItem respondsToSelector:@selector(durationFromExternalMetadata)]) {
            @try { dur = [avItem durationFromExternalMetadata]; } @catch (NSException *e) {}
        }
        if ((!isfinite(dur) || dur <= 0.0) && [avItem respondsToSelector:@selector(playableDuration)]) {
            @try { dur = [avItem playableDuration]; } @catch (NSException *e) {}
        }
    }

    if (mi) {
        if (title.length == 0) {
            id tObj = [mi valueForProperty:MPMediaItemPropertyTitle];
            if ([tObj isKindOfClass:[NSString class]]) title = (NSString *)tObj;
        }
        if (artist.length == 0) {
            id aObj = [mi valueForProperty:MPMediaItemPropertyArtist];
            if ([aObj isKindOfClass:[NSString class]]) artist = (NSString *)aObj;
        }
        if (!isfinite(dur) || dur <= 0.0) {
            id dObj = [mi valueForProperty:MPMediaItemPropertyPlaybackDuration];
            if ([dObj isKindOfClass:[NSNumber class]]) dur = [(NSNumber *)dObj doubleValue];
        }
        if (lyrics.length == 0) {
            @try {
                id lObj = [mi valueForProperty:MPMediaItemPropertyLyrics];
                if ([lObj isKindOfClass:[NSString class]]) lyrics = (NSString *)lObj;
            } @catch (NSException *e) {
            }
        }
    }

    if (!isfinite(dur) || dur < 0.0) dur = 0.0;

    NSString *key = nil;
    if (mi) {
        id pidObj = [mi valueForProperty:MPMediaItemPropertyPersistentID];
        key = pidObj ? [NSString stringWithFormat:@"%@", pidObj] : [NSString stringWithFormat:@"%p", mi];
    } else if (avItem) {
        key = [NSString stringWithFormat:@"av_%p_%@", avItem, title ? title : @""];
    }

    if (outKey) *outKey = key;
    if (outTitle) *outTitle = title;
    if (outArtist) *outArtist = artist;
    if (outLyrics) *outLyrics = lyrics;
    if (outDuration) *outDuration = dur;
    if (outMediaItem) *outMediaItem = mi;
}

// ============================================================================
// Crisp Classic iOS 6 Vector Icons & Placeholders (Thread-safe dispatch_once)
// ============================================================================
static UIImage *CM6PlayIconImage(UIColor *color, CGSize sz) {
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 1.5f);

    CGFloat mx = sz.width * 0.22f;
    CGFloat my = sz.height * 0.14f;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, mx, my);
    CGPathAddLineToPoint(path, NULL, sz.width - mx * 0.85f, sz.height * 0.5f);
    CGPathAddLineToPoint(path, NULL, mx, sz.height - my);
    CGPathCloseSubpath(path);
    CGContextAddPath(ctx, path);
    CGContextDrawPath(ctx, kCGPathFillStroke);
    CGPathRelease(path);

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *CM6PauseIconImage(UIColor *color, CGSize sz) {
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    [color setFill];
    CGFloat bw = sz.width * 0.24f;
    CGFloat bh = sz.height * 0.74f;
    CGFloat my = (sz.height - bh) * 0.5f;
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(sz.width * 0.18f, my, bw, bh) cornerRadius:1.4f] fill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(sz.width * 0.58f, my, bw, bh) cornerRadius:1.4f] fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *CM6DoubleTriangleIcon(BOOL forward, UIColor *color, CGSize sz) {
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 1.3f);

    CGFloat w = sz.width;
    CGFloat h = sz.height;
    CGFloat my = h * 0.14f;
    CGFloat midY = h * 0.5f;

    if (forward) {
        CGMutablePathRef p1 = CGPathCreateMutable();
        CGPathMoveToPoint(p1, NULL, w * 0.10f, my);
        CGPathAddLineToPoint(p1, NULL, w * 0.48f, midY);
        CGPathAddLineToPoint(p1, NULL, w * 0.10f, h - my);
        CGPathCloseSubpath(p1);
        CGContextAddPath(ctx, p1);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p1);

        CGMutablePathRef p2 = CGPathCreateMutable();
        CGPathMoveToPoint(p2, NULL, w * 0.52f, my);
        CGPathAddLineToPoint(p2, NULL, w * 0.90f, midY);
        CGPathAddLineToPoint(p2, NULL, w * 0.52f, h - my);
        CGPathCloseSubpath(p2);
        CGContextAddPath(ctx, p2);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p2);
    } else {
        CGMutablePathRef p1 = CGPathCreateMutable();
        CGPathMoveToPoint(p1, NULL, w * 0.48f, my);
        CGPathAddLineToPoint(p1, NULL, w * 0.10f, midY);
        CGPathAddLineToPoint(p1, NULL, w * 0.48f, h - my);
        CGPathCloseSubpath(p1);
        CGContextAddPath(ctx, p1);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p1);

        CGMutablePathRef p2 = CGPathCreateMutable();
        CGPathMoveToPoint(p2, NULL, w * 0.90f, my);
        CGPathAddLineToPoint(p2, NULL, w * 0.52f, midY);
        CGPathAddLineToPoint(p2, NULL, w * 0.90f, h - my);
        CGPathCloseSubpath(p2);
        CGContextAddPath(ctx, p2);
        CGContextDrawPath(ctx, kCGPathFillStroke);
        CGPathRelease(p2);
    }

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *CM6DeckPlayIcon(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6PlayIconImage([UIColor colorWithWhite:0.93f alpha:1.0f], CGSizeMake(24.0f, 26.0f));
    });
    return img;
}

static UIImage *CM6DeckPauseIcon(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6PauseIconImage([UIColor colorWithWhite:0.93f alpha:1.0f], CGSizeMake(24.0f, 26.0f));
    });
    return img;
}

static UIImage *CM6DeckPrevIcon(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6DoubleTriangleIcon(NO, [UIColor colorWithWhite:0.90f alpha:1.0f], CGSizeMake(28.0f, 18.0f));
    });
    return img;
}

static UIImage *CM6DeckNextIcon(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6DoubleTriangleIcon(YES, [UIColor colorWithWhite:0.90f alpha:1.0f], CGSizeMake(28.0f, 18.0f));
    });
    return img;
}

static UIImage *CM6MiniPlayIcon(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6PlayIconImage([UIColor colorWithWhite:0.20f alpha:1.0f], CGSizeMake(17.0f, 18.0f));
    });
    return img;
}

static UIImage *CM6MiniPauseIcon(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6PauseIconImage([UIColor colorWithWhite:0.20f alpha:1.0f], CGSizeMake(17.0f, 18.0f));
    });
    return img;
}

static UIImage *CM6MiniNextIcon(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6DoubleTriangleIcon(YES, [UIColor colorWithWhite:0.24f alpha:1.0f], CGSizeMake(20.0f, 14.0f));
    });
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

static UIImage *CM6RepeatIconImage(unsigned int repeatType) {
    // MPAVController repeatType: 0 = Off, 1 = One, 2 = All
    static UIImage *imgOff = nil;
    static UIImage *imgAll = nil;
    static UIImage *imgOne = nil;
    BOOL isOne = (repeatType == 1);
    BOOL isOn = (repeatType == 1 || repeatType == 2);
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
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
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
    });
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

// ============================================================================
// Single-Queue, Zero-Library-Scan Media Artwork Cache (60fps, Low RAM)
// ============================================================================
@interface CM6MediaCache : NSObject
@property (nonatomic, strong) NSCache *songArtCache;
@property (nonatomic, strong) NSCache *playlistMosaicCache;
@property (nonatomic, strong) NSCache *playlistSubtitleCache;
@property (nonatomic, strong) dispatch_queue_t mediaQueue;
+ (CM6MediaCache *)sharedCache;
- (UIImage *)cachedArtForSong:(MPMediaItem *)item;
- (void)loadArtForSong:(MPMediaItem *)item shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *img))completion;
- (void)loadLargeArtForSong:(MPMediaItem *)item completion:(void (^)(UIImage *img))completion;
- (void)loadPlaylistMeta:(MPMediaPlaylist *)playlist shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *mosaic, NSString *subtitle))completion;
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
        self.songArtCache.countLimit = 90;
        self.playlistMosaicCache = [[NSCache alloc] init];
        self.playlistMosaicCache.countLimit = 40;
        self.playlistSubtitleCache = [[NSCache alloc] init];
        self.playlistSubtitleCache.countLimit = 60;

        dispatch_queue_t q = dispatch_queue_create("com.solidglass.classicmusic6.media", DISPATCH_QUEUE_SERIAL);
        dispatch_set_target_queue(q, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0));
        self.mediaQueue = q;

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onLibraryChanged:) name:MPMediaLibraryDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(onMemoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)onLibraryChanged:(NSNotification *)note {
    [self.playlistMosaicCache removeAllObjects];
    [self.playlistSubtitleCache removeAllObjects];
}

- (void)onMemoryWarning:(NSNotification *)note {
    [self.songArtCache removeAllObjects];
    [self.playlistMosaicCache removeAllObjects];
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

- (void)loadArtForSong:(MPMediaItem *)item shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *img))completion {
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

    dispatch_async(self.mediaQueue, ^{
        @autoreleasepool {
            if (shouldDecode && !shouldDecode()) return;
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
    if (!completion) return;
    if (!item) {
        completion(CM6LargePlaceholderArtworkImage());
        return;
    }
    dispatch_async(self.mediaQueue, ^{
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

- (void)loadPlaylistMeta:(MPMediaPlaylist *)playlist shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *mosaic, NSString *subtitle))completion {
    if (!playlist || !completion) return;
    id key = [playlist valueForProperty:MPMediaPlaylistPropertyPersistentID];
    if (!key) key = [NSString stringWithFormat:@"%p", playlist];

    UIImage *cachedImg = [self.playlistMosaicCache objectForKey:key];
    NSString *cachedSub = [self.playlistSubtitleCache objectForKey:key];
    if (cachedImg && cachedSub) {
        completion(cachedImg, cachedSub);
        return;
    }

    dispatch_async(self.mediaQueue, ^{
        @autoreleasepool {
            if (shouldDecode && !shouldDecode()) return;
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
            // Fast bounded scan: never run hundreds of SQLite queries on huge playlists
            NSUInteger durLimit = (cnt <= 60) ? cnt : 40;
            NSUInteger artLimit = (cnt <= 30) ? cnt : 30;
            double sampleDur = 0.0;
            NSUInteger sampleCount = 0;
            NSMutableArray *pickedArt = [NSMutableArray arrayWithCapacity:4];
            NSMutableSet *seenAlbums = [NSMutableSet set];

            for (NSUInteger i = 0; i < cnt; i++) {
                if (i >= durLimit && (i >= artLimit || pickedArt.count >= 4)) break;
                MPMediaItem *it = [items objectAtIndex:i];
                if (i < durLimit) {
                    id dObj = [it valueForProperty:MPMediaItemPropertyPlaybackDuration];
                    if ([dObj isKindOfClass:[NSNumber class]]) {
                        double d = [(NSNumber *)dObj doubleValue];
                        if (isfinite(d) && d > 0.0) {
                            sampleDur += d;
                            sampleCount++;
                        }
                    }
                }
                if (i < artLimit && pickedArt.count < 4) {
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

            double totalDur = (cnt <= durLimit) ? sampleDur : (sampleCount > 0 ? (sampleDur / (double)sampleCount) * (double)cnt : 0.0);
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
// Real-Time Synced Lyrics Engine (Async Parse + LRC + Smart Weighted Auto-Sync)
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
    NSString *keyCopy = [trackKey copy];
    dispatch_async([CM6MediaCache sharedCache].mediaQueue, ^{
        @autoreleasepool {
            NSDictionary *cur = [NSDictionary dictionaryWithContentsOfFile:kCM6LyricSyncPrefsPath];
            NSMutableDictionary *d = cur ? [cur mutableCopy] : [NSMutableDictionary dictionary];
            [d setObject:[NSNumber numberWithDouble:offset] forKey:keyCopy];
            [d writeToFile:kCM6LyricSyncPrefsPath atomically:YES];
        }
    });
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

    // 2. Plain lyrics -> Smart weighted karaoke timing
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
- (void)lyricsViewDidFinishLoading:(BOOL)hasLyrics;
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
- (void)loadLyricsAsync:(NSString *)rawLyrics duration:(double)duration trackKey:(NSString *)trackKey title:(NSString *)title artist:(NSString *)artist;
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
        self.dimBackdrop.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.56f];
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
    b.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.46f];
    b.layer.cornerRadius = 10.0f;
    b.layer.borderWidth = 0.5f;
    b.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.24f].CGColor;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.84f] forState:UIControlStateNormal];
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

- (void)loadLyricsAsync:(NSString *)rawLyrics duration:(double)duration trackKey:(NSString *)trackKey title:(NSString *)title artist:(NSString *)artist {
    self.trackKey = trackKey;
    self.activeIndex = -1;
    self.userScrollHoldUntil = 0.0;
    self.cachedHeightWidth = 0.0f;
    self.lines = nil;
    self.nudgeEarlierBtn.hidden = YES;
    self.nudgeLaterBtn.hidden = YES;
    [self.tableView reloadData];

    NSString *keyCopy = [trackKey copy];
    NSString *rawCopy = [rawLyrics copy];
    NSString *titleCopy = [title copy];
    NSString *artistCopy = [artist copy];
    __weak CM6LyricsView *weakSelf = self;

    dispatch_async([CM6MediaCache sharedCache].mediaQueue, ^{
        @autoreleasepool {
            NSString *source = CM6TryLoadExternalLRC(titleCopy, artistCopy);
            if (source.length == 0) source = rawCopy;
            BOOL exact = NO;
            NSArray *parsed = CM6ParseLyrics(source, duration, &exact);
            double savedOffset = CM6SavedSyncOffsetForTrackKey(keyCopy);

            dispatch_async(dispatch_get_main_queue(), ^{
                CM6LyricsView *ss = weakSelf;
                if (!ss || ![keyCopy isEqualToString:ss.trackKey]) return;
                ss.lines = parsed;
                ss.isExactLRC = exact;
                ss.userSyncOffset = savedOffset;
                BOOL has = (parsed && parsed.count > 0);
                ss.nudgeEarlierBtn.hidden = !has;
                ss.nudgeLaterBtn.hidden = !has;
                [ss.tableView reloadData];
                if (has) {
                    [ss.tableView setContentOffset:CGPointMake(0.0f, -ss.tableView.contentInset.top) animated:NO];
                }
                if (ss.delegate) {
                    [ss.delegate lyricsViewDidFinishLoading:has];
                }
            });
        }
    });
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
// Classic iOS 6 Mini Player Overview Bar (Docked Above UITabBar Outside)
// ============================================================================
static const CGFloat kCM6MiniBarHeight = 48.0f;
static __weak UIView *gCM6ActiveNowPlayingView = nil;

@interface CM6MiniPlayerBar : UIView
@property (nonatomic, weak) UITabBarController *ownerTabBarController;
@property (nonatomic, strong) CAGradientLayer *bgGradient;
@property (nonatomic, strong) UIView *topBorder;
@property (nonatomic, strong) UIView *progressFill;
@property (nonatomic, strong) UIImageView *artView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UIButton *playPauseBtn;
@property (nonatomic, strong) UIButton *nextBtn;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, copy) NSString *lastTrackKey;
@property (nonatomic, assign) double trackDuration;
@property (nonatomic, assign) NSInteger lastPlayState;
- (void)refreshState;
- (void)startPolling;
- (void)stopPolling;
@end

static void CM6AdjustTableInsetsInView(UIView *root, CGFloat extraBottom) {
    if (!root) return;
    if ([root isKindOfClass:[UITableView class]]) {
        UITableView *tv = (UITableView *)root;
        UIEdgeInsets ci = tv.contentInset;
        if (fabsf((float)(ci.bottom - extraBottom)) > 1.0f && ci.bottom < 120.0f) {
            ci.bottom = extraBottom;
            tv.contentInset = ci;
            UIEdgeInsets si = tv.scrollIndicatorInsets;
            si.bottom = extraBottom;
            tv.scrollIndicatorInsets = si;
        }
        return;
    }
    for (UIView *sub in root.subviews) {
        CM6AdjustTableInsetsInView(sub, extraBottom);
    }
}

static BOOL CM6TriggerNowPlayingInTabController(UITabBarController *tbc) {
    if (!tbc) return NO;
    if ([tbc respondsToSelector:@selector(showNowPlayingViewController)]) {
        @try {
            [tbc showNowPlayingViewController];
            return YES;
        } @catch (NSException *e) {
        }
    }
    UIViewController *sel = tbc.selectedViewController;
    UINavigationController *nav = [sel isKindOfClass:[UINavigationController class]]
        ? (UINavigationController *)sel
        : sel.navigationController;
    UIViewController *topVC = nav ? nav.topViewController : sel;
    UIBarButtonItem *rightItem = topVC ? topVC.navigationItem.rightBarButtonItem : nil;
    if (rightItem && rightItem.target && rightItem.action) {
        if ([[UIApplication sharedApplication] sendAction:rightItem.action to:rightItem.target from:rightItem forEvent:nil]) {
            return YES;
        }
    }
    if (rightItem && rightItem.customView && [rightItem.customView isKindOfClass:[UIControl class]]) {
        [(UIControl *)rightItem.customView sendActionsForControlEvents:UIControlEventTouchUpInside];
        return YES;
    }
    return NO;
}

@implementation CM6MiniPlayerBar

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.clipsToBounds = YES;
        self.lastPlayState = -1;
        self.layer.zPosition = 30.0f;

        self.bgGradient = [CAGradientLayer layer];
        self.bgGradient.colors = [NSArray arrayWithObjects:
            (id)[UIColor colorWithRed:0.95f green:0.96f blue:0.97f alpha:0.98f].CGColor,
            (id)[UIColor colorWithRed:0.86f green:0.88f blue:0.90f alpha:0.98f].CGColor,
            nil];
        [self.layer insertSublayer:self.bgGradient atIndex:0];

        self.topBorder = [[UIView alloc] initWithFrame:CGRectZero];
        self.topBorder.backgroundColor = [UIColor colorWithWhite:0.68f alpha:1.0f];
        self.topBorder.userInteractionEnabled = NO;
        [self addSubview:self.topBorder];

        self.progressFill = [[UIView alloc] initWithFrame:CGRectZero];
        self.progressFill.backgroundColor = [UIColor colorWithRed:0.18f green:0.50f blue:0.92f alpha:0.95f];
        self.progressFill.userInteractionEnabled = NO;
        [self addSubview:self.progressFill];

        self.artView = [[UIImageView alloc] initWithFrame:CGRectZero];
        self.artView.contentMode = UIViewContentModeScaleAspectFill;
        self.artView.clipsToBounds = YES;
        self.artView.layer.cornerRadius = 4.5f;
        self.artView.layer.borderWidth = 0.5f;
        self.artView.layer.borderColor = [UIColor colorWithWhite:0.0f alpha:0.25f].CGColor;
        self.artView.image = CM6SongPlaceholderImage();
        self.artView.userInteractionEnabled = NO;
        [self addSubview:self.artView];

        self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.titleLabel.backgroundColor = [UIColor clearColor];
        self.titleLabel.textColor = [UIColor colorWithWhite:0.14f alpha:1.0f];
        self.titleLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.8f];
        self.titleLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.titleLabel.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:13.5f];
        if (!self.titleLabel.font) self.titleLabel.font = [UIFont boldSystemFontOfSize:13.5f];
        self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.titleLabel.userInteractionEnabled = NO;
        [self addSubview:self.titleLabel];

        self.artistLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.artistLabel.backgroundColor = [UIColor clearColor];
        self.artistLabel.textColor = [UIColor colorWithWhite:0.38f alpha:1.0f];
        self.artistLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.7f];
        self.artistLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        self.artistLabel.font = [UIFont fontWithName:@"HelveticaNeue" size:11.5f];
        if (!self.artistLabel.font) self.artistLabel.font = [UIFont systemFontOfSize:11.5f];
        self.artistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.artistLabel.userInteractionEnabled = NO;
        [self addSubview:self.artistLabel];

        self.playPauseBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.playPauseBtn setImage:CM6MiniPlayIcon() forState:UIControlStateNormal];
        [self.playPauseBtn addTarget:self action:@selector(onPlayPauseTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.playPauseBtn];

        self.nextBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.nextBtn setImage:CM6MiniNextIcon() forState:UIControlStateNormal];
        [self.nextBtn addTarget:self action:@selector(onNextTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.nextBtn];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onBarTapped:)];
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (void)dealloc {
    [self stopPolling];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.bgGradient.frame = self.bounds;
    self.topBorder.frame = CGRectMake(0.0f, 0.0f, w, 0.5f);

    self.artView.frame = CGRectMake(8.0f, floorf((float)((h - 36.0f) * 0.5f)), 36.0f, 36.0f);
    self.nextBtn.frame = CGRectMake(w - 38.0f, 4.0f, 34.0f, h - 8.0f);
    self.playPauseBtn.frame = CGRectMake(w - 76.0f, 4.0f, 36.0f, h - 8.0f);

    CGFloat textX = 52.0f;
    CGFloat textW = MAX(60.0f, (w - 80.0f) - textX);
    self.titleLabel.frame = CGRectMake(textX, 7.0f, textW, 18.0f);
    self.artistLabel.frame = CGRectMake(textX, 25.0f, textW, 15.0f);
}

- (void)startPolling {
    [self refreshState];
    if (!self.pollTimer) {
        self.pollTimer = [NSTimer timerWithTimeInterval:0.50
                                                 target:self
                                               selector:@selector(refreshState)
                                               userInfo:nil
                                                repeats:YES];
        [[NSRunLoop mainRunLoop] addTimer:self.pollTimer forMode:NSRunLoopCommonModes];
    }
}

- (void)stopPolling {
    [self.pollTimer invalidate];
    self.pollTimer = nil;
}

- (void)onBarTapped:(UITapGestureRecognizer *)gr {
    CGPoint pt = [gr locationInView:self];
    if (pt.x >= self.bounds.size.width - 78.0f) return;
    CM6TriggerNowPlayingInTabController(self.ownerTabBarController);
}

- (void)onPlayPauseTapped {
    CM6PlayerTogglePlayPause();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshState];
    });
}

- (void)onNextTapped {
    CM6PlayerSkipBy(1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshState];
    });
}

- (void)refreshState {
    UITabBarController *tbc = self.ownerTabBarController;
    if (!tbc || !tbc.view) return;

    // Hide mini bar whenever tab bar is hidden/slid off-screen or Now Playing is active
    UIView *activeNP = gCM6ActiveNowPlayingView;
    BOOL tabBarHidden = (tbc.tabBar.hidden ||
                         tbc.tabBar.alpha < 0.05f ||
                         fabsf((float)tbc.tabBar.frame.origin.x) > 4.0f ||
                         tbc.tabBar.frame.origin.y >= tbc.view.bounds.size.height - 4.0f ||
                         (activeNP != nil && !activeNP.hidden && activeNP.window != nil));

    NSString *key = nil;
    NSString *title = nil;
    NSString *artist = nil;
    double dur = 0.0;
    MPMediaItem *mi = nil;
    CM6ReadCurrentTrackInfo(&key, &title, &artist, NULL, &dur, &mi);

    BOOL shouldShow = (!tabBarHidden && key.length > 0);
    if (shouldShow) {
        CGRect tbFrame = tbc.tabBar.frame;
        CGRect target = CGRectMake(0.0f, tbFrame.origin.y - kCM6MiniBarHeight, tbc.view.bounds.size.width, kCM6MiniBarHeight);
        if (!CGRectEqualToRect(self.frame, target)) {
            self.frame = target;
        }
        if (self.hidden) {
            self.hidden = NO;
        }
        CM6AdjustTableInsetsInView(tbc.selectedViewController.view, kCM6MiniBarHeight);
    } else {
        if (!self.hidden) {
            self.hidden = YES;
            CM6AdjustTableInsetsInView(tbc.selectedViewController.view, 0.0f);
        }
        return;
    }

    self.trackDuration = dur;
    if (![key isEqualToString:self.lastTrackKey]) {
        self.lastTrackKey = key;
        self.titleLabel.text = (title.length > 0) ? title : (CM6IsVietnamese() ? @"\u0110ang ph\u00e1t" : @"Now Playing");
        self.artistLabel.text = (artist.length > 0) ? artist : @"";

        if (mi) {
            UIImage *cached = [[CM6MediaCache sharedCache] cachedArtForSong:mi];
            if (cached) {
                self.artView.image = cached;
            } else {
                self.artView.image = CM6SongPlaceholderImage();
                __weak CM6MiniPlayerBar *weakSelf = self;
                NSString *expectedKey = [key copy];
                [[CM6MediaCache sharedCache] loadArtForSong:mi shouldDecode:^BOOL{
                    return YES;
                } completion:^(UIImage *img) {
                    CM6MiniPlayerBar *ss = weakSelf;
                    if (ss && [expectedKey isEqualToString:ss.lastTrackKey] && img) {
                        ss.artView.image = img;
                    }
                }];
            }
        } else {
            self.artView.image = CM6SongPlaceholderImage();
        }
    }

    BOOL playing = CM6PlayerIsPlaying();
    NSInteger ps = playing ? 1 : 0;
    if (ps != self.lastPlayState) {
        self.lastPlayState = ps;
        [self.playPauseBtn setImage:(playing ? CM6MiniPauseIcon() : CM6MiniPlayIcon()) forState:UIControlStateNormal];
    }

    double cur = CM6PlayerCurrentTime();
    float frac = (dur > 0.5 && cur >= 0.0) ? (float)MAX(0.0, MIN(1.0, cur / dur)) : 0.0f;
    self.progressFill.frame = CGRectMake(0.0f, 0.0f, self.bounds.size.width * frac, 2.0f);
}

@end

static __weak CM6MiniPlayerBar *gCM6MiniPlayerBar = nil;

// ============================================================================
// Refined Stock iOS 6 Now Playing Overlay (Overview First + Synced Lyrics)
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
@property (nonatomic, assign) BOOL userWantsLyrics;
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
        self.layer.zPosition = 50.0f;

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
        self.lyricsTogglePill.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.52f];
        self.lyricsTogglePill.layer.cornerRadius = 11.0f;
        self.lyricsTogglePill.layer.borderWidth = 0.5f;
        self.lyricsTogglePill.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.28f].CGColor;
        [self.lyricsTogglePill setTitle:(CM6IsVietnamese() ? @"L\u1eddi b\u00e0i h\u00e1t" : @"Lyrics") forState:UIControlStateNormal];
        [self.lyricsTogglePill setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.92f] forState:UIControlStateNormal];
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

        self.repeatButton = [self makeButtonWithImage:CM6RepeatIconImage(0) action:@selector(onRepeatTapped:)];
        [self.bottomDeck addSubview:self.repeatButton];

        self.prevButton = [self makeButtonWithImage:CM6DeckPrevIcon() action:@selector(onPrevTapped:)];
        [self.bottomDeck addSubview:self.prevButton];

        self.playPauseButton = [self makeButtonWithImage:CM6DeckPlayIcon() action:@selector(onPlayPauseTapped:)];
        [self.bottomDeck addSubview:self.playPauseButton];

        self.nextButton = [self makeButtonWithImage:CM6DeckNextIcon() action:@selector(onNextTapped:)];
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

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onAVNotification:) name:@"MPAVControllerItemChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onAVNotification:) name:@"MPAVControllerPlaybackStateChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onAVNotification:) name:@"MPAVControllerTimeDidJumpNotification" object:nil];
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
    CGFloat pillW = CM6IsVietnamese() ? 72.0f : 52.0f;
    self.lyricsTogglePill.frame = CGRectMake(8.0f, stageH - 28.0f, pillW, 22.0f);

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

- (void)onAVNotification:(NSNotification *)note {
    CM6CapturePlayer(note.object);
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
        [self.lyricsTogglePill setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.90f] forState:UIControlStateNormal];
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
    self.userWantsLyrics = nextVis;
    [self setLyricsVisible:nextVis animated:YES];
}

- (void)lyricsViewDidFinishLoading:(BOOL)hasLyrics {
    self.lyricsTogglePill.hidden = !hasLyrics;
    [self setLyricsVisible:(hasLyrics && self.userWantsLyrics) animated:NO];
}

- (void)refreshNowPlaying {
    NSString *trackKey = nil;
    NSString *title = nil;
    NSString *artist = nil;
    NSString *lyricsText = nil;
    double duration = 0.0;
    MPMediaItem *item = nil;
    CM6ReadCurrentTrackInfo(&trackKey, &title, &artist, &lyricsText, &duration, &item);
    if (trackKey.length == 0) return;

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    BOOL isPlaying = CM6PlayerIsPlaying();

    if (![trackKey isEqualToString:self.lastTrackKey]) {
        self.lastTrackKey = trackKey;
        self.trackDuration = duration;
        self.hasTimeAnchor = NO;
        self.seekLockUntil = 0.0;
        self.lastDisplayedElapsedSec = -1;
        self.lastDisplayedRemainingSec = -1;

        __weak CM6NowPlayingOverlayView *weakSelf = self;
        NSString *expectedKey = [trackKey copy];
        [[CM6MediaCache sharedCache] loadLargeArtForSong:item completion:^(UIImage *img) {
            CM6NowPlayingOverlayView *ss = weakSelf;
            if (ss && [expectedKey isEqualToString:ss.lastTrackKey] && img) {
                ss.artworkView.image = img;
            }
        }];

        [self.lyricsView loadLyricsAsync:lyricsText duration:duration trackKey:trackKey title:title artist:artist];
    }

    if (duration > 0.5) self.trackDuration = duration;
    double dur = self.trackDuration;

    if (self.hasTimeAnchor) {
        if (self.lastKnownPlaying && !isPlaying) {
            self.lastAnchorElapsed = self.lastAnchorElapsed + MAX(0.0, now - self.lastAnchorMonoTime);
            self.lastAnchorMonoTime = now;
        } else if (!self.lastKnownPlaying && isPlaying) {
            self.lastAnchorMonoTime = now;
        }
    }

    double rawCur = CM6PlayerCurrentTime();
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

    if (dur > 0.0 && elapsed > dur) elapsed = dur;
    if (elapsed < 0.0 || !isfinite(elapsed)) elapsed = 0.0;
    self.lastKnownPlaying = isPlaying;

    if (!self.scrubber.isDragging) {
        float frac = (dur > 0.5) ? (float)(elapsed / dur) : 0.0f;
        [self.scrubber setValue:frac animated:NO];
        NSInteger eSec = (NSInteger)floor(elapsed + 0.5);
        NSInteger rSec = (NSInteger)floor(MAX(0.0, dur - elapsed) + 0.5);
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
        [self.playPauseButton setImage:(isPlaying ? CM6DeckPauseIcon() : CM6DeckPlayIcon()) forState:UIControlStateNormal];
    }

    unsigned int st = CM6PlayerShuffleType();
    NSInteger shufState = (st != 0) ? 1 : 0;
    if (shufState != self.lastAppliedShuffleState) {
        self.lastAppliedShuffleState = shufState;
        [self.shuffleButton setImage:CM6ShuffleIconImage(shufState == 1) forState:UIControlStateNormal];
    }

    unsigned int rt = CM6PlayerRepeatType();
    if ((NSInteger)rt != self.lastAppliedRepeatState) {
        self.lastAppliedRepeatState = (NSInteger)rt;
        [self.repeatButton setImage:CM6RepeatIconImage(rt) forState:UIControlStateNormal];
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

    CM6PlayerSeekToTime(clamped);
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
    CM6PlayerSkipBy(-1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.14 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
    });
}

- (void)onPlayPauseTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    self.seekLockUntil = 0.0;
    CM6PlayerTogglePlayPause();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
    });
}

- (void)onNextTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    self.seekLockUntil = 0.0;
    self.hasTimeAnchor = NO;
    CM6PlayerSkipBy(1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.14 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
    });
}

- (void)onShuffleTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    unsigned int cur = CM6PlayerShuffleType();
    unsigned int next = (cur == 0) ? 1 : 0;
    CM6PlayerSetShuffleType(next);
    self.lastAppliedShuffleState = (next != 0) ? 1 : 0;
    [self.shuffleButton setImage:CM6ShuffleIconImage(next != 0) forState:UIControlStateNormal];
}

- (void)onRepeatTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    // Cycle: Off (0) -> All (2) -> One (1) -> Off (0)
    unsigned int cur = CM6PlayerRepeatType();
    unsigned int next = 2;
    if (cur == 2) next = 1;
    else if (cur == 1) next = 0;
    CM6PlayerSetRepeatType(next);
    self.lastAppliedRepeatState = (NSInteger)next;
    [self.repeatButton setImage:CM6RepeatIconImage(next) forState:UIControlStateNormal];
}

@end

// ============================================================================
// Direct IUMediaTableCell Enhancement (Runs AFTER IUMediaTableCell layout!)
// ============================================================================
static const NSInteger kCM6ThumbTag = 61061;
static const NSInteger kCM6PlaylistSubTag = 61062;
static char kCM6CellBindKey;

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
            id c = [obj configuration];
            if (c) return c;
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
    if ([cfg respondsToSelector:@selector(mediaEntity)]) {
        @try {
            id me = [cfg mediaEntity];
            if (me) return me;
        } @catch (NSException *e) {
        }
    }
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

static id CM6FindConfigurationAndDrawView(UITableViewCell *cell, UIView **outDrawView) {
    id cfg = CM6GetConfiguration(cell);
    UIView *drawView = nil;
    UIView *fallbackDraw = nil;

    for (UIView *sub in cell.contentView.subviews) {
        if (sub.tag == kCM6ThumbTag || sub.tag == kCM6PlaylistSubTag) continue;
        id subCfg = CM6GetConfiguration(sub);
        NSString *cls = NSStringFromClass([sub class]);
        BOOL isIUContent = (subCfg != nil) ||
            (cls && ([cls rangeOfString:@"ContentView" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                     [cls rangeOfString:@"Configuration" options:NSCaseInsensitiveSearch].location != NSNotFound));
        if (isIUContent) {
            if (!cfg && subCfg) cfg = subCfg;
            if (!drawView) drawView = sub;
        } else if (!fallbackDraw && sub.frame.size.width > 100.0f && ![sub isKindOfClass:[UIControl class]]) {
            fallbackDraw = sub;
        }
    }

    if (!cfg || !drawView) {
        for (UIView *sub in cell.subviews) {
            if (sub == cell.contentView || sub.tag == kCM6ThumbTag || sub.tag == kCM6PlaylistSubTag) continue;
            id subCfg = CM6GetConfiguration(sub);
            NSString *cls = NSStringFromClass([sub class]);
            BOOL isIUContent = (subCfg != nil) ||
                (cls && ([cls rangeOfString:@"ContentView" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                         [cls rangeOfString:@"Configuration" options:NSCaseInsensitiveSearch].location != NSNotFound));
            if (isIUContent) {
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

static void CM6ResetCellEnhancement(UITableViewCell *cell) {
    if (!cell) return;
    UIView *iv = [cell.contentView viewWithTag:kCM6ThumbTag];
    if (!iv) iv = [cell viewWithTag:kCM6ThumbTag];
    if ([iv isKindOfClass:[UIImageView class]]) {
        iv.hidden = YES;
        [(UIImageView *)iv setImage:nil];
    }
    UIView *sub = [cell.contentView viewWithTag:kCM6PlaylistSubTag];
    if (!sub) sub = [cell viewWithTag:kCM6PlaylistSubTag];
    if ([sub isKindOfClass:[UILabel class]]) {
        sub.hidden = YES;
        [(UILabel *)sub setText:@""];
    }
    objc_setAssociatedObject(cell, &kCM6CellBindKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static void CM6EnhanceMediaCell(UITableViewCell *cell) {
    if (!cell) return;

    UIView *drawView = nil;
    id cfg = CM6FindConfigurationAndDrawView(cell, &drawView);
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
    if (contentH < 20.0f) return;

    // ---- CASE A: "Add Playlist..." row ("Thêm DS bài hát...") ----
    BOOL isAddPlaylistRow = ([cfgCls rangeOfString:@"AddPlaylist" options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                            (!entity && cfgTitle.length > 0 &&
                             ([cfgTitle rangeOfString:@"Th\u00eam DS" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                              [cfgTitle rangeOfString:@"Add Playlist" options:NSCaseInsensitiveSearch].location != NSNotFound));
    if (isAddPlaylistRow) {
        CGFloat addSz = (contentH >= 50.0f) ? 40.0f : 34.0f;
        UIImageView *iv = CM6EnsureThumbInHost(host, contentH, addSz, 6.0f);
        if (iv.image != CM6AddPlaylistIconImage()) iv.image = CM6AddPlaylistIconImage();
        UILabel *sub = (UILabel *)[host viewWithTag:kCM6PlaylistSubTag];
        if (sub) sub.hidden = YES;
        if (drawView) {
            CGFloat shiftX = addSz + 10.0f;
            CGRect nf = CGRectMake(shiftX, 0.0f, MAX(80.0f, contentW - shiftX), contentH);
            if (!CGRectEqualToRect(drawView.frame, nf)) {
                drawView.frame = nf;
                [drawView setNeedsDisplay];
            }
        }
        return;
    }

    // ---- CASE B: Playlist row ("DS bài hát") ----
    if ([entity isKindOfClass:[MPMediaPlaylist class]]) {
        MPMediaPlaylist *playlist = (MPMediaPlaylist *)entity;
        CGFloat plThumbSz = (contentH >= 50.0f) ? 42.0f : 36.0f;
        CGFloat plShiftX = plThumbSz + 10.0f;
        UIImageView *iv = CM6EnsureThumbInHost(host, contentH, plThumbSz, 6.0f);
        UILabel *subLbl = CM6EnsurePlaylistSubInHost(host, plShiftX + 8.0f, contentW, contentH);
        if (drawView) {
            CGRect nf = CGRectMake(plShiftX, -8.0f, MAX(80.0f, contentW - plShiftX), contentH);
            if (!CGRectEqualToRect(drawView.frame, nf)) {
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
            [[CM6MediaCache sharedCache] loadPlaylistMeta:playlist shouldDecode:^BOOL{
                UITableViewCell *sc = weakCell;
                if (!sc) return NO;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                return [bindKey isEqualToString:curKey];
            } completion:^(UIImage *mosaic, NSString *subtitle) {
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
        return;
    }

    // ---- CASE C: Song row ("Bài hát" & Playlist song lists) ----
    if ([entity isKindOfClass:[MPMediaItem class]]) {
        MPMediaItem *song = (MPMediaItem *)entity;
        CGFloat sgSz = (contentH >= 44.0f) ? 36.0f : 32.0f;
        CGFloat sgShiftX = sgSz + 8.0f;
        UIImageView *iv = CM6EnsureThumbInHost(host, contentH, sgSz, 5.0f);
        UILabel *sub = (UILabel *)[host viewWithTag:kCM6PlaylistSubTag];
        if (sub) sub.hidden = YES;

        if (drawView) {
            CGRect nf = CGRectMake(sgShiftX, 0.0f, MAX(80.0f, contentW - sgShiftX), contentH);
            if (!CGRectEqualToRect(drawView.frame, nf)) {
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
                [[CM6MediaCache sharedCache] loadArtForSong:song shouldDecode:^BOOL{
                    UITableViewCell *sc = weakCell;
                    if (!sc) return NO;
                    NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                    return [bindKey isEqualToString:curKey];
                } completion:^(UIImage *img) {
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
}

// ============================================================================
// Attachment Helpers (Now Playing Overlay + Outside Mini Player Overview Bar)
// ============================================================================
static char kCM6NowPlayingOverlayKey;
static char kCM6MiniBarKey;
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

    if ([vc respondsToSelector:@selector(player)]) {
        @try {
            CM6CapturePlayer([vc player]);
        } @catch (NSException *e) {
        }
    }
    if (!gCM6AVController) {
        CM6CapturePlayer(CM6SafeObjectIvar(vc, "_player"));
    }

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
    if (nb && !nb.hidden && nb.superview && vc.view.window) {
        CGRect nbRect = [vc.view convertRect:nb.frame fromView:nb.superview];
        CGFloat nbBottom = CGRectGetMaxY(nbRect);
        if (nbBottom > 20.0f && nbBottom < 110.0f) {
            topInset = nbBottom;
        }
    }
    CGRect vb = vc.view.bounds;
    if (topInset < 20.0f && vb.size.height >= 450.0f) {
        topInset = 64.0f;
    }

    CGRect targetFrame = CGRectMake(0.0f, topInset, vb.size.width, MAX(200.0f, vb.size.height - topInset));
    if (!CGRectEqualToRect(ov.frame, targetFrame)) {
        ov.frame = targetFrame;
    }

    ov.hidden = NO;
    gCM6ActiveNowPlayingOverlay = ov;
    gCM6ActiveNowPlayingView = ov;
    if (startTimer) {
        [ov startTracking];
    }
}

static void CM6AttachMiniPlayerBar(UITabBarController *tbc) {
    if (!tbc || !tbc.view || !tbc.tabBar) return;
    CM6MiniPlayerBar *bar = objc_getAssociatedObject(tbc, &kCM6MiniBarKey);
    if (!bar) {
        bar = [[CM6MiniPlayerBar alloc] initWithFrame:CGRectZero];
        bar.ownerTabBarController = tbc;
        bar.hidden = YES;
        objc_setAssociatedObject(tbc, &kCM6MiniBarKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [tbc.view addSubview:bar];
    } else if (bar.superview != tbc.view) {
        [tbc.view addSubview:bar];
    }
    gCM6MiniPlayerBar = bar;
    [bar startPolling];
}

// ============================================================================
// Hooks: UIViewController + UITabBarController (Zero layout loops!)
// ============================================================================
%hook UIViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (CM6IsNowPlayingFrontController(self)) {
        CM6AttachNowPlayingOverlay(self, NO);
        CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
        if (bar) bar.hidden = YES;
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
    } else if ([self isKindOfClass:[UITabBarController class]]) {
        CM6AttachMiniPlayerBar((UITabBarController *)self);
    } else {
        if (!gCM6MiniPlayerBar && self.tabBarController) {
            CM6AttachMiniPlayerBar(self.tabBarController);
        }
        CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
        if (bar) [bar refreshState];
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

// ============================================================================
// Dynamic Hooks for iPodUI (IUMediaTableCell) & MediaPlayer (MPAVController)
// ============================================================================
%group IPodUIHooks

%hook IUMediaTableCell

- (void)layoutSubviews {
    %orig;
    CM6EnhanceMediaCell((UITableViewCell *)self);
}

- (void)setConfiguration:(id)cfg {
    %orig;
    CM6EnhanceMediaCell((UITableViewCell *)self);
}

- (void)prepareForReuse {
    %orig;
    CM6ResetCellEnhancement((UITableViewCell *)self);
}

%end

%end

%group IUTableCellFallbackHooks

%hook IUTableCell

- (void)layoutSubviews {
    %orig;
    CM6EnhanceMediaCell((UITableViewCell *)self);
}

- (void)setConfiguration:(id)cfg {
    %orig;
    CM6EnhanceMediaCell((UITableViewCell *)self);
}

- (void)prepareForReuse {
    %orig;
    CM6ResetCellEnhancement((UITableViewCell *)self);
}

%end

%end

%group MPAVHooks

%hook MPAVController

- (id)init {
    id res = %orig;
    CM6CapturePlayer(res);
    return res;
}

- (void)play {
    CM6CapturePlayer(self);
    %orig;
}

- (void)pause {
    CM6CapturePlayer(self);
    %orig;
}

- (void)setCurrentTime:(double)time {
    CM6CapturePlayer(self);
    %orig;
}

%end

%end

// ============================================================================
// Constructor: Initialize Groups + Global MPAVController Notification Capture
// ============================================================================
%ctor {
    %init;
    if (objc_getClass("IUMediaTableCell") != Nil) {
        %init(IPodUIHooks);
    } else if (objc_getClass("IUTableCell") != Nil) {
        %init(IUTableCellFallbackHooks);
    }
    if (objc_getClass("MPAVController") != Nil) {
        %init(MPAVHooks);
    }

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserverForName:@"MPAVControllerItemChangedNotification"
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    CM6CapturePlayer(note.object);
                    CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
                    if (bar) [bar refreshState];
                }];
    [nc addObserverForName:@"MPAVControllerPlaybackStateChangedNotification"
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    CM6CapturePlayer(note.object);
                    CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
                    if (bar) [bar refreshState];
                }];
}
