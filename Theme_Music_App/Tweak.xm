// ClassicMusic6 v2.4.1 - Unified Stock-Faithful iOS 6.1.3 Music.app Enhancements
// Built on the proven v1.1.0 in-process MPAVController foundation (zero crash, zero IPC deadlock, low RAM)
// Target: iPhone 4S (armv7, iOS 6.1.3, 320x480pt, 512MB RAM, 60fps) | com.apple.mobileipod | ARC
// Zero Obj-C literals | Zero Obj-C subscripting | Zero iOS 7+ APIs | Unix LF only
//
// v2.4.1 Key Improvements:
//   1. Fixed Invisible Text in "DS bai hat Moi" Alert: fixed CM6ViewIsAncestorOf(foundTF, foundTF)
//      which previously hid UITextField's internal UIFieldEditor & placeholder label, restoring crisp
//      typing, cursor & placeholder while keeping the 2 black side bezel brackets 100% gone.
//   2. Smooth Bi-Directional 3D Flip Between Now Playing Front & Back Info Screen: keeps infoOv
//      visible through viewWillDisappear: and defers unhiding front ov until the native iOS 6 3D flip
//      completes (viewDidDisappear: / Front viewWillAppear:), making Back -> Front just as smooth!

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <MediaPlayer/MediaPlayer.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <substrate.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

// ============================================================================
// Private iPodUI & MediaPlayer In-Process Declarations (Zero private linking)
// ============================================================================
@interface IUMediaTableCell : UITableViewCell
@end
@interface IUTableCell : UITableViewCell
@end
@interface IUMediaEntityCellConfiguration : NSObject
@end
@interface MPAVController : NSObject
@end

@interface NSObject (CM6InProcessPrivate)
// IUMediaTableCell / IUTableCellConfiguration / IUMediaQueryDataSource
- (id)configuration;
- (id)cellConfiguration;
- (void)setConfiguration:(id)cfg needsDisplay:(BOOL)needsDisplay;
- (CGSize)layoutSize;
- (void)setLayoutSize:(CGSize)size;
- (void)reloadLayoutInformation;
- (id)entity;
- (id)mediaEntity;
- (id)mediaItem;
- (id)playlist;
- (id)representedObject;
- (id)dataSource;
- (id)query;
- (NSArray *)queries;
- (NSArray *)entities;
- (id)entityAtIndex:(NSUInteger)index;
- (NSString *)title;
- (NSString *)stringForLabelAtIndex:(NSUInteger)index;
- (NSUInteger)numberOfLabels;
- (void)configureForEntity:(id)entity query:(id)query entityIndex:(unsigned int)index entityCount:(unsigned int)count;
// MPAVController / MPAVItem (100% in-process, zero Mach IPC deadlock!)
+ (id)sharedInstance;
+ (id)URLAssetWithURL:(NSURL *)URL options:(NSDictionary *)options;
- (id)player;
- (id)currentItem;
- (NSString *)mainTitle;
- (NSString *)artist;
- (NSString *)lyrics;
- (double)durationFromExternalMetadata;
- (double)playableDuration;
- (double)currentTime;
- (void)setCurrentTime:(double)time;
- (void)setCurrentTime:(double)time options:(int)options;
- (float)rate;
- (BOOL)isPlaying;
- (void)play;
- (void)pause;
- (void)togglePlayback;
- (void)changePlaybackIndexBy:(int)delta;
- (void)changePlaybackIndexBy:(int)delta deltaType:(int)type ignoreElapsedTime:(BOOL)ignore;
- (void)changePlaybackIndexBy:(int)delta deltaType:(int)type ignoreElapsedTime:(BOOL)ignore allowSkippingUnskippableContent:(BOOL)allow;
- (NSArray *)actionRows;
- (void)performActionForActionRow:(id)row animated:(BOOL)animated;
- (unsigned int)shuffleType;
- (void)setShuffleType:(unsigned int)type;
- (unsigned int)repeatType;
- (void)setRepeatType:(unsigned int)type;
- (id)feeder;
- (NSUInteger)currentIndex;
- (NSUInteger)indexOfMediaItem:(MPMediaItem *)item;
- (void)setQuery:(id)query;
- (void)reloadFeederWithStartQueueIndex:(unsigned int)index;
- (void)setAllowsGroupOpacity:(BOOL)allows;
// MusicLibrary / MPMediaLibrary in-process playlist helpers
+ (id)sharedLibrary;
- (id)initWithPersistentID:(long long)pid inLibrary:(id)library;
- (BOOL)deleteFromLibrary;
- (BOOL)removePlaylist:(MPMediaPlaylist *)playlist;
- (void)notifyContentsDidChange;
// Navigation helpers
- (id)context;
- (id)rootContext;
- (id)newViewControllerWithIdentifier:(NSString *)identifier;
- (void)_nowPlayingButtonAction:(id)sender;
- (void)nowPlayingButtonAction:(id)sender;
- (void)_showNowPlayingViewController;
- (void)showNowPlayingViewController;
- (void)showNowPlaying;
- (void)pushNowPlayingViewControllerAnimated:(BOOL)animated;
- (void)pushNowPlayingViewController;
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
// In-Process MPAVController Bridge (Zero Mach IPC Deadlock, 0ms Read)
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

static MPMediaItem *CM6CurrentMediaItemFromAVItem(id avItem) {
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
    if (!p) return NO;
    if ([p respondsToSelector:@selector(isPlaying)]) {
        @try {
            return [p isPlaying];
        } @catch (NSException *e) {
            return NO;
        }
    }
    if ([p respondsToSelector:@selector(rate)]) {
        @try {
            return ([p rate] > 0.01f);
        } @catch (NSException *e) {
            return NO;
        }
    }
    return NO;
}

static double CM6PlayerPlaybackRate(void) {
    id p = CM6ActivePlayer();
    if (!p || ![p respondsToSelector:@selector(rate)]) return CM6PlayerIsPlaying() ? 1.0 : 0.0;
    @try {
        float r = [p rate];
        if (isfinite(r) && r > 0.01f && r < 4.0f) return (double)r;
    } @catch (NSException *e) {
    }
    return CM6PlayerIsPlaying() ? 1.0 : 0.0;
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
    if (!p) return;
    @try {
        if ([p respondsToSelector:@selector(setCurrentTime:options:)]) {
            [p setCurrentTime:seconds options:0];
        } else if ([p respondsToSelector:@selector(setCurrentTime:)]) {
            [p setCurrentTime:seconds];
        }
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
    MPMediaItem *mi = CM6CurrentMediaItemFromAVItem(avItem);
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
        if (outLyrics && [avItem respondsToSelector:@selector(lyrics)]) {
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
        if (outLyrics && lyrics.length == 0) {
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
// Crisp Classic iOS 6 Vector Icons, Rounded Thumbnail Pre-Renderer & Placeholders
// ============================================================================
static UIImage *CM6RenderRoundedThumb(UIImage *src, CGFloat side, CGFloat cornerRadius, BOOL withBorder) {
    if (!src || side < 8.0f) return src;
    CGSize sz = CGSizeMake(side, side);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) {
        UIGraphicsEndImageContext();
        return src;
    }

    CGRect bounds = CGRectMake(0.0f, 0.0f, side, side);
    UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:cornerRadius];
    CGContextSaveGState(ctx);
    [clip addClip];

    // Aspect-fill center crop so non-square covers never distort
    CGSize imgSz = src.size;
    CGRect drawRect = bounds;
    if (imgSz.width > 0.0f && imgSz.height > 0.0f) {
        CGFloat scale = MAX(side / imgSz.width, side / imgSz.height);
        CGFloat dw = imgSz.width * scale;
        CGFloat dh = imgSz.height * scale;
        drawRect = CGRectMake((side - dw) * 0.5f, (side - dh) * 0.5f, dw, dh);
    }
    [src drawInRect:drawRect];
    CGContextRestoreGState(ctx);

    if (withBorder) {
        CGRect strokeRect = CGRectInset(bounds, 0.25f, 0.25f);
        UIBezierPath *borderPath = [UIBezierPath bezierPathWithRoundedRect:strokeRect cornerRadius:cornerRadius];
        [[UIColor colorWithWhite:0.0f alpha:0.22f] setStroke];
        borderPath.lineWidth = 0.5f;
        [borderPath stroke];
    }

    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out ? out : src;
}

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

static UIImage *CM6ListShuffleIconImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(22.0f, 16.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        UIColor *c = [UIColor colorWithWhite:0.22f alpha:1.0f];
        CGContextSetStrokeColorWithColor(ctx, c.CGColor);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextSetLineWidth(ctx, 2.0f);

        CGMutablePathRef p1 = CGPathCreateMutable();
        CGPathMoveToPoint(p1, NULL, 2.0f, 12.0f);
        CGPathAddLineToPoint(p1, NULL, 5.5f, 12.0f);
        CGPathAddCurveToPoint(p1, NULL, 9.0f, 12.0f, 10.0f, 4.0f, 13.8f, 4.0f);
        CGPathAddLineToPoint(p1, NULL, 18.2f, 4.0f);
        CGContextAddPath(ctx, p1);
        CGContextStrokePath(ctx);
        CGPathRelease(p1);

        CGMutablePathRef a1 = CGPathCreateMutable();
        CGPathMoveToPoint(a1, NULL, 15.6f, 1.8f);
        CGPathAddLineToPoint(a1, NULL, 18.8f, 4.0f);
        CGPathAddLineToPoint(a1, NULL, 15.6f, 6.2f);
        CGContextAddPath(ctx, a1);
        CGContextStrokePath(ctx);
        CGPathRelease(a1);

        CGMutablePathRef p2 = CGPathCreateMutable();
        CGPathMoveToPoint(p2, NULL, 2.0f, 4.0f);
        CGPathAddLineToPoint(p2, NULL, 5.5f, 4.0f);
        CGPathAddCurveToPoint(p2, NULL, 9.0f, 4.0f, 10.0f, 12.0f, 13.8f, 12.0f);
        CGPathAddLineToPoint(p2, NULL, 18.2f, 12.0f);
        CGContextAddPath(ctx, p2);
        CGContextStrokePath(ctx);
        CGPathRelease(p2);

        CGMutablePathRef a2 = CGPathCreateMutable();
        CGPathMoveToPoint(a2, NULL, 15.6f, 9.8f);
        CGPathAddLineToPoint(a2, NULL, 18.8f, 12.0f);
        CGPathAddLineToPoint(a2, NULL, 15.6f, 14.2f);
        CGContextAddPath(ctx, a2);
        CGContextStrokePath(ctx);
        CGPathRelease(a2);

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static UIImage *CM6NowPlayingSpeakerIconImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(14.0f, 14.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        UIColor *blue = [UIColor colorWithRed:0.11f green:0.38f blue:0.78f alpha:1.0f];
        CGContextSetFillColorWithColor(ctx, blue.CGColor);
        CGContextSetStrokeColorWithColor(ctx, blue.CGColor);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineWidth(ctx, 1.3f);

        CGMutablePathRef spk = CGPathCreateMutable();
        CGPathMoveToPoint(spk, NULL, 1.5f, 5.0f);
        CGPathAddLineToPoint(spk, NULL, 4.0f, 5.0f);
        CGPathAddLineToPoint(spk, NULL, 7.2f, 2.2f);
        CGPathAddLineToPoint(spk, NULL, 7.2f, 11.8f);
        CGPathAddLineToPoint(spk, NULL, 4.0f, 9.0f);
        CGPathAddLineToPoint(spk, NULL, 1.5f, 9.0f);
        CGPathCloseSubpath(spk);
        CGContextAddPath(ctx, spk);
        CGContextFillPath(ctx);
        CGPathRelease(spk);

        CGContextAddArc(ctx, 7.5f, 7.0f, 2.5f, (CGFloat)(-M_PI * 0.30), (CGFloat)(M_PI * 0.30), false);
        CGContextStrokePath(ctx);
        CGContextAddArc(ctx, 7.5f, 7.0f, 4.7f, (CGFloat)(-M_PI * 0.32), (CGFloat)(M_PI * 0.32), false);
        CGContextStrokePath(ctx);

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static UIImage *CM6SilverSearchBarBgImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(2.0f, 44.0f);
        UIGraphicsBeginImageContextWithOptions(sz, YES, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = {
            0.882f, 0.886f, 0.894f, 1.0f,
            0.768f, 0.776f, 0.792f, 1.0f
        };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        [[UIColor colorWithWhite:1.0f alpha:0.55f] setFill];
        CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, sz.width, 0.5f));
        [[UIColor colorWithRed:0.61f green:0.62f blue:0.64f alpha:1.0f] setFill];
        CGContextFillRect(ctx, CGRectMake(0.0f, sz.height - 0.5f, sz.width, 0.5f));

        UIImage *raw = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        img = [raw resizableImageWithCapInsets:UIEdgeInsetsZero];
    });
    return img;
}

static UIImage *CM6SilverSearchFieldBgImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(36.0f, 30.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGRect pill = CGRectInset(CGRectMake(0.0f, 0.0f, sz.width, sz.height), 0.5f, 0.5f);
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:pill cornerRadius:14.5f];

        CGContextSaveGState(ctx);
        [path addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[12] = {
            0.915f, 0.918f, 0.922f, 1.0f,
            0.960f, 0.962f, 0.966f, 1.0f,
            0.972f, 0.974f, 0.978f, 1.0f
        };
        CGFloat locs[3] = { 0.0f, 0.22f, 1.0f };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, locs, 3);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, pill.origin.y), CGPointMake(0.0f, CGRectGetMaxY(pill)), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);
        CGContextRestoreGState(ctx);

        [[UIColor colorWithRed:0.62f green:0.64f blue:0.66f alpha:1.0f] setStroke];
        path.lineWidth = 0.75f;
        [path stroke];

        UIImage *raw = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        img = [raw resizableImageWithCapInsets:UIEdgeInsetsMake(0.0f, 16.0f, 0.0f, 16.0f)];
    });
    return img;
}

static UIImage *CM6SilverCancelButtonBgImage(BOOL highlighted) {
    static UIImage *imgNorm = nil;
    static UIImage *imgHigh = nil;
    if (highlighted && imgHigh) return imgHigh;
    if (!highlighted && imgNorm) return imgNorm;

    CGSize sz = CGSizeMake(14.0f, 30.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect r = CGRectInset(CGRectMake(0.0f, 0.0f, sz.width, sz.height), 0.5f, 0.5f);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:5.0f];

    CGContextSaveGState(ctx);
    [path addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[8] = {
        highlighted ? 0.74f : 0.94f, highlighted ? 0.75f : 0.95f, highlighted ? 0.77f : 0.96f, 1.0f,
        highlighted ? 0.64f : 0.79f, highlighted ? 0.65f : 0.80f, highlighted ? 0.67f : 0.82f, 1.0f
    };
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, r.origin.y), CGPointMake(0.0f, CGRectGetMaxY(r)), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(ctx);

    [[UIColor colorWithWhite:0.52f alpha:0.90f] setStroke];
    path.lineWidth = 0.75f;
    [path stroke];

    UIImage *raw = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    UIImage *res = [raw resizableImageWithCapInsets:UIEdgeInsetsMake(0.0f, 6.0f, 0.0f, 6.0f)];
    if (highlighted) imgHigh = res; else imgNorm = res;
    return res;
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
        CGSize sz = CGSizeMake(38.0f, 38.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGRect bounds = CGRectMake(0.0f, 0.0f, sz.width, sz.height);
        UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:4.0f];

        CGContextSaveGState(ctx);
        [clip addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = { 0.90f, 0.91f, 0.93f, 1.0f, 0.78f, 0.80f, 0.84f, 1.0f };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        [[UIColor colorWithWhite:0.48f alpha:0.85f] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9.5f, 23.0f, 6.8f, 5.2f)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(20.5f, 20.5f, 6.8f, 5.2f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(14.8f, 11.0f, 1.7f, 14.0f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(25.8f, 8.8f, 1.7f, 14.0f)] fill];
        CGMutablePathRef beam = CGPathCreateMutable();
        CGPathMoveToPoint(beam, NULL, 14.8f, 11.0f);
        CGPathAddLineToPoint(beam, NULL, 27.5f, 8.6f);
        CGPathAddLineToPoint(beam, NULL, 27.5f, 11.6f);
        CGPathAddLineToPoint(beam, NULL, 14.8f, 14.0f);
        CGPathCloseSubpath(beam);
        CGContextAddPath(ctx, beam);
        CGContextFillPath(ctx);
        CGPathRelease(beam);
        CGContextRestoreGState(ctx);

        UIBezierPath *border = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(bounds, 0.25f, 0.25f) cornerRadius:4.0f];
        [[UIColor colorWithWhite:0.0f alpha:0.20f] setStroke];
        border.lineWidth = 0.5f;
        [border stroke];

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

// ============================================================================
// Unified Classic iOS 6 Color & Typography System (Consistent Across All Tabs)
// ============================================================================
static UIColor *CM6ThemeRowBgColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.949f green:0.953f blue:0.961f alpha:1.0f];
    return c;
}

static UIColor *CM6ThemeTitleColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.175f green:0.190f blue:0.215f alpha:1.0f];
    return c;
}

static UIColor *CM6ThemeSubColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.425f green:0.448f blue:0.482f alpha:1.0f];
    return c;
}

static UIColor *CM6ThemeSepColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.800f green:0.815f blue:0.835f alpha:1.0f];
    return c;
}

static UIColor *CM6ThemeActiveBlueColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.105f green:0.355f blue:0.710f alpha:1.0f];
    return c;
}

static UIColor *CM6ThemeBadgeBgColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.885f green:0.895f blue:0.910f alpha:1.0f];
    return c;
}

static UIColor *CM6ThemeBadgeBorderColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.680f green:0.700f blue:0.730f alpha:0.95f];
    return c;
}

static UIColor *CM6ThemeBadgeTextColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.290f green:0.315f blue:0.355f alpha:1.0f];
    return c;
}

static UIFont *CM6ThemeTitleFont(CGFloat size) {
    UIFont *f = [UIFont fontWithName:@"HelveticaNeue-Bold" size:size];
    return f ? f : [UIFont boldSystemFontOfSize:size];
}

static UIFont *CM6ThemeSubFont(CGFloat size) {
    UIFont *f = [UIFont fontWithName:@"HelveticaNeue" size:size];
    return f ? f : [UIFont systemFontOfSize:size];
}

static UIImage *CM6ChevronIconImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(8.0f, 13.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextSetLineWidth(ctx, 2.0f);

        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1.0f alpha:0.75f].CGColor);
        CGContextMoveToPoint(ctx, 1.5f, 2.0f);
        CGContextAddLineToPoint(ctx, 6.2f, 7.0f);
        CGContextAddLineToPoint(ctx, 1.5f, 12.0f);
        CGContextStrokePath(ctx);

        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:0.54f alpha:0.95f].CGColor);
        CGContextMoveToPoint(ctx, 1.5f, 1.5f);
        CGContextAddLineToPoint(ctx, 6.2f, 6.5f);
        CGContextAddLineToPoint(ctx, 1.5f, 11.5f);
        CGContextStrokePath(ctx);

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

// style: 0 = Crisp White (Cancel / Edit), 1 = Classic Grey (Delete), 2 = Satin Graphite (Save/Primary)
// Uses UIImageResizingModeStretch so taller buttons NEVER tile into horizontal bottom stripes!
static UIImage *CM6StyledButtonBgImage(int style, BOOL pressed) {
    static UIImage *cache[6] = { nil, nil, nil, nil, nil, nil };
    int clampedStyle = (style < 0 || style > 2) ? 0 : style;
    int idx = clampedStyle * 2 + (pressed ? 1 : 0);
    if (cache[idx]) return cache[idx];

    CGSize sz = CGSizeMake(28.0f, 44.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect r = CGRectInset(CGRectMake(0.0f, 0.0f, sz.width, sz.height), 0.75f, 0.75f);
    UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:7.0f];

    CGContextSaveGState(ctx);
    [pill addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[8];
    if (clampedStyle == 2) {
        // Satin Graphite (Save / Primary)
        if (!pressed) {
            comps[0] = 0.255f; comps[1] = 0.282f; comps[2] = 0.329f; comps[3] = 1.0f;
            comps[4] = 0.155f; comps[5] = 0.173f; comps[6] = 0.208f; comps[7] = 1.0f;
        } else {
            comps[0] = 0.130f; comps[1] = 0.145f; comps[2] = 0.175f; comps[3] = 1.0f;
            comps[4] = 0.205f; comps[5] = 0.225f; comps[6] = 0.265f; comps[7] = 1.0f;
        }
    } else if (clampedStyle == 1) {
        // Classic Matte Grey (Delete)
        if (!pressed) {
            comps[0] = 0.878f; comps[1] = 0.894f; comps[2] = 0.918f; comps[3] = 1.0f;
            comps[4] = 0.788f; comps[5] = 0.812f; comps[6] = 0.847f; comps[7] = 1.0f;
        } else {
            comps[0] = 0.735f; comps[1] = 0.760f; comps[2] = 0.798f; comps[3] = 1.0f;
            comps[4] = 0.815f; comps[5] = 0.836f; comps[6] = 0.868f; comps[7] = 1.0f;
        }
    } else {
        // Crisp Pearl White (Cancel / Edit)
        if (!pressed) {
            comps[0] = 1.000f; comps[1] = 1.000f; comps[2] = 1.000f; comps[3] = 1.0f;
            comps[4] = 0.935f; comps[5] = 0.943f; comps[6] = 0.955f; comps[7] = 1.0f;
        } else {
            comps[0] = 0.875f; comps[1] = 0.888f; comps[2] = 0.908f; comps[3] = 1.0f;
            comps[4] = 0.925f; comps[5] = 0.935f; comps[6] = 0.950f; comps[7] = 1.0f;
        }
    }
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, r.origin.y), CGPointMake(0.0f, CGRectGetMaxY(r)), 0);
    CGGradientRelease(grad);

    // Subtle, restrained upper-half glass sheen (modern-classic polish, never harsh!)
    if (!pressed) {
        CGFloat sheenComps[8];
        if (clampedStyle == 2) {
            sheenComps[0] = 1.0f; sheenComps[1] = 1.0f; sheenComps[2] = 1.0f; sheenComps[3] = 0.14f;
            sheenComps[4] = 1.0f; sheenComps[5] = 1.0f; sheenComps[6] = 1.0f; sheenComps[7] = 0.01f;
        } else if (clampedStyle == 1) {
            sheenComps[0] = 1.0f; sheenComps[1] = 1.0f; sheenComps[2] = 1.0f; sheenComps[3] = 0.32f;
            sheenComps[4] = 1.0f; sheenComps[5] = 1.0f; sheenComps[6] = 1.0f; sheenComps[7] = 0.02f;
        } else {
            sheenComps[0] = 1.0f; sheenComps[1] = 1.0f; sheenComps[2] = 1.0f; sheenComps[3] = 0.45f;
            sheenComps[4] = 1.0f; sheenComps[5] = 1.0f; sheenComps[6] = 1.0f; sheenComps[7] = 0.02f;
        }
        CGGradientRef sheen = CGGradientCreateWithColorComponents(cs, sheenComps, NULL, 2);
        CGFloat sheenH = floorf((float)(r.size.height * 0.46f));
        CGContextDrawLinearGradient(ctx, sheen,
                                    CGPointMake(0.0f, r.origin.y),
                                    CGPointMake(0.0f, r.origin.y + sheenH), 0);
        CGGradientRelease(sheen);
    }
    CGColorSpaceRelease(cs);

    // Crisp 1px top inner specular highlight + soft bottom edge lift
    [[UIColor colorWithWhite:1.0f alpha:(clampedStyle == 2 ? 0.20f : 0.88f)] setFill];
    CGContextFillRect(ctx, CGRectMake(r.origin.x, r.origin.y, r.size.width, 1.0f));
    [[UIColor colorWithWhite:1.0f alpha:(clampedStyle == 2 ? 0.06f : 0.35f)] setFill];
    CGContextFillRect(ctx, CGRectMake(r.origin.x, CGRectGetMaxY(r) - 1.0f, r.size.width, 1.0f));
    CGContextRestoreGState(ctx);

    UIColor *borderCol = (clampedStyle == 2)
        ? [UIColor colorWithRed:0.11f green:0.13f blue:0.16f alpha:0.95f]
        : ((clampedStyle == 1)
            ? [UIColor colorWithRed:0.61f green:0.64f blue:0.69f alpha:0.95f]
            : [UIColor colorWithRed:0.74f green:0.77f blue:0.81f alpha:0.95f]);
    [borderCol setStroke];
    pill.lineWidth = 0.85f;
    [pill stroke];

    UIImage *raw = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    UIEdgeInsets caps = UIEdgeInsetsMake(9.0f, 9.0f, 9.0f, 9.0f);
    if ([raw respondsToSelector:@selector(resizableImageWithCapInsets:resizingMode:)]) {
        cache[idx] = [raw resizableImageWithCapInsets:caps resizingMode:UIImageResizingModeStretch];
    } else {
        cache[idx] = [raw resizableImageWithCapInsets:caps];
    }
    return cache[idx];
}

static UIImage *CM6AlertCardBgImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(36.0f, 120.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGRect r = CGRectInset(CGRectMake(0.0f, 0.0f, sz.width, sz.height), 0.75f, 0.75f);
        UIBezierPath *cardPath = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:11.0f];

        CGContextSaveGState(ctx);
        [cardPath addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = {
            0.988f, 0.990f, 0.995f, 0.985f,
            0.918f, 0.927f, 0.942f, 0.985f
        };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, r.origin.y), CGPointMake(0.0f, CGRectGetMaxY(r)), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        // Soft top glass edge (classic + modern blend)
        [[UIColor colorWithWhite:1.0f alpha:0.92f] setFill];
        CGContextFillRect(ctx, CGRectMake(r.origin.x, r.origin.y, r.size.width, 1.2f));
        CGContextRestoreGState(ctx);

        [[UIColor colorWithRed:0.60f green:0.63f blue:0.68f alpha:0.92f] setStroke];
        cardPath.lineWidth = 0.9f;
        [cardPath stroke];

        UIImage *raw = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        UIEdgeInsets caps = UIEdgeInsetsMake(16.0f, 16.0f, 16.0f, 16.0f);
        if ([raw respondsToSelector:@selector(resizableImageWithCapInsets:resizingMode:)]) {
            img = [raw resizableImageWithCapInsets:caps resizingMode:UIImageResizingModeStretch];
        } else {
            img = [raw resizableImageWithCapInsets:caps];
        }
    });
    return img;
}

static UIImage *CM6SectionHeaderBgImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(2.0f, 22.0f);
        UIGraphicsBeginImageContextWithOptions(sz, YES, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = {
            0.78f, 0.80f, 0.83f, 1.0f,
            0.66f, 0.69f, 0.73f, 1.0f
        };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        [[UIColor colorWithWhite:1.0f alpha:0.48f] setFill];
        CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, sz.width, 0.5f));
        [[UIColor colorWithWhite:0.44f alpha:0.55f] setFill];
        CGContextFillRect(ctx, CGRectMake(0.0f, 21.5f, sz.width, 0.5f));

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static UIView *CM6BuildClassicSectionHeader(CGFloat width, NSString *title) {
    CGFloat w = MAX(320.0f, width);
    UIImageView *hdr = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, w, 22.0f)];
    hdr.image = CM6SectionHeaderBgImage();
    hdr.contentMode = UIViewContentModeScaleToFill;
    hdr.opaque = YES;

    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(10.0f, 1.0f, w - 20.0f, 20.0f)];
    lbl.backgroundColor = [UIColor clearColor];
    lbl.font = CM6ThemeTitleFont(13.5f);
    lbl.textColor = CM6ThemeTitleColor();
    lbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.78f];
    lbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
    lbl.text = title ? title : @"";
    [hdr addSubview:lbl];

    return hdr;
}

static void CM6StyleSilverCancelButtonInView(UIView *root) {
    for (UIView *sub in root.subviews) {
        if ([sub isKindOfClass:[UIButton class]]) {
            UIButton *btn = (UIButton *)sub;
            [btn setBackgroundImage:CM6SilverCancelButtonBgImage(NO) forState:UIControlStateNormal];
            [btn setBackgroundImage:CM6SilverCancelButtonBgImage(YES) forState:UIControlStateHighlighted];
            [btn setTitleColor:CM6ThemeTitleColor() forState:UIControlStateNormal];
            [btn setTitleColor:[UIColor colorWithWhite:0.14f alpha:1.0f] forState:UIControlStateHighlighted];
            [btn setTitleShadowColor:[UIColor colorWithWhite:1.0f alpha:0.85f] forState:UIControlStateNormal];
            btn.titleLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        } else {
            CM6StyleSilverCancelButtonInView(sub);
        }
    }
}

static UIImage *CM6RenderCircularAvatar(UIImage *src, CGFloat side) {
    if (!src || side < 8.0f) return src;
    CGSize sz = CGSizeMake(side, side);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) {
        UIGraphicsEndImageContext();
        return src;
    }

    CGRect bounds = CGRectMake(0.0f, 0.0f, side, side);
    CGRect circle = CGRectInset(bounds, 0.5f, 0.5f);
    UIBezierPath *clip = [UIBezierPath bezierPathWithOvalInRect:circle];
    CGContextSaveGState(ctx);
    [clip addClip];

    CGSize imgSz = src.size;
    CGRect drawRect = circle;
    if (imgSz.width > 0.0f && imgSz.height > 0.0f) {
        CGFloat scale = MAX(circle.size.width / imgSz.width, circle.size.height / imgSz.height);
        CGFloat dw = imgSz.width * scale;
        CGFloat dh = imgSz.height * scale;
        drawRect = CGRectMake(circle.origin.x + (circle.size.width - dw) * 0.5f,
                              circle.origin.y + (circle.size.height - dh) * 0.5f,
                              dw, dh);
    }
    [src drawInRect:drawRect];

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat glossComps[8] = { 1.0f, 1.0f, 1.0f, 0.22f, 1.0f, 1.0f, 1.0f, 0.0f };
    CGGradientRef gloss = CGGradientCreateWithColorComponents(cs, glossComps, NULL, 2);
    CGContextDrawLinearGradient(ctx, gloss, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, side * 0.42f), 0);
    CGGradientRelease(gloss);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(ctx);

    [[UIColor colorWithWhite:0.0f alpha:0.24f] setStroke];
    clip.lineWidth = 0.65f;
    [clip stroke];

    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out ? out : src;
}

static UIImage *CM6ArtistPlaceholderImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(40.0f, 40.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGRect circle = CGRectInset(CGRectMake(0.0f, 0.0f, sz.width, sz.height), 0.5f, 0.5f);
        UIBezierPath *clip = [UIBezierPath bezierPathWithOvalInRect:circle];

        CGContextSaveGState(ctx);
        [clip addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = { 0.91f, 0.915f, 0.925f, 1.0f, 0.79f, 0.80f, 0.825f, 1.0f };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        // Classic silver-grey artist bust silhouette
        [[UIColor colorWithWhite:0.48f alpha:0.86f] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(14.5f, 9.5f, 11.0f, 11.0f)] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(8.5f, 22.5f, 23.0f, 14.0f) cornerRadius:9.0f] fill];
        CGContextRestoreGState(ctx);

        [[UIColor colorWithWhite:0.0f alpha:0.22f] setStroke];
        clip.lineWidth = 0.65f;
        [clip stroke];

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static UIImage *CM6MoreTileIcon(NSInteger kind) {
    // kind: 0=Genre, 1=Composer, 2=Compilation, 3=ShuffleAll, 4=SleepTimer, 5=Generic
    static UIImage *cache[6] = { nil, nil, nil, nil, nil, nil };
    if (kind < 0 || kind > 5) kind = 5;
    if (cache[kind]) return cache[kind];

    CGSize sz = CGSizeMake(34.0f, 34.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect bounds = CGRectInset(CGRectMake(0.0f, 0.0f, sz.width, sz.height), 0.5f, 0.5f);
    UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:6.0f];

    CGContextSaveGState(ctx);
    [clip addClip];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[8] = { 0.915f, 0.920f, 0.930f, 1.0f, 0.795f, 0.805f, 0.830f, 1.0f };
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
    CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    [[UIColor colorWithWhite:1.0f alpha:0.65f] setFill];
    CGContextFillRect(ctx, CGRectMake(0.0f, 0.5f, sz.width, 1.0f));

    UIColor *glyph = [UIColor colorWithWhite:0.42f alpha:0.95f];
    [glyph setFill];
    [glyph setStroke];
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    if (kind == 0) {
        // Genre: beamed eighth notes
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.0f, 20.5f, 6.2f, 4.8f)] fill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(18.0f, 18.5f, 6.2f, 4.8f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(12.6f, 10.0f, 1.6f, 12.2f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(22.6f, 8.2f, 1.6f, 12.2f)] fill];
        CGMutablePathRef b = CGPathCreateMutable();
        CGPathMoveToPoint(b, NULL, 12.6f, 10.0f);
        CGPathAddLineToPoint(b, NULL, 24.2f, 8.0f);
        CGPathAddLineToPoint(b, NULL, 24.2f, 10.8f);
        CGPathAddLineToPoint(b, NULL, 12.6f, 12.8f);
        CGPathCloseSubpath(b);
        CGContextAddPath(ctx, b);
        CGContextFillPath(ctx);
        CGPathRelease(b);
    } else if (kind == 1) {
        // Composer: classic music staff lines + note
        for (int i = 0; i < 4; i++) {
            CGContextFillRect(ctx, CGRectMake(7.0f, 10.0f + i * 4.5f, 20.0f, 1.0f));
        }
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(12.0f, 16.5f, 7.0f, 5.2f)] fill];
        [[UIBezierPath bezierPathWithRect:CGRectMake(17.5f, 8.0f, 1.7f, 11.0f)] fill];
    } else if (kind == 2) {
        // Compilations: stacked records/cards
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(10.0f, 7.5f, 14.0f, 3.0f) cornerRadius:1.2f] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(8.0f, 11.5f, 18.0f, 3.0f) cornerRadius:1.2f] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(7.0f, 15.5f, 20.0f, 11.0f) cornerRadius:2.5f] fill];
    } else if (kind == 3) {
        // Shuffle All: crisp crossed arrows
        CGContextSetLineWidth(ctx, 1.8f);
        CGMutablePathRef p1 = CGPathCreateMutable();
        CGPathMoveToPoint(p1, NULL, 8.0f, 22.0f);
        CGPathAddLineToPoint(p1, NULL, 11.5f, 22.0f);
        CGPathAddCurveToPoint(p1, NULL, 15.0f, 22.0f, 16.0f, 12.0f, 20.0f, 12.0f);
        CGPathAddLineToPoint(p1, NULL, 25.0f, 12.0f);
        CGContextAddPath(ctx, p1);
        CGContextStrokePath(ctx);
        CGPathRelease(p1);

        CGMutablePathRef p2 = CGPathCreateMutable();
        CGPathMoveToPoint(p2, NULL, 8.0f, 12.0f);
        CGPathAddLineToPoint(p2, NULL, 11.5f, 12.0f);
        CGPathAddCurveToPoint(p2, NULL, 15.0f, 12.0f, 16.0f, 22.0f, 20.0f, 22.0f);
        CGPathAddLineToPoint(p2, NULL, 25.0f, 22.0f);
        CGContextAddPath(ctx, p2);
        CGContextStrokePath(ctx);
        CGPathRelease(p2);

        CGMutablePathRef a1 = CGPathCreateMutable();
        CGPathMoveToPoint(a1, NULL, 22.5f, 9.5f);
        CGPathAddLineToPoint(a1, NULL, 25.8f, 12.0f);
        CGPathAddLineToPoint(a1, NULL, 22.5f, 14.5f);
        CGContextAddPath(ctx, a1);
        CGContextStrokePath(ctx);
        CGPathRelease(a1);

        CGMutablePathRef a2 = CGPathCreateMutable();
        CGPathMoveToPoint(a2, NULL, 22.5f, 19.5f);
        CGPathAddLineToPoint(a2, NULL, 25.8f, 22.0f);
        CGPathAddLineToPoint(a2, NULL, 22.5f, 24.5f);
        CGContextAddPath(ctx, a2);
        CGContextStrokePath(ctx);
        CGPathRelease(a2);
    } else if (kind == 4) {
        // Sleep Timer: classic clock face
        CGContextSetLineWidth(ctx, 1.8f);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(8.5f, 8.5f, 17.0f, 17.0f));
        CGContextMoveToPoint(ctx, 17.0f, 17.0f);
        CGContextAddLineToPoint(ctx, 17.0f, 12.0f);
        CGContextMoveToPoint(ctx, 17.0f, 17.0f);
        CGContextAddLineToPoint(ctx, 21.5f, 19.0f);
        CGContextStrokePath(ctx);
    } else {
        // Generic classic list bars
        for (int i = 0; i < 3; i++) {
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(8.5f, 10.0f + i * 6.0f, 17.0f, 2.5f) cornerRadius:1.2f] fill];
        }
    }
    CGContextRestoreGState(ctx);

    [[UIColor colorWithWhite:0.0f alpha:0.22f] setStroke];
    clip.lineWidth = 0.6f;
    [clip stroke];

    UIImage *res = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    cache[kind] = res;
    return res;
}

static UIImage *CM6AddPlaylistIconImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Neutral classic grey-white beveled tile matching the Genius / music placeholder palette
        CGSize sz = CGSizeMake(42.0f, 42.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGRect bounds = CGRectInset(CGRectMake(0.0f, 0.0f, sz.width, sz.height), 0.5f, 0.5f);
        UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:5.0f];

        CGContextSaveGState(ctx);
        [clip addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = { 0.91f, 0.915f, 0.925f, 1.0f, 0.79f, 0.80f, 0.825f, 1.0f };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, sz.height), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        [[UIColor colorWithWhite:1.0f alpha:0.65f] setFill];
        CGContextFillRect(ctx, CGRectMake(0.0f, 0.5f, sz.width, 1.0f));

        // Soft white bevel shadow under "+"
        [[UIColor colorWithWhite:1.0f alpha:0.75f] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(19.5f, 12.2f, 3.0f, 18.6f) cornerRadius:1.4f] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(11.7f, 20.0f, 18.6f, 3.0f) cornerRadius:1.4f] fill];

        // Classic neutral metallic grey "+" matching the musical note placeholder
        [[UIColor colorWithWhite:0.46f alpha:0.90f] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(19.5f, 11.4f, 3.0f, 18.6f) cornerRadius:1.4f] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(11.7f, 19.2f, 18.6f, 3.0f) cornerRadius:1.4f] fill];
        CGContextRestoreGState(ctx);

        [[UIColor colorWithWhite:0.0f alpha:0.22f] setStroke];
        clip.lineWidth = 0.6f;
        [clip stroke];

        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static UIImage *CM6PlaylistMosaicImage(NSArray *images) {
    CGSize sz = CGSizeMake(44.0f, 44.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    UIBezierPath *back2 = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(6.0f, 0.5f, 32.0f, 6.0f) cornerRadius:2.0f];
    [[UIColor colorWithRed:0.76f green:0.79f blue:0.84f alpha:0.95f] setFill];
    [back2 fill];
    [[UIColor colorWithWhite:0.0f alpha:0.18f] setStroke];
    back2.lineWidth = 0.5f;
    [back2 stroke];

    UIBezierPath *back1 = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.0f, 2.5f, 38.0f, 7.0f) cornerRadius:2.5f];
    [[UIColor colorWithRed:0.87f green:0.89f blue:0.92f alpha:0.98f] setFill];
    [back1 fill];
    [[UIColor colorWithWhite:0.0f alpha:0.20f] setStroke];
    back1.lineWidth = 0.5f;
    [back1 stroke];

    CGRect coverRect = CGRectMake(0.5f, 5.0f, 43.0f, 38.5f);
    UIBezierPath *clipPath = [UIBezierPath bezierPathWithRoundedRect:coverRect cornerRadius:4.0f];
    CGContextSaveGState(ctx);
    [clipPath addClip];

    [[UIColor colorWithWhite:0.86f alpha:1.0f] setFill];
    CGContextFillRect(ctx, coverRect);

    NSUInteger cnt = images ? images.count : 0;
    if (cnt == 0) {
        [CM6SongPlaceholderImage() drawInRect:coverRect];
    } else if (cnt == 1) {
        UIImage *im = [images objectAtIndex:0];
        [im drawInRect:coverRect];
    } else {
        CGFloat halfW = coverRect.size.width * 0.5f;
        CGFloat halfH = coverRect.size.height * 0.5f;
        CGFloat ox = coverRect.origin.x;
        CGFloat oy = coverRect.origin.y;
        CGRect quads[4];
        quads[0] = CGRectMake(ox, oy, halfW, halfH);
        quads[1] = CGRectMake(ox + halfW, oy, halfW, halfH);
        quads[2] = CGRectMake(ox, oy + halfH, halfW, halfH);
        quads[3] = CGRectMake(ox + halfW, oy + halfH, halfW, halfH);
        for (NSUInteger i = 0; i < 4; i++) {
            NSUInteger pick = i;
            while (pick >= cnt) pick -= cnt;
            UIImage *im = [images objectAtIndex:pick];
            [im drawInRect:quads[i]];
        }
        [[UIColor colorWithWhite:1.0f alpha:0.42f] setFill];
        CGContextFillRect(ctx, CGRectMake(ox + halfW - 0.25f, oy, 0.5f, coverRect.size.height));
        CGContextFillRect(ctx, CGRectMake(ox, oy + halfH - 0.25f, coverRect.size.width, 0.5f));
    }

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat glossComps[8] = { 1.0f, 1.0f, 1.0f, 0.24f, 1.0f, 1.0f, 1.0f, 0.0f };
    CGGradientRef gloss = CGGradientCreateWithColorComponents(cs, glossComps, NULL, 2);
    CGContextDrawLinearGradient(ctx, gloss,
                                CGPointMake(0.0f, coverRect.origin.y),
                                CGPointMake(0.0f, coverRect.origin.y + coverRect.size.height * 0.34f), 0);
    CGGradientRelease(gloss);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(ctx);

    [[UIColor colorWithWhite:0.0f alpha:0.26f] setStroke];
    clipPath.lineWidth = 0.6f;
    [clipPath stroke];

    UIImage *res = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return res;
}

static UIImage *CM6PlaylistPlaceholderImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6PlaylistMosaicImage(nil);
    });
    return img;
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
// RAM-Frugal, 60fps Pre-Scaled Media & Lyrics Cache (iPhone 4S 512MB RAM)
// ============================================================================
static void CM6EnhanceVisibleMediaCellsInView(UIView *root);

@interface CM6MediaCache : NSObject
@property (nonatomic, strong) NSCache *songArtCache;
@property (nonatomic, strong) NSCache *artistArtCache;
@property (nonatomic, strong) NSCache *largeArtCache;
@property (nonatomic, strong) NSCache *playlistMosaicCache;
@property (nonatomic, strong) NSCache *playlistSubtitleCache;
@property (nonatomic, strong) NSCache *playlistCountCache;
@property (nonatomic, strong) NSCache *lyricsCache;
@property (nonatomic, strong) NSArray *allSongsSnapshot;
@property (nonatomic, strong) NSArray *allSongSectionsSnapshot;
@property (nonatomic, strong) NSDictionary *songsByTitleSnapshot;
@property (nonatomic, assign) BOOL songIndexLoading;
@property (nonatomic, strong) dispatch_queue_t mediaQueue;
@property (nonatomic, strong) dispatch_queue_t lyricsQueue;
+ (CM6MediaCache *)sharedCache;
- (void)ensureSongIndexLoaded;
- (MPMediaItem *)songForTitle:(NSString *)title subtitle:(NSString *)subtitle;
- (UIImage *)cachedArtForSong:(MPMediaItem *)item;
- (UIImage *)cachedAvatarForArtistItem:(MPMediaItem *)item;
- (UIImage *)cachedLargeArtForSong:(MPMediaItem *)item;
- (void)loadArtForSong:(MPMediaItem *)item coalesce:(BOOL)coalesce shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *img))completion;
- (void)loadAvatarForArtistItem:(MPMediaItem *)item coalesce:(BOOL)coalesce shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *img))completion;
- (void)loadLargeArtForSong:(MPMediaItem *)item completion:(void (^)(UIImage *img))completion;
- (void)loadPlaylistMeta:(MPMediaPlaylist *)playlist shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *mosaic, NSString *subtitle, NSUInteger songCount))completion;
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
        // Strict RAM budget: 96 pre-scaled 38x38pt (~22KB each) = ~2.1MB max!
        self.songArtCache = [[NSCache alloc] init];
        self.songArtCache.countLimit = 96;
        self.artistArtCache = [[NSCache alloc] init];
        self.artistArtCache.countLimit = 96;
        self.largeArtCache = [[NSCache alloc] init];
        self.largeArtCache.countLimit = 2;
        self.playlistMosaicCache = [[NSCache alloc] init];
        self.playlistMosaicCache.countLimit = 24;
        self.playlistSubtitleCache = [[NSCache alloc] init];
        self.playlistSubtitleCache.countLimit = 36;
        self.playlistCountCache = [[NSCache alloc] init];
        self.playlistCountCache.countLimit = 36;
        self.lyricsCache = [[NSCache alloc] init];
        self.lyricsCache.countLimit = 8;

        self.mediaQueue = dispatch_queue_create("com.solidglass.classicmusic6.media", DISPATCH_QUEUE_SERIAL);
        self.lyricsQueue = dispatch_queue_create("com.solidglass.classicmusic6.lyrics", DISPATCH_QUEUE_SERIAL);

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onLibraryChanged:) name:MPMediaLibraryDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(onMemoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
        [nc addObserver:self selector:@selector(onDidEnterBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    }
    return self;
}

- (void)onLibraryChanged:(NSNotification *)note {
    [self.playlistMosaicCache removeAllObjects];
    [self.playlistSubtitleCache removeAllObjects];
    [self.playlistCountCache removeAllObjects];
    self.allSongsSnapshot = nil;
    self.allSongSectionsSnapshot = nil;
    self.songsByTitleSnapshot = nil;
    self.songIndexLoading = NO;
}

- (void)ensureSongIndexLoaded {
    if (self.allSongsSnapshot || self.songIndexLoading) return;
    self.songIndexLoading = YES;
    dispatch_async(self.mediaQueue, ^{
        @autoreleasepool {
            NSArray *items = nil;
            NSArray *sections = nil;
            NSMutableDictionary *byTitle = [NSMutableDictionary dictionary];
            @try {
                MPMediaQuery *q = [MPMediaQuery songsQuery];
                items = [q items];
                sections = [q itemSections];
                for (MPMediaItem *it in items) {
                    id tObj = [it valueForProperty:MPMediaItemPropertyTitle];
                    if (![tObj isKindOfClass:[NSString class]]) continue;
                    NSString *key = [[(NSString *)tObj stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
                    if (key.length == 0) continue;
                    id existing = [byTitle objectForKey:key];
                    if (!existing) {
                        [byTitle setObject:it forKey:key];
                    } else if ([existing isKindOfClass:[NSMutableArray class]]) {
                        [(NSMutableArray *)existing addObject:it];
                    } else {
                        NSMutableArray *arr = [NSMutableArray arrayWithObjects:existing, it, nil];
                        [byTitle setObject:arr forKey:key];
                    }
                }
            } @catch (NSException *e) {
            }
            NSArray *finalItems = items ? items : [NSArray array];
            NSArray *finalSecs = sections ? sections : [NSArray array];
            NSDictionary *finalMap = [NSDictionary dictionaryWithDictionary:byTitle];
            dispatch_async(dispatch_get_main_queue(), ^{
                self.allSongsSnapshot = finalItems;
                self.allSongSectionsSnapshot = finalSecs;
                self.songsByTitleSnapshot = finalMap;
                self.songIndexLoading = NO;
                for (UIWindow *win in [[UIApplication sharedApplication] windows]) {
                    CM6EnhanceVisibleMediaCellsInView(win);
                }
            });
        }
    });
}

- (MPMediaItem *)songForTitle:(NSString *)title subtitle:(NSString *)subtitle {
    if (title.length == 0) return nil;
    if (!self.songsByTitleSnapshot) {
        [self ensureSongIndexLoaded];
        return nil;
    }
    NSString *key = [[title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if (key.length == 0) return nil;
    id hit = [self.songsByTitleSnapshot objectForKey:key];
    if (!hit) return nil;
    if ([hit isKindOfClass:[MPMediaItem class]]) return (MPMediaItem *)hit;
    if ([hit isKindOfClass:[NSArray class]]) {
        NSArray *arr = (NSArray *)hit;
        if (arr.count == 0) return nil;
        if (subtitle.length > 0) {
            NSString *lowSub = [subtitle lowercaseString];
            for (MPMediaItem *it in arr) {
                id artObj = [it valueForProperty:MPMediaItemPropertyArtist];
                id albObj = [it valueForProperty:MPMediaItemPropertyAlbumTitle];
                if ([artObj isKindOfClass:[NSString class]] && [(NSString *)artObj length] > 0 &&
                    [lowSub rangeOfString:[(NSString *)artObj lowercaseString]].location != NSNotFound) {
                    return it;
                }
                if ([albObj isKindOfClass:[NSString class]] && [(NSString *)albObj length] > 0 &&
                    [lowSub rangeOfString:[(NSString *)albObj lowercaseString]].location != NSNotFound) {
                    return it;
                }
            }
        }
        return [arr objectAtIndex:0];
    }
    return nil;
}

- (void)onDidEnterBackground:(NSNotification *)note {
    [self.largeArtCache removeAllObjects];
}

- (void)onMemoryWarning:(NSNotification *)note {
    [self.songArtCache removeAllObjects];
    [self.artistArtCache removeAllObjects];
    [self.largeArtCache removeAllObjects];
    [self.playlistMosaicCache removeAllObjects];
    [self.lyricsCache removeAllObjects];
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

- (UIImage *)cachedAvatarForArtistItem:(MPMediaItem *)item {
    id key = [self cacheKeyForSong:item];
    if (!key) return nil;
    id cached = [self.artistArtCache objectForKey:key];
    if ([cached isKindOfClass:[UIImage class]]) return (UIImage *)cached;
    return nil;
}

- (void)loadAvatarForArtistItem:(MPMediaItem *)item coalesce:(BOOL)coalesce shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *img))completion {
    if (!item || !completion) return;
    id key = [self cacheKeyForSong:item];
    if (!key) {
        completion(CM6ArtistPlaceholderImage());
        return;
    }
    id cached = [self.artistArtCache objectForKey:key];
    if (cached) {
        completion([cached isKindOfClass:[UIImage class]] ? (UIImage *)cached : CM6ArtistPlaceholderImage());
        return;
    }
    void (^enqueueBlock)(void) = ^{
        if (shouldDecode && !shouldDecode()) return;
        dispatch_async(self.mediaQueue, ^{
            @autoreleasepool {
                if (shouldDecode && !shouldDecode()) return;
                id existing = [self.artistArtCache objectForKey:key];
                if (existing) {
                    UIImage *hit = [existing isKindOfClass:[UIImage class]] ? (UIImage *)existing : CM6ArtistPlaceholderImage();
                    dispatch_async(dispatch_get_main_queue(), ^{ completion(hit); });
                    return;
                }
                UIImage *decoded = nil;
                @try {
                    MPMediaItemArtwork *art = [item valueForProperty:MPMediaItemPropertyArtwork];
                    if (art) {
                        UIImage *raw = [art imageWithSize:CGSizeMake(40.0f, 40.0f)];
                        if (raw) decoded = CM6RenderCircularAvatar(raw, 40.0f);
                    }
                } @catch (NSException *e) {
                }
                if (decoded) [self.artistArtCache setObject:decoded forKey:key];
                else [self.artistArtCache setObject:[NSNull null] forKey:key];
                UIImage *finalImg = decoded ? decoded : CM6ArtistPlaceholderImage();
                dispatch_async(dispatch_get_main_queue(), ^{ completion(finalImg); });
            }
        });
    };
    if (coalesce) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.016 * NSEC_PER_SEC)), dispatch_get_main_queue(), enqueueBlock);
    } else {
        enqueueBlock();
    }
}

- (UIImage *)cachedLargeArtForSong:(MPMediaItem *)item {
    id key = [self cacheKeyForSong:item];
    if (!key) return nil;
    id cached = [self.largeArtCache objectForKey:key];
    if ([cached isKindOfClass:[UIImage class]]) return (UIImage *)cached;
    return nil;
}

- (void)loadArtForSong:(MPMediaItem *)item coalesce:(BOOL)coalesce shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *img))completion {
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

    void (^enqueueBlock)(void) = ^{
        if (shouldDecode && !shouldDecode()) return;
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
                        UIImage *rawImg = [art imageWithSize:CGSizeMake(40.0f, 40.0f)];
                        if (rawImg) {
                            // Explicitly downsample & bake 4.5pt rounded corners + border on background queue:
                            // Exact 40x40pt (80x80px @2x) ~25KB RAM per image & zero CA offscreen masking = 60fps!
                            decoded = CM6RenderRoundedThumb(rawImg, 40.0f, 4.5f, YES);
                        }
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
    };

    if (coalesce) {
        // 16ms (1-frame) micro-coalesce: instantaneous on normal scroll, skips offscreen cells during fast flings
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.016 * NSEC_PER_SEC)), dispatch_get_main_queue(), enqueueBlock);
    } else {
        enqueueBlock();
    }
}

- (void)loadLargeArtForSong:(MPMediaItem *)item completion:(void (^)(UIImage *img))completion {
    if (!completion) return;
    if (!item) {
        completion(CM6LargePlaceholderArtworkImage());
        return;
    }
    id key = [self cacheKeyForSong:item];
    if (key) {
        id hit = [self.largeArtCache objectForKey:key];
        if (hit) {
            completion([hit isKindOfClass:[UIImage class]] ? (UIImage *)hit : CM6LargePlaceholderArtworkImage());
            return;
        }
    }
    dispatch_async(self.mediaQueue, ^{
        @autoreleasepool {
            UIImage *artImg = nil;
            @try {
                MPMediaItemArtwork *art = [item valueForProperty:MPMediaItemPropertyArtwork];
                if (art) artImg = [art imageWithSize:CGSizeMake(320.0f, 320.0f)];
            } @catch (NSException *e) {
            }
            if (key) {
                if (artImg) [self.largeArtCache setObject:artImg forKey:key];
                else [self.largeArtCache setObject:[NSNull null] forKey:key];
            }
            UIImage *finalImg = artImg ? artImg : CM6LargePlaceholderArtworkImage();
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(finalImg);
            });
        }
    });
}

- (void)loadPlaylistMeta:(MPMediaPlaylist *)playlist shouldDecode:(BOOL (^)(void))shouldDecode completion:(void (^)(UIImage *mosaic, NSString *subtitle, NSUInteger songCount))completion {
    if (!playlist || !completion) return;
    id key = [playlist isKindOfClass:[MPMediaPlaylist class]]
        ? [playlist valueForProperty:MPMediaPlaylistPropertyPersistentID]
        : nil;
    if (!key) key = [NSString stringWithFormat:@"%p", playlist];

    UIImage *cachedImg = [self.playlistMosaicCache objectForKey:key];
    NSString *cachedSub = [self.playlistSubtitleCache objectForKey:key];
    NSNumber *cachedCnt = [self.playlistCountCache objectForKey:key];
    if (cachedImg && cachedSub && cachedCnt) {
        completion(cachedImg, cachedSub, [cachedCnt unsignedIntegerValue]);
        return;
    }

    dispatch_async(self.mediaQueue, ^{
        @autoreleasepool {
            if (shouldDecode && !shouldDecode()) return;
            UIImage *hitImg = [self.playlistMosaicCache objectForKey:key];
            NSString *hitSub = [self.playlistSubtitleCache objectForKey:key];
            NSNumber *hitCnt = [self.playlistCountCache objectForKey:key];
            if (hitImg && hitSub && hitCnt) {
                NSUInteger cVal = [hitCnt unsignedIntegerValue];
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(hitImg, hitSub, cVal);
                });
                return;
            }

            NSArray *items = nil;
            @try {
                items = playlist.items;
            } @catch (NSException *e) {
            }
            NSUInteger cnt = items ? items.count : 0;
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
            [self.playlistCountCache setObject:[NSNumber numberWithUnsignedInteger:cnt] forKey:key];

            dispatch_async(dispatch_get_main_queue(), ^{
                completion(mosaic, sub, cnt);
            });
        }
    });
}

@end

static UIImage *CM6VolumeSpeakerIconImage(BOOL loud) {
    static UIImage *imgLow = nil;
    static UIImage *imgHigh = nil;
    if (!loud && imgLow) return imgLow;
    if (loud && imgHigh) return imgHigh;

    CGSize sz = CGSizeMake(16.0f, 14.0f);
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIColor *col = loud
        ? [UIColor colorWithWhite:0.88f alpha:0.95f]
        : [UIColor colorWithWhite:0.78f alpha:0.88f];
    [col setFill];
    [col setStroke];

    // Classic iOS 6 speaker silhouette
    CGFloat ox = loud ? 0.5f : 3.5f;
    CGMutablePathRef spk = CGPathCreateMutable();
    CGPathMoveToPoint(spk, NULL, ox, 5.0f);
    CGPathAddLineToPoint(spk, NULL, ox + 2.8f, 5.0f);
    CGPathAddLineToPoint(spk, NULL, ox + 6.4f, 2.0f);
    CGPathAddLineToPoint(spk, NULL, ox + 6.4f, 12.0f);
    CGPathAddLineToPoint(spk, NULL, ox + 2.8f, 9.0f);
    CGPathAddLineToPoint(spk, NULL, ox, 9.0f);
    CGPathCloseSubpath(spk);
    CGContextAddPath(ctx, spk);
    CGContextFillPath(ctx);
    CGPathRelease(spk);

    if (loud) {
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineWidth(ctx, 1.35f);
        CGContextAddArc(ctx, ox + 6.8f, 7.0f, 3.0f, -0.78f, 0.78f, 0);
        CGContextStrokePath(ctx);
        CGContextAddArc(ctx, ox + 6.8f, 7.0f, 5.6f, -0.82f, 0.82f, 0);
        CGContextStrokePath(ctx);
        CGContextAddArc(ctx, ox + 6.8f, 7.0f, 8.0f, -0.82f, 0.82f, 0);
        CGContextStrokePath(ctx);
    }

    UIImage *res = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (loud) imgHigh = res;
    else imgLow = res;
    return res;
}

static UIImage *CM6VolumeTrackMinImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Classic iOS 6 brushed silver/platinum metallic filled volume track (replaces bright blue!)
        CGSize sz = CGSizeMake(14.0f, 9.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGRect r = CGRectInset(CGRectMake(0.0f, 0.5f, sz.width, 8.0f), 0.25f, 0.25f);
        UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:3.75f];

        CGContextSaveGState(ctx);
        [pill addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[12] = {
            0.94f, 0.95f, 0.97f, 1.0f,
            0.80f, 0.82f, 0.86f, 1.0f,
            0.66f, 0.69f, 0.74f, 1.0f
        };
        CGFloat locs[3] = { 0.0f, 0.50f, 1.0f };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, locs, 3);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, r.origin.y), CGPointMake(0.0f, CGRectGetMaxY(r)), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        [[UIColor colorWithWhite:1.0f alpha:0.60f] setFill];
        CGContextFillRect(ctx, CGRectMake(r.origin.x, r.origin.y, r.size.width, 1.0f));
        CGContextRestoreGState(ctx);

        [[UIColor colorWithWhite:0.0f alpha:0.45f] setStroke];
        pill.lineWidth = 0.5f;
        [pill stroke];

        UIImage *raw = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        img = [raw resizableImageWithCapInsets:UIEdgeInsetsMake(0.0f, 5.0f, 0.0f, 5.0f)];
    });
    return img;
}

static UIImage *CM6VolumeTrackMaxImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Classic recessed dark iOS 6 metallic trough
        CGSize sz = CGSizeMake(14.0f, 9.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGRect r = CGRectInset(CGRectMake(0.0f, 0.5f, sz.width, 8.0f), 0.25f, 0.25f);
        UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:3.75f];

        CGContextSaveGState(ctx);
        [pill addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = {
            0.05f, 0.06f, 0.08f, 0.96f,
            0.16f, 0.18f, 0.21f, 0.96f
        };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, r.origin.y), CGPointMake(0.0f, CGRectGetMaxY(r)), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);
        CGContextRestoreGState(ctx);

        [[UIColor colorWithWhite:1.0f alpha:0.20f] setStroke];
        pill.lineWidth = 0.5f;
        [pill stroke];

        UIImage *raw = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        img = [raw resizableImageWithCapInsets:UIEdgeInsetsMake(0.0f, 5.0f, 0.0f, 5.0f)];
    });
    return img;
}

static UIImage *CM6VolumeThumbKnobImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Compensates for iOS 6 UISlider's +2pt vertical thumb offset so the round chrome knob
        // sits dead-center on the 8pt silver volume track!
        CGSize sz = CGSizeMake(22.0f, 24.0f);
        UIGraphicsBeginImageContextWithOptions(sz, NO, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        UIImage *knob = CM6ClassicChromeKnobImage(19.0f);
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeMake(0.0f, 1.0f), 2.0f, [UIColor colorWithWhite:0.0f alpha:0.55f].CGColor);
        [knob drawInRect:CGRectMake(1.5f, 0.5f, 19.0f, 19.0f)];
        CGContextRestoreGState(ctx);
        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

static void CM6PlayerSkipTrackDirect(int delta) {
    id p = CM6ActivePlayer();
    if (!p) return;
    @try {
        if (delta < 0) {
            if ([p respondsToSelector:@selector(changePlaybackIndexBy:deltaType:ignoreElapsedTime:allowSkippingUnskippableContent:)]) {
                [p changePlaybackIndexBy:delta deltaType:0 ignoreElapsedTime:YES allowSkippingUnskippableContent:YES];
                return;
            }
            if ([p respondsToSelector:@selector(changePlaybackIndexBy:deltaType:ignoreElapsedTime:)]) {
                [p changePlaybackIndexBy:delta deltaType:0 ignoreElapsedTime:YES];
                return;
            }
            id beforeItem = [p respondsToSelector:@selector(currentItem)] ? [p currentItem] : nil;
            if ([p respondsToSelector:@selector(setCurrentTime:)]) {
                [p setCurrentTime:0.0];
            }
            if ([p respondsToSelector:@selector(changePlaybackIndexBy:)]) {
                [p changePlaybackIndexBy:-1];
                id afterItem = [p respondsToSelector:@selector(currentItem)] ? [p currentItem] : nil;
                if (beforeItem && afterItem == beforeItem) {
                    [p changePlaybackIndexBy:-1];
                }
            }
            return;
        }
        if ([p respondsToSelector:@selector(changePlaybackIndexBy:)]) {
            [p changePlaybackIndexBy:delta];
        }
    } @catch (NSException *e) {
    }
}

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
        [UIView animateWithDuration:0.10 animations:^{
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
    [UIView animateWithDuration:0.08 animations:^{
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
    [UIView animateWithDuration:0.12 animations:^{
        self.knobView.transform = CGAffineTransformIdentity;
    }];
    if (self.onValueCommitted) {
        self.onValueCommitted(self.value);
    }
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    self.isDragging = NO;
    [UIView animateWithDuration:0.12 animations:^{
        self.knobView.transform = CGAffineTransformIdentity;
    }];
}

@end

// ============================================================================
// Real-Time Precision Synced Lyrics Engine (LRC + Enhanced LRC + 2-Pt Auto-Sync)
// ============================================================================
@interface CM6LyricWord : NSObject
@property (nonatomic, assign) double timeSeconds;
@property (nonatomic, assign) NSUInteger charLocation;
@property (nonatomic, assign) NSUInteger charLength;
@end

@implementation CM6LyricWord
@end

@interface CM6LyricLine : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) double timeSeconds;
@property (nonatomic, assign) double endTimeSeconds;
@property (nonatomic, assign) double weight;
@property (nonatomic, assign) CGFloat cachedHeight;
@property (nonatomic, strong) NSArray *words; // Optional Enhanced LRC <mm:ss.xx> spans
@end

@implementation CM6LyricLine
@end

@interface CM6ParsedLyricsBundle : NSObject
@property (nonatomic, strong) NSArray *lines;
@property (nonatomic, assign) BOOL isExactLRC;
@property (nonatomic, assign) double parsedDuration;
@end

@implementation CM6ParsedLyricsBundle
@end

static NSString *const kCM6LyricSyncPrefsPath = @"/var/mobile/Library/Preferences/com.solidglass.classicmusic6.lyricsync.plist";

static void CM6ReadSavedSyncForTrackKey(NSString *trackKey, double *outOffset, double *outScale) {
    if (outOffset) *outOffset = 0.0;
    if (outScale) *outScale = 1.0;
    if (trackKey.length == 0) return;
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kCM6LyricSyncPrefsPath];
    id val = [d objectForKey:trackKey];
    if ([val isKindOfClass:[NSNumber class]]) {
        double v = [(NSNumber *)val doubleValue];
        if (isfinite(v) && fabs(v) < 600.0 && outOffset) *outOffset = v;
    } else if ([val isKindOfClass:[NSDictionary class]]) {
        NSDictionary *sub = (NSDictionary *)val;
        id offObj = [sub objectForKey:@"offset"];
        id sclObj = [sub objectForKey:@"scale"];
        if ([offObj isKindOfClass:[NSNumber class]]) {
            double v = [(NSNumber *)offObj doubleValue];
            if (isfinite(v) && fabs(v) < 600.0 && outOffset) *outOffset = v;
        }
        if ([sclObj isKindOfClass:[NSNumber class]]) {
            double s = [(NSNumber *)sclObj doubleValue];
            if (isfinite(s) && s >= 0.60 && s <= 1.60 && outScale) *outScale = s;
        }
    }
}

static void CM6SaveSyncForTrackKey(NSString *trackKey, double offset, double scale) {
    if (trackKey.length == 0 || !isfinite(offset) || !isfinite(scale)) return;
    NSString *keyCopy = [trackKey copy];
    double clampedScale = MAX(0.60, MIN(1.60, scale));
    dispatch_async([CM6MediaCache sharedCache].lyricsQueue, ^{
        @autoreleasepool {
            NSDictionary *cur = [NSDictionary dictionaryWithContentsOfFile:kCM6LyricSyncPrefsPath];
            NSMutableDictionary *d = cur ? [cur mutableCopy] : [NSMutableDictionary dictionary];
            NSDictionary *entry = [NSDictionary dictionaryWithObjectsAndKeys:
                                   [NSNumber numberWithDouble:offset], @"offset",
                                   [NSNumber numberWithDouble:clampedScale], @"scale",
                                   nil];
            [d setObject:entry forKey:keyCopy];
            [d writeToFile:kCM6LyricSyncPrefsPath atomically:YES];
        }
    });
}

static NSString *CM6ReadTextFileAnyEncoding(NSString *path) {
    if (path.length == 0) return nil;
    NSError *err = nil;
    NSString *txt = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:&err];
    if (txt.length > 0) return txt;
    err = nil;
    txt = [NSString stringWithContentsOfFile:path encoding:NSUTF16StringEncoding error:&err];
    if (txt.length > 0) return txt;
    err = nil;
    NSStringEncoding usedEnc = NSUTF8StringEncoding;
    txt = [NSString stringWithContentsOfFile:path usedEncoding:&usedEnc error:&err];
    return (txt.length > 0) ? txt : nil;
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
        [candidates addObject:[NSString stringWithFormat:@"%@/%@ - %@.lrc", dir, title, artist]];
    }
    [candidates addObject:[NSString stringWithFormat:@"%@/%@.lrc", dir, title]];

    for (NSString *path in candidates) {
        if ([fm fileExistsAtPath:path]) {
            NSString *txt = CM6ReadTextFileAnyEncoding(path);
            if (txt.length > 0) return txt;
        }
    }

    // Case-insensitive match fallback inside /var/mobile/Media/Lyrics
    NSArray *files = [fm contentsOfDirectoryAtPath:dir error:nil];
    if (files.count > 0) {
        NSString *lowerTitle = [title lowercaseString];
        NSString *lowerArtist = artist ? [artist lowercaseString] : nil;
        NSString *bestMatch = nil;
        for (NSString *fname in files) {
            NSString *lf = [fname lowercaseString];
            if (![lf hasSuffix:@".lrc"]) continue;
            if ([lf rangeOfString:lowerTitle].location != NSNotFound) {
                if (lowerArtist.length > 0 && [lf rangeOfString:lowerArtist].location != NSNotFound) {
                    bestMatch = fname;
                    break;
                }
                if (!bestMatch) bestMatch = fname;
            }
        }
        if (bestMatch) {
            NSString *txt = CM6ReadTextFileAnyEncoding([dir stringByAppendingPathComponent:bestMatch]);
            if (txt.length > 0) return txt;
        }
    }
    return nil;
}

// Parses mm:ss, mm:ss.xx, mm:ss.xxx, mm:ss:xx, mm:ss,xx accurately
static BOOL CM6ParseLRCTimestampTag(NSString *tag, double *outSeconds) {
    if (tag.length < 4 || !outSeconds) return NO;
    unichar c0 = [tag characterAtIndex:0];
    if (c0 < '0' || c0 > '9') return NO;

    NSRange colonR = [tag rangeOfString:@":"];
    if (colonR.location == NSNotFound || colonR.location == 0 || colonR.location + 1 >= tag.length) return NO;

    NSString *mStr = [tag substringToIndex:colonR.location];
    NSString *rest = [tag substringFromIndex:(colonR.location + 1)];
    if (rest.length == 0) return NO;

    // Normalize comma or second colon (e.g. 01:23:45 or 01:23,45 -> 01:23.45)
    rest = [rest stringByReplacingOccurrencesOfString:@"," withString:@"."];
    rest = [rest stringByReplacingOccurrencesOfString:@":" withString:@"."];

    double mins = [mStr doubleValue];
    double secs = [rest doubleValue];
    if (!isfinite(mins) || !isfinite(secs) || mins < 0.0 || secs < 0.0 || secs >= 60.0) return NO;
    *outSeconds = mins * 60.0 + secs;
    return YES;
}

// Parses optional Enhanced LRC inline word timestamps: <00:12.34>Word <00:12.80>next
static NSString *CM6ParseEnhancedLRCWords(NSString *rawLineText, double lineStart, double offsetSec, NSArray **outWords) {
    if (outWords) *outWords = nil;
    if (rawLineText.length == 0 || [rawLineText rangeOfString:@"<"].location == NSNotFound) {
        return rawLineText;
    }

    NSMutableString *clean = [NSMutableString stringWithCapacity:rawLineText.length];
    NSMutableArray *words = [NSMutableArray array];
    NSUInteger len = rawLineText.length;
    NSUInteger i = 0;
    double pendingTime = lineStart;
    BOOL hasWordTag = NO;

    while (i < len) {
        unichar ch = [rawLineText characterAtIndex:i];
        if (ch == '<') {
            NSRange closeR = [rawLineText rangeOfString:@">" options:0 range:NSMakeRange(i + 1, len - i - 1)];
            if (closeR.location != NSNotFound) {
                NSString *tag = [rawLineText substringWithRange:NSMakeRange(i + 1, closeR.location - i - 1)];
                double tSec = 0.0;
                if (CM6ParseLRCTimestampTag(tag, &tSec)) {
                    pendingTime = MAX(0.0, tSec - offsetSec);
                    hasWordTag = YES;
                    i = closeR.location + 1;
                    continue;
                }
            }
        }
        NSUInteger segStart = i;
        while (i < len && [rawLineText characterAtIndex:i] != '<') {
            i++;
        }
        NSString *seg = [rawLineText substringWithRange:NSMakeRange(segStart, i - segStart)];
        if (seg.length > 0) {
            NSUInteger loc = clean.length;
            [clean appendString:seg];
            CM6LyricWord *w = [[CM6LyricWord alloc] init];
            w.timeSeconds = pendingTime;
            w.charLocation = loc;
            w.charLength = seg.length;
            [words addObject:w];
        }
    }

    if (!hasWordTag || words.count < 2) {
        return rawLineText;
    }

    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString *trimmed = [clean stringByTrimmingCharactersInSet:ws];
    if (trimmed.length == 0) return @"";

    // Adjust word locations if leading whitespace was trimmed
    NSRange trimRange = [clean rangeOfString:trimmed];
    if (trimRange.location != NSNotFound && trimRange.location > 0) {
        NSUInteger shift = trimRange.location;
        for (CM6LyricWord *w in words) {
            if (w.charLocation >= shift) {
                w.charLocation -= shift;
            } else {
                NSUInteger diff = shift - w.charLocation;
                w.charLocation = 0;
                w.charLength = (w.charLength > diff) ? (w.charLength - diff) : 0;
            }
            if (w.charLocation + w.charLength > trimmed.length) {
                w.charLength = (trimmed.length > w.charLocation) ? (trimmed.length - w.charLocation) : 0;
            }
        }
    }

    if (outWords) *outWords = words;
    return trimmed;
}

static BOOL CM6IsSectionHeaderLine(NSString *s) {
    if (s.length < 3 || s.length > 40) return NO;
    unichar first = [s characterAtIndex:0];
    unichar last = [s characterAtIndex:(s.length - 1)];
    if (first == '[' && last == ']') return YES;
    return NO;
}

static NSArray *CM6ParseLyrics(NSString *rawText, double duration, BOOL *outIsExactLRC) {
    if (outIsExactLRC) *outIsExactLRC = NO;
    if (rawText.length == 0) return nil;

    // Strip UTF-8 BOM if present
    if ([rawText characterAtIndex:0] == 0xFEFF) {
        rawText = [rawText substringFromIndex:1];
    }

    NSString *normalized = [rawText stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    normalized = [normalized stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
    NSArray *rawLines = [normalized componentsSeparatedByString:@"\n"];
    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];

    // Pass 0: Check standard LRC [offset:+/-ms] metadata tag
    double lrcOffsetSec = 0.0;
    for (NSString *line in rawLines) {
        NSString *s = [line stringByTrimmingCharactersInSet:ws];
        if (s.length < 9 || [s characterAtIndex:0] != '[') continue;
        NSString *low = [s lowercaseString];
        if ([low hasPrefix:@"[offset:"]) {
            NSRange closeR = [s rangeOfString:@"]"];
            if (closeR.location != NSNotFound && closeR.location > 8) {
                NSString *numStr = [[s substringWithRange:NSMakeRange(8, closeR.location - 8)] stringByTrimmingCharactersInSet:ws];
                double ms = [numStr doubleValue];
                if (isfinite(ms) && fabs(ms) < 600000.0) {
                    lrcOffsetSec = ms / 1000.0;
                }
            }
            break;
        }
    }

    // Pass 1: Exact LRC timestamps: [mm:ss.xxx], [mm:ss:xx], [mm:ss,xx], [mm:ss]
    NSMutableArray *allEvents = [NSMutableArray array]; // Includes empty break markers to compute endTimeSeconds
    NSUInteger lyricLineCount = 0;

    for (NSString *line in rawLines) {
        NSString *s = [line stringByTrimmingCharactersInSet:ws];
        if (s.length == 0) continue;

        NSMutableArray *times = [NSMutableArray array];
        NSUInteger pos = 0;
        while (pos < s.length && [s characterAtIndex:pos] == '[') {
            NSRange closeR = [s rangeOfString:@"]" options:0 range:NSMakeRange(pos, s.length - pos)];
            if (closeR.location == NSNotFound) break;
            NSString *tag = [s substringWithRange:NSMakeRange(pos + 1, closeR.location - pos - 1)];
            double tSec = 0.0;
            if (CM6ParseLRCTimestampTag(tag, &tSec)) {
                // Positive [offset:+500] shifts timestamps earlier by 0.5s per LRC standard
                double adjusted = MAX(0.0, tSec - lrcOffsetSec);
                [times addObject:[NSNumber numberWithDouble:adjusted]];
            }
            pos = closeR.location + 1;
        }

        if (times.count > 0) {
            NSString *rawContent = [[s substringFromIndex:pos] stringByTrimmingCharactersInSet:ws];
            for (NSNumber *tNum in times) {
                double tVal = [tNum doubleValue];
                NSArray *wordSpans = nil;
                NSString *cleanText = CM6ParseEnhancedLRCWords(rawContent, tVal, lrcOffsetSec, &wordSpans);
                CM6LyricLine *entry = [[CM6LyricLine alloc] init];
                entry.text = cleanText ? cleanText : @"";
                entry.timeSeconds = tVal;
                entry.endTimeSeconds = -1.0;
                entry.weight = 1.0;
                entry.words = wordSpans;
                [allEvents addObject:entry];
                if (entry.text.length > 0) lyricLineCount++;
            }
        }
    }

    if (lyricLineCount >= 2) {
        [allEvents sortUsingComparator:^NSComparisonResult(CM6LyricLine *a, CM6LyricLine *b) {
            if (a.timeSeconds < b.timeSeconds) return NSOrderedAscending;
            if (a.timeSeconds > b.timeSeconds) return NSOrderedDescending;
            return NSOrderedSame;
        }];

        // Resolve endTimeSeconds using next event (including empty instrumental break markers!)
        NSMutableArray *lrcEntries = [NSMutableArray arrayWithCapacity:lyricLineCount];
        NSUInteger totalEvents = allEvents.count;
        for (NSUInteger i = 0; i < totalEvents; i++) {
            CM6LyricLine *cur = [allEvents objectAtIndex:i];
            if (cur.text.length == 0) continue;
            if (i + 1 < totalEvents) {
                CM6LyricLine *nxt = [allEvents objectAtIndex:(i + 1)];
                if (nxt.timeSeconds > cur.timeSeconds) {
                    cur.endTimeSeconds = nxt.timeSeconds;
                }
            } else if (duration > cur.timeSeconds) {
                cur.endTimeSeconds = duration;
            }
            [lrcEntries addObject:cur];
        }

        if (outIsExactLRC) *outIsExactLRC = YES;
        return lrcEntries;
    }

    // Pass 2: Plain untimed lyrics -> Smart weighted vocal timing
    NSMutableArray *plainEntries = [NSMutableArray array];
    NSMutableArray *gapsBefore = [NSMutableArray array];
    double pendingGap = 0.0;
    double totalWeight = 0.0;

    for (NSString *line in rawLines) {
        NSString *s = [line stringByTrimmingCharactersInSet:ws];
        if (s.length == 0) {
            if (plainEntries.count > 0) {
                pendingGap += 1.80;
            }
            continue;
        }
        if (CM6IsSectionHeaderLine(s)) {
            if (plainEntries.count > 0) {
                pendingGap += 1.40;
            }
            continue;
        }
        NSArray *words = [s componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSUInteger wordCount = 0;
        for (NSString *w in words) {
            if (w.length > 0) wordCount++;
        }
        double wgt = 1.65 + 0.44 * (double)wordCount + 0.03 * (double)s.length;
        if (wgt < 2.0) wgt = 2.0;
        if (wgt > 10.5) wgt = 10.5;

        CM6LyricLine *entry = [[CM6LyricLine alloc] init];
        entry.text = s;
        entry.weight = wgt;
        entry.endTimeSeconds = -1.0;
        [plainEntries addObject:entry];
        [gapsBefore addObject:[NSNumber numberWithDouble:pendingGap]];
        totalWeight += pendingGap + wgt;
        pendingGap = 0.0;
    }

    if (plainEntries.count == 0) return nil;

    double dur = (duration > 10.0) ? duration : (double)plainEntries.count * 3.5;
    double intro = MIN(14.0, dur * 0.08);
    double outro = MIN(12.0, dur * 0.07);
    double vocalSpan = MAX(10.0, dur - intro - outro);
    double cursor = 0.0;

    for (NSUInteger i = 0; i < plainEntries.count; i++) {
        CM6LyricLine *entry = [plainEntries objectAtIndex:i];
        double gap = [[gapsBefore objectAtIndex:i] doubleValue];
        cursor += gap;
        entry.timeSeconds = intro + (totalWeight > 0.0 ? (cursor / totalWeight) * vocalSpan : 0.0);
        cursor += entry.weight;
        entry.endTimeSeconds = intro + (totalWeight > 0.0 ? (cursor / totalWeight) * vocalSpan : 0.0);
    }

    return plainEntries;
}

// ============================================================================
// Real-Time Scrolling Lyrics View (60fps GPU-Smooth + Word-Level ELRC Highlight)
// ============================================================================
@protocol CM6LyricsViewDelegate <NSObject>
- (void)lyricsViewDidRequestSeekToTime:(double)seconds;
- (void)lyricsViewDidFinishLoading:(BOOL)hasLyrics;
@end

@interface CM6LyricsView : UIView <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, weak) id<CM6LyricsViewDelegate> delegate;
@property (nonatomic, strong) UIView *dimBackdrop;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *toastLabel;
@property (nonatomic, strong) UIFont *lyricFont;
@property (nonatomic, assign) CGFloat cachedHeightWidth;
@property (nonatomic, strong) NSArray *lines;
@property (nonatomic, copy) NSString *trackKey;
@property (nonatomic, assign) BOOL isExactLRC;
@property (nonatomic, assign) double userSyncOffset;
@property (nonatomic, assign) double userSyncScale;
@property (nonatomic, assign) BOOL hasCalibAnchor1;
@property (nonatomic, assign) double calibAnchor1Elapsed;
@property (nonatomic, assign) double calibAnchor1LineTime;
@property (nonatomic, assign) double lastPlaybackElapsed;
@property (nonatomic, assign) NSInteger activeIndex;
@property (nonatomic, assign) NSInteger lastWordHighlightIndex;
@property (nonatomic, assign) CFTimeInterval userScrollHoldUntil;
@property (nonatomic, assign) NSUInteger premeasureGeneration;
- (void)loadLyricsAsync:(NSString *)rawLyrics mediaItem:(MPMediaItem *)mediaItem duration:(double)duration trackKey:(NSString *)trackKey title:(NSString *)title artist:(NSString *)artist;
- (void)updatePlaybackElapsed:(double)elapsed animated:(BOOL)animated;
- (void)prepareForPresentationAtElapsed:(double)elapsed;
- (BOOL)hasLyrics;
@end

@implementation CM6LyricsView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.activeIndex = -1;
        self.lastWordHighlightIndex = -1;
        self.userSyncScale = 1.0;

        // Avoid offscreen GPU group-opacity FBO on PowerVR SGX543MP2 when fading lyrics!
        if ([self.layer respondsToSelector:@selector(setAllowsGroupOpacity:)]) {
            [self.layer setAllowsGroupOpacity:NO];
        }

        // Single consistent font prevents vertical reflow jitter during 60fps line transitions
        self.lyricFont = [UIFont fontWithName:@"HelveticaNeue-Bold" size:15.5f];
        if (!self.lyricFont) self.lyricFont = [UIFont boldSystemFontOfSize:15.5f];

        self.dimBackdrop = [[UIView alloc] initWithFrame:self.bounds];
        self.dimBackdrop.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.58f];
        self.dimBackdrop.alpha = 0.0f;
        self.dimBackdrop.userInteractionEnabled = NO;
        [self addSubview:self.dimBackdrop];

        self.tableView = [[UITableView alloc] initWithFrame:self.bounds style:UITableViewStylePlain];
        self.tableView.backgroundColor = [UIColor clearColor];
        self.tableView.opaque = NO;
        self.tableView.alpha = 0.0f;
        self.tableView.scrollsToTop = NO;
        self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        self.tableView.showsVerticalScrollIndicator = NO;
        self.tableView.showsHorizontalScrollIndicator = NO;
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        if ([self.tableView.layer respondsToSelector:@selector(setAllowsGroupOpacity:)]) {
            [self.tableView.layer setAllowsGroupOpacity:NO];
        }
        [self addSubview:self.tableView];

        self.toastLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.toastLabel.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.76f];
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

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.dimBackdrop.frame = self.bounds;
    BOOL sizeChanged = (fabsf((float)(self.tableView.frame.size.height - h)) > 1.0f ||
                        fabsf((float)(self.tableView.frame.size.width - w)) > 1.0f);
    self.tableView.frame = self.bounds;
    CGFloat padV = floorf((float)(h * 0.38f));
    if (fabsf((float)(self.tableView.contentInset.top - padV)) > 1.0f) {
        self.tableView.contentInset = UIEdgeInsetsMake(padV, 0.0f, padV, 0.0f);
        sizeChanged = YES;
    }
    self.toastLabel.frame = CGRectMake(floorf((float)((w - 180.0f) * 0.5f)), 10.0f, 180.0f, 22.0f);
    if (sizeChanged && h > 40.0f && self.lines && self.lines.count > 0 && CACurrentMediaTime() >= self.userScrollHoldUntil) {
        NSInteger rowToCenter = (self.activeIndex >= 0) ? self.activeIndex : 0;
        [self scrollRowToCenter:rowToCenter animated:NO];
    }
}

- (BOOL)hasLyrics {
    return (self.lines && self.lines.count > 0);
}

- (void)showToast:(NSString *)msg {
    self.toastLabel.text = msg;
    [UIView animateWithDuration:0.15 animations:^{
        self.toastLabel.alpha = 1.0f;
    } completion:^(BOOL finished) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.22 animations:^{
                self.toastLabel.alpha = 0.0f;
            }];
        });
    }];
}

- (void)premeasureSliceFromIndex:(NSUInteger)startIdx generation:(NSUInteger)gen maxWidth:(CGFloat)maxW {
    if (gen != self.premeasureGeneration || !self.lines || startIdx >= self.lines.count) return;
    NSUInteger endIdx = MIN(self.lines.count, startIdx + 24);
    UIFont *font = self.lyricFont;
    CGSize bound = CGSizeMake(maxW, 130.0f);
    for (NSUInteger i = startIdx; i < endIdx; i++) {
        CM6LyricLine *ln = [self.lines objectAtIndex:i];
        if (ln.cachedHeight <= 1.0f) {
            CGSize sz = [ln.text sizeWithFont:font constrainedToSize:bound lineBreakMode:NSLineBreakByWordWrapping];
            ln.cachedHeight = MAX(30.0f, ceilf((float)sz.height) + 14.0f);
        }
    }
    if (endIdx < self.lines.count) {
        __weak CM6LyricsView *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            CM6LyricsView *ss = weakSelf;
            if (ss) [ss premeasureSliceFromIndex:endIdx generation:gen maxWidth:maxW];
        });
    }
}

- (void)applyParsedBundle:(CM6ParsedLyricsBundle *)bundle savedOffset:(double)savedOffset savedScale:(double)savedScale {
    self.premeasureGeneration++;
    self.lines = bundle ? bundle.lines : nil;
    self.isExactLRC = bundle ? bundle.isExactLRC : NO;
    self.userSyncOffset = self.isExactLRC ? 0.0 : savedOffset;
    self.userSyncScale = self.isExactLRC ? 1.0 : savedScale;
    self.hasCalibAnchor1 = NO;
    self.activeIndex = -1;
    self.lastWordHighlightIndex = -1;
    BOOL has = (self.lines && self.lines.count > 0);
    if (has) {
        CGFloat maxW = MAX(180.0f, (self.tableView.bounds.size.width > 80.0f ? self.tableView.bounds.size.width : 320.0f) - 44.0f);
        self.cachedHeightWidth = maxW;
        NSUInteger gen = self.premeasureGeneration;
        __weak CM6LyricsView *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            CM6LyricsView *ss = weakSelf;
            if (ss) [ss premeasureSliceFromIndex:0 generation:gen maxWidth:maxW];
        });
    }
    [self.tableView reloadData];
    if (has) {
        [self.tableView setContentOffset:CGPointMake(0.0f, -self.tableView.contentInset.top) animated:NO];
    }
    if (self.delegate) {
        [self.delegate lyricsViewDidFinishLoading:has];
    }
}

- (void)prepareForPresentationAtElapsed:(double)elapsed {
    if (!self.lines || self.lines.count == 0) return;
    self.userScrollHoldUntil = 0.0;
    // Ensure any remaining unmeasured lines are cached once before reveal so tap-fade runs at locked 60fps
    CGFloat maxW = MAX(180.0f, (self.tableView.bounds.size.width > 80.0f ? self.tableView.bounds.size.width : 320.0f) - 44.0f);
    if (fabsf((float)(self.cachedHeightWidth - maxW)) > 1.0f) {
        self.cachedHeightWidth = maxW;
        for (CM6LyricLine *item in self.lines) item.cachedHeight = 0.0f;
    }
    UIFont *font = self.lyricFont;
    CGSize bound = CGSizeMake(maxW, 130.0f);
    for (CM6LyricLine *ln in self.lines) {
        if (ln.cachedHeight <= 1.0f) {
            CGSize sz = [ln.text sizeWithFont:font constrainedToSize:bound lineBreakMode:NSLineBreakByWordWrapping];
            ln.cachedHeight = MAX(30.0f, ceilf((float)sz.height) + 14.0f);
        }
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self updatePlaybackElapsed:elapsed animated:NO];
    [self.tableView layoutIfNeeded];
    [CATransaction commit];
}

- (void)loadLyricsAsync:(NSString *)rawLyrics mediaItem:(MPMediaItem *)mediaItem duration:(double)duration trackKey:(NSString *)trackKey title:(NSString *)title artist:(NSString *)artist {
    self.trackKey = trackKey;
    self.activeIndex = -1;
    self.lastWordHighlightIndex = -1;
    self.userScrollHoldUntil = 0.0;
    self.cachedHeightWidth = 0.0f;
    self.hasCalibAnchor1 = NO;

    id cachedObj = (trackKey.length > 0) ? [[CM6MediaCache sharedCache].lyricsCache objectForKey:trackKey] : nil;
    if ([cachedObj isKindOfClass:[CM6ParsedLyricsBundle class]]) {
        CM6ParsedLyricsBundle *bundle = (CM6ParsedLyricsBundle *)cachedObj;
        BOOL stalePlainDuration = (!bundle.isExactLRC && duration > 1.0 && fabs(bundle.parsedDuration - duration) > 2.0);
        if (!stalePlainDuration) {
            double savedOff = 0.0;
            double savedScl = 1.0;
            CM6ReadSavedSyncForTrackKey(trackKey, &savedOff, &savedScl);
            [self applyParsedBundle:bundle savedOffset:savedOff savedScale:savedScl];
            return;
        }
    }

    self.lines = nil;
    [self.tableView reloadData];

    NSString *keyCopy = [trackKey copy];
    NSString *rawCopy = [rawLyrics copy];
    NSString *titleCopy = [title copy];
    NSString *artistCopy = [artist copy];
    MPMediaItem *itemRef = mediaItem;
    __weak CM6LyricsView *weakSelf = self;

    dispatch_async([CM6MediaCache sharedCache].lyricsQueue, ^{
        @autoreleasepool {
            // Layer 1: External .lrc file
            NSString *source = CM6TryLoadExternalLRC(titleCopy, artistCopy);
            // Layer 2: Embedded lyrics passed from MPAVItem / MPMediaItem
            if (source.length == 0) source = rawCopy;
            // Layer 3: Background MPMediaItemPropertyLyrics + direct AVURLAsset ID3/MP4 lyrics read!
            if (source.length == 0 && itemRef) {
                @try {
                    id lObj = [itemRef valueForProperty:MPMediaItemPropertyLyrics];
                    if ([lObj isKindOfClass:[NSString class]] && [(NSString *)lObj length] > 0) {
                        source = (NSString *)lObj;
                    }
                } @catch (NSException *e) {}
                if (source.length == 0) {
                    @try {
                        id urlObj = [itemRef valueForProperty:MPMediaItemPropertyAssetURL];
                        Class avAssetCls = NSClassFromString(@"AVURLAsset");
                        if ([urlObj isKindOfClass:[NSURL class]] && avAssetCls && [avAssetCls respondsToSelector:@selector(URLAssetWithURL:options:)]) {
                            id asset = [avAssetCls URLAssetWithURL:(NSURL *)urlObj options:nil];
                            if (asset && [asset respondsToSelector:@selector(lyrics)]) {
                                id al = [asset lyrics];
                                if ([al isKindOfClass:[NSString class]] && [(NSString *)al length] > 0) {
                                    source = (NSString *)al;
                                }
                            }
                        }
                    } @catch (NSException *e) {}
                }
            }

            BOOL exact = NO;
            NSArray *parsed = CM6ParseLyrics(source, duration, &exact);
            double savedOff = 0.0;
            double savedScl = 1.0;
            CM6ReadSavedSyncForTrackKey(keyCopy, &savedOff, &savedScl);

            CM6ParsedLyricsBundle *bundle = nil;
            if (parsed && parsed.count > 0) {
                bundle = [[CM6ParsedLyricsBundle alloc] init];
                bundle.lines = parsed;
                bundle.isExactLRC = exact;
                bundle.parsedDuration = duration;
                // Only cache valid parsed lyrics (never poison cache with NSNull on async metadata race!)
                if (keyCopy.length > 0 && (exact || duration > 1.0)) {
                    [[CM6MediaCache sharedCache].lyricsCache setObject:bundle forKey:keyCopy];
                }
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                CM6LyricsView *ss = weakSelf;
                if (!ss || ![keyCopy isEqualToString:ss.trackKey]) return;
                [ss applyParsedBundle:bundle savedOffset:savedOff savedScale:savedScl];
            });
        }
    });
}

- (double)effectiveLyricTimeForElapsed:(double)elapsed {
    if (self.isExactLRC) {
        return elapsed + self.userSyncOffset;
    }
    return elapsed * self.userSyncScale + self.userSyncOffset;
}

- (void)scrollRowToCenter:(NSInteger)row animated:(BOOL)animated {
    if (row < 0 || !self.lines || row >= (NSInteger)self.lines.count) return;
    if (self.tableView.bounds.size.height < 20.0f) return;
    NSIndexPath *ip = [NSIndexPath indexPathForRow:row inSection:0];
    @try {
        [self.tableView scrollToRowAtIndexPath:ip
                              atScrollPosition:UITableViewScrollPositionMiddle
                                      animated:animated];
    } @catch (NSException *e) {
    }
}

- (void)applyWordHighlightToCell:(UITableViewCell *)cell line:(CM6LyricLine *)ln effectiveTime:(double)effTime {
    if (!cell || !ln || !ln.words || ln.words.count < 2) return;
    UILabel *lbl = (UILabel *)[cell.contentView viewWithTag:701];
    if (!lbl || ![lbl respondsToSelector:@selector(setAttributedText:)]) return;

    NSInteger wordIdx = -1;
    for (NSInteger i = (NSInteger)ln.words.count - 1; i >= 0; i--) {
        CM6LyricWord *w = [ln.words objectAtIndex:(NSUInteger)i];
        if (effTime >= w.timeSeconds - 0.03) {
            wordIdx = i;
            break;
        }
    }
    if (wordIdx == self.lastWordHighlightIndex && lbl.attributedText.length == ln.text.length) return;
    self.lastWordHighlightIndex = wordIdx;

    NSUInteger sungEnd = 0;
    if (wordIdx >= 0 && wordIdx < (NSInteger)ln.words.count) {
        CM6LyricWord *curW = [ln.words objectAtIndex:(NSUInteger)wordIdx];
        sungEnd = MIN(ln.text.length, curW.charLocation + curW.charLength);
    }

    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:ln.text];
    if (self.lyricFont) {
        [attr addAttribute:NSFontAttributeName
                     value:self.lyricFont
                     range:NSMakeRange(0, ln.text.length)];
    }
    if (sungEnd > 0) {
        [attr addAttribute:NSForegroundColorAttributeName
                     value:[UIColor whiteColor]
                     range:NSMakeRange(0, sungEnd)];
    }
    if (sungEnd < ln.text.length) {
        [attr addAttribute:NSForegroundColorAttributeName
                     value:[UIColor colorWithWhite:1.0f alpha:0.46f]
                     range:NSMakeRange(sungEnd, ln.text.length - sungEnd)];
    }
    lbl.attributedText = attr;
}

- (void)updatePlaybackElapsed:(double)elapsed animated:(BOOL)animated {
    self.lastPlaybackElapsed = elapsed;
    if (!self.lines || self.lines.count == 0) return;

    // Tiny 0.04s lead compensates for display pipeline so line highlights right on the beat
    double effectiveTime = [self effectiveLyricTimeForElapsed:elapsed];
    double lookupTime = effectiveTime + 0.04;

    // O(log N) binary search for exact active line
    NSInteger count = (NSInteger)self.lines.count;
    CM6LyricLine *firstLn = [self.lines objectAtIndex:0];
    NSInteger found = -1;
    if (lookupTime >= firstLn.timeSeconds) {
        NSInteger lo = 0;
        NSInteger hi = count - 1;
        while (lo <= hi) {
            NSInteger mid = lo + ((hi - lo) >> 1);
            CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)mid];
            if (ln.timeSeconds <= lookupTime) {
                found = mid;
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }
    }

    // Check instrumental break endTimeSeconds (e.g. empty [mm:ss.xx] line in LRC)
    if (found >= 0 && found < count) {
        CM6LyricLine *activeLn = [self.lines objectAtIndex:(NSUInteger)found];
        if (self.isExactLRC && activeLn.endTimeSeconds > activeLn.timeSeconds && effectiveTime > activeLn.endTimeSeconds + 0.10) {
            // Keep scroll position near next line but dim past line during instrumental interlude
            if (found + 1 < count) {
                CM6LyricLine *nextLn = [self.lines objectAtIndex:(NSUInteger)(found + 1)];
                if (nextLn.timeSeconds - activeLn.endTimeSeconds > 2.0) {
                    found = -1;
                }
            }
        }
    }

    if (found != self.activeIndex) {
        NSInteger prevActive = self.activeIndex;
        self.activeIndex = found;
        self.lastWordHighlightIndex = -1;

        BOOL isBigJump = (prevActive < 0 || found < 0 || labs(found - prevActive) > 4);
        BOOL smoothScroll = (animated && !isBigJump);

        if (CACurrentMediaTime() >= self.userScrollHoldUntil) {
            if (found >= 0) {
                [self scrollRowToCenter:found animated:smoothScroll];
            } else if (lookupTime < firstLn.timeSeconds) {
                [self scrollRowToCenter:0 animated:smoothScroll];
            }
        }

        NSArray *visible = [self.tableView indexPathsForVisibleRows];
        NSTimeInterval dur = smoothScroll ? 0.16 : 0.0;
        if (dur > 0.0) {
            [UIView animateWithDuration:dur animations:^{
                for (NSIndexPath *ip in visible) {
                    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
                    [self applyStyleToCell:cell row:ip.row activeRow:found];
                }
            }];
        } else {
            for (NSIndexPath *ip in visible) {
                UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
                [self applyStyleToCell:cell row:ip.row activeRow:found];
            }
        }
    }

    // Update Enhanced LRC word-by-word highlight on the active cell in real time
    if (found >= 0 && found < count) {
        CM6LyricLine *activeLn = [self.lines objectAtIndex:(NSUInteger)found];
        if (activeLn.words && activeLn.words.count >= 2) {
            NSIndexPath *ip = [NSIndexPath indexPathForRow:found inSection:0];
            UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
            if (cell) {
                [self applyWordHighlightToCell:cell line:activeLn effectiveTime:effectiveTime];
            }
        }
    }
}

- (void)applyStyleToCell:(UITableViewCell *)cell row:(NSInteger)row activeRow:(NSInteger)activeRow {
    if (!cell) return;
    UILabel *lbl = (UILabel *)[cell.contentView viewWithTag:701];
    if (!lbl) return;
    BOOL isActive = (row == activeRow);
    if (isActive) {
        lbl.textColor = [UIColor whiteColor];
        lbl.alpha = 1.0f;
    } else {
        // Restore plain text color if cell previously had word-by-word attributedText
        if (self.lines && row >= 0 && row < (NSInteger)self.lines.count) {
            CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)row];
            if (ln.words && ln.words.count >= 2) {
                lbl.text = ln.text;
            }
        }
        lbl.textColor = [UIColor colorWithWhite:1.0f alpha:0.92f];
        lbl.alpha = (activeRow >= 0 && row < activeRow) ? 0.34f : 0.48f;
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.lines ? (NSInteger)self.lines.count : 0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.lines || indexPath.row >= (NSInteger)self.lines.count) return 30.0f;
    CGFloat maxW = MAX(180.0f, tableView.bounds.size.width - 44.0f);
    if (fabsf((float)(self.cachedHeightWidth - maxW)) > 1.0f) {
        self.cachedHeightWidth = maxW;
        for (CM6LyricLine *item in self.lines) {
            item.cachedHeight = 0.0f;
        }
    }
    CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)indexPath.row];
    if (ln.cachedHeight > 1.0f) return ln.cachedHeight;
    CGSize sz = [ln.text sizeWithFont:self.lyricFont constrainedToSize:CGSizeMake(maxW, 130.0f) lineBreakMode:NSLineBreakByWordWrapping];
    ln.cachedHeight = MAX(30.0f, ceilf((float)sz.height) + 14.0f);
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
        lbl.font = self.lyricFont;
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.numberOfLines = 0;
        lbl.lineBreakMode = NSLineBreakByWordWrapping;
        lbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.88f];
        lbl.shadowOffset = CGSizeMake(0.0f, 1.0f);
        [cell.contentView addSubview:lbl];
    }

    UILabel *lbl = (UILabel *)[cell.contentView viewWithTag:701];
    lbl.transform = CGAffineTransformIdentity;
    lbl.frame = CGRectInset(cell.contentView.bounds, 22.0f, 4.0f);
    lbl.font = self.lyricFont;
    if (self.lines && indexPath.row < (NSInteger)self.lines.count) {
        CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)indexPath.row];
        lbl.text = ln.text;
    }
    [self applyStyleToCell:cell row:indexPath.row activeRow:self.activeIndex];
    if (indexPath.row == self.activeIndex && self.lines && indexPath.row < (NSInteger)self.lines.count) {
        CM6LyricLine *ln = [self.lines objectAtIndex:(NSUInteger)indexPath.row];
        if (ln.words && ln.words.count >= 2) {
            [self applyWordHighlightToCell:cell line:ln effectiveTime:[self effectiveLyricTimeForElapsed:self.lastPlaybackElapsed]];
        }
    }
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
        double nowElapsed = self.lastPlaybackElapsed;
        if (self.hasCalibAnchor1 &&
            fabs(nowElapsed - self.calibAnchor1Elapsed) >= 12.0 &&
            fabs(ln.timeSeconds - self.calibAnchor1LineTime) >= 8.0) {
            // 2-point linear tempo calibration keeps untimed lyrics locked for the entire song!
            double newScale = (ln.timeSeconds - self.calibAnchor1LineTime) / (nowElapsed - self.calibAnchor1Elapsed);
            if (isfinite(newScale) && newScale >= 0.65 && newScale <= 1.55) {
                self.userSyncScale = newScale;
                self.userSyncOffset = ln.timeSeconds - nowElapsed * newScale;
                CM6SaveSyncForTrackKey(self.trackKey, self.userSyncOffset, self.userSyncScale);
                [self updatePlaybackElapsed:nowElapsed animated:YES];
                [self showToast:(CM6IsVietnamese() ? @"\u0110\u00e3 kh\u1edbp nh\u1ecbp to\u00e0n b\u00e0i" : @"Tempo Synced")];
                return;
            }
        }
        self.hasCalibAnchor1 = YES;
        self.calibAnchor1Elapsed = nowElapsed;
        self.calibAnchor1LineTime = ln.timeSeconds;
        self.userSyncOffset = ln.timeSeconds - nowElapsed * self.userSyncScale;
        CM6SaveSyncForTrackKey(self.trackKey, self.userSyncOffset, self.userSyncScale);
        [self updatePlaybackElapsed:nowElapsed animated:YES];
        [self showToast:(CM6IsVietnamese() ? @"\u0110\u00e3 kh\u1edbp l\u1eddi b\u00e0i h\u00e1t" : @"Lyrics Synced")];
    }
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    self.userScrollHoldUntil = CACurrentMediaTime() + 3.5;
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    self.userScrollHoldUntil = CACurrentMediaTime() + 3.0;
}

@end

// ============================================================================
// Classic iOS 6 Mini Player Overview Bar (Verified Tap -> Now Playing)
// ============================================================================
static const CGFloat kCM6MiniBarHeight = 48.0f;
static __weak UIView *gCM6ActiveNowPlayingView = nil;
static BOOL gCM6ModalSheetOpen = NO;

@interface CM6MiniPlayerBar : UIView
@property (nonatomic, weak) UITabBarController *ownerTabBarController;
@property (nonatomic, strong) CAGradientLayer *bgGradient;
@property (nonatomic, strong) UIView *topBorder;
@property (nonatomic, strong) UIView *progressFill;
@property (nonatomic, strong) UIButton *openNowPlayingBtn;
@property (nonatomic, strong) UIImageView *artView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UIButton *playPauseBtn;
@property (nonatomic, strong) UIButton *nextBtn;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, weak) id lastAVItemObj;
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
            [tv setNeedsLayout];
        }
        return;
    }
    for (UIView *sub in root.subviews) {
        CM6AdjustTableInsetsInView(sub, extraBottom);
    }
}

static BOOL CM6StringLooksLikeNonNowPlayingAction(NSString *s) {
    if (s.length == 0) return NO;
    if ([s caseInsensitiveCompare:@"Edit"] == NSOrderedSame ||
        [s caseInsensitiveCompare:@"Done"] == NSOrderedSame ||
        [s caseInsensitiveCompare:@"Cancel"] == NSOrderedSame ||
        [s caseInsensitiveCompare:@"Store"] == NSOrderedSame ||
        [s caseInsensitiveCompare:@"S\u1eeda"] == NSOrderedSame ||
        [s caseInsensitiveCompare:@"Xong"] == NSOrderedSame ||
        [s caseInsensitiveCompare:@"H\u1ee7y"] == NSOrderedSame) {
        return YES;
    }
    return NO;
}

static BOOL CM6ViewContainsNowPlayingHint(UIView *v) {
    if (!v) return NO;
    NSString *cls = NSStringFromClass([v class]);
    if (cls && [cls rangeOfString:@"NowPlaying" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return YES;
    }
    if ([v isKindOfClass:[UIButton class]]) {
        NSString *t = [(UIButton *)v currentTitle];
        if (t && ([t rangeOfString:@"Now Playing" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                  [t rangeOfString:@"\u0110ang ph\u00e1t" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
            return YES;
        }
    }
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *t = [(UILabel *)v text];
        if (t && ([t rangeOfString:@"Now Playing" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                  [t rangeOfString:@"\u0110ang ph\u00e1t" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
            return YES;
        }
    }
    for (UIView *sub in v.subviews) {
        if (CM6ViewContainsNowPlayingHint(sub)) return YES;
    }
    return NO;
}

static BOOL CM6FireControlDirectly(UIControl *ctrl) {
    if (!ctrl || !ctrl.enabled) return NO;
    NSSet *targets = [ctrl allTargets];
    if (targets.count == 0) return NO;
    UIControlEvents evs = [ctrl allControlEvents];
    if (evs & UIControlEventTouchUpInside) {
        [ctrl sendActionsForControlEvents:UIControlEventTouchUpInside];
        return YES;
    }
    if (evs != 0) {
        [ctrl sendActionsForControlEvents:evs];
        return YES;
    }
    [ctrl sendActionsForControlEvents:UIControlEventTouchUpInside];
    return YES;
}

static BOOL CM6FireControlInTree(UIView *root, BOOL requireVisible) {
    if (!root) return NO;
    if (requireVisible && (root.hidden || root.alpha < 0.05f)) return NO;
    if ([root isKindOfClass:[UIControl class]]) {
        if (CM6FireControlDirectly((UIControl *)root)) return YES;
    }
    for (UIView *sub in root.subviews) {
        if (CM6FireControlInTree(sub, requireVisible)) return YES;
    }
    return NO;
}

static BOOL CM6DidNowPlayingOpen(UINavigationController *nav, NSUInteger beforeCount, UIViewController *beforeTop, UITabBarController *tbc) {
    UIView *activeNP = gCM6ActiveNowPlayingView;
    if (activeNP && !activeNP.hidden && activeNP.window != nil) return YES;
    if (nav) {
        if (nav.viewControllers.count > beforeCount) return YES;
        if (nav.topViewController != beforeTop) return YES;
    }
    if (tbc && tbc.presentedViewController != nil) return YES;
    return NO;
}

static BOOL CM6FireBarButtonItemIfValid(UIBarButtonItem *item, BOOL strictNowPlayingOnly) {
    if (!item) return NO;
    if (CM6StringLooksLikeNonNowPlayingAction(item.title)) return NO;

    BOOL hasNPHint = NO;
    if (item.customView && CM6ViewContainsNowPlayingHint(item.customView)) hasNPHint = YES;
    if (item.action) {
        NSString *selName = NSStringFromSelector(item.action);
        if (selName && [selName rangeOfString:@"NowPlaying" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            hasNPHint = YES;
        }
    }
    if (strictNowPlayingOnly && !hasNPHint) return NO;

    if (item.customView) {
        if (CM6FireControlInTree(item.customView, NO)) return YES;
    }
    if (item.target && item.action) {
        if ([[UIApplication sharedApplication] sendAction:item.action to:item.target from:item forEvent:nil]) {
            return YES;
        }
    }
    return NO;
}

static BOOL CM6FireNowPlayingButtonInNavBar(UINavigationBar *nb, BOOL strictOnly) {
    if (!nb || nb.hidden || nb.alpha < 0.05f) return NO;

    // Pass 1: Explicit IUNowPlayingNavigationButton or "Now Playing" / "Dang phat" button
    for (UIView *sub in nb.subviews) {
        if (sub.hidden || sub.alpha < 0.05f) continue;
        if (CM6ViewContainsNowPlayingHint(sub)) {
            if (CM6FireControlInTree(sub, YES)) return YES;
        }
    }
    if (strictOnly) return NO;

    // Pass 2: Rightmost non-Edit UIControl in the navigation bar
    CGFloat halfW = nb.bounds.size.width * 0.50f;
    UIControl *bestCtrl = nil;
    CGFloat bestX = -1.0f;
    for (UIView *sub in nb.subviews) {
        if (sub.hidden || sub.alpha < 0.05f) continue;
        if (sub.frame.origin.x >= halfW && [sub isKindOfClass:[UIControl class]]) {
            if ([sub isKindOfClass:[UIButton class]] && CM6StringLooksLikeNonNowPlayingAction([(UIButton *)sub currentTitle])) {
                continue;
            }
            UIControl *c = (UIControl *)sub;
            if ([[c allTargets] count] > 0 && sub.frame.origin.x > bestX) {
                bestX = sub.frame.origin.x;
                bestCtrl = c;
            }
        }
    }
    if (bestCtrl) {
        return CM6FireControlDirectly(bestCtrl);
    }
    return NO;
}

static UINavigationBar *CM6FindVisibleNavBarInView(UIView *root) {
    if (!root || root.hidden || root.alpha < 0.05f) return nil;
    if ([root isKindOfClass:[UINavigationBar class]]) {
        return (UINavigationBar *)root;
    }
    for (UIView *sub in root.subviews) {
        UINavigationBar *found = CM6FindVisibleNavBarInView(sub);
        if (found) return found;
    }
    return nil;
}

static BOOL CM6TryInvokeNowPlayingSelectors(id target, UINavigationController *nav, NSUInteger beforeCount, UIViewController *beforeTop, UITabBarController *tbc) {
    if (!target || target == [NSNull null]) return NO;
    if ([target respondsToSelector:@selector(_nowPlayingButtonAction:)]) {
        @try { [target _nowPlayingButtonAction:nil]; } @catch (NSException *e) {}
        if (CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    }
    if ([target respondsToSelector:@selector(nowPlayingButtonAction:)]) {
        @try { [target nowPlayingButtonAction:nil]; } @catch (NSException *e) {}
        if (CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    }
    if ([target respondsToSelector:@selector(_showNowPlayingViewController)]) {
        @try { [target _showNowPlayingViewController]; } @catch (NSException *e) {}
        if (CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    }
    if ([target respondsToSelector:@selector(showNowPlayingViewController)]) {
        @try { [target showNowPlayingViewController]; } @catch (NSException *e) {}
        if (CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    }
    if ([target respondsToSelector:@selector(showNowPlaying)]) {
        @try { [target showNowPlaying]; } @catch (NSException *e) {}
        if (CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    }
    if ([target respondsToSelector:@selector(pushNowPlayingViewControllerAnimated:)]) {
        @try { [target pushNowPlayingViewControllerAnimated:YES]; } @catch (NSException *e) {}
        if (CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    }
    if ([target respondsToSelector:@selector(pushNowPlayingViewController)]) {
        @try { [target pushNowPlayingViewController]; } @catch (NSException *e) {}
        if (CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    }
    return NO;
}

static BOOL CM6TriggerNowPlayingInTabController(UITabBarController *tbc) {
    if (!tbc) return NO;
    UIViewController *sel = tbc.selectedViewController;
    UINavigationController *nav = [sel isKindOfClass:[UINavigationController class]]
        ? (UINavigationController *)sel
        : sel.navigationController;
    UIViewController *topVC = nav ? nav.topViewController : sel;
    NSUInteger beforeCount = nav ? nav.viewControllers.count : 0;
    UIViewController *beforeTop = topVC;

    // 1. Strict IUNowPlayingNavigationButton match on current navigation bar & barButtonItem
    if (nav && nav.navigationBar) {
        if (CM6FireNowPlayingButtonInNavBar(nav.navigationBar, YES) &&
            CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    }
    if (topVC && CM6FireBarButtonItemIfValid(topVC.navigationItem.rightBarButtonItem, YES) &&
        CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    if (nav && nav.navigationBar && CM6FireBarButtonItemIfValid(nav.navigationBar.topItem.rightBarButtonItem, YES) &&
        CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;

    // 2. Visible UINavigationBar anywhere in tbc.view (strict first, then rightmost non-Edit)
    UINavigationBar *visBar = CM6FindVisibleNavBarInView(tbc.view);
    if (visBar && CM6FireNowPlayingButtonInNavBar(visBar, YES) &&
        CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;

    // 3. Relaxed non-Edit rightBarButtonItem on active topVC / navBar
    if (topVC && CM6FireBarButtonItemIfValid(topVC.navigationItem.rightBarButtonItem, NO) &&
        CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    if (nav && nav.navigationBar && CM6FireBarButtonItemIfValid(nav.navigationBar.topItem.rightBarButtonItem, NO) &&
        CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    if (nav && nav.navigationBar && CM6FireNowPlayingButtonInNavBar(nav.navigationBar, NO) &&
        CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;
    if (visBar && visBar != nav.navigationBar && CM6FireNowPlayingButtonInNavBar(visBar, NO) &&
        CM6DidNowPlayingOpen(nav, beforeCount, beforeTop, tbc)) return YES;

    // 4. Direct iPodUI controller & delegate selectors (works even on More tab!)
    id appDel = [[UIApplication sharedApplication] delegate];
    id topCtx = (topVC && [topVC respondsToSelector:@selector(context)]) ? [topVC context] : nil;
    id tbcCtx = [tbc respondsToSelector:@selector(rootContext)] ? [tbc rootContext] : nil;
    NSArray *targets = [NSArray arrayWithObjects:
        topVC ? (id)topVC : (id)[NSNull null],
        nav ? (id)nav : (id)[NSNull null],
        tbc,
        appDel ? appDel : (id)[NSNull null],
        topCtx ? topCtx : (id)[NSNull null],
        tbcCtx ? tbcCtx : (id)[NSNull null],
        nil];
    for (id t in targets) {
        if (CM6TryInvokeNowPlayingSelectors(t, nav, beforeCount, beforeTop, tbc)) return YES;
    }

    // 5. Fallback via iPodUI IUViewControllerContext newViewControllerWithIdentifier:@"NowPlaying"
    id ctx = topCtx ? topCtx : tbcCtx;
    if (!ctx && appDel && [appDel respondsToSelector:@selector(rootContext)]) {
        @try { ctx = [appDel rootContext]; } @catch (NSException *e) {}
    }
    if (ctx && nav && [ctx respondsToSelector:@selector(newViewControllerWithIdentifier:)]) {
        @try {
            UIViewController *npVC = [ctx newViewControllerWithIdentifier:@"NowPlaying"];
            if ([npVC isKindOfClass:[UIViewController class]]) {
                [nav pushViewController:npVC animated:YES];
                return YES;
            }
        } @catch (NSException *e) {
        }
    }

    // 6. Last resort (e.g. More tab): check another tab's strict NowPlaying button
    for (UIViewController *vc in tbc.viewControllers) {
        UINavigationController *otherNav = [vc isKindOfClass:[UINavigationController class]] ? (UINavigationController *)vc : vc.navigationController;
        UIViewController *otherTop = otherNav ? otherNav.topViewController : vc;
        if (otherTop && otherTop != topVC) {
            if (CM6FireBarButtonItemIfValid(otherTop.navigationItem.rightBarButtonItem, YES)) return YES;
        }
    }

    return NO;
}

@implementation CM6MiniPlayerBar

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.clipsToBounds = YES;
        self.userInteractionEnabled = YES;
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
        self.progressFill.backgroundColor = CM6ThemeActiveBlueColor();
        self.progressFill.userInteractionEnabled = NO;
        [self addSubview:self.progressFill];

        self.openNowPlayingBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        self.openNowPlayingBtn.backgroundColor = [UIColor clearColor];
        [self.openNowPlayingBtn addTarget:self action:@selector(onOpenDown) forControlEvents:UIControlEventTouchDown];
        [self.openNowPlayingBtn addTarget:self action:@selector(onOpenCancel) forControlEvents:(UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit)];
        [self.openNowPlayingBtn addTarget:self action:@selector(onOpenNowPlayingTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.openNowPlayingBtn];

        self.artView = [[UIImageView alloc] initWithFrame:CGRectZero];
        self.artView.contentMode = UIViewContentModeScaleAspectFill;
        self.artView.clipsToBounds = NO;
        self.artView.image = CM6SongPlaceholderImage();
        self.artView.userInteractionEnabled = NO;
        [self addSubview:self.artView];

        self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.titleLabel.backgroundColor = [UIColor clearColor];
        self.titleLabel.textColor = CM6ThemeTitleColor();
        self.titleLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.85f];
        self.titleLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.titleLabel.font = CM6ThemeTitleFont(14.0f);
        self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        self.titleLabel.userInteractionEnabled = NO;
        [self addSubview:self.titleLabel];

        self.artistLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.artistLabel.backgroundColor = [UIColor clearColor];
        self.artistLabel.textColor = CM6ThemeSubColor();
        self.artistLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.75f];
        self.artistLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.artistLabel.font = CM6ThemeSubFont(12.0f);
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

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onAVDidChange:) name:@"MPAVControllerItemChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onAVDidChange:) name:@"MPAVControllerPlaybackStateChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onAppDidEnterBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [nc addObserver:self selector:@selector(onAppWillEnterForeground:) name:UIApplicationWillEnterForegroundNotification object:nil];
    }
    return self;
}

- (void)onAVDidChange:(NSNotification *)note {
    CM6CapturePlayer(note.object);
    self.lastAVItemObj = nil;
    [self refreshState];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopPolling];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.bgGradient.frame = self.bounds;
    self.topBorder.frame = CGRectMake(0.0f, 0.0f, w, 0.5f);

    self.openNowPlayingBtn.frame = CGRectMake(0.0f, 0.0f, MAX(120.0f, w - 78.0f), h);
    self.artView.frame = CGRectMake(8.0f, floorf((float)((h - 36.0f) * 0.5f)), 36.0f, 36.0f);
    self.nextBtn.frame = CGRectMake(w - 38.0f, 4.0f, 34.0f, h - 8.0f);
    self.playPauseBtn.frame = CGRectMake(w - 76.0f, 4.0f, 36.0f, h - 8.0f);

    CGFloat textX = 52.0f;
    CGFloat textW = MAX(60.0f, (w - 80.0f) - textX);
    self.titleLabel.frame = CGRectMake(textX, 7.0f, textW, 18.0f);
    self.artistLabel.frame = CGRectMake(textX, 25.0f, textW, 15.0f);
}

- (void)ensureProgressTimerRunning:(BOOL)shouldRun {
    if (shouldRun && !self.hidden && !gCM6ModalSheetOpen) {
        if (!self.pollTimer) {
            // 1Hz lightweight progress-only tick (track & state changes arrive via notifications = cool CPU!)
            self.pollTimer = [NSTimer timerWithTimeInterval:1.0
                                                     target:self
                                                   selector:@selector(onProgressTick)
                                                   userInfo:nil
                                                    repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:self.pollTimer forMode:NSRunLoopCommonModes];
        }
    } else {
        [self stopPolling];
    }
}

- (void)onProgressTick {
    if (self.hidden || gCM6ModalSheetOpen) {
        [self stopPolling];
        return;
    }
    id curAV = CM6CurrentAVItem();
    if (curAV != self.lastAVItemObj) {
        [self refreshState];
        return;
    }
    if (!CM6PlayerIsPlaying()) {
        [self refreshState];
        return;
    }
    double dur = self.trackDuration;
    double cur = CM6PlayerCurrentTime();
    float frac = (dur > 0.5 && cur >= 0.0) ? (float)MAX(0.0, MIN(1.0, cur / dur)) : 0.0f;
    self.progressFill.frame = CGRectMake(0.0f, 0.0f, self.bounds.size.width * frac, 2.0f);
}

- (void)startPolling {
    [self refreshState];
}

- (void)stopPolling {
    [self.pollTimer invalidate];
    self.pollTimer = nil;
}

- (void)onAppDidEnterBackground:(NSNotification *)note {
    [self stopPolling];
}

- (void)onAppWillEnterForeground:(NSNotification *)note {
    [self refreshState];
}

- (void)onOpenDown {
    self.openNowPlayingBtn.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.10f];
}

- (void)onOpenCancel {
    self.openNowPlayingBtn.backgroundColor = [UIColor clearColor];
}

- (void)onOpenNowPlayingTapped {
    self.openNowPlayingBtn.backgroundColor = [UIColor clearColor];
    CM6TriggerNowPlayingInTabController(self.ownerTabBarController);
}

- (void)onPlayPauseTapped {
    BOOL nextPlaying = !CM6PlayerIsPlaying();
    self.lastPlayState = nextPlaying ? 1 : 0;
    [self.playPauseBtn setImage:(nextPlaying ? CM6MiniPauseIcon() : CM6MiniPlayIcon()) forState:UIControlStateNormal];
    CM6PlayerTogglePlayPause();
    [self ensureProgressTimerRunning:nextPlaying];
}

- (void)onNextTapped {
    CM6PlayerSkipBy(1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshState];
    });
}

- (void)refreshState {
    UITabBarController *tbc = self.ownerTabBarController;
    if (!tbc || !tbc.view) return;

    UIView *activeNP = gCM6ActiveNowPlayingView;
    BOOL tabBarHidden = (gCM6ModalSheetOpen ||
                         tbc.presentedViewController != nil ||
                         tbc.tabBar.hidden ||
                         tbc.tabBar.alpha < 0.05f ||
                         fabsf((float)tbc.tabBar.frame.origin.x) > 4.0f ||
                         tbc.tabBar.frame.origin.y >= tbc.view.bounds.size.height - 4.0f ||
                         (activeNP != nil && !activeNP.hidden && activeNP.window != nil));

    self.lastAVItemObj = CM6CurrentAVItem();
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
        // CRITICAL: Keep Mini Player at the end of tbc.view.subviews so UIKit hit-testing ALWAYS hits it!
        if (self.superview == tbc.view && [tbc.view.subviews lastObject] != self) {
            [tbc.view bringSubviewToFront:self];
        }
        CM6AdjustTableInsetsInView(tbc.selectedViewController.view, kCM6MiniBarHeight);
    } else {
        if (!self.hidden) {
            self.hidden = YES;
            CM6AdjustTableInsetsInView(tbc.selectedViewController.view, 0.0f);
        }
        [self ensureProgressTimerRunning:NO];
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
                [[CM6MediaCache sharedCache] loadArtForSong:mi coalesce:NO shouldDecode:^BOOL{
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

    [self ensureProgressTimerRunning:playing];

    double cur = CM6PlayerCurrentTime();
    float frac = (dur > 0.5 && cur >= 0.0) ? (float)MAX(0.0, MIN(1.0, cur / dur)) : 0.0f;
    self.progressFill.frame = CGRectMake(0.0f, 0.0f, self.bounds.size.width * frac, 2.0f);
}

@end

static __weak CM6MiniPlayerBar *gCM6MiniPlayerBar = nil;

// ============================================================================
// Refined Stock iOS 6 Now Playing Overlay (15Hz Zero-SQLite Precision Sync)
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
@property (nonatomic, strong) UIImageView *volLowIcon;
@property (nonatomic, strong) UIImageView *volHighIcon;
@property (nonatomic, strong) MPVolumeView *volumeView;
@property (nonatomic, assign) BOOL volumeSliderStyled;
@property (nonatomic, strong) NSTimer *progressTimer;
@property (nonatomic, assign) double activeTimerInterval;
@property (nonatomic, weak) id lastAVItemObj;
@property (nonatomic, copy) NSString *lastTrackKey;
@property (nonatomic, assign) double trackDuration;
@property (nonatomic, assign) BOOL showingLyrics;
@property (nonatomic, assign) BOOL userWantsLyrics;
@property (nonatomic, assign) BOOL hasTimeAnchor;
@property (nonatomic, assign) double lastAnchorElapsed;
@property (nonatomic, assign) CFTimeInterval lastAnchorMonoTime;
@property (nonatomic, assign) double lastReportedElapsed;
@property (nonatomic, assign) double lastComputedElapsed;
@property (nonatomic, assign) BOOL lastKnownPlaying;
@property (nonatomic, assign) NSInteger pausedTickCount;
@property (nonatomic, assign) NSInteger lastDisplayedElapsedSec;
@property (nonatomic, assign) NSInteger lastDisplayedRemainingSec;
@property (nonatomic, assign) NSInteger lastAppliedPlayState;
@property (nonatomic, assign) NSInteger lastAppliedShuffleState;
@property (nonatomic, assign) NSInteger lastAppliedRepeatState;
@property (nonatomic, assign) CFTimeInterval seekLockUntil;
@property (nonatomic, assign) double seekLockTarget;
@property (nonatomic, assign) CFTimeInterval seekLockStartTime;
@property (nonatomic, assign) CFTimeInterval trackChangeGraceUntil;
@property (nonatomic, copy) NSString *lastLyricsText;
@property (nonatomic, copy) NSString *lastTrackTitle;
@property (nonatomic, copy) NSString *lastTrackArtist;
@property (nonatomic, strong) MPMediaItem *lastMediaItem;
@property (nonatomic, assign) double lastLyricsParsedDuration;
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

        UISwipeGestureRecognizer *artSwipeLeft = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(onSwipeNextTrack)];
        artSwipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
        [self.artworkView addGestureRecognizer:artSwipeLeft];

        UISwipeGestureRecognizer *artSwipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(onSwipePrevTrack)];
        artSwipeRight.direction = UISwipeGestureRecognizerDirectionRight;
        [self.artworkView addGestureRecognizer:artSwipeRight];

        self.lyricsView = [[CM6LyricsView alloc] initWithFrame:CGRectZero];
        self.lyricsView.delegate = self;
        self.lyricsView.alpha = 1.0f;
        self.lyricsView.hidden = YES;
        [self addSubview:self.lyricsView];

        UISwipeGestureRecognizer *lyrSwipeLeft = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(onSwipeNextTrack)];
        lyrSwipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
        [self.lyricsView addGestureRecognizer:lyrSwipeLeft];

        UISwipeGestureRecognizer *lyrSwipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(onSwipePrevTrack)];
        lyrSwipeRight.direction = UISwipeGestureRecognizerDirectionRight;
        [self.lyricsView addGestureRecognizer:lyrSwipeRight];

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

        self.volLowIcon = [[UIImageView alloc] initWithImage:CM6VolumeSpeakerIconImage(NO)];
        self.volLowIcon.contentMode = UIViewContentModeCenter;
        self.volLowIcon.userInteractionEnabled = NO;
        [self.bottomDeck addSubview:self.volLowIcon];

        self.volHighIcon = [[UIImageView alloc] initWithImage:CM6VolumeSpeakerIconImage(YES)];
        self.volHighIcon.contentMode = UIViewContentModeCenter;
        self.volHighIcon.userInteractionEnabled = NO;
        [self.bottomDeck addSubview:self.volHighIcon];

        self.volumeView = [[MPVolumeView alloc] initWithFrame:CGRectZero];
        self.volumeView.showsVolumeSlider = YES;
        self.volumeView.showsRouteButton = YES;
        [self applyClassicVolumeSliderTheme];
        [self.bottomDeck addSubview:self.volumeView];

        self.lastDisplayedElapsedSec = -1;
        self.lastDisplayedRemainingSec = -1;
        self.lastAppliedPlayState = -1;
        self.lastAppliedShuffleState = -1;
        self.lastAppliedRepeatState = -1;

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onAVItemChanged:) name:@"MPAVControllerItemChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onAVStateChanged:) name:@"MPAVControllerPlaybackStateChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onAVStateChanged:) name:@"MPAVControllerRateDidChangeNotification" object:nil];
        [nc addObserver:self selector:@selector(onAVTimeJumped:) name:@"MPAVControllerTimeDidJumpNotification" object:nil];
        [nc addObserver:self selector:@selector(onLyricsReady:) name:@"MPAVItemLyricsDidChangeNotification" object:nil];
        [nc addObserver:self selector:@selector(onLyricsReady:) name:@"MPAVControllerItemReadyToPlayNotification" object:nil];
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

    self.volLowIcon.frame  = CGRectMake(14.0f, 99.5f, 16.0f, 14.0f);
    self.volHighIcon.frame = CGRectMake(w - 30.0f, 99.5f, 16.0f, 14.0f);
    self.volumeView.frame  = CGRectMake(36.0f, 95.0f, MAX(120.0f, w - 72.0f), 30.0f);
    if (!self.volumeSliderStyled) {
        [self applyClassicVolumeSliderTheme];
    }
}

- (void)applyClassicVolumeSliderTheme {
    if (!self.volumeView) return;
    UIImage *minImg = CM6VolumeTrackMinImage();
    UIImage *maxImg = CM6VolumeTrackMaxImage();
    UIImage *knobImg = CM6VolumeThumbKnobImage();

    if ([self.volumeView respondsToSelector:@selector(setMinimumVolumeSliderImage:forState:)]) {
        [self.volumeView setMinimumVolumeSliderImage:minImg forState:UIControlStateNormal];
    }
    if ([self.volumeView respondsToSelector:@selector(setMaximumVolumeSliderImage:forState:)]) {
        [self.volumeView setMaximumVolumeSliderImage:maxImg forState:UIControlStateNormal];
    }
    if ([self.volumeView respondsToSelector:@selector(setVolumeThumbImage:forState:)]) {
        [self.volumeView setVolumeThumbImage:knobImg forState:UIControlStateNormal];
        [self.volumeView setVolumeThumbImage:knobImg forState:UIControlStateHighlighted];
    }

    for (UIView *sub in self.volumeView.subviews) {
        if ([sub isKindOfClass:[UISlider class]]) {
            UISlider *sl = (UISlider *)sub;
            [sl setMinimumTrackImage:minImg forState:UIControlStateNormal];
            [sl setMaximumTrackImage:maxImg forState:UIControlStateNormal];
            [sl setThumbImage:knobImg forState:UIControlStateNormal];
            [sl setThumbImage:knobImg forState:UIControlStateHighlighted];
            self.volumeSliderStyled = YES;
        }
    }
}

- (void)animateArtworkSwipeDirection:(BOOL)isNext {
    CGFloat shift = isNext ? -34.0f : 34.0f;
    UIView *target = self.showingLyrics ? (UIView *)self.lyricsView : (UIView *)self.artworkView;
    [UIView animateWithDuration:0.11 animations:^{
        target.transform = CGAffineTransformMakeTranslation(shift, 0.0f);
        target.alpha = 0.65f;
    } completion:^(BOOL finished) {
        target.transform = CGAffineTransformMakeTranslation(-shift * 0.55f, 0.0f);
        CM6FluidAnimate(0.18, ^{
            target.transform = CGAffineTransformIdentity;
            target.alpha = 1.0f;
        }, nil);
    }];
}

- (void)onSwipeNextTrack {
    [self animateArtworkSwipeDirection:YES];
    self.seekLockUntil = 0.0;
    self.hasTimeAnchor = NO;
    self.lastAVItemObj = nil;
    CM6PlayerSkipTrackDirect(1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
        [self ensureTimerRunning:CM6PlayerIsPlaying()];
    });
}

- (void)onSwipePrevTrack {
    [self animateArtworkSwipeDirection:NO];
    self.seekLockUntil = 0.0;
    self.hasTimeAnchor = NO;
    self.lastAVItemObj = nil;
    CM6PlayerSkipTrackDirect(-1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
        [self ensureTimerRunning:CM6PlayerIsPlaying()];
    });
}

- (void)ensureTimerRunning:(BOOL)shouldRun {
    if (shouldRun && !self.hidden && self.window != nil) {
        self.pausedTickCount = 0;
        // 15Hz (66ms) when Lyrics are visible for tight real-time sync; 4Hz (250ms) on artwork = 4x cooler CPU!
        BOOL highRate = (self.showingLyrics && [self.lyricsView hasLyrics]);
        double desiredInterval = highRate ? 0.066 : 0.25;
        if (!self.progressTimer || fabs(self.activeTimerInterval - desiredInterval) > 0.01) {
            [self stopTracking];
            self.activeTimerInterval = desiredInterval;
            self.progressTimer = [NSTimer timerWithTimeInterval:desiredInterval
                                                         target:self
                                                       selector:@selector(onTick)
                                                       userInfo:nil
                                                        repeats:YES];
            [[NSRunLoop mainRunLoop] addTimer:self.progressTimer forMode:NSRunLoopCommonModes];
        }
    } else {
        [self stopTracking];
    }
}

- (void)startTracking {
    [self refreshNowPlaying];
    [self ensureTimerRunning:CM6PlayerIsPlaying()];
}

- (void)stopTracking {
    [self.progressTimer invalidate];
    self.progressTimer = nil;
    self.activeTimerInterval = 0.0;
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

- (void)onAVItemChanged:(NSNotification *)note {
    CM6CapturePlayer(note.object);
    self.lastAVItemObj = nil;
    if (!self.hidden && self.superview) {
        [self refreshNowPlaying];
        [self ensureTimerRunning:CM6PlayerIsPlaying()];
    }
}

- (void)onAVStateChanged:(NSNotification *)note {
    CM6CapturePlayer(note.object);
    if (!self.hidden && self.superview) {
        [self syncPlaybackClockAndUI];
        [self ensureTimerRunning:CM6PlayerIsPlaying()];
    }
}

- (void)onAVTimeJumped:(NSNotification *)note {
    CM6CapturePlayer(note.object);
    self.hasTimeAnchor = NO;
    double rawCur = CM6PlayerCurrentTime();
    if (isfinite(rawCur) && rawCur >= 0.0) {
        if (CACurrentMediaTime() < self.seekLockUntil && fabs(rawCur - self.seekLockTarget) <= 4.0) {
            self.seekLockUntil = 0.0;
        }
    }
    if (!self.hidden && self.superview) {
        [self syncPlaybackClockAndUI];
    }
}

- (void)onTick {
    if (self.hidden || !self.window) {
        [self stopTracking];
        return;
    }
    id curItem = CM6CurrentAVItem();
    if (curItem != self.lastAVItemObj) {
        [self refreshTrackMetadata];
    }
    [self syncPlaybackClockAndUI];
}

- (void)setLyricsVisible:(BOOL)visible animated:(BOOL)animated {
    self.showingLyrics = visible;
    if (visible) {
        self.lyricsView.alpha = 1.0f;
        self.lyricsView.hidden = NO;
        [self.lyricsTogglePill setTitleColor:[UIColor colorWithRed:0.35f green:0.76f blue:1.0f alpha:1.0f] forState:UIControlStateNormal];
        if ([self.lyricsView hasLyrics]) {
            [self.lyricsView prepareForPresentationAtElapsed:self.lastComputedElapsed];
        }
    } else {
        [self.lyricsTogglePill setTitleColor:[UIColor colorWithWhite:1.0f alpha:0.90f] forState:UIControlStateNormal];
    }
    if (CM6PlayerIsPlaying()) {
        [self ensureTimerRunning:YES];
    }
    if (!animated) {
        self.lyricsView.dimBackdrop.alpha = visible ? 1.0f : 0.0f;
        self.lyricsView.tableView.alpha = visible ? 1.0f : 0.0f;
        self.lyricsView.hidden = !visible;
        return;
    }
    // Fade leaf subviews directly (zero offscreen GPU FBO pass on PowerVR SGX543MP2 = silky 60fps!)
    [UIView animateWithDuration:0.16
                          delay:0.0
                        options:(UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState)
                     animations:^{
                         self.lyricsView.dimBackdrop.alpha = visible ? 1.0f : 0.0f;
                         self.lyricsView.tableView.alpha = visible ? 1.0f : 0.0f;
                     }
                     completion:^(BOOL finished) {
                         if (!self.showingLyrics) {
                             self.lyricsView.hidden = YES;
                         }
                     }];
}

- (void)onLyricsReady:(NSNotification *)note {
    if (self.hidden || !self.superview || [self.lyricsView hasLyrics]) return;
    NSString *key = nil;
    NSString *title = nil;
    NSString *artist = nil;
    NSString *lyricsText = nil;
    double duration = 0.0;
    MPMediaItem *item = nil;
    CM6ReadCurrentTrackInfo(&key, &title, &artist, &lyricsText, &duration, &item);
    if (key.length > 0 && [key isEqualToString:self.lastTrackKey] && lyricsText.length > 0) {
        self.lastLyricsText = lyricsText;
        self.lastMediaItem = item;
        if (duration > 0.5) self.trackDuration = duration;
        [self.lyricsView loadLyricsAsync:lyricsText mediaItem:item duration:self.trackDuration trackKey:key title:title artist:artist];
    }
}

- (void)onArtworkTapped {
    if (![self.lyricsView hasLyrics]) {
        // Retry lyrics read on demand if async metadata arrived after track start!
        [self onLyricsReady:nil];
        return;
    }
    BOOL nextVis = !self.showingLyrics;
    self.userWantsLyrics = nextVis;
    [self setLyricsVisible:nextVis animated:YES];
}

- (void)lyricsViewDidFinishLoading:(BOOL)hasLyrics {
    self.lyricsTogglePill.hidden = !hasLyrics;
    BOOL shouldShow = (hasLyrics && self.userWantsLyrics);
    [self setLyricsVisible:shouldShow animated:NO];
    if (shouldShow) {
        [self.lyricsView updatePlaybackElapsed:self.lastComputedElapsed animated:NO];
    }
}

- (void)refreshTrackMetadata {
    id curAVItem = CM6CurrentAVItem();
    self.lastAVItemObj = curAVItem;

    NSString *trackKey = nil;
    NSString *title = nil;
    NSString *artist = nil;
    NSString *lyricsText = nil;
    double duration = 0.0;
    MPMediaItem *item = nil;
    CM6ReadCurrentTrackInfo(&trackKey, &title, &artist, &lyricsText, &duration, &item);
    if (trackKey.length == 0) return;

    if (duration > 0.5) self.trackDuration = duration;

    if (![trackKey isEqualToString:self.lastTrackKey]) {
        CFTimeInterval now = CACurrentMediaTime();
        self.lastTrackKey = trackKey;
        self.trackDuration = duration;
        self.lastLyricsText = lyricsText;
        self.lastTrackTitle = title;
        self.lastTrackArtist = artist;
        self.lastMediaItem = item;
        self.lastLyricsParsedDuration = duration;
        self.hasTimeAnchor = NO;
        self.seekLockUntil = 0.0;
        self.lastComputedElapsed = 0.0;
        self.lastReportedElapsed = 0.0;
        self.lastAnchorElapsed = 0.0;
        self.lastAnchorMonoTime = now;
        self.trackChangeGraceUntil = now + 0.65;
        self.lastDisplayedElapsedSec = -1;
        self.lastDisplayedRemainingSec = -1;

        UIImage *cachedLarge = [[CM6MediaCache sharedCache] cachedLargeArtForSong:item];
        if (cachedLarge) {
            self.artworkView.image = cachedLarge;
        } else {
            UIImage *cachedMini = [[CM6MediaCache sharedCache] cachedArtForSong:item];
            if (cachedMini) self.artworkView.image = cachedMini;
            __weak CM6NowPlayingOverlayView *weakSelf = self;
            NSString *expectedKey = [trackKey copy];
            [[CM6MediaCache sharedCache] loadLargeArtForSong:item completion:^(UIImage *img) {
                CM6NowPlayingOverlayView *ss = weakSelf;
                if (ss && [expectedKey isEqualToString:ss.lastTrackKey] && img) {
                    ss.artworkView.image = img;
                }
            }];
        }

        [self.lyricsView loadLyricsAsync:lyricsText mediaItem:item duration:duration trackKey:trackKey title:title artist:artist];

        if (lyricsText.length == 0) {
            // One-shot async retry after 0.55s in case MPAVItem finishes loading ID3/MP4 lyrics slightly after track switch
            __weak CM6NowPlayingOverlayView *weakSelf = self;
            NSString *expectedKey = [trackKey copy];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.55 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                CM6NowPlayingOverlayView *ss = weakSelf;
                if (ss && [expectedKey isEqualToString:ss.lastTrackKey] && ![ss.lyricsView hasLyrics]) {
                    [ss onLyricsReady:nil];
                }
            });
        }
    } else if (self.trackDuration > 1.0 && self.lastLyricsParsedDuration <= 1.0 && !self.lyricsView.isExactLRC) {
        // Duration became available after track-change init -> re-parse plain lyrics with true duration!
        self.lastLyricsParsedDuration = self.trackDuration;
        [self.lyricsView loadLyricsAsync:self.lastLyricsText mediaItem:self.lastMediaItem duration:self.trackDuration trackKey:self.lastTrackKey title:self.lastTrackTitle artist:self.lastTrackArtist];
    }
}

- (void)syncPlaybackClockAndUI {
    CFTimeInterval now = CACurrentMediaTime();
    BOOL isPlaying = CM6PlayerIsPlaying();
    double rate = CM6PlayerPlaybackRate();
    double dur = self.trackDuration;
    if (dur <= 0.5) {
        id curAV = CM6CurrentAVItem();
        if (curAV && [curAV respondsToSelector:@selector(playableDuration)]) {
            @try {
                double pd = [curAV playableDuration];
                if (isfinite(pd) && pd > 1.0) {
                    self.trackDuration = pd;
                    dur = pd;
                    if (self.lastLyricsParsedDuration <= 1.0 && !self.lyricsView.isExactLRC && self.lastTrackKey.length > 0) {
                        self.lastLyricsParsedDuration = pd;
                        [self.lyricsView loadLyricsAsync:self.lastLyricsText mediaItem:self.lastMediaItem duration:pd trackKey:self.lastTrackKey title:self.lastTrackTitle artist:self.lastTrackArtist];
                    }
                }
            } @catch (NSException *e) {
            }
        }
    }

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

    // Track-switch stale-time guard: ignore old song's tail timestamp during the brief transition window
    if (now < self.trackChangeGraceUntil && now >= self.seekLockUntil) {
        if (rawValid && rawCur <= 4.0) {
            self.trackChangeGraceUntil = 0.0;
        } else if (rawValid && rawCur > 4.0) {
            rawValid = NO;
            elapsed = 0.0;
        }
    }

    if (now < self.seekLockUntil) {
        double expected = self.seekLockTarget + (isPlaying ? MAX(0.0, (now - self.seekLockStartTime) * (rate > 0.01 ? rate : 1.0)) : 0.0);
        if (rawValid && (now - self.seekLockStartTime) >= 0.10 && fabs(rawCur - expected) <= 3.0) {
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
        if (!self.hasTimeAnchor || fabs(rawCur - self.lastReportedElapsed) > 0.012) {
            self.lastReportedElapsed = rawCur;
            self.lastAnchorElapsed = rawCur;
            self.lastAnchorMonoTime = now;
            self.hasTimeAnchor = YES;
            elapsed = rawCur;
        } else if (isPlaying) {
            double dt = MIN(1.0, MAX(0.0, now - self.lastAnchorMonoTime));
            elapsed = self.lastAnchorElapsed + dt * (rate > 0.01 ? rate : 1.0);
        } else {
            elapsed = rawCur;
            self.lastAnchorElapsed = rawCur;
            self.lastAnchorMonoTime = now;
        }
    } else if (self.hasTimeAnchor) {
        double dt = isPlaying ? MIN(1.0, MAX(0.0, now - self.lastAnchorMonoTime)) : 0.0;
        elapsed = self.lastAnchorElapsed + dt * (rate > 0.01 ? rate : 1.0);
    }

    if (dur > 0.0 && elapsed > dur) elapsed = dur;
    if (elapsed < 0.0 || !isfinite(elapsed)) elapsed = 0.0;
    self.lastKnownPlaying = isPlaying;
    self.lastComputedElapsed = elapsed;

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

    if (!self.scrubber.isDragging && self.showingLyrics && [self.lyricsView hasLyrics]) {
        [self.lyricsView updatePlaybackElapsed:elapsed animated:YES];
    }

    // Auto-idle timer only after confirmed pause (~0.33s) so play-start/track-skip transitions never stall
    if (!isPlaying && !self.scrubber.isDragging && now >= self.seekLockUntil) {
        self.pausedTickCount++;
        if (self.pausedTickCount >= 5) {
            [self stopTracking];
        }
    } else {
        self.pausedTickCount = 0;
    }
}

- (void)refreshNowPlaying {
    [self refreshTrackMetadata];
    [self syncPlaybackClockAndUI];
}

- (void)commitSeekToSeconds:(double)target {
    if (self.trackDuration <= 0.5) return;
    double clamped = MAX(0.0, MIN(self.trackDuration - 0.25, target));
    CFTimeInterval now = CACurrentMediaTime();

    self.trackChangeGraceUntil = 0.0;
    self.seekLockStartTime = now;
    self.seekLockTarget = clamped;
    self.seekLockUntil = now + 0.55;
    self.lastAnchorElapsed = clamped;
    self.lastAnchorMonoTime = now;
    self.lastReportedElapsed = clamped;
    self.lastComputedElapsed = clamped;
    self.hasTimeAnchor = YES;

    float frac = (float)(clamped / self.trackDuration);
    [self.scrubber setValue:frac animated:NO];
    self.lastDisplayedElapsedSec = (NSInteger)floor(clamped + 0.5);
    self.lastDisplayedRemainingSec = (NSInteger)floor(MAX(0.0, self.trackDuration - clamped) + 0.5);
    self.elapsedLabel.text = CM6FormatTime((double)self.lastDisplayedElapsedSec, NO);
    self.remainingLabel.text = CM6FormatTime((double)self.lastDisplayedRemainingSec, YES);
    if (self.showingLyrics && [self.lyricsView hasLyrics]) {
        self.lyricsView.userScrollHoldUntil = 0.0;
        [self.lyricsView updatePlaybackElapsed:clamped animated:YES];
    }

    CM6PlayerSeekToTime(clamped);
    [self ensureTimerRunning:CM6PlayerIsPlaying()];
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
        // Track lyrics frame-by-frame live while dragging the scrubber!
        if (self.showingLyrics && [self.lyricsView hasLyrics]) {
            self.lyricsView.userScrollHoldUntil = 0.0;
            [self.lyricsView updatePlaybackElapsed:target animated:NO];
        }
    }
}

#pragma mark - CM6LyricsViewDelegate

- (void)lyricsViewDidRequestSeekToTime:(double)seconds {
    [self commitSeekToSeconds:seconds];
}

#pragma mark - Transport Actions

- (void)onBtnDown:(UIButton *)btn {
    [UIView animateWithDuration:0.06 animations:^{
        btn.transform = CGAffineTransformMakeScale(0.86f, 0.86f);
    }];
}

- (void)onBtnUp:(UIButton *)btn {
    CM6FluidAnimate(0.18, ^{
        btn.transform = CGAffineTransformIdentity;
    }, nil);
}

- (void)onPrevTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    self.seekLockUntil = 0.0;
    self.hasTimeAnchor = NO;
    self.lastAVItemObj = nil;
    CM6PlayerSkipBy(-1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
        [self ensureTimerRunning:CM6PlayerIsPlaying()];
    });
}

- (void)onPlayPauseTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    self.seekLockUntil = 0.0;
    BOOL nextPlaying = !CM6PlayerIsPlaying();
    self.lastAppliedPlayState = nextPlaying ? 1 : 0;
    [self.playPauseButton setImage:(nextPlaying ? CM6DeckPauseIcon() : CM6DeckPlayIcon()) forState:UIControlStateNormal];
    CM6PlayerTogglePlayPause();
    [self ensureTimerRunning:nextPlaying];
}

- (void)onNextTapped:(UIButton *)btn {
    [self onBtnUp:btn];
    self.seekLockUntil = 0.0;
    self.hasTimeAnchor = NO;
    self.lastAVItemObj = nil;
    CM6PlayerSkipBy(1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshNowPlaying];
        [self ensureTimerRunning:CM6PlayerIsPlaying()];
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
// Guaranteed, 60fps Song & Playlist Cell Enhancement (4-Layer + All Layouts)
// ============================================================================
static const NSInteger kCM6ThumbTag = 61061;
static const NSInteger kCM6PlaylistSubTag = 61062;
static const NSInteger kCM6PlaylistBadgeTag = 61063;
static char kCM6CellBindKey;
static char kCM6CellShiftedKey;
static char kCM6CellRetryKey;
static char kCM6CfgEntityKey;

static id CM6SafeObjectIvar(id obj, const char *ivarName) {
    if (!obj || !ivarName) return nil;
    Ivar iv = class_getInstanceVariable([obj class], ivarName);
    if (iv == NULL) return nil;
    const char *enc = ivar_getTypeEncoding(iv);
    if (!enc || enc[0] != '@') return nil;
    return object_getIvar(obj, iv);
}

// Safely scans ONLY object ('@') ivars up to 8 class levels for MPMediaItem / MPMediaPlaylist
static id CM6SafeScanForMediaEntityInternal(id obj, int recurseDepth) {
    if (!obj) return nil;
    Class cls = [obj class];
    for (int depth = 0; depth < 8 && cls != Nil && cls != [NSObject class] && cls != [UIView class] && cls != [UITableViewCell class]; depth++) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(cls, &count);
        if (ivars != NULL) {
            for (unsigned int i = 0; i < count; i++) {
                const char *enc = ivar_getTypeEncoding(ivars[i]);
                if (!enc || enc[0] != '@') continue;
                id val = object_getIvar(obj, ivars[i]);
                if (!val) continue;
                if ([val isKindOfClass:[MPMediaItem class]] || [val isKindOfClass:[MPMediaPlaylist class]]) {
                    free(ivars);
                    return val;
                }
                if (recurseDepth > 0) {
                    NSString *vc = NSStringFromClass([val class]);
                    if (vc && ([vc hasPrefix:@"IU"] || [vc hasPrefix:@"MP"])) {
                        id nested = CM6SafeScanForMediaEntityInternal(val, recurseDepth - 1);
                        if (nested) {
                            free(ivars);
                            return nested;
                        }
                    }
                }
            }
            free(ivars);
        }
        cls = class_getSuperclass(cls);
    }
    return nil;
}

static id CM6SafeScanForMediaEntity(id obj) {
    return CM6SafeScanForMediaEntityInternal(obj, 1);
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
    if ([obj respondsToSelector:@selector(cellConfiguration)]) {
        @try {
            id c = [obj cellConfiguration];
            if (c) return c;
        } @catch (NSException *e) {
        }
    }
    id iv = CM6SafeObjectIvar(obj, "_configuration");
    if (iv) return iv;
    return CM6SafeObjectIvar(obj, "_cellConfiguration");
}

static id CM6GetEntityFromConfig(id cfg) {
    if (!cfg) return nil;
    id assoc = objc_getAssociatedObject(cfg, &kCM6CfgEntityKey);
    if (assoc) return assoc;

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
    iv = CM6SafeObjectIvar(cfg, "_representedObject");
    if (iv) return iv;
    return CM6SafeScanForMediaEntity(cfg);
}

static MPMediaQuery *CM6SafeLiveQueryFromObject(id obj) {
    if (!obj) return nil;
    Class mqCls = NSClassFromString(@"MPMediaQuery");
    if (!mqCls) return nil;
    if ([obj isKindOfClass:mqCls]) return (MPMediaQuery *)obj;
    if ([obj respondsToSelector:@selector(query)]) {
        @try {
            id q = [obj query];
            if (q && [q isKindOfClass:mqCls]) return (MPMediaQuery *)q;
        } @catch (NSException *e) {
        }
    }
    id ivQ = CM6SafeObjectIvar(obj, "_query");
    if (ivQ && [ivQ isKindOfClass:mqCls]) return (MPMediaQuery *)ivQ;
    if ([obj respondsToSelector:@selector(queries)]) {
        @try {
            id qs = [obj queries];
            if ([qs isKindOfClass:[NSArray class]] && [(NSArray *)qs count] > 0) {
                id first = [(NSArray *)qs objectAtIndex:0];
                if ([first isKindOfClass:mqCls]) return (MPMediaQuery *)first;
            }
        } @catch (NSException *e) {
        }
    }
    id ivQs = CM6SafeObjectIvar(obj, "_queries");
    if ([ivQs isKindOfClass:[NSArray class]] && [(NSArray *)ivQs count] > 0) {
        id first = [(NSArray *)ivQs objectAtIndex:0];
        if ([first isKindOfClass:mqCls]) return (MPMediaQuery *)first;
    }
    return nil;
}

static UITableView *CM6FindTableViewForCell(UITableViewCell *cell) {
    UIView *sv = cell.superview;
    while (sv && ![sv isKindOfClass:[UITableView class]]) {
        sv = sv.superview;
    }
    return [sv isKindOfClass:[UITableView class]] ? (UITableView *)sv : nil;
}

static UIViewController *CM6FindViewControllerForView(UIView *v) {
    UIResponder *r = v;
    int guard = 0;
    while (r && guard < 12) {
        if ([r isKindOfClass:[UIViewController class]]) {
            return (UIViewController *)r;
        }
        r = [r nextResponder];
        guard++;
    }
    return nil;
}

static BOOL CM6StringLooksLikeShuffleTitle(NSString *s) {
    if (s.length == 0) return NO;
    return ([s rangeOfString:@"Shuffle" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [s rangeOfString:@"Ng\u1eabu nhi\u00ean" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [s rangeOfString:@"X\u00e1o tr\u1ed9n" options:NSCaseInsensitiveSearch].location != NSNotFound);
}

static void CM6ExtractCellStrings(UITableViewCell *cell, id cfg, NSString **outTitle, NSString **outSub) {
    NSString *title = nil;
    NSString *sub = nil;

    if (cfg) {
        if ([cfg respondsToSelector:@selector(title)]) {
            @try {
                id t = [cfg title];
                if ([t isKindOfClass:[NSString class]] && [(NSString *)t length] > 0) title = (NSString *)t;
            } @catch (NSException *e) {
            }
        }
        if ([cfg respondsToSelector:@selector(stringForLabelAtIndex:)]) {
            @try {
                id s0 = [cfg stringForLabelAtIndex:0];
                if ([s0 isKindOfClass:[NSString class]] && [(NSString *)s0 length] > 0) {
                    if (title.length == 0) title = (NSString *)s0;
                    else if (![title isEqualToString:(NSString *)s0]) sub = (NSString *)s0;
                }
                id s1 = [cfg stringForLabelAtIndex:1];
                if ([s1 isKindOfClass:[NSString class]] && [(NSString *)s1 length] > 0 && sub.length == 0) {
                    sub = (NSString *)s1;
                }
            } @catch (NSException *e) {
            }
        }
        if (title.length == 0) {
            id iv = CM6SafeObjectIvar(cfg, "_title");
            if ([iv isKindOfClass:[NSString class]] && [(NSString *)iv length] > 0) title = (NSString *)iv;
        }
    }

    if (title.length == 0 && cell.textLabel.text.length > 0) title = cell.textLabel.text;
    if (sub.length == 0 && cell.detailTextLabel.text.length > 0) sub = cell.detailTextLabel.text;

    if (title.length == 0) {
        UILabel *topLbl = nil;
        UILabel *botLbl = nil;
        for (UIView *v in cell.contentView.subviews) {
            if (v.tag == kCM6ThumbTag || v.tag == kCM6PlaylistSubTag || v.tag == kCM6PlaylistBadgeTag) continue;
            if ([v isKindOfClass:[UILabel class]]) {
                UILabel *l = (UILabel *)v;
                if (l.text.length == 0) continue;
                if (!topLbl || l.frame.origin.y < topLbl.frame.origin.y) {
                    botLbl = topLbl;
                    topLbl = l;
                } else if (!botLbl || l.frame.origin.y < botLbl.frame.origin.y) {
                    botLbl = l;
                }
            }
        }
        if (topLbl) title = topLbl.text;
        if (botLbl && sub.length == 0) sub = botLbl.text;
    }

    if (outTitle) *outTitle = title;
    if (outSub) *outSub = sub;
}

static NSString *CM6TableHeaderTitleForSection(UITableView *tv, NSInteger section) {
    if (!tv || section < 0) return nil;
    id ds = tv.dataSource;
    if (ds && [ds respondsToSelector:@selector(tableView:titleForHeaderInSection:)]) {
        @try {
            NSString *t = [ds tableView:tv titleForHeaderInSection:section];
            if ([t isKindOfClass:[NSString class]] && t.length > 0) return t;
        } @catch (NSException *e) {
        }
    }
    return nil;
}

static id CM6EntityFromItemsAndSections(NSArray *items, NSArray *secs, UITableView *tv, NSIndexPath *ip) {
    if (!items || items.count == 0 || !tv || !ip) return nil;
    NSInteger tvSecs = [tv numberOfSections];
    if (tvSecs <= 0 || ip.section < 0 || ip.section >= tvSecs) return nil;

    NSString *header0 = CM6TableHeaderTitleForSection(tv, 0);
    BOOL hasLeadingActionSec = (tvSecs > 1 && header0.length == 0 && [tv numberOfRowsInSection:0] <= 2);
    if (hasLeadingActionSec && ip.section == 0) {
        // Section 0 is "Ngau nhien" (Shuffle) action row -> never attach song artwork!
        return nil;
    }

    // Method A: Exact section header title match ("A", "B", "D", "Đ", "#", ...)
    NSString *curHeader = CM6TableHeaderTitleForSection(tv, ip.section);
    if (curHeader.length > 0 && secs && secs.count > 0) {
        for (MPMediaQuerySection *sec in secs) {
            if (sec.title.length > 0 && [sec.title caseInsensitiveCompare:curHeader] == NSOrderedSame) {
                NSInteger tvRows = [tv numberOfRowsInSection:ip.section];
                NSInteger rowOffset = tvRows - (NSInteger)sec.range.length;
                if (rowOffset < 0) rowOffset = 0;
                if (ip.row >= rowOffset) {
                    NSUInteger idx = sec.range.location + (NSUInteger)(ip.row - rowOffset);
                    if (idx < items.count) return [items objectAtIndex:idx];
                }
                break;
            }
        }
    }

    // Method B: Exact cumulative flat row index across song sections (immune to Vietnamese locale section split/merge!)
    NSInteger startSec = hasLeadingActionSec ? 1 : 0;
    if (ip.section >= startSec) {
        NSUInteger totalSongRows = 0;
        NSUInteger flatIdx = 0;
        for (NSInteger s = startSec; s < tvSecs; s++) {
            NSInteger rc = [tv numberOfRowsInSection:s];
            if (rc < 0) rc = 0;
            if (s < ip.section) flatIdx += (NSUInteger)rc;
            totalSongRows += (NSUInteger)rc;
        }
        flatIdx += (NSUInteger)ip.row;
        // Verify this table matches the songs list count (not a filtered search results table)
        NSInteger diff = (NSInteger)totalSongRows - (NSInteger)items.count;
        if (diff >= -2 && diff <= 2) {
            NSInteger adj = (diff > 0 && ip.section == startSec) ? diff : 0;
            if ((NSInteger)flatIdx >= adj) {
                NSUInteger idx = flatIdx - (NSUInteger)adj;
                if (idx < items.count) return [items objectAtIndex:idx];
            }
        }
    }

    // Method C: Section-offset fallback
    if (secs && secs.count > 0) {
        NSInteger secOffset = tvSecs - (NSInteger)secs.count;
        if (secOffset >= 0 && ip.section >= secOffset) {
            NSUInteger secIdx = (NSUInteger)(ip.section - secOffset);
            if (secIdx < secs.count) {
                MPMediaQuerySection *sec = [secs objectAtIndex:secIdx];
                NSInteger tvRows = [tv numberOfRowsInSection:ip.section];
                NSInteger rowOffset = (ip.section == secOffset) ? (tvRows - (NSInteger)sec.range.length) : 0;
                if (rowOffset < 0) rowOffset = 0;
                if (ip.row >= rowOffset) {
                    NSUInteger idx = sec.range.location + (NSUInteger)(ip.row - rowOffset);
                    if (idx < items.count) return [items objectAtIndex:idx];
                }
            }
        }
    } else {
        NSInteger tvRows = [tv numberOfRowsInSection:ip.section];
        NSInteger rowOffset = tvRows - (NSInteger)items.count;
        if (rowOffset < 0) rowOffset = 0;
        if (ip.row >= rowOffset) {
            NSUInteger idx = (NSUInteger)(ip.row - rowOffset);
            if (idx < items.count) return [items objectAtIndex:idx];
        }
    }
    return nil;
}

static id CM6EntityFromTableViewCell(UITableViewCell *cell, UITableView *tv, NSIndexPath *ip, BOOL isSongsScreen, BOOL *outIsAddPlaylistRow) {
    if (outIsAddPlaylistRow) *outIsAddPlaylistRow = NO;
    if (!cell || !tv || !ip) return nil;

    id ds = tv.dataSource;
    if (!ds) ds = tv.delegate;
    id innerDS = nil;
    if (ds) {
        if ([ds respondsToSelector:@selector(dataSource)]) {
            @try { innerDS = [ds dataSource]; } @catch (NSException *e) {}
        }
        if (!innerDS) innerDS = CM6SafeObjectIvar(ds, "_dataSource");
    }

    MPMediaQuery *q = CM6SafeLiveQueryFromObject(ds);
    if (!q && innerDS) q = CM6SafeLiveQueryFromObject(innerDS);

    if (q) {
        MPMediaGrouping grp = q.groupingType;
        if (grp == MPMediaGroupingTitle) {
            id hit = CM6EntityFromItemsAndSections(q.items, q.itemSections, tv, ip);
            if (hit) return hit;
        } else if (grp == MPMediaGroupingPlaylist) {
            NSArray *cols = q.collections;
            if (cols) {
                NSInteger tvRows = [tv numberOfRowsInSection:ip.section];
                NSInteger rowOffset = tvRows - (NSInteger)cols.count;
                if (rowOffset > 0 && ip.section == 0 && ip.row == 0) {
                    if (outIsAddPlaylistRow) *outIsAddPlaylistRow = YES;
                    return nil;
                }
                if (rowOffset < 0) rowOffset = 0;
                if (ip.row >= rowOffset) {
                    NSUInteger idx = (NSUInteger)(ip.row - rowOffset);
                    if (idx < cols.count) return [cols objectAtIndex:idx];
                }
            }
        }
    }

    // Try innerDS entities array directly (IUMediaQueriesDataSource)
    id entProvider = innerDS ? innerDS : ds;
    if (entProvider && [entProvider respondsToSelector:@selector(entities)]) {
        @try {
            id ents = [entProvider entities];
            if ([ents isKindOfClass:[NSArray class]] && [(NSArray *)ents count] > 0) {
                NSArray *arr = (NSArray *)ents;
                id first = [arr objectAtIndex:0];
                if ([first isKindOfClass:[MPMediaItem class]] || [first isKindOfClass:[MPMediaPlaylist class]]) {
                    NSArray *secs = q ? q.itemSections : nil;
                    id hit = CM6EntityFromItemsAndSections(arr, secs, tv, ip);
                    if (hit) return hit;
                }
            }
        } @catch (NSException *e) {
        }
    }

    // Layer 3: 100% public-API [MPMediaQuery songsQuery] section+row lookup for "Bai hat" ("Songs") tab
    if (isSongsScreen) {
        CM6MediaCache *cache = [CM6MediaCache sharedCache];
        if (!cache.allSongsSnapshot) {
            [cache ensureSongIndexLoaded];
        } else if (cache.allSongsSnapshot.count > 0) {
            id hit = CM6EntityFromItemsAndSections(cache.allSongsSnapshot, cache.allSongSectionsSnapshot, tv, ip);
            if (hit) return hit;
        }
    }

    return nil;
}

static id CM6FindConfigurationAndDrawView(UITableViewCell *cell, UIView **outDrawView, UIView **outHost) {
    id cfg = CM6GetConfiguration(cell);
    UIView *drawView = nil;
    UIView *fallbackDraw = nil;
    BOOL hasLabelSubview = NO;

    for (UIView *sub in cell.contentView.subviews) {
        if (sub.tag == kCM6ThumbTag || sub.tag == kCM6PlaylistSubTag || sub.tag == kCM6PlaylistBadgeTag) continue;
        if ([sub isKindOfClass:[UILabel class]]) {
            hasLabelSubview = YES;
            continue;
        }
        id subCfg = CM6GetConfiguration(sub);
        NSString *cls = NSStringFromClass([sub class]);
        BOOL isIUContent = (subCfg != nil) ||
            (cls && ([cls rangeOfString:@"ContentView" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                     [cls rangeOfString:@"Configuration" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                     [cls hasPrefix:@"IU"]));
        if (isIUContent) {
            if (!cfg && subCfg) cfg = subCfg;
            if (!drawView) drawView = sub;
        } else if (!fallbackDraw && sub.frame.size.width > 100.0f && ![sub isKindOfClass:[UIControl class]] && ![sub isKindOfClass:[UIImageView class]]) {
            fallbackDraw = sub;
        }
    }

    if (!cfg || !drawView) {
        for (UIView *sub in cell.subviews) {
            if (sub == cell.contentView ||
                sub == cell.backgroundView ||
                sub == cell.selectedBackgroundView ||
                sub == cell.accessoryView ||
                sub.tag == kCM6ThumbTag || sub.tag == kCM6PlaylistSubTag || sub.tag == kCM6PlaylistBadgeTag) {
                continue;
            }
            id subCfg = CM6GetConfiguration(sub);
            NSString *cls = NSStringFromClass([sub class]);
            BOOL isIUContent = (subCfg != nil) ||
                (cls && ([cls rangeOfString:@"ContentView" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                         [cls rangeOfString:@"Configuration" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                         [cls hasPrefix:@"IU"]));
            if (isIUContent) {
                if (!cfg && subCfg) cfg = subCfg;
                if (!drawView) drawView = sub;
            }
        }
    }

    if (!cfg) {
        cfg = CM6GetConfiguration(cell.contentView);
    }
    if (!drawView) drawView = fallbackDraw;

    // If cell.contentView itself draws text via drawRect: (no UILabel subviews and no child drawView),
    // treat cell.contentView as drawView and mount the thumbnail in cell!
    UIView *host = nil;
    if (drawView && drawView.superview) {
        host = drawView.superview;
    } else if (!drawView && !hasLabelSubview && cell.textLabel.text.length == 0 && cell.contentView && cell.contentView.superview == cell) {
        drawView = cell.contentView;
        host = cell;
    } else {
        host = cell.contentView;
    }

    if (outDrawView) *outDrawView = drawView;
    if (outHost) *outHost = host;
    return cfg;
}

static UIImageView *CM6EnsureThumbInHost(UITableViewCell *cell, UIView *host, CGFloat leftX, CGFloat cellH, CGFloat size) {
    if (!host) return nil;
    UIImageView *iv = (UIImageView *)[host viewWithTag:kCM6ThumbTag];
    if (!iv && host != cell.contentView) {
        iv = (UIImageView *)[cell.contentView viewWithTag:kCM6ThumbTag];
        if (iv) [host addSubview:iv];
    }
    if (!iv && host != cell) {
        iv = (UIImageView *)[cell viewWithTag:kCM6ThumbTag];
        if (iv) [host addSubview:iv];
    }
    if (!iv) {
        iv = [[UIImageView alloc] initWithFrame:CGRectZero];
        iv.tag = kCM6ThumbTag;
        iv.contentMode = UIViewContentModeScaleToFill;
        // Rounded corners & border are pre-baked in bitmap: zero CoreAnimation offscreen pass = 60fps!
        iv.clipsToBounds = NO;
        iv.userInteractionEnabled = NO;
        iv.layer.zPosition = 10.0f;
        [host addSubview:iv];
    }
    CGRect target = CGRectMake(leftX, floorf((float)((cellH - size) * 0.5f)), size, size);
    if (!CGRectEqualToRect(iv.frame, target)) {
        iv.frame = target;
    }
    if (iv.hidden) iv.hidden = NO;
    if ([host.subviews lastObject] != iv) {
        [host bringSubviewToFront:iv];
    }
    return iv;
}

static UILabel *CM6EnsurePlaylistSubInHost(UIView *host, CGFloat leftX, CGFloat rightReserve, CGFloat cellW, CGFloat cellH) {
    if (!host) return nil;
    UILabel *lbl = (UILabel *)[host viewWithTag:kCM6PlaylistSubTag];
    if (!lbl) {
        lbl = [[UILabel alloc] initWithFrame:CGRectZero];
        lbl.tag = kCM6PlaylistSubTag;
        lbl.backgroundColor = [UIColor clearColor];
        lbl.textColor = [UIColor colorWithRed:0.46f green:0.50f blue:0.55f alpha:1.0f];
        lbl.highlightedTextColor = [UIColor colorWithWhite:1.0f alpha:0.88f];
        lbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.75f];
        lbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        lbl.font = [UIFont fontWithName:@"HelveticaNeue" size:12.0f];
        if (!lbl.font) lbl.font = [UIFont systemFontOfSize:12.0f];
        lbl.lineBreakMode = NSLineBreakByTruncatingTail;
        lbl.layer.zPosition = 11.0f;
        [host addSubview:lbl];
    }
    CGRect target = CGRectMake(leftX, floorf((float)(cellH * 0.5f + 2.0f)), MAX(70.0f, cellW - leftX - rightReserve), 16.0f);
    if (!CGRectEqualToRect(lbl.frame, target)) {
        lbl.frame = target;
    }
    if (lbl.hidden) lbl.hidden = NO;
    return lbl;
}

static UILabel *CM6EnsurePlaylistBadgeInHost(UIView *host, UITableViewCell *cell, CGFloat cellW, CGFloat cellH) {
    if (!host) return nil;
    UILabel *badge = (UILabel *)[host viewWithTag:kCM6PlaylistBadgeTag];
    if (!badge) {
        badge = [[UILabel alloc] initWithFrame:CGRectZero];
        badge.tag = kCM6PlaylistBadgeTag;
        badge.backgroundColor = [UIColor colorWithRed:0.84f green:0.88f blue:0.93f alpha:1.0f];
        badge.textColor = [UIColor colorWithRed:0.25f green:0.32f blue:0.43f alpha:1.0f];
        badge.highlightedTextColor = [UIColor whiteColor];
        badge.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.70f];
        badge.shadowOffset = CGSizeMake(0.0f, 0.5f);
        badge.font = [UIFont fontWithName:@"HelveticaNeue-Bold" size:11.5f];
        if (!badge.font) badge.font = [UIFont boldSystemFontOfSize:11.5f];
        badge.textAlignment = NSTextAlignmentCenter;
        badge.layer.cornerRadius = 10.0f;
        badge.layer.borderWidth = 0.5f;
        badge.layer.borderColor = [UIColor colorWithRed:0.64f green:0.70f blue:0.78f alpha:0.90f].CGColor;
        badge.clipsToBounds = YES;
        badge.layer.zPosition = 11.0f;
        [host addSubview:badge];
    }
    CGFloat rightMargin = (host == cell) ? 34.0f : 6.0f;
    CGFloat bw = 26.0f;
    if (badge.text.length >= 3) bw = 38.0f;
    else if (badge.text.length >= 2) bw = 32.0f;
    CGRect target = CGRectMake(cellW - rightMargin - bw, floorf((float)((cellH - 20.0f) * 0.5f)), bw, 20.0f);
    if (!CGRectEqualToRect(badge.frame, target)) {
        badge.frame = target;
    }
    return badge;
}

static void CM6ShiftCellText(UITableViewCell *cell, id cfg, UIView *drawView, CGFloat shiftX, CGFloat shiftY, CGFloat contentW, CGFloat contentH) {
    objc_setAssociatedObject(cell, &kCM6CellShiftedKey, [NSNumber numberWithBool:YES], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (drawView) {
        CGRect nf = CGRectMake(shiftX, shiftY, MAX(80.0f, contentW - shiftX), contentH);
        BOOL changed = !CGRectEqualToRect(drawView.frame, nf);
        if (!drawView.clipsToBounds) {
            drawView.clipsToBounds = YES;
        }
        if (changed) {
            drawView.frame = nf;
        }
        // Update IUTableCellConfiguration.layoutSize (verified CGSize ABI) so iOS 6 ellipsizes text cleanly before section index!
        if (cfg && [cfg respondsToSelector:@selector(layoutSize)] && [cfg respondsToSelector:@selector(setLayoutSize:)]) {
            Method m = class_getInstanceMethod([cfg class], @selector(layoutSize));
            char retType[32];
            retType[0] = '\0';
            if (m != NULL) {
                method_getReturnType(m, retType, sizeof(retType));
            }
            if (strncmp(retType, "{CGSize", 7) == 0) {
                @try {
                    CGSize curSz = [cfg layoutSize];
                    if (curSz.width > 10.0f &&
                        (fabsf((float)(curSz.width - nf.size.width)) > 1.0f || fabsf((float)(curSz.height - nf.size.height)) > 1.0f)) {
                        [cfg setLayoutSize:nf.size];
                        if ([cfg respondsToSelector:@selector(reloadLayoutInformation)]) {
                            [cfg reloadLayoutInformation];
                        }
                        changed = YES;
                    }
                } @catch (NSException *e) {
                }
            }
        }
        if (changed) {
            [drawView setNeedsDisplay];
        }
    } else {
        for (UIView *sub in cell.contentView.subviews) {
            if (sub.tag == kCM6ThumbTag || sub.tag == kCM6PlaylistSubTag || sub.tag == kCM6PlaylistBadgeTag) continue;
            if ([sub isKindOfClass:[UILabel class]]) {
                CGRect f = sub.frame;
                if (f.origin.x < shiftX + 4.0f) {
                    f.origin.x = shiftX + 8.0f;
                    f.origin.y += shiftY;
                    f.size.width = MAX(80.0f, contentW - f.origin.x - 10.0f);
                    sub.frame = f;
                }
            }
        }
    }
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
    UIView *badge = [cell.contentView viewWithTag:kCM6PlaylistBadgeTag];
    if (!badge) badge = [cell viewWithTag:kCM6PlaylistBadgeTag];
    if ([badge isKindOfClass:[UILabel class]]) {
        badge.hidden = YES;
        [(UILabel *)badge setText:@""];
    }
    NSNumber *wasShifted = objc_getAssociatedObject(cell, &kCM6CellShiftedKey);
    if (wasShifted && [wasShifted boolValue]) {
        UIView *drawView = nil;
        UIView *host = nil;
        CM6FindConfigurationAndDrawView(cell, &drawView, &host);
        if (drawView && drawView.superview) {
            CGRect fullRect = drawView.superview.bounds;
            if (fullRect.size.width > 40.0f && fullRect.size.height > 10.0f && !CGRectEqualToRect(drawView.frame, fullRect)) {
                drawView.frame = fullRect;
                [drawView setNeedsDisplay];
            }
        }
        objc_setAssociatedObject(cell, &kCM6CellShiftedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    objc_setAssociatedObject(cell, &kCM6CellBindKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(cell, &kCM6CellRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@class CM6SongsOverlayView;
@class CM6PlaylistsOverlayView;
@class CM6ArtistsOverlayView;
@class CM6MoreOverlayView;
@class CM6NowPlayingInfoOverlayView;

static char kCM6SongsOverlayKey;
static char kCM6PlaylistsOverlayKey;
static char kCM6ArtistsOverlayKey;
static char kCM6MoreOverlayKey;

static __weak CM6SongsOverlayView *gCM6RootSongsOverlay = nil;
static NSString *gCM6PendingPlayPIDKey = nil;
static BOOL gCM6PendingShuffleAll = NO;

static BOOL CM6TableHasOwnOverlay(UITableView *tv) {
    if (!tv) return NO;
    return (objc_getAssociatedObject(tv, &kCM6SongsOverlayKey) != nil ||
            objc_getAssociatedObject(tv, &kCM6PlaylistsOverlayKey) != nil ||
            objc_getAssociatedObject(tv, &kCM6ArtistsOverlayKey) != nil ||
            objc_getAssociatedObject(tv, &kCM6MoreOverlayKey) != nil);
}

static BOOL CM6IsInsideOwnOverlay(UIView *v) {
    UIView *p = v.superview;
    int guard = 0;
    while (p && guard < 10) {
        if ([p isKindOfClass:[CM6LyricsView class]] ||
            [p isKindOfClass:[CM6NowPlayingOverlayView class]] ||
            [p isKindOfClass:NSClassFromString(@"CM6SongsOverlayView")] ||
            [p isKindOfClass:NSClassFromString(@"CM6PlaylistsOverlayView")] ||
            [p isKindOfClass:NSClassFromString(@"CM6ArtistsOverlayView")] ||
            [p isKindOfClass:NSClassFromString(@"CM6MoreOverlayView")] ||
            [p isKindOfClass:NSClassFromString(@"CM6NowPlayingInfoOverlayView")]) {
            return YES;
        }
        p = p.superview;
        guard++;
    }
    return NO;
}

static void CM6EnhanceMediaCell(UITableViewCell *cell) {
    if (!cell) return;
    if (cell.reuseIdentifier && [cell.reuseIdentifier hasPrefix:@"CM6"]) return;
    if (CM6IsInsideOwnOverlay(cell)) return;

    UITableView *tv = CM6FindTableViewForCell(cell);
    // Zero wasted CPU on hidden stock tables already replaced by our dedicated overlays!
    if (tv && CM6TableHasOwnOverlay(tv)) return;

    UIView *drawView = nil;
    UIView *host = nil;
    id cfg = CM6FindConfigurationAndDrawView(cell, &drawView, &host);
    NSString *cfgCls = cfg ? NSStringFromClass([cfg class]) : nil;

    UIViewController *vc = tv ? CM6FindViewControllerForView(tv) : nil;
    NSString *vcCls = vc ? NSStringFromClass([vc class]) : nil;
    NSString *dsCls = (tv && tv.dataSource) ? NSStringFromClass([tv.dataSource class]) : nil;

    // Resolve visible navigation bar title & active tab title even across nested iPodUI child controllers!
    UITabBarController *tbc = vc ? vc.tabBarController : nil;
    if (!tbc && gCM6MiniPlayerBar) tbc = gCM6MiniPlayerBar.ownerTabBarController;
    UINavigationController *nav = vc ? vc.navigationController : nil;
    if (!nav && tbc && [tbc.selectedViewController isKindOfClass:[UINavigationController class]]) {
        nav = (UINavigationController *)tbc.selectedViewController;
    }
    NSString *vcTitle = nil;
    if (vc && vc.navigationItem.title.length > 0) vcTitle = vc.navigationItem.title;
    else if (vc && vc.title.length > 0) vcTitle = vc.title;
    else if (nav && nav.navigationBar.topItem.title.length > 0) vcTitle = nav.navigationBar.topItem.title;
    else if (nav && nav.topViewController.navigationItem.title.length > 0) vcTitle = nav.topViewController.navigationItem.title;
    else if (nav && nav.topViewController.title.length > 0) vcTitle = nav.topViewController.title;
    NSString *tabTitle = (tbc && tbc.tabBar.selectedItem.title.length > 0) ? tbc.tabBar.selectedItem.title : nil;
    BOOL isAtTabRoot = (!nav || nav.viewControllers.count <= 1);

    // Exclude non-song/non-playlist screens (Albums, Artists, More, Shuffle, Genres, etc.)
    if (cfgCls) {
        BOOL cfgIsSong = ([cfgCls rangeOfString:@"Song" options:NSCaseInsensitiveSearch].location != NSNotFound);
        if ([cfgCls rangeOfString:@"Shuffle" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            CM6ResetCellEnhancement(cell);
            return;
        }
        if (!cfgIsSong &&
            ([cfgCls rangeOfString:@"Album" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [cfgCls rangeOfString:@"Artist" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [cfgCls rangeOfString:@"Genre" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [cfgCls rangeOfString:@"Composer" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [cfgCls rangeOfString:@"Podcast" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [cfgCls rangeOfString:@"Video" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [cfgCls rangeOfString:@"More" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
            CM6ResetCellEnhancement(cell);
            return;
        }
    }

    BOOL isSongsScreen = NO;
    BOOL isExcludedScreen = NO;
    NSString *effectiveTitle = vcTitle.length > 0 ? vcTitle : (isAtTabRoot ? tabTitle : nil);
    if (effectiveTitle.length > 0) {
        if ([effectiveTitle caseInsensitiveCompare:@"B\u00e0i h\u00e1t"] == NSOrderedSame ||
            [effectiveTitle caseInsensitiveCompare:@"Songs"] == NSOrderedSame ||
            [effectiveTitle rangeOfString:@"T\u1ea5t c\u1ea3 B\u00e0i h\u00e1t" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [effectiveTitle rangeOfString:@"All Songs" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            isSongsScreen = YES;
        } else if ([effectiveTitle caseInsensitiveCompare:@"Album"] == NSOrderedSame ||
                   [effectiveTitle caseInsensitiveCompare:@"Albums"] == NSOrderedSame ||
                   [effectiveTitle caseInsensitiveCompare:@"Ngh\u1ec7 s\u1ef9"] == NSOrderedSame ||
                   [effectiveTitle caseInsensitiveCompare:@"Ngh\u1ec7 s\u0129"] == NSOrderedSame ||
                   [effectiveTitle caseInsensitiveCompare:@"Artists"] == NSOrderedSame ||
                   [effectiveTitle caseInsensitiveCompare:@"Th\u00eam"] == NSOrderedSame ||
                   [effectiveTitle caseInsensitiveCompare:@"More"] == NSOrderedSame) {
            isExcludedScreen = YES;
        }
    }
    if (!isSongsScreen && !isExcludedScreen && isAtTabRoot && tabTitle.length > 0) {
        if ([tabTitle caseInsensitiveCompare:@"B\u00e0i h\u00e1t"] == NSOrderedSame ||
            [tabTitle caseInsensitiveCompare:@"Songs"] == NSOrderedSame) {
            isSongsScreen = YES;
        }
    }
    if (!isSongsScreen && ((cfgCls && [cfgCls rangeOfString:@"Song" options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                           (vcCls && [vcCls rangeOfString:@"Song" options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                           (dsCls && [dsCls rangeOfString:@"Song" options:NSCaseInsensitiveSearch].location != NSNotFound))) {
        isSongsScreen = YES;
    }
    if (!isSongsScreen && !isExcludedScreen) {
        NSString *checkStr = vcCls ? vcCls : dsCls;
        if (checkStr &&
            ([checkStr rangeOfString:@"Album" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [checkStr rangeOfString:@"Artist" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [checkStr rangeOfString:@"More" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [checkStr rangeOfString:@"Genre" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [checkStr rangeOfString:@"Podcast" options:NSCaseInsensitiveSearch].location != NSNotFound ||
             [checkStr rangeOfString:@"Video" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
            isExcludedScreen = YES;
        }
    }
    if (isExcludedScreen) {
        CM6ResetCellEnhancement(cell);
        return;
    }

    NSString *cellTitle = nil;
    NSString *cellSub = nil;
    CM6ExtractCellStrings(cell, cfg, &cellTitle, &cellSub);

    if (CM6StringLooksLikeShuffleTitle(cellTitle)) {
        CM6ResetCellEnhancement(cell);
        return;
    }

    NSIndexPath *ip = tv ? [tv indexPathForCell:cell] : nil;

    // 4-Layer Entity Resolution:
    //   1. Configuration / cell object ivars
    //   2. Live UITableView dataSource (query / queries / entities)
    //   3. Public [MPMediaQuery songsQuery] section+row mapping (with title verification)
    //   4. Public [MPMediaQuery songsQuery] title+subtitle dictionary lookup
    BOOL tableAddPlaylist = NO;
    id entity = CM6GetEntityFromConfig(cfg);
    if (!entity) {
        entity = CM6SafeScanForMediaEntity(cell);
    }
    if (!entity && tv && ip) {
        entity = CM6EntityFromTableViewCell(cell, tv, ip, isSongsScreen, &tableAddPlaylist);
        // Cross-check section/row hit against visible title if available (handles search filter / custom sort)
        if ([entity isKindOfClass:[MPMediaItem class]] && cellTitle.length > 0) {
            id itemTitle = [(MPMediaItem *)entity valueForProperty:MPMediaItemPropertyTitle];
            if ([itemTitle isKindOfClass:[NSString class]] && [(NSString *)itemTitle length] > 0 &&
                [(NSString *)itemTitle caseInsensitiveCompare:cellTitle] != NSOrderedSame) {
                MPMediaItem *byTitle = [[CM6MediaCache sharedCache] songForTitle:cellTitle subtitle:cellSub];
                if (byTitle) entity = byTitle;
            }
        }
    }
    if (!entity && cellTitle.length > 0 && (isSongsScreen || (cfgCls && [cfgCls rangeOfString:@"Track" options:NSCaseInsensitiveSearch].location != NSNotFound))) {
        entity = [[CM6MediaCache sharedCache] songForTitle:cellTitle subtitle:cellSub];
    }

    // If cell hasn't been assigned an indexPath yet in UITableView, retry once on next runloop turn
    if (!entity && !tableAddPlaylist && tv && !ip) {
        NSNumber *retried = objc_getAssociatedObject(cell, &kCM6CellRetryKey);
        if (!retried) {
            objc_setAssociatedObject(cell, &kCM6CellRetryKey, [NSNumber numberWithBool:YES], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UITableViewCell *weakCell = cell;
            dispatch_async(dispatch_get_main_queue(), ^{
                UITableViewCell *sc = weakCell;
                if (sc && sc.superview) {
                    objc_setAssociatedObject(sc, &kCM6CellRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    CM6EnhanceMediaCell(sc);
                }
            });
        }
        return;
    }

    if (!host) host = cell.contentView;
    CGFloat contentW = host.bounds.size.width;
    CGFloat contentH = host.bounds.size.height;
    if (contentW < 100.0f) contentW = cell.bounds.size.width;
    if (contentH < 20.0f) contentH = cell.bounds.size.height;
    if (contentH < 20.0f) return;

    // ---- CASE A: "Add Playlist..." row ("Them DS bai hat...") ----
    BOOL isAddPlaylistRow = tableAddPlaylist ||
                            (cfgCls && [cfgCls rangeOfString:@"AddPlaylist" options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                            (!entity && cellTitle.length > 0 &&
                             ([cellTitle rangeOfString:@"Th\u00eam DS" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                              [cellTitle rangeOfString:@"Add Playlist" options:NSCaseInsensitiveSearch].location != NSNotFound));
    if (isAddPlaylistRow) {
        CGFloat addSz = (contentH >= 50.0f) ? 42.0f : 36.0f;
        CGFloat shiftX = addSz + 10.0f;
        UIImageView *iv = CM6EnsureThumbInHost(cell, host, 7.0f, contentH, addSz);
        if (iv.image != CM6AddPlaylistIconImage()) iv.image = CM6AddPlaylistIconImage();
        UILabel *sub = CM6EnsurePlaylistSubInHost(host, shiftX + 10.0f, 16.0f, contentW, contentH);
        sub.text = CM6IsVietnamese() ? @"T\u1ea1o danh s\u00e1ch ph\u00e1t m\u1edbi" : @"Create a new playlist";
        UIView *badge = [host viewWithTag:kCM6PlaylistBadgeTag];
        if (badge) badge.hidden = YES;
        CM6ShiftCellText(cell, cfg, drawView, shiftX, -7.0f, contentW, contentH);
        return;
    }

    // ---- CASE B: Playlist row ("DS bai hat") ----
    if ([entity isKindOfClass:[MPMediaPlaylist class]]) {
        MPMediaPlaylist *playlist = (MPMediaPlaylist *)entity;
        CGFloat plThumbSz = (contentH >= 50.0f) ? 44.0f : 38.0f;
        CGFloat plShiftX = plThumbSz + 10.0f;
        UIImageView *iv = CM6EnsureThumbInHost(cell, host, 7.0f, contentH, plThumbSz);
        CGFloat badgeReserve = (host == cell) ? 76.0f : 48.0f;
        UILabel *subLbl = CM6EnsurePlaylistSubInHost(host, plShiftX + 10.0f, badgeReserve, contentW, contentH);
        UILabel *badgeLbl = CM6EnsurePlaylistBadgeInHost(host, cell, contentW, contentH);
        CM6ShiftCellText(cell, cfg, drawView, plShiftX, -8.0f, contentW, contentH);

        id pidObj = [playlist valueForProperty:MPMediaPlaylistPropertyPersistentID];
        NSString *bindKey = [NSString stringWithFormat:@"pl_%@", pidObj ? pidObj : [NSString stringWithFormat:@"%p", playlist]];
        NSString *prevKey = objc_getAssociatedObject(cell, &kCM6CellBindKey);
        if (![bindKey isEqualToString:prevKey] || !iv.image) {
            objc_setAssociatedObject(cell, &kCM6CellBindKey, bindKey, OBJC_ASSOCIATION_COPY_NONATOMIC);
            iv.image = CM6PlaylistPlaceholderImage();
            subLbl.text = @"";
            badgeLbl.hidden = YES;
            __weak UITableViewCell *weakCell = cell;
            __weak UIView *weakHost = host;
            [[CM6MediaCache sharedCache] loadPlaylistMeta:playlist shouldDecode:^BOOL{
                UITableViewCell *sc = weakCell;
                if (!sc) return NO;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                return [bindKey isEqualToString:curKey];
            } completion:^(UIImage *mosaic, NSString *subtitle, NSUInteger songCount) {
                UITableViewCell *sc = weakCell;
                UIView *sh = weakHost;
                if (!sc || !sh) return;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                if (![bindKey isEqualToString:curKey]) return;
                UIImageView *curIV = (UIImageView *)[sh viewWithTag:kCM6ThumbTag];
                UILabel *curSub = (UILabel *)[sh viewWithTag:kCM6PlaylistSubTag];
                UILabel *curBadge = (UILabel *)[sh viewWithTag:kCM6PlaylistBadgeTag];
                if (curIV && mosaic) curIV.image = mosaic;
                if (curSub && subtitle) curSub.text = subtitle;
                if (curBadge) {
                    curBadge.text = [NSString stringWithFormat:@"%lu", (unsigned long)songCount];
                    curBadge.hidden = NO;
                    CGFloat cw = sh.bounds.size.width;
                    CGFloat ch = sh.bounds.size.height;
                    if (cw < 100.0f) cw = sc.bounds.size.width;
                    if (ch < 20.0f) ch = sc.bounds.size.height;
                    CM6EnsurePlaylistBadgeInHost(sh, sc, cw, ch);
                }
            }];
        }
        return;
    }

    // ---- CASE C: Song row ("Bai hat" & Playlist song lists) ----
    if ([entity isKindOfClass:[MPMediaItem class]]) {
        MPMediaItem *song = (MPMediaItem *)entity;
        CGFloat sgSz = (contentH >= 50.0f) ? 42.0f : 36.0f;
        CGFloat sgShiftX = sgSz + 6.0f;
        UIImageView *iv = CM6EnsureThumbInHost(cell, host, 6.0f, contentH, sgSz);
        UILabel *sub = (UILabel *)[host viewWithTag:kCM6PlaylistSubTag];
        if (sub) sub.hidden = YES;
        UIView *badge = [host viewWithTag:kCM6PlaylistBadgeTag];
        if (badge) badge.hidden = YES;
        CM6ShiftCellText(cell, cfg, drawView, sgShiftX, 0.0f, contentW, contentH);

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
                [[CM6MediaCache sharedCache] loadArtForSong:song coalesce:YES shouldDecode:^BOOL{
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
        return;
    }

    CM6ResetCellEnhancement(cell);
}

// ============================================================================
// Stock-Faithful Classic iOS 6 Songs Overlay ("Bai hat" with 40x40 Album Art)
// ============================================================================
@interface CM6SongEntry : NSObject
@property (nonatomic, strong) MPMediaItem *item;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *searchBlob;
@property (nonatomic, copy) NSString *pidKey;
@property (nonatomic, assign) NSUInteger origIndex;
@property (nonatomic, copy) NSString *sectionTitle;
@property (nonatomic, assign) NSUInteger sectionRow;
@end

@implementation CM6SongEntry
@end

@interface CM6SongSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) NSArray *entries;
@end

@implementation CM6SongSection
@end

@interface CM6SongsTableView : UITableView
@end

@implementation CM6SongsTableView

- (void)layoutSubviews {
    [super layoutSubviews];
    // Pin the right-edge A-Z # index bar to the visible viewport (bounds.origin.y = contentOffset.y!)
    // cleanly between the pinned Search bar at top and Mini Player at bottom!
    CGFloat topPad = 2.0f;
    CGFloat botInset = MAX(0.0f, self.contentInset.bottom);
    CGFloat availH = self.bounds.size.height - topPad - botInset - 2.0f;
    if (availH < 80.0f) return;

    CGFloat visTop = self.bounds.origin.y + topPad;
    for (UIView *sub in self.subviews) {
        NSString *cls = NSStringFromClass([sub class]);
        if (cls && [cls rangeOfString:@"TableViewIndex" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            CGRect f = sub.frame;
            CGRect target = CGRectMake(f.origin.x, visTop, f.size.width, availH);
            BOOL heightChanged = (fabsf((float)(f.size.height - target.size.height)) > 0.5f);
            if (fabsf((float)(f.origin.y - target.origin.y)) > 0.5f || heightChanged) {
                sub.frame = target;
                if (heightChanged) {
                    [sub setNeedsDisplay];
                }
            }
            break;
        }
    }
}

@end

static UITableView *CM6FindStockTableViewInView(UIView *root);

static MPMediaPlaylist *CM6FindPlaylistByPersistentID(NSNumber *pid) {
    if (!pid) return nil;
    @try {
        MPMediaQuery *pq = [MPMediaQuery playlistsQuery];
        NSArray *cols = [pq collections];
        for (MPMediaPlaylist *pl in cols) {
            if (![pl isKindOfClass:[MPMediaPlaylist class]]) continue;
            id pObj = [pl valueForProperty:MPMediaPlaylistPropertyPersistentID];
            if (pObj && [pObj isEqual:pid]) {
                return pl;
            }
        }
    } @catch (NSException *e) {
    }
    return nil;
}

@protocol CM6PlaylistDeletionProtocol <NSObject>
- (BOOL)deletePlaylistWithPersistentID:(NSNumber *)pid name:(NSString *)name;
@end

static char kCM6SavedRightBarBtnKey;
static char kCM6AutoFinishEditKey;

@interface CM6SongsOverlayView : UIView <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate, UIActionSheetDelegate>
@property (nonatomic, weak) UITableView *stockTableView;
@property (nonatomic, strong) MPMediaPlaylist *targetPlaylist;
@property (nonatomic, assign) BOOL isPickerMode;
@property (nonatomic, strong) NSMutableSet *pickedPIDKeys;
@property (nonatomic, strong) UIView *playlistBannerView;
@property (nonatomic, strong) UIImageView *playlistBannerArt;
@property (nonatomic, strong) UILabel *playlistBannerTitle;
@property (nonatomic, strong) UILabel *playlistBannerSub;
@property (nonatomic, strong) UIButton *playlistEditBtn;
@property (nonatomic, strong) UIButton *playlistDeleteBtn;
@property (nonatomic, assign) BOOL playlistEditable;
@property (nonatomic, assign) BOOL suppressHideForInlineDelete;
@property (nonatomic, assign) BOOL isReorderMode;
@property (nonatomic, copy) NSString *savedBannerSubtitle;
@property (nonatomic, strong) UILongPressGestureRecognizer *reorderLongPress;
@property (nonatomic, strong) UIImageView *dragSnapshotView;
@property (nonatomic, strong) NSIndexPath *dragInitialIP;
@property (nonatomic, strong) NSIndexPath *dragCurrentIP;
@property (nonatomic, assign) CGFloat dragTouchOffsetY;
@property (nonatomic, strong) CM6SongsTableView *tableView;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UILabel *footerCountLabel;
@property (nonatomic, strong) UIFont *songTitleFont;
@property (nonatomic, strong) UIFont *songSubFont;
@property (nonatomic, strong) UIFont *shuffleFont;
@property (nonatomic, strong) UIFont *sectionHeaderFont;
@property (nonatomic, strong) UIColor *rowBgColor;
@property (nonatomic, strong) NSArray *allEntries;
@property (nonatomic, strong) NSArray *sections;
@property (nonatomic, strong) NSArray *sectionIndexTitles;
@property (nonatomic, strong) NSArray *filteredEntries;
@property (nonatomic, assign) BOOL isSearching;
@property (nonatomic, assign) BOOL isSearchEditing;
@property (nonatomic, assign) BOOL isLoadingData;
@property (nonatomic, copy) NSString *currentPlayingPID;
- (void)configureForPlaylist:(MPMediaPlaylist *)playlist;
- (void)configureForPickerWithPrompt:(NSString *)prompt;
- (void)reloadSongsIfNeeded:(BOOL)force;
- (void)refreshNowPlayingHighlight;
- (void)triggerShuffleAll;
- (BOOL)playSongByPIDKey:(NSString *)pidKey;
- (void)setInlineEditMode:(BOOL)editing;
@end

@implementation CM6SongsOverlayView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = CM6ThemeRowBgColor();
        self.rowBgColor = CM6ThemeRowBgColor();
        self.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        self.clipsToBounds = YES;

        self.songTitleFont = CM6ThemeTitleFont(16.0f);
        self.songSubFont = CM6ThemeSubFont(12.5f);
        self.shuffleFont = CM6ThemeTitleFont(17.0f);
        self.sectionHeaderFont = CM6ThemeTitleFont(13.5f);

        CGFloat initW = MAX(320.0f, frame.size.width);
        CGFloat initH = MAX(100.0f, frame.size.height);

        // Pin stock-faithful classic silver iOS 6 Search Bar directly above tableView so the
        // right-edge quick index (magnifying glass + A..Z #) NEVER overlaps the search bar or Cancel button!
        self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, 44.0f)];
        self.searchBar.placeholder = CM6IsVietnamese() ? @"T\u00ecm ki\u1ebfm" : @"Search";
        self.searchBar.tintColor = [UIColor colorWithRed:0.78f green:0.79f blue:0.81f alpha:1.0f];
        if ([self.searchBar respondsToSelector:@selector(setBackgroundImage:)]) {
            [self.searchBar setBackgroundImage:CM6SilverSearchBarBgImage()];
        }
        if ([self.searchBar respondsToSelector:@selector(setSearchFieldBackgroundImage:forState:)]) {
            [self.searchBar setSearchFieldBackgroundImage:CM6SilverSearchFieldBgImage() forState:UIControlStateNormal];
        }
        self.searchBar.delegate = self;
        [self addSubview:self.searchBar];

        self.tableView = [[CM6SongsTableView alloc] initWithFrame:CGRectMake(0.0f, 44.0f, initW, MAX(60.0f, initH - 44.0f)) style:UITableViewStylePlain];
        self.tableView.backgroundColor = self.rowBgColor;
        self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
        self.tableView.separatorColor = CM6ThemeSepColor();
        self.tableView.sectionIndexMinimumDisplayRowCount = 8;
        if ([self.tableView respondsToSelector:@selector(setSectionIndexColor:)]) {
            [self.tableView setSectionIndexColor:CM6ThemeSubColor()];
        }
        if ([self.tableView respondsToSelector:@selector(setSectionIndexTrackingBackgroundColor:)]) {
            [self.tableView setSectionIndexTrackingBackgroundColor:[UIColor colorWithWhite:0.0f alpha:0.08f]];
        }
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        [self addSubview:self.tableView];

        // Smooth 60fps press-and-hold drag reordering (enabled ONLY during Reorder mode -> 0% overhead normally!)
        self.reorderLongPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onReorderLongPress:)];
        self.reorderLongPress.minimumPressDuration = 0.25;
        self.reorderLongPress.enabled = NO;
        [self.tableView addGestureRecognizer:self.reorderLongPress];

        UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, 46.0f)];
        footer.backgroundColor = self.rowBgColor;
        self.footerCountLabel = [[UILabel alloc] initWithFrame:footer.bounds];
        self.footerCountLabel.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        self.footerCountLabel.backgroundColor = self.rowBgColor;
        self.footerCountLabel.textAlignment = NSTextAlignmentCenter;
        self.footerCountLabel.font = CM6ThemeSubFont(13.0f);
        self.footerCountLabel.textColor = CM6ThemeSubColor();
        self.footerCountLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        self.footerCountLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        [footer addSubview:self.footerCountLabel];
        self.tableView.tableFooterView = footer;

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onTrackChanged:) name:@"MPAVControllerItemChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onLibraryChanged:) name:MPMediaLibraryDidChangeNotification object:nil];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.searchBar.frame = CGRectMake(0.0f, 0.0f, w, 44.0f);
    self.tableView.frame = CGRectMake(0.0f, 44.0f, w, MAX(60.0f, h - 44.0f));
}

- (void)styleSilverCancelButtonInView:(UIView *)root {
    CM6StyleSilverCancelButtonInView(root);
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)onTrackChanged:(NSNotification *)note {
    [self refreshNowPlayingHighlight];
}

- (void)onLibraryChanged:(NSNotification *)note {
    [self reloadSongsIfNeeded:YES];
}

- (void)refreshNowPlayingHighlight {
    NSString *key = nil;
    CM6ReadCurrentTrackInfo(&key, NULL, NULL, NULL, NULL, NULL);
    if ((key == nil && self.currentPlayingPID == nil) || [key isEqualToString:self.currentPlayingPID]) {
        return;
    }
    self.currentPlayingPID = key;
    NSArray *visible = [self.tableView indexPathsForVisibleRows];
    for (NSIndexPath *ip in visible) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
        if (!cell || ![cell.reuseIdentifier isEqualToString:@"CM6SongRowCell"]) continue;
        CM6SongEntry *entry = [self entryForIndexPath:ip];
        [self updateActiveStyleOnCell:cell isPlaying:(entry && self.currentPlayingPID.length > 0 && [entry.pidKey isEqualToString:self.currentPlayingPID])];
    }
}

- (void)configureForPlaylist:(MPMediaPlaylist *)playlist {
    self.targetPlaylist = playlist;
    if (playlist) {
        if (!self.playlistBannerView) {
            CGFloat w = MAX(320.0f, self.bounds.size.width);
            UIView *banner = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, w, 62.0f)];
            banner.backgroundColor = [UIColor colorWithRed:0.905f green:0.913f blue:0.925f alpha:1.0f];

            CAGradientLayer *bg = [CAGradientLayer layer];
            bg.frame = banner.bounds;
            bg.colors = [NSArray arrayWithObjects:
                (id)[UIColor colorWithRed:0.945f green:0.950f blue:0.960f alpha:1.0f].CGColor,
                (id)[UIColor colorWithRed:0.875f green:0.885f blue:0.900f alpha:1.0f].CGColor,
                nil];
            [banner.layer insertSublayer:bg atIndex:0];

            UIView *botLine = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 61.5f, w, 0.5f)];
            botLine.backgroundColor = [UIColor colorWithWhite:0.70f alpha:1.0f];
            botLine.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [banner addSubview:botLine];

            UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(10.0f, 8.0f, 46.0f, 46.0f)];
            art.contentMode = UIViewContentModeScaleToFill;
            art.image = CM6PlaylistPlaceholderImage();
            [banner addSubview:art];
            self.playlistBannerArt = art;

            UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(66.0f, 11.0f, w - 78.0f, 22.0f)];
            tLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            tLbl.backgroundColor = [UIColor clearColor];
            tLbl.font = CM6ThemeTitleFont(16.0f);
            tLbl.textColor = CM6ThemeTitleColor();
            tLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.85f];
            tLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
            tLbl.lineBreakMode = NSLineBreakByTruncatingTail;
            [banner addSubview:tLbl];
            self.playlistBannerTitle = tLbl;

            UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectMake(66.0f, 34.0f, w - 78.0f, 16.0f)];
            sLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            sLbl.backgroundColor = [UIColor clearColor];
            sLbl.font = self.songSubFont;
            sLbl.textColor = CM6ThemeSubColor();
            sLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.75f];
            sLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
            sLbl.lineBreakMode = NSLineBreakByTruncatingTail;
            [banner addSubview:sLbl];
            self.playlistBannerSub = sLbl;

            UIButton *editBtn = [UIButton buttonWithType:UIButtonTypeCustom];
            editBtn.frame = CGRectMake(w - 108.0f, 17.0f, 46.0f, 28.0f);
            editBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
            [editBtn setBackgroundImage:CM6StyledButtonBgImage(0, NO) forState:UIControlStateNormal];
            [editBtn setBackgroundImage:CM6StyledButtonBgImage(0, YES) forState:UIControlStateHighlighted];
            [editBtn setTitle:(CM6IsVietnamese() ? @"S\u1eeda" : @"Edit") forState:UIControlStateNormal];
            [editBtn setTitleColor:[UIColor colorWithRed:0.16f green:0.18f blue:0.22f alpha:1.0f] forState:UIControlStateNormal];
            [editBtn setTitleShadowColor:[UIColor colorWithWhite:1.0f alpha:0.90f] forState:UIControlStateNormal];
            editBtn.titleLabel.font = CM6ThemeTitleFont(12.0f);
            editBtn.titleLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
            [editBtn addTarget:self action:@selector(onPlaylistEditTapped) forControlEvents:UIControlEventTouchUpInside];
            editBtn.hidden = YES;
            [banner addSubview:editBtn];
            self.playlistEditBtn = editBtn;

            UIButton *delBtn = [UIButton buttonWithType:UIButtonTypeCustom];
            delBtn.frame = CGRectMake(w - 56.0f, 17.0f, 46.0f, 28.0f);
            delBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
            [delBtn setBackgroundImage:CM6StyledButtonBgImage(1, NO) forState:UIControlStateNormal];
            [delBtn setBackgroundImage:CM6StyledButtonBgImage(1, YES) forState:UIControlStateHighlighted];
            [delBtn setTitle:(CM6IsVietnamese() ? @"X\u00f3a" : @"Delete") forState:UIControlStateNormal];
            [delBtn setTitleColor:CM6ThemeTitleColor() forState:UIControlStateNormal];
            [delBtn setTitleShadowColor:[UIColor colorWithWhite:1.0f alpha:0.80f] forState:UIControlStateNormal];
            delBtn.titleLabel.font = CM6ThemeTitleFont(12.0f);
            delBtn.titleLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
            [delBtn addTarget:self action:@selector(onPlaylistDeleteTapped) forControlEvents:UIControlEventTouchUpInside];
            delBtn.hidden = YES;
            [banner addSubview:delBtn];
            self.playlistDeleteBtn = delBtn;

            self.playlistBannerView = banner;
        }
        BOOL isEditable = [self detectPlaylistEditable:playlist];
        self.playlistEditable = isEditable;
        if (!isEditable && self.tableView.isEditing) {
            [self setInlineEditMode:NO];
        }
        self.playlistEditBtn.hidden = (!isEditable || self.tableView.isEditing);
        self.playlistDeleteBtn.hidden = !isEditable;
        CGFloat bw = MAX(320.0f, self.playlistBannerView.bounds.size.width);
        CGFloat textRight = isEditable ? (bw - 116.0f) : (bw - 12.0f);
        self.playlistBannerTitle.frame = CGRectMake(66.0f, 11.0f, MAX(80.0f, textRight - 66.0f), 22.0f);
        self.playlistBannerSub.frame = CGRectMake(66.0f, 34.0f, MAX(80.0f, textRight - 66.0f), 16.0f);

        id nameObj = [playlist valueForProperty:MPMediaPlaylistPropertyName];
        self.playlistBannerTitle.text = [nameObj isKindOfClass:[NSString class]] ? (NSString *)nameObj : @"";
        self.playlistBannerSub.text = @"";
        self.tableView.tableHeaderView = self.playlistBannerView;

        __weak CM6SongsOverlayView *weakSelf = self;
        [[CM6MediaCache sharedCache] loadPlaylistMeta:playlist shouldDecode:^BOOL{
            return (weakSelf != nil);
        } completion:^(UIImage *mosaic, NSString *subtitle, NSUInteger songCount) {
            CM6SongsOverlayView *ss = weakSelf;
            if (!ss || ss.targetPlaylist != playlist) return;
            if (mosaic) ss.playlistBannerArt.image = mosaic;
            if (subtitle) {
                ss.savedBannerSubtitle = subtitle;
                if (!ss.isReorderMode) ss.playlistBannerSub.text = subtitle;
            }
        }];
    } else {
        if (self.tableView.isEditing) {
            [self setInlineEditMode:NO];
        }
        self.playlistEditable = NO;
        self.tableView.tableHeaderView = nil;
    }
}

- (void)configureForPickerWithPrompt:(NSString *)prompt {
    self.isPickerMode = YES;
    self.targetPlaylist = nil;
    self.playlistEditable = NO;
    self.tableView.tableHeaderView = nil;
    if (!self.pickedPIDKeys) {
        self.pickedPIDKeys = [NSMutableSet set];
    }
    // Pre-mark songs already inside the destination playlist if its name appears in prompt (e.g. "Them bai hat vao “A”.")
    if (prompt.length > 0 && self.pickedPIDKeys.count == 0) {
        NSString *plName = nil;
        NSRange q1 = [prompt rangeOfString:@"\u201C"];
        NSRange q2 = [prompt rangeOfString:@"\u201D"];
        if (q1.location != NSNotFound && q2.location != NSNotFound && q2.location > q1.location + 1) {
            plName = [prompt substringWithRange:NSMakeRange(q1.location + 1, q2.location - q1.location - 1)];
        } else {
            NSRange a1 = [prompt rangeOfString:@"\""];
            if (a1.location != NSNotFound && a1.location + 1 < prompt.length) {
                NSRange a2 = [prompt rangeOfString:@"\"" options:0 range:NSMakeRange(a1.location + 1, prompt.length - a1.location - 1)];
                if (a2.location != NSNotFound && a2.location > a1.location + 1) {
                    plName = [prompt substringWithRange:NSMakeRange(a1.location + 1, a2.location - a1.location - 1)];
                }
            }
        }
        if (plName.length > 0) {
            @try {
                MPMediaQuery *pq = [MPMediaQuery playlistsQuery];
                for (MPMediaPlaylist *pl in [pq collections]) {
                    id nObj = [pl valueForProperty:MPMediaPlaylistPropertyName];
                    if ([nObj isKindOfClass:[NSString class]] && [(NSString *)nObj caseInsensitiveCompare:plName] == NSOrderedSame) {
                        for (MPMediaItem *it in pl.items) {
                            id pObj = [it valueForProperty:MPMediaItemPropertyPersistentID];
                            if (pObj) [self.pickedPIDKeys addObject:[NSString stringWithFormat:@"%@", pObj]];
                        }
                        break;
                    }
                }
            } @catch (NSException *e) {}
        }
    }
}

- (UIButton *)findStockButtonInView:(UIView *)root matchingExact:(NSArray *)titles {
    if (!root || !titles) return nil;
    if ([root isKindOfClass:[UIButton class]]) {
        NSString *t = [(UIButton *)root titleForState:UIControlStateNormal];
        if (t.length == 0) t = [(UIButton *)root currentTitle];
        if (t.length > 0) {
            for (NSString *cand in titles) {
                if ([t caseInsensitiveCompare:cand] == NSOrderedSame) {
                    return (UIButton *)root;
                }
            }
        }
    }
    for (UIView *sub in root.subviews) {
        UIButton *hit = [self findStockButtonInView:sub matchingExact:titles];
        if (hit) return hit;
    }
    return nil;
}

- (BOOL)detectPlaylistEditable:(MPMediaPlaylist *)playlist {
    if (!playlist) return NO;
    if ((playlist.playlistAttributes & MPMediaPlaylistAttributeOnTheGo) != 0) return YES;
    UITableView *stv = self.stockTableView;
    if (stv) {
        NSArray *editNames = [NSArray arrayWithObjects:@"S\u1eeda", @"Edit", nil];
        if ([self findStockButtonInView:stv matchingExact:editNames] != nil) return YES;
        if (stv.dataSource && [stv.dataSource respondsToSelector:@selector(tableView:canEditRowAtIndexPath:)]) {
            NSInteger secs = [stv numberOfSections];
            for (NSInteger s = secs - 1; s >= 0; s--) {
                if ([stv numberOfRowsInSection:s] > 0) {
                    @try {
                        NSIndexPath *ip = [NSIndexPath indexPathForRow:([stv numberOfRowsInSection:s] - 1) inSection:s];
                        if ([stv.dataSource tableView:stv canEditRowAtIndexPath:ip]) return YES;
                    } @catch (NSException *e) {}
                    break;
                }
            }
        }
    }
    return NO;
}

- (NSString *)playlistOrderDefaultsKey {
    if (!self.targetPlaylist) return nil;
    id pidObj = [self.targetPlaylist valueForProperty:MPMediaPlaylistPropertyPersistentID];
    if (!pidObj) return nil;
    return [NSString stringWithFormat:@"CM6PlaylistOrder_%@", pidObj];
}

- (void)saveCurrentPlaylistOrderToDefaults {
    NSString *key = [self playlistOrderDefaultsKey];
    if (key.length == 0 || !self.sections || self.sections.count == 0) return;
    CM6SongSection *sec = [self.sections objectAtIndex:0];
    if (!sec || !sec.entries) return;
    NSMutableArray *order = [NSMutableArray arrayWithCapacity:sec.entries.count];
    for (CM6SongEntry *e in sec.entries) {
        if (e.pidKey.length > 0) [order addObject:e.pidKey];
    }
    [[NSUserDefaults standardUserDefaults] setObject:order forKey:key];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)persistPlaylistMoveFromRow:(NSInteger)fromRow toRow:(NSInteger)toRow {
    if (!self.targetPlaylist || fromRow == toRow || fromRow < 0 || toRow < 0) return;

    // 1. Save custom order persistently so it ALWAYS survives restarts & exact origIndex playback mapping!
    [self saveCurrentPlaylistOrderToDefaults];

    // 2. Forward move to native iOS 6 IUPlaylistSongsDataSource so MediaLibrary.sqlitedb updates too!
    UITableView *stv = self.stockTableView;
    if (stv && stv.dataSource && [stv.dataSource respondsToSelector:@selector(tableView:moveRowAtIndexPath:toIndexPath:)]) {
        NSUInteger totalSongs = self.allEntries ? self.allEntries.count : 0;
        NSInteger tvSecs = [stv numberOfSections];
        NSIndexPath *stockFrom = nil;
        NSIndexPath *stockTo = nil;
        for (NSInteger s = tvSecs - 1; s >= 0; s--) {
            NSInteger rows = [stv numberOfRowsInSection:s];
            if (rows >= (NSInteger)totalSongs && totalSongs > 0) {
                NSInteger rowOffset = rows - (NSInteger)totalSongs;
                NSInteger sf = rowOffset + fromRow;
                NSInteger st = rowOffset + toRow;
                if (sf >= 0 && sf < rows && st >= 0 && st < rows) {
                    stockFrom = [NSIndexPath indexPathForRow:sf inSection:s];
                    stockTo = [NSIndexPath indexPathForRow:st inSection:s];
                }
                break;
            }
        }
        if (stockFrom && stockTo) {
            BOOL movedNative = NO;
            UIViewController *vc = CM6FindViewControllerForView(stv);
            self.suppressHideForInlineDelete = YES;
            @try {
                BOOL wasEd = vc ? vc.isEditing : NO;
                if (vc && !wasEd) [vc setEditing:YES animated:NO];
                [stv.dataSource tableView:stv moveRowAtIndexPath:stockFrom toIndexPath:stockTo];
                movedNative = YES;
                if (vc && !wasEd) [vc setEditing:NO animated:NO];
            } @catch (NSException *e) {}
            self.suppressHideForInlineDelete = NO;

            if (movedNative && self.sections && self.sections.count > 0) {
                CM6SongSection *sec = [self.sections objectAtIndex:0];
                for (NSUInteger i = 0; i < sec.entries.count; i++) {
                    CM6SongEntry *e = [sec.entries objectAtIndex:i];
                    e.origIndex = i;
                    e.sectionRow = i;
                }
            }
        }
    }
}

- (void)cleanupDragSnapshotAnimated:(BOOL)animated {
    UIImageView *snap = self.dragSnapshotView;
    NSIndexPath *finalIP = self.dragCurrentIP;
    NSIndexPath *initIP = self.dragInitialIP;
    self.dragSnapshotView = nil;
    self.dragInitialIP = nil;
    self.dragCurrentIP = nil;

    void (^finishBlock)(void) = ^{
        if (finalIP) {
            UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:finalIP];
            if (cell) cell.hidden = NO;
        }
        for (UITableViewCell *visCell in [self.tableView visibleCells]) {
            if (visCell.hidden) visCell.hidden = NO;
        }
        if (snap) [snap removeFromSuperview];
        if (initIP && finalIP && initIP.row != finalIP.row) {
            [self persistPlaylistMoveFromRow:initIP.row toRow:finalIP.row];
        }
    };

    if (animated && snap && finalIP) {
        CGRect dst = [self.tableView rectForRowAtIndexPath:finalIP];
        [UIView animateWithDuration:0.15
                              delay:0.0
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
                             snap.transform = CGAffineTransformIdentity;
                             snap.alpha = 1.0f;
                             snap.center = CGPointMake(CGRectGetMidX(dst), CGRectGetMidY(dst));
                         }
                         completion:^(BOOL finished) {
                             finishBlock();
                         }];
    } else {
        finishBlock();
    }
}

- (void)onReorderLongPress:(UILongPressGestureRecognizer *)gr {
    if (!self.isReorderMode || !self.targetPlaylist || self.isSearching || !self.sections || self.sections.count == 0) {
        if (self.dragSnapshotView) [self cleanupDragSnapshotAnimated:NO];
        return;
    }
    CGPoint pt = [gr locationInView:self.tableView];

    if (gr.state == UIGestureRecognizerStateBegan) {
        NSIndexPath *ip = [self.tableView indexPathForRowAtPoint:pt];
        if (!ip || ip.section != 1) return;
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
        if (!cell) return;

        // Render a crisp single-shot Retina snapshot (zero ongoing CPU draw!)
        UIGraphicsBeginImageContextWithOptions(cell.bounds.size, YES, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        if (ctx) {
            [cell.layer renderInContext:ctx];
        }
        UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        if (!img) return;

        UIImageView *snap = [[UIImageView alloc] initWithImage:img];
        snap.frame = cell.frame;
        snap.layer.shadowColor = [UIColor blackColor].CGColor;
        snap.layer.shadowOpacity = 0.28f;
        snap.layer.shadowRadius = 7.0f;
        snap.layer.shadowOffset = CGSizeMake(0.0f, 3.0f);
        snap.layer.shadowPath = [UIBezierPath bezierPathWithRect:snap.bounds].CGPath;
        [self.tableView addSubview:snap];

        self.dragSnapshotView = snap;
        self.dragInitialIP = ip;
        self.dragCurrentIP = ip;
        self.dragTouchOffsetY = pt.y - cell.center.y;
        cell.hidden = YES;

        [UIView animateWithDuration:0.12 animations:^{
            snap.transform = CGAffineTransformMakeScale(1.03f, 1.03f);
            snap.alpha = 0.96f;
        }];
    } else if (gr.state == UIGestureRecognizerStateChanged) {
        UIImageView *snap = self.dragSnapshotView;
        if (!snap || !self.dragCurrentIP) return;

        CM6SongSection *sec = [self.sections objectAtIndex:0];
        if (!sec || sec.entries.count < 2) return;
        CGRect firstRect = [self.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
        CGRect lastRect = [self.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)(sec.entries.count - 1) inSection:1]];
        CGFloat minY = CGRectGetMidY(firstRect);
        CGFloat maxY = CGRectGetMidY(lastRect);
        CGFloat targetY = MAX(minY, MIN(maxY, pt.y - self.dragTouchOffsetY));
        snap.center = CGPointMake(snap.center.x, targetY);

        // Gentle auto-scroll near viewport edges for longer playlists
        CGFloat visY = targetY - self.tableView.contentOffset.y;
        CGFloat visH = self.tableView.bounds.size.height - MAX(0.0f, self.tableView.contentInset.bottom);
        CGFloat maxOff = MAX(0.0f, self.tableView.contentSize.height - visH);
        if (maxOff > 4.0f) {
            CGFloat curOff = self.tableView.contentOffset.y;
            if (visY < 32.0f && curOff > 0.0f) {
                self.tableView.contentOffset = CGPointMake(0.0f, MAX(0.0f, curOff - 7.0f));
            } else if (visY > visH - 36.0f && curOff < maxOff) {
                self.tableView.contentOffset = CGPointMake(0.0f, MIN(maxOff, curOff + 7.0f));
            }
        }

        NSIndexPath *overIP = [self.tableView indexPathForRowAtPoint:CGPointMake(self.tableView.bounds.size.width * 0.5f, targetY)];
        if (overIP && overIP.section == 1 && overIP.row != self.dragCurrentIP.row &&
            overIP.row >= 0 && overIP.row < (NSInteger)sec.entries.count &&
            self.dragCurrentIP.row >= 0 && self.dragCurrentIP.row < (NSInteger)sec.entries.count) {
            NSMutableArray *mut = [NSMutableArray arrayWithArray:sec.entries];
            id moved = [mut objectAtIndex:(NSUInteger)self.dragCurrentIP.row];
            [mut removeObjectAtIndex:(NSUInteger)self.dragCurrentIP.row];
            [mut insertObject:moved atIndex:(NSUInteger)overIP.row];
            sec.entries = mut;
            self.allEntries = mut;

            NSIndexPath *prevIP = self.dragCurrentIP;
            self.dragCurrentIP = overIP;
            [self.tableView moveRowAtIndexPath:prevIP toIndexPath:overIP];
            UITableViewCell *movedCell = [self.tableView cellForRowAtIndexPath:overIP];
            if (movedCell) movedCell.hidden = YES;
            [self.tableView bringSubviewToFront:snap];
        }
    } else {
        [self cleanupDragSnapshotAnimated:YES];
    }
}

- (void)setInlineEditMode:(BOOL)editing reorderMode:(BOOL)reorder {
    if (self.dragSnapshotView) {
        [self cleanupDragSnapshotAnimated:NO];
    }
    self.isReorderMode = (editing && reorder);
    self.reorderLongPress.enabled = self.isReorderMode;
    if (self.tableView.isEditing != editing) {
        [self.tableView setEditing:editing animated:YES];
    } else if (editing) {
        // Refresh reorder handles when toggling between delete-only & reorder mode
        [self.tableView reloadData];
    }

    BOOL vi = CM6IsVietnamese();
    if (self.playlistEditBtn) {
        self.playlistEditBtn.hidden = (editing || !self.playlistEditable);
    }
    if (editing) {
        // Keep the playlist banner cleanly visible (never half-clipped under the search bar!)
        [self.tableView setContentOffset:CGPointZero animated:YES];
        [self.playlistDeleteBtn setBackgroundImage:CM6StyledButtonBgImage(0, NO) forState:UIControlStateNormal];
        [self.playlistDeleteBtn setBackgroundImage:CM6StyledButtonBgImage(0, YES) forState:UIControlStateHighlighted];
        [self.playlistDeleteBtn setTitle:(vi ? @"Xong" : @"Done") forState:UIControlStateNormal];
        [self.playlistDeleteBtn setTitleColor:CM6ThemeActiveBlueColor() forState:UIControlStateNormal];
        if (self.isReorderMode) {
            self.playlistBannerSub.text = vi ? @"Gi\u1eef & k\u00e9o b\u00e0i h\u00e1t \u0111\u1ec3 \u0111\u1ed5i v\u1ecb tr\u00ed" : @"Hold & drag songs to reorder";
            self.playlistBannerSub.textColor = CM6ThemeActiveBlueColor();
        }
    } else {
        [self.playlistDeleteBtn setBackgroundImage:CM6StyledButtonBgImage(1, NO) forState:UIControlStateNormal];
        [self.playlistDeleteBtn setBackgroundImage:CM6StyledButtonBgImage(1, YES) forState:UIControlStateHighlighted];
        [self.playlistDeleteBtn setTitle:(vi ? @"X\u00f3a" : @"Delete") forState:UIControlStateNormal];
        [self.playlistDeleteBtn setTitleColor:CM6ThemeTitleColor() forState:UIControlStateNormal];
        self.playlistBannerSub.textColor = CM6ThemeSubColor();
        if (self.savedBannerSubtitle.length > 0) {
            self.playlistBannerSub.text = self.savedBannerSubtitle;
        }
    }
    // Re-align visible cells smoothly for editing indentation
    NSArray *vis = [self.tableView indexPathsForVisibleRows];
    for (NSIndexPath *ip in vis) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
        if (!cell || ![cell.reuseIdentifier isEqualToString:@"CM6SongRowCell"]) continue;
        CM6SongEntry *entry = [self entryForIndexPath:ip];
        [self updateActiveStyleOnCell:cell isPlaying:(entry && self.currentPlayingPID.length > 0 && [entry.pidKey isEqualToString:self.currentPlayingPID])];
    }
}

- (void)setInlineEditMode:(BOOL)editing {
    [self setInlineEditMode:editing reorderMode:NO];
}

- (void)onPlaylistEditTapped {
    if (!self.targetPlaylist) return;
    if (self.tableView.isEditing) {
        [self setInlineEditMode:NO];
    }
    BOOL vi = CM6IsVietnamese();
    id nameObj = [self.targetPlaylist valueForProperty:MPMediaPlaylistPropertyName];
    NSString *plName = ([nameObj isKindOfClass:[NSString class]] && [(NSString *)nameObj length] > 0)
        ? (NSString *)nameObj
        : (vi ? @"Danh s\u00e1ch ph\u00e1t" : @"Playlist");

    NSString *title = vi
        ? [NSString stringWithFormat:@"Ch\u1ec9nh s\u1eeda \"%@\"", plName]
        : [NSString stringWithFormat:@"Edit \"%@\"", plName];
    NSString *addTitle = vi ? @"Th\u00eam b\u00e0i h\u00e1t m\u1edbi" : @"Add Songs";
    NSString *reorderTitle = vi ? @"S\u1eafp x\u1ebfp & S\u1eeda th\u1ee9 t\u1ef1" : @"Reorder Tracks";
    NSString *cancelTitle = vi ? @"H\u1ee7y" : @"Cancel";

    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:title
                                                       delegate:self
                                              cancelButtonTitle:nil
                                         destructiveButtonTitle:nil
                                              otherButtonTitles:addTitle, reorderTitle, nil];
    sheet.tag = 1;
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:cancelTitle];

    UITabBarController *tbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
    if (tbc && tbc.tabBar) {
        [sheet showFromTabBar:tbc.tabBar];
    } else {
        [sheet showInView:self];
    }
}

- (void)onPlaylistDeleteTapped {
    if (!self.targetPlaylist) return;
    if (self.tableView.isEditing) {
        [self setInlineEditMode:NO];
        return;
    }

    BOOL vi = CM6IsVietnamese();
    id nameObj = [self.targetPlaylist valueForProperty:MPMediaPlaylistPropertyName];
    NSString *plName = ([nameObj isKindOfClass:[NSString class]] && [(NSString *)nameObj length] > 0)
        ? (NSString *)nameObj
        : (vi ? @"Danh s\u00e1ch ph\u00e1t" : @"Playlist");

    NSString *title = vi
        ? [NSString stringWithFormat:@"X\u00f3a trong \"%@\"", plName]
        : [NSString stringWithFormat:@"Delete in \"%@\"", plName];
    NSString *delPlaylistTitle = vi ? @"X\u00f3a danh s\u00e1ch" : @"Delete Playlist";
    NSString *delSongsTitle = vi ? @"X\u00f3a b\u00e0i h\u00e1t" : @"Remove Songs";
    NSString *cancelTitle = vi ? @"H\u1ee7y" : @"Cancel";

    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:title
                                                       delegate:self
                                              cancelButtonTitle:nil
                                         destructiveButtonTitle:delPlaylistTitle
                                              otherButtonTitles:delSongsTitle, nil];
    sheet.tag = 2;
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:cancelTitle];

    UITabBarController *tbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
    if (tbc && tbc.tabBar) {
        [sheet showFromTabBar:tbc.tabBar];
    } else {
        [sheet showInView:self];
    }
}

- (BOOL)tryInvokeAddTracksSelectorOnObject:(id)obj {
    if (!obj || obj == [NSNull null]) return NO;
    Class cls = [obj class];
    for (int depth = 0; depth < 6 && cls != Nil && cls != [UIViewController class] && cls != [NSObject class]; depth++) {
        unsigned int mCount = 0;
        Method *methods = class_copyMethodList(cls, &mCount);
        if (methods != NULL) {
            for (unsigned int i = 0; i < mCount; i++) {
                SEL sel = method_getName(methods[i]);
                NSString *sName = NSStringFromSelector(sel);
                if (!sName) continue;
                NSString *low = [sName lowercaseString];
                BOOL looksLikeAdd = ([low rangeOfString:@"addtracks"].location != NSNotFound ||
                                     [low rangeOfString:@"addsongs"].location != NSNotFound ||
                                     [low rangeOfString:@"additems"].location != NSNotFound ||
                                     [low rangeOfString:@"addmedia"].location != NSNotFound ||
                                     [low rangeOfString:@"addbuttonaction"].location != NSNotFound ||
                                     [low rangeOfString:@"_addaction"].location != NSNotFound);
                if (!looksLikeAdd) continue;
                if ([low hasPrefix:@"set"] || [low hasPrefix:@"can"] || [low hasPrefix:@"is"] ||
                    [low hasPrefix:@"has"] || [low hasPrefix:@"should"]) {
                    continue;
                }
                unsigned int nArgs = method_getNumberOfArguments(methods[i]);
                if (nArgs == 2 || nArgs == 3) {
                    free(methods);
                    @try {
                        [[UIApplication sharedApplication] sendAction:sel to:obj from:self forEvent:nil];
                        return YES;
                    } @catch (NSException *e) {
                        return NO;
                    }
                }
            }
            free(methods);
        }
        cls = class_getSuperclass(cls);
    }
    return NO;
}

- (void)triggerAddSongsToPlaylist {
    UITableView *stv = self.stockTableView;
    UIViewController *vc = stv ? CM6FindViewControllerForView(stv) : nil;
    if (!stv || !vc) return;

    // 1. Try direct native Add Songs selector on controller / delegate / dataSource first
    id del = stv.delegate;
    id ds = stv.dataSource;
    id vcDS = nil;
    if ([vc respondsToSelector:@selector(dataSource)]) {
        @try { vcDS = [(id)vc dataSource]; } @catch (NSException *e) {}
    }
    NSArray *cands = [NSArray arrayWithObjects:
        vc,
        del ? (id)del : (id)[NSNull null],
        vcDS ? (id)vcDS : (id)[NSNull null],
        ds ? (id)ds : (id)[NSNull null],
        nil];
    for (id c in cands) {
        if ([self tryInvokeAddTracksSelectorOnObject:c]) {
            return;
        }
    }

    // 2. Native iOS 6 path: enter editing mode so iOS 6 creates the "+" leftBarButtonItem, then auto-fire "+"!
    objc_setAssociatedObject(vc, &kCM6AutoFinishEditKey, [NSNumber numberWithBool:YES], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self triggerNativePlaylistEditModeAutoOpenAdd:YES];
}

- (void)onTempNativeEditDoneTapped:(id)sender {
    UITableView *stv = self.stockTableView;
    UIViewController *vc = stv ? CM6FindViewControllerForView(stv) : nil;
    if (vc) {
        objc_setAssociatedObject(vc, &kCM6AutoFinishEditKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIBarButtonItem *origRight = objc_getAssociatedObject(vc, &kCM6SavedRightBarBtnKey);
        if (origRight) {
            vc.navigationItem.rightBarButtonItem = origRight;
            objc_setAssociatedObject(vc, &kCM6SavedRightBarBtnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [vc setEditing:NO animated:YES];
    }
}

- (void)triggerNativePlaylistEditModeAutoOpenAdd:(BOOL)autoOpenAdd {
    UITableView *stv = self.stockTableView;
    UIViewController *vc = stv ? CM6FindViewControllerForView(stv) : nil;
    if (!stv || !vc) {
        [self setInlineEditMode:YES];
        return;
    }

    // 1. Try native stock Edit button first
    NSArray *editNames = [NSArray arrayWithObjects:@"S\u1eeda", @"Edit", nil];
    UIButton *stockEditBtn = [self findStockButtonInView:stv matchingExact:editNames];
    BOOL invoked = NO;
    if (stockEditBtn && CM6FireControlDirectly(stockEditBtn)) {
        invoked = YES;
    }

    // 2. Directly activate native UIViewController editing mode (+ add songs, - remove, reorder)
    if (!invoked || !vc.isEditing) {
        @try {
            [vc setEditing:YES animated:YES];
        } @catch (NSException *e) {}
    }

    // 3. Verify after 0.14s: auto-fire "+" if requested, guarantee Done button, NEVER leave blank screen!
    __weak CM6SongsOverlayView *weakSelf = self;
    __weak UIViewController *weakVC = vc;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.14 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CM6SongsOverlayView *ss = weakSelf;
        UIViewController *svc = weakVC;
        if (!ss || !svc) return;
        UITableView *curStv = ss.stockTableView;
        BOOL nativeActive = (svc.isEditing || (curStv && curStv.isEditing) || svc.presentedViewController != nil);
        if (nativeActive) {
            // Ensure user ALWAYS has a visible Done ("Xong") button to return cleanly from native edit mode
            UIBarButtonItem *rb = svc.navigationItem.rightBarButtonItem;
            NSString *rt = rb ? rb.title : nil;
            BOOL looksLikeDone = (rb && (rb.style == UIBarButtonItemStyleDone ||
                                         (rt && ([rt caseInsensitiveCompare:@"Xong"] == NSOrderedSame ||
                                                 [rt caseInsensitiveCompare:@"Done"] == NSOrderedSame))));
            if (!looksLikeDone) {
                if (rb) {
                    objc_setAssociatedObject(svc, &kCM6SavedRightBarBtnKey, rb, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                UIBarButtonItem *doneBtn = [[UIBarButtonItem alloc] initWithTitle:(CM6IsVietnamese() ? @"Xong" : @"Done")
                                                                            style:UIBarButtonItemStyleDone
                                                                           target:ss
                                                                           action:@selector(onTempNativeEditDoneTapped:)];
                svc.navigationItem.rightBarButtonItem = doneBtn;
            }
            if (autoOpenAdd && svc.presentedViewController == nil) {
                UIBarButtonItem *lb = svc.navigationItem.leftBarButtonItem;
                if (lb && lb.target && lb.action) {
                    @try {
                        [[UIApplication sharedApplication] sendAction:lb.action to:lb.target from:lb forEvent:nil];
                    } @catch (NSException *e) {}
                } else if (lb && lb.customView) {
                    CM6FireControlInTree(lb.customView, NO);
                }
            }
        } else {
            objc_setAssociatedObject(svc, &kCM6AutoFinishEditKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ss.hidden = NO;
            [ss setInlineEditMode:YES];
        }
    });
}

- (void)performDeleteCurrentPlaylist {
    if (!self.targetPlaylist) return;
    UITableView *stv = self.stockTableView;
    UIViewController *vc = stv ? CM6FindViewControllerForView(stv) : nil;
    UINavigationController *nav = vc ? vc.navigationController : nil;

    NSNumber *pid = [self.targetPlaylist valueForProperty:MPMediaPlaylistPropertyPersistentID];
    id nameObj = [self.targetPlaylist valueForProperty:MPMediaPlaylistPropertyName];
    NSString *plName = [nameObj isKindOfClass:[NSString class]] ? (NSString *)nameObj : @"";

    // 1. Primary native iOS 6 path: invoke parent "DS bai hat" IUPlaylistsDataSource commitEditingStyle:Delete!
    BOOL deleted = NO;
    if (nav && nav.viewControllers.count >= 2) {
        UIViewController *rootVC = [nav.viewControllers objectAtIndex:0];
        UITableView *plStv = rootVC ? CM6FindStockTableViewInView(rootVC.view) : nil;
        id plObj = plStv ? objc_getAssociatedObject(plStv, &kCM6PlaylistsOverlayKey) : nil;
        if (plObj && [plObj conformsToProtocol:@protocol(CM6PlaylistDeletionProtocol)] &&
            [(id<CM6PlaylistDeletionProtocol>)plObj deletePlaylistWithPersistentID:pid name:plName]) {
            deleted = YES;
        }
    }

    // 2. Secondary path: check stock Delete button inside stv if present
    if (!deleted && stv) {
        NSArray *delNames = [NSArray arrayWithObjects:@"X\u00f3a", @"Delete", nil];
        UIButton *stockDelBtn = [self findStockButtonInView:stv matchingExact:delNames];
        if (stockDelBtn && CM6FireControlDirectly(stockDelBtn)) {
            deleted = YES;
        }
    }

    if (deleted) {
        [[CM6MediaCache sharedCache].playlistMosaicCache removeAllObjects];
        [[CM6MediaCache sharedCache].playlistSubtitleCache removeAllObjects];
        [[CM6MediaCache sharedCache].playlistCountCache removeAllObjects];
        if (nav && nav.viewControllers.count > 1) {
            [nav popViewControllerAnimated:YES];
        }
    }
}

#pragma mark - UIActionSheetDelegate (Playlist Edit & Delete Options)

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    if (actionSheet.tag == 1) {
        // Edit Sheet ("Sua")
        if (buttonIndex == 0) {
            [self triggerAddSongsToPlaylist];
        } else if (buttonIndex == 1) {
            // Smooth press-and-hold drag reordering right inside our album-art list!
            [self setInlineEditMode:YES reorderMode:YES];
        }
        return;
    }
    // Delete Sheet ("Xoa")
    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        [self performDeleteCurrentPlaylist];
        return;
    }
    NSInteger offset = (actionSheet.destructiveButtonIndex >= 0) ? 1 : 0;
    NSInteger choice = buttonIndex - offset;
    if (choice == 0) {
        [self setInlineEditMode:YES];
    }
}

- (void)reloadSongsIfNeeded:(BOOL)force {
    if (self.isLoadingData) return;
    if (!force && self.allEntries && self.allEntries.count > 0) {
        [self refreshNowPlayingHighlight];
        return;
    }
    self.isLoadingData = YES;
    MPMediaPlaylist *playlistRef = self.targetPlaylist;
    __weak CM6SongsOverlayView *weakSelf = self;

    dispatch_async([CM6MediaCache sharedCache].mediaQueue, ^{
        @autoreleasepool {
            NSMutableArray *entries = [NSMutableArray array];
            NSMutableArray *builtSections = [NSMutableArray array];
            NSMutableArray *idxTitles = [NSMutableArray array];

            @try {
                if (playlistRef) {
                    // Playlist Detail mode: preserve exact playlist track order (+ saved custom drag order)!
                    NSArray *items = playlistRef.items;
                    NSUInteger total = items ? items.count : 0;
                    if (total > 0) {
                        NSMutableArray *rawList = [NSMutableArray arrayWithCapacity:total];
                        for (NSUInteger i = 0; i < total; i++) {
                            MPMediaItem *it = [items objectAtIndex:i];
                            CM6SongEntry *e = [CM6SongsOverlayView buildEntryFromItem:it origIndex:i sectionTitle:@"" sectionRow:i];
                            [rawList addObject:e];
                        }

                        NSMutableArray *secList = rawList;
                        id plPIDObj = [playlistRef valueForProperty:MPMediaPlaylistPropertyPersistentID];
                        if (plPIDObj) {
                            NSString *orderKey = [NSString stringWithFormat:@"CM6PlaylistOrder_%@", plPIDObj];
                            NSArray *savedOrder = [[NSUserDefaults standardUserDefaults] objectForKey:orderKey];
                            if ([savedOrder isKindOfClass:[NSArray class]] && savedOrder.count > 0) {
                                NSMutableArray *ordered = [NSMutableArray arrayWithCapacity:total];
                                NSMutableArray *remaining = [NSMutableArray arrayWithArray:rawList];
                                for (id keyObj in savedOrder) {
                                    if (![keyObj isKindOfClass:[NSString class]]) continue;
                                    NSString *wantPID = (NSString *)keyObj;
                                    for (NSUInteger r = 0; r < remaining.count; r++) {
                                        CM6SongEntry *cand = [remaining objectAtIndex:r];
                                        if (cand.pidKey && [cand.pidKey isEqualToString:wantPID]) {
                                            [ordered addObject:cand];
                                            [remaining removeObjectAtIndex:r];
                                            break;
                                        }
                                    }
                                }
                                if (remaining.count > 0) {
                                    [ordered addObjectsFromArray:remaining];
                                }
                                if (ordered.count == total) {
                                    secList = ordered;
                                }
                            }
                        }

                        [entries addObjectsFromArray:secList];
                        CM6SongSection *sec = [[CM6SongSection alloc] init];
                        sec.title = @"";
                        sec.entries = secList;
                        [builtSections addObject:sec];
                    }
                } else {
                    MPMediaQuery *q = [MPMediaQuery songsQuery];
                    NSArray *items = [q items];
                    NSArray *qSecs = [q itemSections];
                    NSUInteger total = items ? items.count : 0;

                    if (qSecs && qSecs.count > 0 && total > 0) {
                        for (MPMediaQuerySection *qs in qSecs) {
                            NSUInteger loc = qs.range.location;
                            NSUInteger len = qs.range.length;
                            if (loc >= total || len == 0) continue;
                            NSUInteger end = MIN(total, loc + len);
                            NSString *secTitle = (qs.title.length > 0) ? qs.title : @"#";
                            NSMutableArray *secList = [NSMutableArray arrayWithCapacity:(end - loc)];
                            for (NSUInteger i = loc; i < end; i++) {
                                MPMediaItem *it = [items objectAtIndex:i];
                                CM6SongEntry *e = [CM6SongsOverlayView buildEntryFromItem:it origIndex:i sectionTitle:secTitle sectionRow:(i - loc)];
                                [secList addObject:e];
                                [entries addObject:e];
                            }
                            if (secList.count > 0) {
                                CM6SongSection *sec = [[CM6SongSection alloc] init];
                                sec.title = secTitle;
                                sec.entries = secList;
                                [builtSections addObject:sec];
                                [idxTitles addObject:secTitle];
                            }
                        }
                    } else if (total > 0) {
                        NSMutableArray *secList = [NSMutableArray arrayWithCapacity:total];
                        for (NSUInteger i = 0; i < total; i++) {
                            MPMediaItem *it = [items objectAtIndex:i];
                            CM6SongEntry *e = [CM6SongsOverlayView buildEntryFromItem:it origIndex:i sectionTitle:@"" sectionRow:i];
                            [secList addObject:e];
                            [entries addObject:e];
                        }
                        CM6SongSection *sec = [[CM6SongSection alloc] init];
                        sec.title = @"";
                        sec.entries = secList;
                        [builtSections addObject:sec];
                    }
                }
            } @catch (NSException *e) {
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                CM6SongsOverlayView *ss = weakSelf;
                if (!ss) return;
                ss.allEntries = entries;
                ss.sections = builtSections;
                ss.sectionIndexTitles = idxTitles;
                ss.isLoadingData = NO;
                NSUInteger cnt = entries.count;
                if (CM6IsVietnamese()) {
                    ss.footerCountLabel.text = [NSString stringWithFormat:@"%lu b\u00e0i h\u00e1t", (unsigned long)cnt];
                } else {
                    ss.footerCountLabel.text = [NSString stringWithFormat:@"%lu %@", (unsigned long)cnt, (cnt == 1 ? @"song" : @"songs")];
                }
                [ss refreshNowPlayingHighlight];
                if (ss.isSearching && ss.searchBar.text.length > 0) {
                    [ss applySearchFilter:ss.searchBar.text];
                } else {
                    [ss.tableView reloadData];
                }
                if (!ss.targetPlaylist) {
                    if (gCM6PendingShuffleAll) {
                        gCM6PendingShuffleAll = NO;
                        [ss triggerShuffleAll];
                    } else if (gCM6PendingPlayPIDKey.length > 0) {
                        NSString *pendingKey = [gCM6PendingPlayPIDKey copy];
                        gCM6PendingPlayPIDKey = nil;
                        [ss playSongByPIDKey:pendingKey];
                    }
                }
            });
        }
    });
}

+ (CM6SongEntry *)buildEntryFromItem:(MPMediaItem *)it origIndex:(NSUInteger)origIdx sectionTitle:(NSString *)secTitle sectionRow:(NSUInteger)secRow {
    CM6SongEntry *e = [[CM6SongEntry alloc] init];
    e.item = it;
    e.origIndex = origIdx;
    e.sectionTitle = secTitle;
    e.sectionRow = secRow;

    id tObj = [it valueForProperty:MPMediaItemPropertyTitle];
    id aObj = [it valueForProperty:MPMediaItemPropertyArtist];
    id albObj = [it valueForProperty:MPMediaItemPropertyAlbumTitle];
    id pidObj = [it valueForProperty:MPMediaItemPropertyPersistentID];

    NSString *title = ([tObj isKindOfClass:[NSString class]] && [(NSString *)tObj length] > 0) ? (NSString *)tObj : @"Unknown";
    NSString *artist = ([aObj isKindOfClass:[NSString class]] && [(NSString *)aObj length] > 0) ? (NSString *)aObj : @"";
    NSString *album = ([albObj isKindOfClass:[NSString class]] && [(NSString *)albObj length] > 0) ? (NSString *)albObj : @"";

    e.title = title;
    if (album.length > 0 && artist.length > 0) {
        e.subtitle = [NSString stringWithFormat:@"%@ - %@", album, artist];
    } else if (artist.length > 0) {
        e.subtitle = artist;
    } else if (album.length > 0) {
        e.subtitle = album;
    } else {
        e.subtitle = @"";
    }
    e.searchBlob = [[NSString stringWithFormat:@"%@ %@ %@", title, artist, album] lowercaseString];
    e.pidKey = pidObj ? [NSString stringWithFormat:@"%@", pidObj] : [NSString stringWithFormat:@"%p", it];
    return e;
}

- (CM6SongEntry *)entryForIndexPath:(NSIndexPath *)ip {
    if (!ip) return nil;
    if (self.isSearching) {
        if (ip.row >= 0 && ip.row < (NSInteger)self.filteredEntries.count) {
            return [self.filteredEntries objectAtIndex:(NSUInteger)ip.row];
        }
        return nil;
    }
    if (!self.isPickerMode && ip.section == 0) return nil; // Shuffle row
    NSUInteger secIdx = (NSUInteger)(ip.section - (self.isPickerMode ? 0 : 1));
    if (secIdx >= self.sections.count) return nil;
    CM6SongSection *sec = [self.sections objectAtIndex:secIdx];
    if (ip.row >= 0 && ip.row < (NSInteger)sec.entries.count) {
        return [sec.entries objectAtIndex:(NSUInteger)ip.row];
    }
    return nil;
}

- (void)applySearchFilter:(NSString *)query {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        self.isSearching = NO;
        self.filteredEntries = nil;
        [self.tableView reloadData];
        return;
    }
    self.isSearching = YES;
    NSString *low = [trimmed lowercaseString];
    NSMutableArray *hits = [NSMutableArray array];
    for (CM6SongEntry *e in self.allEntries) {
        if (e.searchBlob && [e.searchBlob rangeOfString:low].location != NSNotFound) {
            [hits addObject:e];
        }
    }
    self.filteredEntries = hits;
    [self.tableView reloadData];
}

- (NSIndexPath *)stockShuffleIndexPath {
    UITableView *stv = self.stockTableView;
    if (!stv) return nil;
    NSInteger tvSecs = [stv numberOfSections];
    if (tvSecs <= 0) return nil;
    if (self.targetPlaylist) {
        NSUInteger totalSongs = self.allEntries ? self.allEntries.count : 0;
        for (NSInteger s = tvSecs - 1; s >= 0; s--) {
            NSInteger rows = [stv numberOfRowsInSection:s];
            if (rows > (NSInteger)totalSongs && totalSongs > 0) {
                return [NSIndexPath indexPathForRow:(rows - (NSInteger)totalSongs - 1) inSection:s];
            }
            if (rows == (NSInteger)totalSongs && s > 0) {
                for (NSInteger p = s - 1; p >= 0; p--) {
                    NSInteger pRows = [stv numberOfRowsInSection:p];
                    if (pRows > 0 && pRows <= 2) {
                        return [NSIndexPath indexPathForRow:(pRows - 1) inSection:p];
                    }
                }
            }
        }
    }
    for (NSInteger s = 0; s < tvSecs; s++) {
        if ([stv numberOfRowsInSection:s] > 0) {
            return [NSIndexPath indexPathForRow:0 inSection:s];
        }
    }
    return nil;
}

- (NSIndexPath *)stockIndexPathForSongEntry:(CM6SongEntry *)entry {
    UITableView *stv = self.stockTableView;
    if (!stv || !entry) return nil;
    NSInteger tvSecs = [stv numberOfSections];
    if (tvSecs <= 0) return nil;

    // Playlist Detail mode: locate exact playlist songs section in stockTableView
    if (self.targetPlaylist) {
        NSUInteger totalSongs = self.allEntries ? self.allEntries.count : 0;
        for (NSInteger s = tvSecs - 1; s >= 0; s--) {
            NSInteger rows = [stv numberOfRowsInSection:s];
            if (rows >= (NSInteger)totalSongs && totalSongs > 0) {
                NSInteger rowOffset = rows - (NSInteger)totalSongs;
                NSInteger targetRow = rowOffset + (NSInteger)entry.origIndex;
                if (targetRow >= 0 && targetRow < rows) {
                    return [NSIndexPath indexPathForRow:targetRow inSection:s];
                }
            }
        }
    }

    NSString *header0 = CM6TableHeaderTitleForSection(stv, 0);
    BOOL hasLeadingShuffle = (tvSecs > 1 && header0.length == 0 && [stv numberOfRowsInSection:0] <= 2);
    NSInteger startSec = hasLeadingShuffle ? 1 : 0;

    // 1. Exact section header match ("A", "B", ...)
    if (entry.sectionTitle.length > 0) {
        for (NSInteger s = startSec; s < tvSecs; s++) {
            NSString *hdr = CM6TableHeaderTitleForSection(stv, s);
            if (hdr.length > 0 && [hdr caseInsensitiveCompare:entry.sectionTitle] == NSOrderedSame) {
                NSInteger rows = [stv numberOfRowsInSection:s];
                if ((NSInteger)entry.sectionRow < rows) {
                    return [NSIndexPath indexPathForRow:(NSInteger)entry.sectionRow inSection:s];
                }
                break;
            }
        }
    }

    // 2. Cumulative flat index mapping across stock song sections
    NSUInteger rem = entry.origIndex;
    for (NSInteger s = startSec; s < tvSecs; s++) {
        NSInteger rows = [stv numberOfRowsInSection:s];
        if (rows < 0) rows = 0;
        NSInteger skipRow = (s == startSec && !hasLeadingShuffle && tvSecs == 1 && rows == (NSInteger)self.allEntries.count + 1) ? 1 : 0;
        NSUInteger usable = (NSUInteger)MAX(0, rows - skipRow);
        if (rem < usable) {
            return [NSIndexPath indexPathForRow:(skipRow + (NSInteger)rem) inSection:s];
        }
        rem -= usable;
    }
    return nil;
}

- (void)triggerStockRowSelection:(NSIndexPath *)stockIP {
    UITableView *stv = self.stockTableView;
    if (!stv || !stockIP) return;
    id del = stv.delegate;
    if (del && [del respondsToSelector:@selector(tableView:willSelectRowAtIndexPath:)]) {
        @try {
            NSIndexPath *resolved = [del tableView:stv willSelectRowAtIndexPath:stockIP];
            if (resolved) stockIP = resolved;
        } @catch (NSException *e) {
        }
    }
    if (del && [del respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
        @try {
            [stv selectRowAtIndexPath:stockIP animated:NO scrollPosition:UITableViewScrollPositionNone];
            [del tableView:stv didSelectRowAtIndexPath:stockIP];
            [stv deselectRowAtIndexPath:stockIP animated:NO];
        } @catch (NSException *e) {
        }
    }
}

- (void)triggerShuffleAll {
    NSIndexPath *shufIP = [self stockShuffleIndexPath];
    if (shufIP) {
        [self triggerStockRowSelection:shufIP];
    }
}

- (BOOL)playSongByPIDKey:(NSString *)pidKey {
    if (pidKey.length == 0 || !self.allEntries || self.allEntries.count == 0) return NO;
    for (CM6SongEntry *e in self.allEntries) {
        if (e.pidKey && [e.pidKey isEqualToString:pidKey]) {
            NSIndexPath *stockIP = [self stockIndexPathForSongEntry:e];
            if (stockIP) {
                [self triggerStockRowSelection:stockIP];
                return YES;
            }
            break;
        }
    }
    return NO;
}

- (void)updateActiveStyleOnCell:(UITableViewCell *)cell isPlaying:(BOOL)isPlaying {
    UIView *titleClip = [cell.contentView viewWithTag:815];
    UILabel *tLbl = (UILabel *)[cell.contentView viewWithTag:812];
    UILabel *sLbl = (UILabel *)[cell.contentView viewWithTag:813];
    UIImageView *spk = (UIImageView *)[cell.contentView viewWithTag:814];
    UILabel *pickBadge = (UILabel *)[cell.contentView viewWithTag:816];
    UIImageView *art = (UIImageView *)[cell.contentView viewWithTag:811];

    CGFloat tableW = MAX(280.0f, self.tableView.bounds.size.width);
    CGFloat w = self.tableView.isEditing
        ? MAX(190.0f, tableW - (self.isReorderMode ? 74.0f : 38.0f))
        : tableW;
    BOOL hasIndexBar = (!self.isSearching && !self.isSearchEditing && !self.tableView.isEditing && self.sectionIndexTitles && self.sectionIndexTitles.count >= 2);
    CGFloat indexReserve = hasIndexBar ? 20.0f : 10.0f;
    CGFloat spkX = w - indexReserve - 16.0f;
    CGFloat textX = 55.0f;
    BOOL hasRightAccessory = (self.isPickerMode || isPlaying);
    CGFloat rightEdge = hasRightAccessory ? (spkX - 6.0f) : (w - indexReserve - 4.0f);
    CGFloat textW = MAX(80.0f, rightEdge - textX);

    if (titleClip) {
        titleClip.frame = CGRectMake(textX, 6.0f, textW, 20.0f);
    }
    if (sLbl) {
        sLbl.frame = CGRectMake(textX, 27.0f, textW, 16.0f);
    }
    if (spk) {
        spk.frame = CGRectMake(spkX, 18.0f, 14.0f, 14.0f);
        spk.hidden = (self.isPickerMode || !isPlaying);
    }
    if (pickBadge) {
        pickBadge.frame = CGRectMake(spkX - 4.0f, 13.0f, 22.0f, 24.0f);
        pickBadge.hidden = !self.isPickerMode;
    }
    if (!self.isPickerMode) {
        if (tLbl) tLbl.alpha = 1.0f;
        if (sLbl) sLbl.alpha = 1.0f;
        if (art) art.alpha = 1.0f;
    }
    if (tLbl) {
        [tLbl.layer removeAnimationForKey:@"cm6Marquee"];
        BOOL activeVisual = (!self.isPickerMode && isPlaying);
        tLbl.textColor = activeVisual ? CM6ThemeActiveBlueColor() : CM6ThemeTitleColor();

        CGFloat fullW = 0.0f;
        if (activeVisual && tLbl.text.length > 0 && tLbl.font) {
            fullW = ceilf((float)[tLbl.text sizeWithFont:tLbl.font].width);
        }

        if (activeVisual && fullW > textW + 2.0f) {
            // Smooth 0%-CPU GPU marquee inside titleClip so long playing titles never overlap the speaker icon!
            tLbl.lineBreakMode = NSLineBreakByClipping;
            tLbl.frame = CGRectMake(0.0f, 0.0f, fullW + 6.0f, 20.0f);

            CGFloat overflow = (fullW - textW) + 10.0f;
            double pauseStart = 1.1;
            double scrollOut = MAX(2.0, (double)overflow / 26.0);
            double pauseEnd = 1.1;
            double scrollBack = MAX(1.2, scrollOut * 0.60);
            double totalDur = pauseStart + scrollOut + pauseEnd + scrollBack;

            CAKeyframeAnimation *anim = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
            anim.values = [NSArray arrayWithObjects:
                [NSNumber numberWithFloat:0.0f],
                [NSNumber numberWithFloat:0.0f],
                [NSNumber numberWithFloat:(float)(-overflow)],
                [NSNumber numberWithFloat:(float)(-overflow)],
                [NSNumber numberWithFloat:0.0f],
                nil];
            anim.keyTimes = [NSArray arrayWithObjects:
                [NSNumber numberWithDouble:0.0],
                [NSNumber numberWithDouble:(pauseStart / totalDur)],
                [NSNumber numberWithDouble:((pauseStart + scrollOut) / totalDur)],
                [NSNumber numberWithDouble:((pauseStart + scrollOut + pauseEnd) / totalDur)],
                [NSNumber numberWithDouble:1.0],
                nil];
            anim.duration = totalDur;
            anim.repeatCount = HUGE_VALF;
            anim.removedOnCompletion = NO;
            [tLbl.layer addAnimation:anim forKey:@"cm6Marquee"];
        } else {
            tLbl.lineBreakMode = NSLineBreakByTruncatingTail;
            tLbl.frame = CGRectMake(0.0f, 0.0f, textW, 20.0f);
        }
    }
}

#pragma mark - UISearchBarDelegate

- (void)searchBarTextDidBeginEditing:(UISearchBar *)searchBar {
    self.isSearchEditing = YES;
    [searchBar setShowsCancelButton:YES animated:YES];
    [self styleSilverCancelButtonInView:searchBar];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self styleSilverCancelButtonInView:searchBar];
    });
    [self.tableView reloadSectionIndexTitles];
}

- (void)searchBarTextDidEndEditing:(UISearchBar *)searchBar {
    if (!self.isSearching) {
        self.isSearchEditing = NO;
        [searchBar setShowsCancelButton:NO animated:YES];
        [self.tableView reloadSectionIndexTitles];
    }
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self applySearchFilter:searchText];
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    self.isSearchEditing = NO;
    searchBar.text = @"";
    [searchBar setShowsCancelButton:NO animated:YES];
    [searchBar resignFirstResponder];
    [self applySearchFilter:@""];
    [self.tableView reloadSectionIndexTitles];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    if ([self.searchBar isFirstResponder]) {
        [self.searchBar resignFirstResponder];
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (self.isSearching) return 1;
    if (!self.allEntries || self.allEntries.count == 0) return 0;
    return (self.isPickerMode ? 0 : 1) + (NSInteger)self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.isSearching) {
        return self.filteredEntries ? (NSInteger)self.filteredEntries.count : 0;
    }
    if (!self.isPickerMode && section == 0) {
        return (self.allEntries && self.allEntries.count > 0) ? 1 : 0;
    }
    NSUInteger secIdx = (NSUInteger)(section - (self.isPickerMode ? 0 : 1));
    if (secIdx >= self.sections.count) return 0;
    CM6SongSection *sec = [self.sections objectAtIndex:secIdx];
    return (NSInteger)sec.entries.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    if (self.isSearching || (!self.isPickerMode && section == 0)) return 0.0f;
    NSUInteger secIdx = (NSUInteger)(section - (self.isPickerMode ? 0 : 1));
    if (secIdx >= self.sections.count) return 0.0f;
    CM6SongSection *sec = [self.sections objectAtIndex:secIdx];
    return (sec.title.length > 0) ? 22.0f : 0.0f;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (self.isSearching || (!self.isPickerMode && section == 0)) return nil;
    NSUInteger secIdx = (NSUInteger)(section - (self.isPickerMode ? 0 : 1));
    if (secIdx >= self.sections.count) return nil;
    CM6SongSection *sec = [self.sections objectAtIndex:secIdx];
    if (sec.title.length == 0) return nil;
    return CM6BuildClassicSectionHeader(tableView.bounds.size.width, sec.title);
}

- (NSArray *)sectionIndexTitlesForTableView:(UITableView *)tableView {
    if (self.isSearching || self.isSearchEditing || !self.sectionIndexTitles || self.sectionIndexTitles.count < 2) return nil;
    NSMutableArray *titles = [NSMutableArray arrayWithCapacity:(self.sectionIndexTitles.count + 1)];
    [titles addObject:UITableViewIndexSearch];
    [titles addObjectsFromArray:self.sectionIndexTitles];
    return titles;
}

- (NSInteger)tableView:(UITableView *)tableView sectionForSectionIndexTitle:(NSString *)title atIndex:(NSInteger)index {
    if (index == 0) {
        [tableView setContentOffset:CGPointZero animated:YES];
        [self.searchBar becomeFirstResponder];
        return NSNotFound;
    }
    return self.isPickerMode ? (index - 1) : index;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.isSearching && !self.isPickerMode && indexPath.section == 0) return 44.0f;
    return 50.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.isSearching && !self.isPickerMode && indexPath.section == 0) {
        static NSString *const kShuffleReuse = @"CM6ShuffleRowCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kShuffleReuse];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kShuffleReuse];
            cell.backgroundColor = self.rowBgColor;
            cell.contentView.backgroundColor = self.rowBgColor;
            cell.selectionStyle = UITableViewCellSelectionStyleBlue;

            UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectZero];
            lbl.tag = 801;
            lbl.backgroundColor = self.rowBgColor;
            lbl.font = self.shuffleFont;
            lbl.textColor = CM6ThemeTitleColor();
            lbl.highlightedTextColor = [UIColor whiteColor];
            lbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.8f];
            lbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
            [cell.contentView addSubview:lbl];

            UIImageView *ico = [[UIImageView alloc] initWithImage:CM6ListShuffleIconImage()];
            ico.tag = 802;
            [cell.contentView addSubview:ico];
        }
        NSString *shufTxt = CM6IsVietnamese() ? @"Ng\u1eabu nhi\u00ean" : @"Shuffle";
        CGSize ts = [shufTxt sizeWithFont:self.shuffleFont];
        UILabel *lbl = (UILabel *)[cell.contentView viewWithTag:801];
        lbl.text = shufTxt;
        lbl.frame = CGRectMake(10.0f, 10.0f, ceilf((float)ts.width) + 2.0f, 24.0f);
        UIImageView *ico = (UIImageView *)[cell.contentView viewWithTag:802];
        ico.frame = CGRectMake(10.0f + ceilf((float)ts.width) + 10.0f, 14.0f, 22.0f, 16.0f);
        return cell;
    }

    static NSString *const kSongReuse = @"CM6SongRowCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kSongReuse];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kSongReuse];
        cell.backgroundColor = self.rowBgColor;
        cell.contentView.backgroundColor = self.rowBgColor;
        cell.selectionStyle = UITableViewCellSelectionStyleBlue;

        UIView *topHi = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 0.5f)];
        topHi.tag = 810;
        topHi.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.75f];
        topHi.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [cell.contentView addSubview:topHi];

        UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(7.0f, 5.0f, 40.0f, 40.0f)];
        art.tag = 811;
        art.contentMode = UIViewContentModeScaleToFill;
        art.clipsToBounds = NO;
        [cell.contentView addSubview:art];

        UIView *titleClip = [[UIView alloc] initWithFrame:CGRectZero];
        titleClip.tag = 815;
        titleClip.backgroundColor = [UIColor clearColor];
        titleClip.clipsToBounds = YES;
        titleClip.userInteractionEnabled = NO;
        [cell.contentView addSubview:titleClip];

        UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        tLbl.tag = 812;
        tLbl.backgroundColor = [UIColor clearColor];
        tLbl.font = self.songTitleFont;
        tLbl.textColor = CM6ThemeTitleColor();
        tLbl.highlightedTextColor = [UIColor whiteColor];
        tLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.78f];
        tLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        tLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [titleClip addSubview:tLbl];

        UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        sLbl.tag = 813;
        sLbl.backgroundColor = [UIColor clearColor];
        sLbl.font = self.songSubFont;
        sLbl.textColor = CM6ThemeSubColor();
        sLbl.highlightedTextColor = [UIColor colorWithWhite:0.95f alpha:1.0f];
        sLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [cell.contentView addSubview:sLbl];

        UIImageView *spk = [[UIImageView alloc] initWithImage:CM6NowPlayingSpeakerIconImage()];
        spk.tag = 814;
        spk.hidden = YES;
        [cell.contentView addSubview:spk];

        UILabel *pickBadge = [[UILabel alloc] initWithFrame:CGRectZero];
        pickBadge.tag = 816;
        pickBadge.backgroundColor = [UIColor clearColor];
        pickBadge.font = [UIFont boldSystemFontOfSize:17.0f];
        pickBadge.textAlignment = NSTextAlignmentCenter;
        pickBadge.hidden = YES;
        [cell.contentView addSubview:pickBadge];
    }

    CM6SongEntry *entry = [self entryForIndexPath:indexPath];
    BOOL isPlaying = (!self.isPickerMode && entry && self.currentPlayingPID.length > 0 && [entry.pidKey isEqualToString:self.currentPlayingPID]);

    UILabel *tLbl = (UILabel *)[cell.contentView viewWithTag:812];
    UILabel *sLbl = (UILabel *)[cell.contentView viewWithTag:813];
    UIImageView *art = (UIImageView *)[cell.contentView viewWithTag:811];
    UIImageView *spk = (UIImageView *)[cell.contentView viewWithTag:814];
    UILabel *pickBadge = (UILabel *)[cell.contentView viewWithTag:816];

    if (entry) {
        tLbl.text = entry.title;
        sLbl.text = entry.subtitle;
        [self updateActiveStyleOnCell:cell isPlaying:isPlaying];
        if (self.isPickerMode && pickBadge) {
            BOOL picked = (self.pickedPIDKeys && entry.pidKey.length > 0 && [self.pickedPIDKeys containsObject:entry.pidKey]);
            if (picked) {
                pickBadge.text = @"\u2713";
                pickBadge.textColor = CM6ThemeActiveBlueColor();
                tLbl.alpha = 0.55f;
                sLbl.alpha = 0.55f;
                art.alpha = 0.65f;
            } else {
                pickBadge.text = @"+";
                pickBadge.textColor = [UIColor colorWithRed:0.50f green:0.54f blue:0.60f alpha:1.0f];
                tLbl.alpha = 1.0f;
                sLbl.alpha = 1.0f;
                art.alpha = 1.0f;
            }
        }

        NSString *bindKey = entry.pidKey;
        objc_setAssociatedObject(cell, &kCM6CellBindKey, bindKey, OBJC_ASSOCIATION_COPY_NONATOMIC);
        UIImage *cached = [[CM6MediaCache sharedCache] cachedArtForSong:entry.item];
        if (cached) {
            art.image = cached;
        } else {
            art.image = CM6SongPlaceholderImage();
            __weak UITableViewCell *weakCell = cell;
            [[CM6MediaCache sharedCache] loadArtForSong:entry.item coalesce:YES shouldDecode:^BOOL{
                UITableViewCell *sc = weakCell;
                if (!sc) return NO;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                return [bindKey isEqualToString:curKey];
            } completion:^(UIImage *img) {
                UITableViewCell *sc = weakCell;
                if (!sc) return;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                if (![bindKey isEqualToString:curKey]) return;
                UIImageView *curArt = (UIImageView *)[sc.contentView viewWithTag:811];
                if (curArt && img) curArt.image = img;
            }];
        }
    } else {
        tLbl.text = @"";
        sLbl.text = @"";
        art.image = CM6SongPlaceholderImage();
        spk.hidden = YES;
    }

    cell.hidden = (self.dragSnapshotView != nil && self.dragCurrentIP != nil && [indexPath isEqual:self.dragCurrentIP]);
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return (self.isReorderMode && self.targetPlaylist != nil && !self.isSearching && indexPath.section == 1);
}

- (NSIndexPath *)tableView:(UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)sourceIndexPath toProposedIndexPath:(NSIndexPath *)proposedDestinationIndexPath {
    if (proposedDestinationIndexPath.section != 1) {
        return [NSIndexPath indexPathForRow:0 inSection:1];
    }
    return proposedDestinationIndexPath;
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath toIndexPath:(NSIndexPath *)destinationIndexPath {
    if (!self.sections || self.sections.count == 0 || sourceIndexPath.section != 1 || destinationIndexPath.section != 1) return;
    if (sourceIndexPath.row == destinationIndexPath.row) return;
    CM6SongSection *sec = [self.sections objectAtIndex:0];
    if (!sec || !sec.entries) return;
    if (sourceIndexPath.row < 0 || sourceIndexPath.row >= (NSInteger)sec.entries.count ||
        destinationIndexPath.row < 0 || destinationIndexPath.row >= (NSInteger)sec.entries.count) return;
    NSMutableArray *mut = [NSMutableArray arrayWithArray:sec.entries];
    id moved = [mut objectAtIndex:(NSUInteger)sourceIndexPath.row];
    [mut removeObjectAtIndex:(NSUInteger)sourceIndexPath.row];
    [mut insertObject:moved atIndex:(NSUInteger)destinationIndexPath.row];
    sec.entries = mut;
    self.allEntries = mut;
    [self persistPlaylistMoveFromRow:sourceIndexPath.row toRow:destinationIndexPath.row];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.targetPlaylist || !self.playlistEditable || self.isSearching || indexPath.section == 0) return NO;
    UITableView *stv = self.stockTableView;
    CM6SongEntry *entry = [self entryForIndexPath:indexPath];
    NSIndexPath *stockIP = [self stockIndexPathForSongEntry:entry];
    if (stv && stockIP && stv.dataSource && [stv.dataSource respondsToSelector:@selector(tableView:canEditRowAtIndexPath:)]) {
        @try {
            return [stv.dataSource tableView:stv canEditRowAtIndexPath:stockIP];
        } @catch (NSException *e) {}
    }
    return YES;
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return CM6IsVietnamese() ? @"X\u00f3a" : @"Delete";
}

- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)indexPath {
    return (!self.isSearching && indexPath.section != 0);
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!self.targetPlaylist || !self.playlistEditable || self.isSearching || indexPath.section == 0) {
        return UITableViewCellEditingStyleNone;
    }
    return UITableViewCellEditingStyleDelete;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete || !self.targetPlaylist) return;
    UITableView *stv = self.stockTableView;
    CM6SongEntry *entry = [self entryForIndexPath:indexPath];
    NSIndexPath *stockIP = [self stockIndexPathForSongEntry:entry];
    NSNumber *plPID = [self.targetPlaylist valueForProperty:MPMediaPlaylistPropertyPersistentID];
    if (stv && stockIP && stv.dataSource && [stv.dataSource respondsToSelector:@selector(tableView:commitEditingStyle:forRowAtIndexPath:)]) {
        NSInteger beforeRows = [stv numberOfRowsInSection:stockIP.section];
        @try {
            [stv.dataSource tableView:stv commitEditingStyle:UITableViewCellEditingStyleDelete forRowAtIndexPath:stockIP];
        } @catch (NSException *e) {}

        // Some iOS 6 playlist dataSources require controller editing=YES to persist row deletion
        if ([stv numberOfRowsInSection:stockIP.section] == beforeRows) {
            UIViewController *vc = CM6FindViewControllerForView(stv);
            if (vc && !vc.isEditing) {
                self.suppressHideForInlineDelete = YES;
                @try {
                    [vc setEditing:YES animated:NO];
                    [stv.dataSource tableView:stv commitEditingStyle:UITableViewCellEditingStyleDelete forRowAtIndexPath:stockIP];
                    [vc setEditing:NO animated:NO];
                } @catch (NSException *e) {}
                self.suppressHideForInlineDelete = NO;
            }
        }

        [[CM6MediaCache sharedCache].playlistMosaicCache removeAllObjects];
        [[CM6MediaCache sharedCache].playlistSubtitleCache removeAllObjects];
        [[CM6MediaCache sharedCache].playlistCountCache removeAllObjects];

        __weak CM6SongsOverlayView *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.22 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CM6SongsOverlayView *ss = weakSelf;
            if (!ss) return;
            MPMediaPlaylist *fresh = plPID ? CM6FindPlaylistByPersistentID(plPID) : nil;
            if (fresh) {
                ss.targetPlaylist = fresh;
                [ss configureForPlaylist:fresh];
            } else if (ss.targetPlaylist) {
                [ss configureForPlaylist:ss.targetPlaylist];
            }
            [ss reloadSongsIfNeeded:YES];
            if (ss.targetPlaylist && ss.targetPlaylist.items.count == 0 && ss.tableView.isEditing) {
                [ss setInlineEditMode:NO];
            }
        });
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self.searchBar isFirstResponder]) {
        [self.searchBar resignFirstResponder];
    }

    if (!self.isSearching && !self.isPickerMode && indexPath.section == 0) {
        // Trigger stock "Ngau nhien" (Shuffle) row
        NSIndexPath *shufIP = [self stockShuffleIndexPath];
        if (shufIP) {
            [self triggerStockRowSelection:shufIP];
        }
        return;
    }

    CM6SongEntry *entry = [self entryForIndexPath:indexPath];
    if (!entry) return;
    NSIndexPath *stockIP = [self stockIndexPathForSongEntry:entry];
    if (stockIP) {
        [self triggerStockRowSelection:stockIP];
        if (self.isPickerMode && entry.pidKey.length > 0) {
            if (!self.pickedPIDKeys) self.pickedPIDKeys = [NSMutableSet set];
            [self.pickedPIDKeys addObject:entry.pidKey];
            UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
            if (cell) {
                UILabel *tLbl = (UILabel *)[cell.contentView viewWithTag:812];
                UILabel *sLbl = (UILabel *)[cell.contentView viewWithTag:813];
                UIImageView *art = (UIImageView *)[cell.contentView viewWithTag:811];
                UILabel *pickBadge = (UILabel *)[cell.contentView viewWithTag:816];
                if (pickBadge) {
                    pickBadge.text = @"\u2713";
                    pickBadge.textColor = CM6ThemeActiveBlueColor();
                }
                if (tLbl) tLbl.alpha = 0.55f;
                if (sLbl) sLbl.alpha = 0.55f;
                if (art) art.alpha = 0.65f;
            }
        }
    }
}

@end

// ============================================================================
// Stock-Faithful Classic iOS 6 Playlists Overlay ("DS bai hat")
// ============================================================================
@interface CM6PlaylistCell : UITableViewCell
@property (nonatomic, strong) UIImageView *artView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subLabel;
@property (nonatomic, strong) UILabel *countBadgeLabel;
@end

@implementation CM6PlaylistCell

- (id)initWithReuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (self) {
        UIColor *bg = CM6ThemeRowBgColor();
        self.backgroundColor = bg;
        self.contentView.backgroundColor = bg;
        self.selectionStyle = UITableViewCellSelectionStyleBlue;
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

        UIView *topHi = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 0.5f)];
        topHi.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        topHi.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self.contentView addSubview:topHi];

        self.artView = [[UIImageView alloc] initWithFrame:CGRectMake(10.0f, 8.0f, 48.0f, 48.0f)];
        self.artView.contentMode = UIViewContentModeScaleToFill;
        [self.contentView addSubview:self.artView];

        self.nameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.nameLabel.backgroundColor = bg;
        self.nameLabel.font = CM6ThemeTitleFont(16.0f);
        self.nameLabel.textColor = CM6ThemeTitleColor();
        self.nameLabel.highlightedTextColor = [UIColor whiteColor];
        self.nameLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        self.nameLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:self.nameLabel];

        self.subLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.subLabel.backgroundColor = bg;
        self.subLabel.font = CM6ThemeSubFont(12.5f);
        self.subLabel.textColor = CM6ThemeSubColor();
        self.subLabel.highlightedTextColor = [UIColor colorWithWhite:0.95f alpha:1.0f];
        self.subLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:self.subLabel];

        self.countBadgeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.countBadgeLabel.backgroundColor = CM6ThemeBadgeBgColor();
        self.countBadgeLabel.textColor = CM6ThemeBadgeTextColor();
        self.countBadgeLabel.highlightedTextColor = [UIColor whiteColor];
        self.countBadgeLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.75f];
        self.countBadgeLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.countBadgeLabel.font = CM6ThemeTitleFont(11.5f);
        self.countBadgeLabel.textAlignment = NSTextAlignmentCenter;
        self.countBadgeLabel.layer.cornerRadius = 10.0f;
        self.countBadgeLabel.layer.borderWidth = 0.5f;
        self.countBadgeLabel.layer.borderColor = CM6ThemeBadgeBorderColor().CGColor;
        self.countBadgeLabel.clipsToBounds = YES;
        self.countBadgeLabel.hidden = YES;
        [self.contentView addSubview:self.countBadgeLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat cw = self.contentView.bounds.size.width;
    CGFloat ch = self.contentView.bounds.size.height;
    CGFloat totalW = self.bounds.size.width;
    if (cw < 40.0f || ch < 20.0f) return;

    // Guarantee clearance from the right-edge ">" disclosure chevron for EVERY badge width and any future playlist!
    CGFloat safeRight = cw - 8.0f;
    if (self.accessoryType == UITableViewCellAccessoryDisclosureIndicator && totalW > 100.0f) {
        safeRight = MIN(safeRight, totalW - 34.0f);
    }

    self.artView.frame = CGRectMake(10.0f, floorf((float)((ch - 48.0f) * 0.5f)), 48.0f, 48.0f);

    CGFloat textRight = safeRight;
    if (!self.countBadgeLabel.hidden && self.countBadgeLabel.text.length > 0) {
        CGSize txtSz = [self.countBadgeLabel.text sizeWithFont:self.countBadgeLabel.font];
        CGFloat bw = ceilf((float)txtSz.width) + 14.0f;
        if (bw < 28.0f) bw = 28.0f;
        if (bw > 54.0f) bw = 54.0f;
        CGFloat bx = floorf((float)(safeRight - bw));
        self.countBadgeLabel.frame = CGRectMake(bx, floorf((float)((ch - 20.0f) * 0.5f)), bw, 20.0f);
        textRight = bx - 8.0f;
    }

    CGFloat textX = 68.0f;
    CGFloat textW = MAX(80.0f, textRight - textX);
    self.nameLabel.frame = CGRectMake(textX, 12.0f, textW, 21.0f);
    self.subLabel.frame = CGRectMake(textX, 35.0f, textW, 16.0f);
}

@end

@interface CM6PlaylistsOverlayView : UIView <UITableViewDataSource, UITableViewDelegate, CM6PlaylistDeletionProtocol>
@property (nonatomic, weak) UITableView *stockTableView;
@property (nonatomic, strong) UIView *summaryBar;
@property (nonatomic, strong) CAGradientLayer *summaryGradient;
@property (nonatomic, strong) UILabel *summaryLabel;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *footerSummaryLabel;
@property (nonatomic, strong) UIFont *titleFont;
@property (nonatomic, strong) UIFont *subFont;
@property (nonatomic, strong) UIFont *badgeFont;
@property (nonatomic, strong) UIColor *rowBgColor;
@property (nonatomic, strong) NSArray *playlists;
@property (nonatomic, assign) BOOL isLoadingData;
- (void)reloadPlaylistsIfNeeded:(BOOL)force;
@end

@implementation CM6PlaylistsOverlayView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = CM6ThemeRowBgColor();
        self.rowBgColor = CM6ThemeRowBgColor();
        self.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        self.clipsToBounds = YES;

        self.titleFont = CM6ThemeTitleFont(16.0f);
        self.subFont = CM6ThemeSubFont(12.5f);
        self.badgeFont = CM6ThemeTitleFont(11.5f);

        CGFloat initW = MAX(320.0f, frame.size.width);
        CGFloat initH = MAX(100.0f, frame.size.height);

        // Classic iOS 6 brushed silver library summary bar at top
        self.summaryBar = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, 28.0f)];
        self.summaryGradient = [CAGradientLayer layer];
        self.summaryGradient.frame = self.summaryBar.bounds;
        self.summaryGradient.colors = [NSArray arrayWithObjects:
            (id)[UIColor colorWithRed:0.915f green:0.920f blue:0.930f alpha:1.0f].CGColor,
            (id)[UIColor colorWithRed:0.845f green:0.855f blue:0.870f alpha:1.0f].CGColor,
            nil];
        [self.summaryBar.layer insertSublayer:self.summaryGradient atIndex:0];

        UIView *sBot = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 27.5f, initW, 0.5f)];
        sBot.backgroundColor = [UIColor colorWithWhite:0.68f alpha:1.0f];
        sBot.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self.summaryBar addSubview:sBot];

        self.summaryLabel = [[UILabel alloc] initWithFrame:CGRectMake(12.0f, 4.0f, initW - 24.0f, 20.0f)];
        self.summaryLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        self.summaryLabel.backgroundColor = [UIColor clearColor];
        self.summaryLabel.font = CM6ThemeTitleFont(11.5f);
        self.summaryLabel.textColor = CM6ThemeSubColor();
        self.summaryLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.85f];
        self.summaryLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.summaryLabel.text = @"";
        [self.summaryBar addSubview:self.summaryLabel];
        [self addSubview:self.summaryBar];

        self.tableView = [[UITableView alloc] initWithFrame:CGRectMake(0.0f, 28.0f, initW, MAX(60.0f, initH - 28.0f)) style:UITableViewStylePlain];
        self.tableView.backgroundColor = self.rowBgColor;
        self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
        self.tableView.separatorColor = CM6ThemeSepColor();
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        [self addSubview:self.tableView];

        UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, 52.0f)];
        footer.backgroundColor = self.rowBgColor;
        self.footerSummaryLabel = [[UILabel alloc] initWithFrame:CGRectMake(16.0f, 12.0f, initW - 32.0f, 26.0f)];
        self.footerSummaryLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        self.footerSummaryLabel.backgroundColor = self.rowBgColor;
        self.footerSummaryLabel.textAlignment = NSTextAlignmentCenter;
        self.footerSummaryLabel.font = CM6ThemeSubFont(13.0f);
        self.footerSummaryLabel.textColor = CM6ThemeSubColor();
        self.footerSummaryLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        self.footerSummaryLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        [footer addSubview:self.footerSummaryLabel];
        self.tableView.tableFooterView = footer;

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onLibraryChanged:)
                                                     name:MPMediaLibraryDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.summaryBar.frame = CGRectMake(0.0f, 0.0f, w, 28.0f);
    self.summaryGradient.frame = self.summaryBar.bounds;
    self.tableView.frame = CGRectMake(0.0f, 28.0f, w, MAX(60.0f, h - 28.0f));
}

- (void)onLibraryChanged:(NSNotification *)note {
    [self reloadPlaylistsIfNeeded:YES];
}

- (NSArray *)livePlaylistsFromStockTable {
    UITableView *stv = self.stockTableView;
    if (!stv) return nil;
    id ds = stv.dataSource;
    if (!ds) ds = stv.delegate;
    id innerDS = nil;
    if (ds) {
        if ([ds respondsToSelector:@selector(dataSource)]) {
            @try { innerDS = [ds dataSource]; } @catch (NSException *e) {}
        }
        if (!innerDS) innerDS = CM6SafeObjectIvar(ds, "_dataSource");
    }
    MPMediaQuery *q = CM6SafeLiveQueryFromObject(ds);
    if (!q && innerDS) q = CM6SafeLiveQueryFromObject(innerDS);
    if (q && q.groupingType == MPMediaGroupingPlaylist) {
        NSArray *cols = q.collections;
        if (cols && cols.count > 0) return cols;
    }
    return nil;
}

- (NSInteger)stockVisiblePlaylistRowCount {
    UITableView *stv = self.stockTableView;
    if (!stv) return -1;
    NSInteger tvSecs = [stv numberOfSections];
    if (tvSecs <= 0) return -1;
    NSInteger total = 0;
    for (NSInteger s = 0; s < tvSecs; s++) {
        NSInteger r = [stv numberOfRowsInSection:s];
        if (r > 0) total += r;
    }
    // Row 0 is "Add Playlist..." ("Them DS bai hat...")
    return (total >= 1) ? (total - 1) : 0;
}

- (void)reloadPlaylistsIfNeeded:(BOOL)force {
    if (self.isLoadingData) return;
    if (!force && self.playlists && self.playlists.count > 0) return;
    self.isLoadingData = YES;

    NSArray *liveCols = [self livePlaylistsFromStockTable];
    NSInteger expectedStockCount = [self stockVisiblePlaylistRowCount];
    __weak CM6PlaylistsOverlayView *weakSelf = self;

    dispatch_async([CM6MediaCache sharedCache].mediaQueue, ^{
        @autoreleasepool {
            NSArray *cols = liveCols;
            if (!cols || cols.count == 0) {
                @try {
                    MPMediaQuery *pq = [MPMediaQuery playlistsQuery];
                    cols = [pq collections];
                } @catch (NSException *e) {
                }
            }
            if (!cols) cols = [NSArray array];

            // Keep 1-to-1 row alignment with stock Music.app when stock hides empty Genius playlists
            if (expectedStockCount >= 0 && cols.count > (NSUInteger)expectedStockCount) {
                NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:cols.count];
                for (MPMediaPlaylist *pl in cols) {
                    if (![pl isKindOfClass:[MPMediaPlaylist class]]) continue;
                    NSUInteger cnt = pl.count;
                    BOOL isGenius = ((pl.playlistAttributes & MPMediaPlaylistAttributeGenius) != 0);
                    if (!isGenius) {
                        id nObj = [pl valueForProperty:MPMediaPlaylistPropertyName];
                        if ([nObj isKindOfClass:[NSString class]] &&
                            [(NSString *)nObj rangeOfString:@"Genius" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                            isGenius = YES;
                        }
                    }
                    if (isGenius && cnt == 0) continue;
                    [filtered addObject:pl];
                }
                if (filtered.count == (NSUInteger)expectedStockCount) {
                    cols = filtered;
                }
            }

            NSUInteger totalSongs = 0;
            double totalDuration = 0.0;
            @try {
                MPMediaQuery *sq = [MPMediaQuery songsQuery];
                NSArray *allItems = [sq items];
                totalSongs = allItems ? allItems.count : 0;
                NSUInteger limit = MIN(totalSongs, 120);
                double sampleDur = 0.0;
                NSUInteger sampleCnt = 0;
                for (NSUInteger i = 0; i < limit; i++) {
                    MPMediaItem *it = [allItems objectAtIndex:i];
                    id dObj = [it valueForProperty:MPMediaItemPropertyPlaybackDuration];
                    if ([dObj isKindOfClass:[NSNumber class]]) {
                        double d = [(NSNumber *)dObj doubleValue];
                        if (isfinite(d) && d > 0.0) {
                            sampleDur += d;
                            sampleCnt++;
                        }
                    }
                }
                totalDuration = (totalSongs <= limit) ? sampleDur : (sampleCnt > 0 ? (sampleDur / (double)sampleCnt) * (double)totalSongs : 0.0);
            } @catch (NSException *e) {
            }

            NSUInteger plCount = cols.count;
            NSInteger totalMins = (NSInteger)floor(totalDuration / 60.0 + 0.5);
            NSInteger hrs = totalMins / 60;
            NSInteger mins = totalMins % 60;

            NSString *bannerTxt = nil;
            NSString *footTxt = nil;
            if (CM6IsVietnamese()) {
                bannerTxt = [NSString stringWithFormat:@"%lu danh s\u00e1ch ph\u00e1t \u2022 %lu b\u00e0i h\u00e1t",
                             (unsigned long)plCount, (unsigned long)totalSongs];
                if (hrs > 0) {
                    footTxt = [NSString stringWithFormat:@"\u266b  Th\u01b0 vi\u1ec7n nh\u1ea1c: %lu b\u00e0i h\u00e1t (%ldg %ldp)",
                               (unsigned long)totalSongs, (long)hrs, (long)mins];
                } else {
                    footTxt = [NSString stringWithFormat:@"\u266b  Th\u01b0 vi\u1ec7n nh\u1ea1c: %lu b\u00e0i h\u00e1t (%ld ph\u00fat)",
                               (unsigned long)totalSongs, (long)MAX(1, mins)];
                }
            } else {
                bannerTxt = [NSString stringWithFormat:@"%lu %@ \u2022 %lu %@",
                             (unsigned long)plCount, (plCount == 1 ? @"playlist" : @"playlists"),
                             (unsigned long)totalSongs, (totalSongs == 1 ? @"song" : @"songs")];
                if (hrs > 0) {
                    footTxt = [NSString stringWithFormat:@"\u266b  Library: %lu songs (%ldh %ldm)",
                               (unsigned long)totalSongs, (long)hrs, (long)mins];
                } else {
                    footTxt = [NSString stringWithFormat:@"\u266b  Library: %lu songs (%ld min)",
                               (unsigned long)totalSongs, (long)MAX(1, mins)];
                }
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                CM6PlaylistsOverlayView *ss = weakSelf;
                if (!ss) return;
                ss.playlists = cols;
                ss.summaryLabel.text = bannerTxt;
                ss.footerSummaryLabel.text = (totalSongs > 0) ? footTxt : @"";
                ss.isLoadingData = NO;
                [ss.tableView reloadData];
            });
        }
    });
}

- (void)triggerStockRow:(NSIndexPath *)ip {
    UITableView *stv = self.stockTableView;
    if (!stv || !ip) return;
    id del = stv.delegate;
    if (del && [del respondsToSelector:@selector(tableView:willSelectRowAtIndexPath:)]) {
        @try {
            NSIndexPath *resolved = [del tableView:stv willSelectRowAtIndexPath:ip];
            if (resolved) ip = resolved;
        } @catch (NSException *e) {
        }
    }
    if (del && [del respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
        @try {
            [stv selectRowAtIndexPath:ip animated:NO scrollPosition:UITableViewScrollPositionNone];
            [del tableView:stv didSelectRowAtIndexPath:ip];
            [stv deselectRowAtIndexPath:ip animated:NO];
        } @catch (NSException *e) {
        }
    }
}

- (BOOL)tryInvokeAddPlaylistSelectorOnObject:(id)obj {
    if (!obj || obj == [NSNull null]) return NO;
    // 1. Check IUMediaActionRow array first (stock iOS 6 iPodUI action row mechanism)
    if ([obj respondsToSelector:@selector(actionRows)]) {
        @try {
            NSArray *rows = [obj actionRows];
            if ([rows isKindOfClass:[NSArray class]] && rows.count > 0) {
                id r0 = [rows objectAtIndex:0];
                SEL actionGetter = NSSelectorFromString(@"action");
                Method actMethod = r0 ? class_getInstanceMethod([r0 class], actionGetter) : NULL;
                if (actMethod != NULL) {
                    char rType[16];
                    rType[0] = '\0';
                    method_getReturnType(actMethod, rType, sizeof(rType));
                    if (rType[0] == ':') {
                        SEL (*getSelFn)(id, SEL) = (SEL (*)(id, SEL))objc_msgSend;
                        SEL act = getSelFn(r0, actionGetter);
                        if (act) {
                            UITableView *stv = self.stockTableView;
                            UIViewController *vc = stv ? CM6FindViewControllerForView(stv) : nil;
                            if (vc && [vc respondsToSelector:act]) {
                                [[UIApplication sharedApplication] sendAction:act to:vc from:r0 forEvent:nil];
                                return YES;
                            }
                            if ([obj respondsToSelector:act]) {
                                [[UIApplication sharedApplication] sendAction:act to:obj from:r0 forEvent:nil];
                                return YES;
                            }
                            if (stv && stv.delegate && [stv.delegate respondsToSelector:act]) {
                                [[UIApplication sharedApplication] sendAction:act to:stv.delegate from:r0 forEvent:nil];
                                return YES;
                            }
                        }
                    }
                }
            }
        } @catch (NSException *e) {
        }
    }

    // 2. Scan for safe 0-arg or 1-arg AddPlaylist action selector in class hierarchy
    Class cls = [obj class];
    for (int depth = 0; depth < 6 && cls != Nil && cls != [UIViewController class] && cls != [NSObject class]; depth++) {
        unsigned int mCount = 0;
        Method *methods = class_copyMethodList(cls, &mCount);
        if (methods != NULL) {
            for (unsigned int i = 0; i < mCount; i++) {
                SEL sel = method_getName(methods[i]);
                NSString *sName = NSStringFromSelector(sel);
                if (!sName) continue;
                NSString *low = [sName lowercaseString];
                BOOL looksLikeAdd = ([low rangeOfString:@"addplaylist"].location != NSNotFound ||
                                     [low rangeOfString:@"newplaylist"].location != NSNotFound ||
                                     [low rangeOfString:@"createplaylist"].location != NSNotFound);
                if (!looksLikeAdd) continue;
                if ([low hasPrefix:@"set"] || [low hasPrefix:@"can"] || [low hasPrefix:@"is"] ||
                    [low hasPrefix:@"has"] || [low hasPrefix:@"should"] ||
                    ([low rangeOfString:@"button"].location != NSNotFound && [low rangeOfString:@"action"].location == NSNotFound)) {
                    continue;
                }
                unsigned int nArgs = method_getNumberOfArguments(methods[i]); // 2 = 0 args, 3 = 1 arg (sender)
                if (nArgs == 2 || nArgs == 3) {
                    free(methods);
                    @try {
                        [[UIApplication sharedApplication] sendAction:sel to:obj from:self forEvent:nil];
                        return YES;
                    } @catch (NSException *e) {
                        return NO;
                    }
                }
            }
            free(methods);
        }
        cls = class_getSuperclass(cls);
    }
    return NO;
}

- (void)triggerAddPlaylistAction {
    UITableView *stv = self.stockTableView;
    if (!stv) return;

    UIViewController *vc = CM6FindViewControllerForView(stv);
    UITabBarController *tbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
    NSUInteger winCntBefore = [[[UIApplication sharedApplication] windows] count];
    UIViewController *presBefore = tbc ? tbc.presentedViewController : nil;
    UIViewController *vcPresBefore = vc ? vc.presentedViewController : nil;

    // Locate row 0 ("Them DS bai hat...") — NEVER touch tableHeaderView (it is iOS 6's hidden UISearchBar!)
    NSIndexPath *addIP = nil;
    NSInteger tvSecs = [stv numberOfSections];
    for (NSInteger s = 0; s < tvSecs; s++) {
        if ([stv numberOfRowsInSection:s] > 0) {
            addIP = [NSIndexPath indexPathForRow:0 inSection:s];
            break;
        }
    }
    if (addIP) {
        @try {
            [stv scrollToRowAtIndexPath:addIP atScrollPosition:UITableViewScrollPositionTop animated:NO];
            [stv layoutIfNeeded];
        } @catch (NSException *e) {
        }
        [self triggerStockRow:addIP];
    }

    // 3. Verify if an alert/modal appeared; if not, invoke iPodUI's native IUMediaActionRow / addPlaylist action!
    __weak CM6PlaylistsOverlayView *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CM6PlaylistsOverlayView *ss = weakSelf;
        if (!ss) return;
        UITableView *curStv = ss.stockTableView;
        if (!curStv) return;
        UIViewController *curVC = CM6FindViewControllerForView(curStv);
        UITabBarController *curTbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;

        BOOL didPresent = ([[[UIApplication sharedApplication] windows] count] > winCntBefore ||
                           (curTbc && curTbc.presentedViewController != presBefore) ||
                           (curVC && curVC.presentedViewController != vcPresBefore));
        if (didPresent) return;

        id del = curStv.delegate;
        id ds = curStv.dataSource;
        id innerDS = nil;
        if (ds && [ds respondsToSelector:@selector(dataSource)]) {
            @try { innerDS = [ds dataSource]; } @catch (NSException *e) {}
        }
        if (!innerDS && ds) innerDS = CM6SafeObjectIvar(ds, "_dataSource");
        id vcDS = nil;
        if (curVC && [curVC respondsToSelector:@selector(dataSource)]) {
            @try { vcDS = [(id)curVC dataSource]; } @catch (NSException *e) {}
        }
        if (!vcDS && curVC) vcDS = CM6SafeObjectIvar(curVC, "_dataSource");

        // Try performActionForActionRow:animated: on vc/del if actionRows exists
        NSArray *ar = nil;
        if (vcDS && [vcDS respondsToSelector:@selector(actionRows)]) {
            @try { ar = [vcDS actionRows]; } @catch (NSException *e) {}
        }
        if ((!ar || ar.count == 0) && innerDS && [innerDS respondsToSelector:@selector(actionRows)]) {
            @try { ar = [innerDS actionRows]; } @catch (NSException *e) {}
        }
        if ((!ar || ar.count == 0) && ds && [ds respondsToSelector:@selector(actionRows)]) {
            @try { ar = [ds actionRows]; } @catch (NSException *e) {}
        }
        if (ar && ar.count > 0) {
            id r0 = [ar objectAtIndex:0];
            if (curVC && [curVC respondsToSelector:@selector(performActionForActionRow:animated:)]) {
                @try {
                    [curVC performActionForActionRow:r0 animated:YES];
                    return;
                } @catch (NSException *e) {}
            }
            if (del && [del respondsToSelector:@selector(performActionForActionRow:animated:)]) {
                @try {
                    [del performActionForActionRow:r0 animated:YES];
                    return;
                } @catch (NSException *e) {}
            }
        }

        NSArray *cands = [NSArray arrayWithObjects:
            curVC ? (id)curVC : (id)[NSNull null],
            del ? (id)del : (id)[NSNull null],
            vcDS ? (id)vcDS : (id)[NSNull null],
            innerDS ? (id)innerDS : (id)[NSNull null],
            ds ? (id)ds : (id)[NSNull null],
            nil];
        for (id c in cands) {
            if ([ss tryInvokeAddPlaylistSelectorOnObject:c]) return;
        }
    });
}

- (NSIndexPath *)stockIndexPathForPlaylistIndex:(NSUInteger)plIdx {
    UITableView *stv = self.stockTableView;
    if (!stv) return nil;
    NSInteger tvSecs = [stv numberOfSections];
    if (tvSecs <= 0) return nil;
    NSUInteger plCount = self.playlists ? self.playlists.count : 0;

    for (NSInteger s = tvSecs - 1; s >= 0; s--) {
        NSInteger rows = [stv numberOfRowsInSection:s];
        if (rows >= (NSInteger)plCount && plCount > 0) {
            NSInteger rowOffset = rows - (NSInteger)plCount;
            NSInteger targetRow = rowOffset + (NSInteger)plIdx;
            if (targetRow >= 0 && targetRow < rows) {
                return [NSIndexPath indexPathForRow:targetRow inSection:s];
            }
        }
    }
    NSInteger rows0 = [stv numberOfRowsInSection:0];
    if ((NSInteger)(plIdx + 1) < rows0) {
        return [NSIndexPath indexPathForRow:(NSInteger)(plIdx + 1) inSection:0];
    }
    return nil;
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 1 + (self.playlists ? (NSInteger)self.playlists.count : 0);
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return (indexPath.row == 0) ? 56.0f : 64.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat w = MAX(300.0f, tableView.bounds.size.width);

    if (indexPath.row == 0) {
        static NSString *const kAddReuse = @"CM6AddPlaylistRowCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kAddReuse];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kAddReuse];
            cell.backgroundColor = self.rowBgColor;
            cell.contentView.backgroundColor = self.rowBgColor;
            cell.selectionStyle = UITableViewCellSelectionStyleBlue;
            cell.accessoryType = UITableViewCellAccessoryNone;

            UIView *topHi = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 0.5f)];
            topHi.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
            topHi.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [cell.contentView addSubview:topHi];

            UIImageView *ico = [[UIImageView alloc] initWithImage:CM6AddPlaylistIconImage()];
            ico.frame = CGRectMake(12.0f, 7.0f, 42.0f, 42.0f);
            [cell.contentView addSubview:ico];

            UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(68.0f, 9.0f, w - 82.0f, 21.0f)];
            tLbl.tag = 901;
            tLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            tLbl.backgroundColor = self.rowBgColor;
            tLbl.font = self.titleFont;
            tLbl.textColor = CM6ThemeTitleColor();
            tLbl.highlightedTextColor = [UIColor whiteColor];
            tLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
            tLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
            [cell.contentView addSubview:tLbl];

            UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectMake(68.0f, 31.0f, w - 82.0f, 16.0f)];
            sLbl.tag = 902;
            sLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            sLbl.backgroundColor = self.rowBgColor;
            sLbl.font = self.subFont;
            sLbl.textColor = CM6ThemeSubColor();
            sLbl.highlightedTextColor = [UIColor colorWithWhite:0.95f alpha:1.0f];
            [cell.contentView addSubview:sLbl];
        }
        UILabel *tLbl = (UILabel *)[cell.contentView viewWithTag:901];
        UILabel *sLbl = (UILabel *)[cell.contentView viewWithTag:902];
        tLbl.text = CM6IsVietnamese() ? @"Th\u00eam DS b\u00e0i h\u00e1t..." : @"Add Playlist...";
        sLbl.text = CM6IsVietnamese() ? @"T\u1ea1o danh s\u00e1ch ph\u00e1t m\u1edbi" : @"Create a new playlist";
        return cell;
    }

    static NSString *const kPlReuse = @"CM6PlaylistRowCell";
    CM6PlaylistCell *cell = (CM6PlaylistCell *)[tableView dequeueReusableCellWithIdentifier:kPlReuse];
    if (!cell) {
        cell = [[CM6PlaylistCell alloc] initWithReuseIdentifier:kPlReuse];
    }

    NSUInteger plIdx = (NSUInteger)(indexPath.row - 1);
    MPMediaPlaylist *pl = (self.playlists && plIdx < self.playlists.count) ? [self.playlists objectAtIndex:plIdx] : nil;

    if (pl) {
        id nameObj = [pl valueForProperty:MPMediaPlaylistPropertyName];
        cell.nameLabel.text = ([nameObj isKindOfClass:[NSString class]] && [(NSString *)nameObj length] > 0) ? (NSString *)nameObj : @"Playlist";

        id pidObj = [pl valueForProperty:MPMediaPlaylistPropertyPersistentID];
        NSString *bindKey = [NSString stringWithFormat:@"plrow_%@", pidObj ? pidObj : [NSString stringWithFormat:@"%p", pl]];
        objc_setAssociatedObject(cell, &kCM6CellBindKey, bindKey, OBJC_ASSOCIATION_COPY_NONATOMIC);

        cell.artView.image = CM6PlaylistPlaceholderImage();
        cell.subLabel.text = @"";
        cell.countBadgeLabel.text = @"";
        cell.countBadgeLabel.hidden = YES;

        __weak CM6PlaylistCell *weakCell = cell;
        [[CM6MediaCache sharedCache] loadPlaylistMeta:pl shouldDecode:^BOOL{
            CM6PlaylistCell *sc = weakCell;
            if (!sc) return NO;
            NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
            return [bindKey isEqualToString:curKey];
        } completion:^(UIImage *mosaic, NSString *subtitle, NSUInteger songCount) {
            CM6PlaylistCell *sc = weakCell;
            if (!sc) return;
            NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
            if (![bindKey isEqualToString:curKey]) return;
            if (mosaic) sc.artView.image = mosaic;
            if (subtitle) sc.subLabel.text = subtitle;
            sc.countBadgeLabel.text = [NSString stringWithFormat:@"%lu", (unsigned long)songCount];
            sc.countBadgeLabel.hidden = NO;
            [sc setNeedsLayout];
        }];
    } else {
        cell.nameLabel.text = @"";
        cell.subLabel.text = @"";
        cell.artView.image = CM6PlaylistPlaceholderImage();
        cell.countBadgeLabel.hidden = YES;
    }

    return cell;
}

static BOOL CM6ForceDeletePlaylistFromLibrary(MPMediaPlaylist *playlist) {
    if (!playlist) return NO;
    id pidObj = [playlist valueForProperty:MPMediaPlaylistPropertyPersistentID];
    NSNumber *pidNum = [pidObj isKindOfClass:[NSNumber class]] ? (NSNumber *)pidObj : nil;
    if (!pidNum) return NO;

    // 1. MPMediaLibrary -removePlaylist: (in-process MediaPlayer API on iOS 6)
    @try {
        MPMediaLibrary *ml = [MPMediaLibrary defaultMediaLibrary];
        if (ml && [ml respondsToSelector:@selector(removePlaylist:)]) {
            [ml removePlaylist:playlist];
        }
    } @catch (NSException *e) {}

    if (CM6FindPlaylistByPersistentID(pidNum) == nil) {
        return YES;
    }

    // 2. ML3MusicLibrary + ML3Container -deleteFromLibrary (removes synced playlist container ONLY; keeps all audio files!)
    @try {
        Class libCls = NSClassFromString(@"ML3MusicLibrary");
        Class contCls = NSClassFromString(@"ML3Container");
        if (libCls && contCls && [libCls respondsToSelector:@selector(sharedLibrary)]) {
            id lib = [libCls sharedLibrary];
            if (lib) {
                long long pidLL = [pidNum longLongValue];
                id cont = nil;
                if ([contCls instancesRespondToSelector:@selector(initWithPersistentID:inLibrary:)]) {
                    cont = [[contCls alloc] initWithPersistentID:pidLL inLibrary:lib];
                }
                if (cont && [cont respondsToSelector:@selector(deleteFromLibrary)]) {
                    BOOL ok = [cont deleteFromLibrary];
                    if ([lib respondsToSelector:@selector(notifyContentsDidChange)]) {
                        [lib notifyContentsDidChange];
                    }
                    if (ok || CM6FindPlaylistByPersistentID(pidNum) == nil) {
                        return YES;
                    }
                }
            }
        }
    } @catch (NSException *e) {}

    return (CM6FindPlaylistByPersistentID(pidNum) == nil);
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row == 0) return NO;
    NSUInteger plIdx = (NSUInteger)(indexPath.row - 1);
    return (self.playlists != nil && plIdx < self.playlists.count);
}

- (NSString *)tableView:(UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath {
    return CM6IsVietnamese() ? @"X\u00f3a" : @"Delete";
}

- (BOOL)deletePlaylistAtIndex:(NSUInteger)targetIdx {
    if (!self.playlists || targetIdx >= self.playlists.count) return NO;
    MPMediaPlaylist *pl = [self.playlists objectAtIndex:targetIdx];
    id pidObj = [pl valueForProperty:MPMediaPlaylistPropertyPersistentID];
    NSNumber *pidNum = [pidObj isKindOfClass:[NSNumber class]] ? (NSNumber *)pidObj : nil;

    UITableView *stv = self.stockTableView;
    NSIndexPath *stockIP = [self stockIndexPathForPlaylistIndex:targetIdx];
    BOOL stockEditable = NO;
    if (stv && stockIP && stv.dataSource && [stv.dataSource respondsToSelector:@selector(tableView:canEditRowAtIndexPath:)]) {
        @try {
            stockEditable = [stv.dataSource tableView:stv canEditRowAtIndexPath:stockIP];
        } @catch (NSException *e) {}
    }

    if (stockEditable && stv && stockIP && stv.dataSource &&
        [stv.dataSource respondsToSelector:@selector(tableView:commitEditingStyle:forRowAtIndexPath:)]) {
        NSInteger beforeRows = [stv numberOfRowsInSection:stockIP.section];
        @try {
            [stv.dataSource tableView:stv commitEditingStyle:UITableViewCellEditingStyleDelete forRowAtIndexPath:stockIP];
        } @catch (NSException *e) {}
        if ([stv numberOfRowsInSection:stockIP.section] == beforeRows) {
            UIViewController *plVC = CM6FindViewControllerForView(stv);
            if (plVC && !plVC.isEditing) {
                @try {
                    [plVC setEditing:YES animated:NO];
                    [stv.dataSource tableView:stv commitEditingStyle:UITableViewCellEditingStyleDelete forRowAtIndexPath:stockIP];
                    [plVC setEditing:NO animated:NO];
                } @catch (NSException *e) {}
            }
        }
    }

    // If playlist still exists (e.g. synced playlist like EDM / K-Pop / US-UK), remove container via ML3/MPMediaLibrary!
    BOOL deleted = (pidNum == nil || CM6FindPlaylistByPersistentID(pidNum) == nil);
    if (!deleted) {
        deleted = CM6ForceDeletePlaylistFromLibrary(pl);
    }

    [[CM6MediaCache sharedCache].playlistMosaicCache removeAllObjects];
    [[CM6MediaCache sharedCache].playlistSubtitleCache removeAllObjects];
    [[CM6MediaCache sharedCache].playlistCountCache removeAllObjects];

    __weak CM6PlaylistsOverlayView *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.22 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        CM6PlaylistsOverlayView *ss = weakSelf;
        if (!ss) return;
        if (ss.stockTableView) {
            @try { [ss.stockTableView reloadData]; } @catch (NSException *e) {}
        }
        [ss reloadPlaylistsIfNeeded:YES];
    });
    return deleted;
}

- (BOOL)deletePlaylistWithPersistentID:(NSNumber *)pid name:(NSString *)name {
    NSUInteger targetIdx = NSNotFound;
    if (self.playlists) {
        for (NSUInteger i = 0; i < self.playlists.count; i++) {
            MPMediaPlaylist *pl = [self.playlists objectAtIndex:i];
            if (pid) {
                id pObj = [pl valueForProperty:MPMediaPlaylistPropertyPersistentID];
                if (pObj && [pObj isEqual:pid]) {
                    targetIdx = i;
                    break;
                }
            }
        }
        if (targetIdx == NSNotFound && name.length > 0) {
            for (NSUInteger i = 0; i < self.playlists.count; i++) {
                MPMediaPlaylist *pl = [self.playlists objectAtIndex:i];
                id nObj = [pl valueForProperty:MPMediaPlaylistPropertyName];
                if ([nObj isKindOfClass:[NSString class]] && [(NSString *)nObj caseInsensitiveCompare:name] == NSOrderedSame) {
                    targetIdx = i;
                    break;
                }
            }
        }
    }
    if (targetIdx == NSNotFound) return NO;
    return [self deletePlaylistAtIndex:targetIdx];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete || indexPath.row == 0) return;
    NSUInteger plIdx = (NSUInteger)(indexPath.row - 1);
    [self deletePlaylistAtIndex:plIdx];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row == 0) {
        [self triggerAddPlaylistAction];
        return;
    }
    NSUInteger plIdx = (NSUInteger)(indexPath.row - 1);
    NSIndexPath *stockIP = [self stockIndexPathForPlaylistIndex:plIdx];
    if (stockIP) {
        [self triggerStockRow:stockIP];
    }
}

@end

// ============================================================================
// Stock-Faithful Classic iOS 6 Artists Overlay ("Nghe si" with Circular Art)
// ============================================================================
@interface CM6ArtistEntry : NSObject
@property (nonatomic, strong) MPMediaItem *avatarItem;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *searchBlob;
@property (nonatomic, copy) NSString *bindKey;
@property (nonatomic, assign) NSUInteger origIndex;
@property (nonatomic, copy) NSString *sectionTitle;
@property (nonatomic, assign) NSUInteger sectionRow;
@property (nonatomic, assign) NSUInteger albumCount;
@property (nonatomic, assign) NSUInteger songCount;
@end

@implementation CM6ArtistEntry
@end

@interface CM6ArtistSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) NSArray *entries;
@end

@implementation CM6ArtistSection
@end

@interface CM6ArtistsOverlayView : UIView <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, weak) UITableView *stockTableView;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) CM6SongsTableView *tableView;
@property (nonatomic, strong) UILabel *footerLabel;
@property (nonatomic, strong) UIFont *nameFont;
@property (nonatomic, strong) UIFont *subFont;
@property (nonatomic, strong) UIColor *rowBgColor;
@property (nonatomic, strong) NSArray *allEntries;
@property (nonatomic, strong) NSArray *sections;
@property (nonatomic, strong) NSArray *sectionIndexTitles;
@property (nonatomic, strong) NSArray *filteredEntries;
@property (nonatomic, assign) BOOL isSearching;
@property (nonatomic, assign) BOOL isSearchEditing;
@property (nonatomic, assign) BOOL isLoadingData;
- (void)reloadArtistsIfNeeded:(BOOL)force;
@end

@implementation CM6ArtistsOverlayView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = CM6ThemeRowBgColor();
        self.rowBgColor = CM6ThemeRowBgColor();
        self.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        self.clipsToBounds = YES;

        self.nameFont = CM6ThemeTitleFont(16.0f);
        self.subFont = CM6ThemeSubFont(12.5f);

        CGFloat initW = MAX(320.0f, frame.size.width);
        CGFloat initH = MAX(100.0f, frame.size.height);

        self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, 44.0f)];
        self.searchBar.placeholder = CM6IsVietnamese() ? @"T\u00ecm ngh\u1ec7 s\u0129" : @"Search Artists";
        self.searchBar.tintColor = [UIColor colorWithRed:0.78f green:0.79f blue:0.81f alpha:1.0f];
        if ([self.searchBar respondsToSelector:@selector(setBackgroundImage:)]) {
            [self.searchBar setBackgroundImage:CM6SilverSearchBarBgImage()];
        }
        if ([self.searchBar respondsToSelector:@selector(setSearchFieldBackgroundImage:forState:)]) {
            [self.searchBar setSearchFieldBackgroundImage:CM6SilverSearchFieldBgImage() forState:UIControlStateNormal];
        }
        self.searchBar.delegate = self;
        [self addSubview:self.searchBar];

        self.tableView = [[CM6SongsTableView alloc] initWithFrame:CGRectMake(0.0f, 44.0f, initW, MAX(60.0f, initH - 44.0f)) style:UITableViewStylePlain];
        self.tableView.backgroundColor = self.rowBgColor;
        self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
        self.tableView.separatorColor = CM6ThemeSepColor();
        self.tableView.sectionIndexMinimumDisplayRowCount = 8;
        if ([self.tableView respondsToSelector:@selector(setSectionIndexColor:)]) {
            [self.tableView setSectionIndexColor:CM6ThemeSubColor()];
        }
        if ([self.tableView respondsToSelector:@selector(setSectionIndexTrackingBackgroundColor:)]) {
            [self.tableView setSectionIndexTrackingBackgroundColor:[UIColor colorWithWhite:0.0f alpha:0.08f]];
        }
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        [self addSubview:self.tableView];

        UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, 46.0f)];
        footer.backgroundColor = self.rowBgColor;
        self.footerLabel = [[UILabel alloc] initWithFrame:footer.bounds];
        self.footerLabel.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        self.footerLabel.backgroundColor = self.rowBgColor;
        self.footerLabel.textAlignment = NSTextAlignmentCenter;
        self.footerLabel.font = CM6ThemeSubFont(13.0f);
        self.footerLabel.textColor = CM6ThemeSubColor();
        self.footerLabel.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        self.footerLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        [footer addSubview:self.footerLabel];
        self.tableView.tableFooterView = footer;

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onLibraryChanged:)
                                                     name:MPMediaLibraryDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.searchBar.frame = CGRectMake(0.0f, 0.0f, w, 44.0f);
    self.tableView.frame = CGRectMake(0.0f, 44.0f, w, MAX(60.0f, h - 44.0f));
}

- (void)onLibraryChanged:(NSNotification *)note {
    [self reloadArtistsIfNeeded:YES];
}

+ (CM6ArtistEntry *)buildEntryFromCollection:(MPMediaItemCollection *)col origIndex:(NSUInteger)origIdx sectionTitle:(NSString *)secTitle sectionRow:(NSUInteger)secRow preferAlbumArtist:(BOOL)preferAlbumArtist {
    CM6ArtistEntry *e = [[CM6ArtistEntry alloc] init];
    e.origIndex = origIdx;
    e.sectionTitle = secTitle;
    e.sectionRow = secRow;

    MPMediaItem *rep = col.representativeItem;
    NSArray *items = col.items;
    NSUInteger songCnt = items ? items.count : col.count;
    if (!rep && songCnt > 0) rep = [items objectAtIndex:0];

    id nameObj = nil;
    if (preferAlbumArtist) {
        nameObj = rep ? [rep valueForProperty:MPMediaItemPropertyAlbumArtist] : nil;
        if (![nameObj isKindOfClass:[NSString class]] || [(NSString *)nameObj length] == 0) {
            nameObj = rep ? [rep valueForProperty:MPMediaItemPropertyArtist] : nil;
        }
    } else {
        nameObj = rep ? [rep valueForProperty:MPMediaItemPropertyArtist] : nil;
        if (![nameObj isKindOfClass:[NSString class]] || [(NSString *)nameObj length] == 0) {
            nameObj = rep ? [rep valueForProperty:MPMediaItemPropertyAlbumArtist] : nil;
        }
    }
    NSString *name = ([nameObj isKindOfClass:[NSString class]] && [(NSString *)nameObj length] > 0)
        ? (NSString *)nameObj
        : (CM6IsVietnamese() ? @"Ngh\u1ec7 s\u0129 kh\u00f4ng x\u00e1c \u0111\u1ecbnh" : @"Unknown Artist");
    e.name = name;
    e.searchBlob = [name lowercaseString];

    // Pick first track with artwork for crisp circular artist avatar & count distinct albums
    MPMediaItem *artPick = rep;
    NSMutableSet *albumSet = [NSMutableSet set];
    BOOL foundArt = NO;
    NSUInteger scanLimit = MIN(songCnt, 80);
    for (NSUInteger i = 0; i < scanLimit; i++) {
        MPMediaItem *it = [items objectAtIndex:i];
        id albID = [it valueForProperty:MPMediaItemPropertyAlbumPersistentID];
        if (albID) [albumSet addObject:albID];
        if (!foundArt && i < 6) {
            id aw = [it valueForProperty:MPMediaItemPropertyArtwork];
            if (aw) {
                artPick = it;
                foundArt = YES;
            }
        }
    }
    NSUInteger albCnt = MAX((NSUInteger)1, albumSet.count);
    e.avatarItem = artPick;
    e.albumCount = albCnt;
    e.songCount = songCnt;

    if (CM6IsVietnamese()) {
        e.subtitle = [NSString stringWithFormat:@"%lu album \u2022 %lu b\u00e0i h\u00e1t",
                      (unsigned long)albCnt, (unsigned long)songCnt];
    } else {
        e.subtitle = [NSString stringWithFormat:@"%lu %@ \u2022 %lu %@",
                      (unsigned long)albCnt, (albCnt == 1 ? @"album" : @"albums"),
                      (unsigned long)songCnt, (songCnt == 1 ? @"song" : @"songs")];
    }

    id pidObj = artPick ? [artPick valueForProperty:MPMediaItemPropertyPersistentID] : nil;
    e.bindKey = [NSString stringWithFormat:@"art_%lu_%@", (unsigned long)origIdx, pidObj ? pidObj : name];
    return e;
}

- (MPMediaQuery *)liveArtistsQueryFromStockTable {
    UITableView *stv = self.stockTableView;
    if (!stv) return nil;
    id ds = stv.dataSource;
    if (!ds) ds = stv.delegate;
    id innerDS = nil;
    if (ds) {
        if ([ds respondsToSelector:@selector(dataSource)]) {
            @try { innerDS = [ds dataSource]; } @catch (NSException *e) {}
        }
        if (!innerDS) innerDS = CM6SafeObjectIvar(ds, "_dataSource");
    }
    MPMediaQuery *q = CM6SafeLiveQueryFromObject(ds);
    if (!q && innerDS) q = CM6SafeLiveQueryFromObject(innerDS);
    if (!q) {
        UIViewController *vc = CM6FindViewControllerForView(stv);
        if (vc) {
            q = CM6SafeLiveQueryFromObject(vc);
            if (!q && [vc respondsToSelector:@selector(dataSource)]) {
                @try { q = CM6SafeLiveQueryFromObject([(id)vc dataSource]); } @catch (NSException *e) {}
            }
        }
    }
    if (q && (q.groupingType == MPMediaGroupingArtist || q.groupingType == MPMediaGroupingAlbumArtist)) {
        return q;
    }
    return nil;
}

- (NSInteger)stockTotalArtistRows {
    UITableView *stv = self.stockTableView;
    if (!stv) return -1;
    NSInteger tvSecs = [stv numberOfSections];
    if (tvSecs <= 0) return -1;
    NSString *hdr0 = CM6TableHeaderTitleForSection(stv, 0);
    NSInteger startSec = (tvSecs > 1 && hdr0.length == 0 && [stv numberOfRowsInSection:0] <= 1) ? 1 : 0;
    NSInteger total = 0;
    for (NSInteger s = startSec; s < tvSecs; s++) {
        NSInteger r = [stv numberOfRowsInSection:s];
        if (r > 0) total += r;
    }
    return total;
}

- (void)reloadArtistsIfNeeded:(BOOL)force {
    if (self.isLoadingData) return;
    if (!force && self.allEntries && self.allEntries.count > 0) return;
    self.isLoadingData = YES;

    MPMediaQuery *liveQ = [self liveArtistsQueryFromStockTable];
    NSInteger stockRowCount = [self stockTotalArtistRows];
    __weak CM6ArtistsOverlayView *weakSelf = self;
    dispatch_async([CM6MediaCache sharedCache].mediaQueue, ^{
        @autoreleasepool {
            NSMutableArray *entries = [NSMutableArray array];
            NSMutableArray *builtSections = [NSMutableArray array];
            NSMutableArray *idxTitles = [NSMutableArray array];
            NSUInteger totalAlbums = 0;

            @try {
                MPMediaQuery *aq = liveQ;
                if (!aq) {
                    MPMediaQuery *stdQ = [MPMediaQuery artistsQuery];
                    MPMediaQuery *albArtQ = [MPMediaQuery artistsQuery];
                    albArtQ.groupingType = MPMediaGroupingAlbumArtist;
                    if (stockRowCount > 0) {
                        NSInteger dStd = labs((long)[stdQ.collections count] - (long)stockRowCount);
                        NSInteger dAlb = labs((long)[albArtQ.collections count] - (long)stockRowCount);
                        aq = (dAlb < dStd) ? albArtQ : stdQ;
                    } else {
                        aq = stdQ;
                    }
                }
                BOOL preferAlbArtist = (aq.groupingType == MPMediaGroupingAlbumArtist);
                NSArray *cols = [aq collections];
                NSArray *qSecs = [aq collectionSections];
                NSUInteger total = cols ? cols.count : 0;

                if (qSecs && qSecs.count > 0 && total > 0) {
                    for (MPMediaQuerySection *qs in qSecs) {
                        NSUInteger loc = qs.range.location;
                        NSUInteger len = qs.range.length;
                        if (loc >= total || len == 0) continue;
                        NSUInteger end = MIN(total, loc + len);
                        NSString *secTitle = (qs.title.length > 0) ? qs.title : @"#";
                        NSMutableArray *secList = [NSMutableArray arrayWithCapacity:(end - loc)];
                        for (NSUInteger i = loc; i < end; i++) {
                            MPMediaItemCollection *col = [cols objectAtIndex:i];
                            CM6ArtistEntry *e = [CM6ArtistsOverlayView buildEntryFromCollection:col origIndex:i sectionTitle:secTitle sectionRow:(i - loc) preferAlbumArtist:preferAlbArtist];
                            totalAlbums += e.albumCount;
                            [secList addObject:e];
                            [entries addObject:e];
                        }
                        if (secList.count > 0) {
                            CM6ArtistSection *sec = [[CM6ArtistSection alloc] init];
                            sec.title = secTitle;
                            sec.entries = secList;
                            [builtSections addObject:sec];
                            [idxTitles addObject:secTitle];
                        }
                    }
                } else if (total > 0) {
                    NSMutableArray *secList = [NSMutableArray arrayWithCapacity:total];
                    for (NSUInteger i = 0; i < total; i++) {
                        MPMediaItemCollection *col = [cols objectAtIndex:i];
                        CM6ArtistEntry *e = [CM6ArtistsOverlayView buildEntryFromCollection:col origIndex:i sectionTitle:@"" sectionRow:i preferAlbumArtist:preferAlbArtist];
                        totalAlbums += e.albumCount;
                        [secList addObject:e];
                        [entries addObject:e];
                    }
                    CM6ArtistSection *sec = [[CM6ArtistSection alloc] init];
                    sec.title = @"";
                    sec.entries = secList;
                    [builtSections addObject:sec];
                }
            } @catch (NSException *e) {
            }

            NSUInteger artistCnt = entries.count;
            NSString *footStr = nil;
            if (CM6IsVietnamese()) {
                footStr = [NSString stringWithFormat:@"%lu ngh\u1ec7 s\u1ef9 \u2022 %lu album",
                           (unsigned long)artistCnt, (unsigned long)totalAlbums];
            } else {
                footStr = [NSString stringWithFormat:@"%lu %@ \u2022 %lu %@",
                           (unsigned long)artistCnt, (artistCnt == 1 ? @"artist" : @"artists"),
                           (unsigned long)totalAlbums, (totalAlbums == 1 ? @"album" : @"albums")];
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                CM6ArtistsOverlayView *ss = weakSelf;
                if (!ss) return;
                ss.allEntries = entries;
                ss.sections = builtSections;
                ss.sectionIndexTitles = idxTitles;
                ss.footerLabel.text = (artistCnt > 0) ? footStr : @"";
                ss.isLoadingData = NO;
                if (ss.isSearching && ss.searchBar.text.length > 0) {
                    [ss applySearchFilter:ss.searchBar.text];
                } else {
                    [ss.tableView reloadData];
                }
            });
        }
    });
}

- (CM6ArtistEntry *)entryForIndexPath:(NSIndexPath *)ip {
    if (!ip) return nil;
    if (self.isSearching) {
        if (ip.row >= 0 && ip.row < (NSInteger)self.filteredEntries.count) {
            return [self.filteredEntries objectAtIndex:(NSUInteger)ip.row];
        }
        return nil;
    }
    if (ip.section < 0 || ip.section >= (NSInteger)self.sections.count) return nil;
    CM6ArtistSection *sec = [self.sections objectAtIndex:(NSUInteger)ip.section];
    if (ip.row >= 0 && ip.row < (NSInteger)sec.entries.count) {
        return [sec.entries objectAtIndex:(NSUInteger)ip.row];
    }
    return nil;
}

- (void)applySearchFilter:(NSString *)query {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        self.isSearching = NO;
        self.filteredEntries = nil;
        [self.tableView reloadData];
        return;
    }
    self.isSearching = YES;
    NSString *low = [trimmed lowercaseString];
    NSMutableArray *hits = [NSMutableArray array];
    for (CM6ArtistEntry *e in self.allEntries) {
        if (e.searchBlob && [e.searchBlob rangeOfString:low].location != NSNotFound) {
            [hits addObject:e];
        }
    }
    self.filteredEntries = hits;
    [self.tableView reloadData];
}

- (NSString *)stockArtistNameAtIndexPath:(NSIndexPath *)ip {
    UITableView *stv = self.stockTableView;
    if (!stv || !ip) return nil;
    UITableViewCell *cell = [stv cellForRowAtIndexPath:ip];
    if (!cell && stv.dataSource && [stv.dataSource respondsToSelector:@selector(tableView:cellForRowAtIndexPath:)]) {
        @try {
            cell = [stv.dataSource tableView:stv cellForRowAtIndexPath:ip];
        } @catch (NSException *e) {
            cell = nil;
        }
    }
    if (!cell) return nil;

    id cfg = CM6GetConfiguration(cell);
    if (!cfg) {
        UIView *dw = nil;
        UIView *host = nil;
        cfg = CM6FindConfigurationAndDrawView(cell, &dw, &host);
    }
    NSString *title = nil;
    NSString *sub = nil;
    CM6ExtractCellStrings(cell, cfg, &title, &sub);
    if (title.length > 0) return title;

    id ent = CM6GetEntityFromConfig(cfg);
    if (!ent) ent = CM6SafeScanForMediaEntity(cell);
    if ([ent isKindOfClass:[MPMediaItemCollection class]]) {
        MPMediaItem *rep = [(MPMediaItemCollection *)ent representativeItem];
        id a = rep ? [rep valueForProperty:MPMediaItemPropertyArtist] : nil;
        if ([a isKindOfClass:[NSString class]] && [(NSString *)a length] > 0) return (NSString *)a;
        id aa = rep ? [rep valueForProperty:MPMediaItemPropertyAlbumArtist] : nil;
        if ([aa isKindOfClass:[NSString class]] && [(NSString *)aa length] > 0) return (NSString *)aa;
    } else if ([ent isKindOfClass:[MPMediaItem class]]) {
        id a = [(MPMediaItem *)ent valueForProperty:MPMediaItemPropertyArtist];
        if ([a isKindOfClass:[NSString class]] && [(NSString *)a length] > 0) return (NSString *)a;
    }
    return nil;
}

- (BOOL)artistName:(NSString *)a matchesName:(NSString *)b {
    if (a.length == 0 || b.length == 0) return NO;
    NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSString *ta = [a stringByTrimmingCharactersInSet:ws];
    NSString *tb = [b stringByTrimmingCharactersInSet:ws];
    if ([ta caseInsensitiveCompare:tb] == NSOrderedSame) return YES;
    return NO;
}

- (NSIndexPath *)scanSection:(NSInteger)section inStockTable:(UITableView *)stv forArtistName:(NSString *)targetName {
    if (!stv || targetName.length == 0 || section < 0 || section >= [stv numberOfSections]) return nil;
    NSInteger rows = [stv numberOfRowsInSection:section];
    for (NSInteger r = 0; r < rows; r++) {
        NSIndexPath *ip = [NSIndexPath indexPathForRow:r inSection:section];
        NSString *nm = [self stockArtistNameAtIndexPath:ip];
        if ([self artistName:nm matchesName:targetName]) {
            return ip;
        }
    }
    return nil;
}

- (NSIndexPath *)stockIndexPathForArtistEntry:(CM6ArtistEntry *)entry {
    UITableView *stv = self.stockTableView;
    if (!stv || !entry) return nil;
    NSInteger tvSecs = [stv numberOfSections];
    if (tvSecs <= 0) return nil;

    NSInteger matchedSection = -1;
    NSIndexPath *candidate = nil;

    // 1. Exact section header match ("A", "B", "C", "D", "Đ", "#")
    if (entry.sectionTitle.length > 0) {
        for (NSInteger s = 0; s < tvSecs; s++) {
            NSString *hdr = CM6TableHeaderTitleForSection(stv, s);
            if (hdr.length > 0 && [hdr caseInsensitiveCompare:entry.sectionTitle] == NSOrderedSame) {
                matchedSection = s;
                NSInteger rows = [stv numberOfRowsInSection:s];
                if ((NSInteger)entry.sectionRow < rows) {
                    candidate = [NSIndexPath indexPathForRow:(NSInteger)entry.sectionRow inSection:s];
                }
                break;
            }
        }
    }

    // 2. Verify candidate's actual stock artist name — eliminates off-by-1 shifts (e.g. AlbumArtist vs Artist)!
    if (candidate) {
        NSString *candName = [self stockArtistNameAtIndexPath:candidate];
        if (candName.length == 0 || [self artistName:candName matchesName:entry.name]) {
            return candidate;
        }
    }

    // 3. Scan the matched section by exact artist name first (super fast, ~5-25 rows!)
    if (matchedSection >= 0) {
        NSIndexPath *exact = [self scanSection:matchedSection inStockTable:stv forArtistName:entry.name];
        if (exact) return exact;
        if (matchedSection > 0) {
            exact = [self scanSection:(matchedSection - 1) inStockTable:stv forArtistName:entry.name];
            if (exact) return exact;
        }
        if (matchedSection + 1 < tvSecs) {
            exact = [self scanSection:(matchedSection + 1) inStockTable:stv forArtistName:entry.name];
            if (exact) return exact;
        }
    }

    // 4. Full stock section scan by exact name (handles "The Chainsmokers" under T vs C, Vietnamese D/Đ, etc.)
    for (NSInteger s = 0; s < tvSecs; s++) {
        if (s == matchedSection) continue;
        NSIndexPath *exact = [self scanSection:s inStockTable:stv forArtistName:entry.name];
        if (exact) return exact;
    }

    // 5. Cumulative flat row index fallback
    NSString *hdr0 = CM6TableHeaderTitleForSection(stv, 0);
    NSInteger startSec = (tvSecs > 1 && hdr0.length == 0 && [stv numberOfRowsInSection:0] <= 1) ? 1 : 0;
    NSUInteger rem = entry.origIndex;
    for (NSInteger s = startSec; s < tvSecs; s++) {
        NSInteger rows = [stv numberOfRowsInSection:s];
        if (rows < 0) rows = 0;
        if (rem < (NSUInteger)rows) {
            return [NSIndexPath indexPathForRow:(NSInteger)rem inSection:s];
        }
        rem -= (NSUInteger)rows;
    }
    return candidate;
}

#pragma mark - UISearchBarDelegate

- (void)searchBarTextDidBeginEditing:(UISearchBar *)searchBar {
    self.isSearchEditing = YES;
    [searchBar setShowsCancelButton:YES animated:YES];
    CM6StyleSilverCancelButtonInView(searchBar);
    dispatch_async(dispatch_get_main_queue(), ^{
        CM6StyleSilverCancelButtonInView(searchBar);
    });
    [self.tableView reloadSectionIndexTitles];
}

- (void)searchBarTextDidEndEditing:(UISearchBar *)searchBar {
    if (!self.isSearching) {
        self.isSearchEditing = NO;
        [searchBar setShowsCancelButton:NO animated:YES];
        [self.tableView reloadSectionIndexTitles];
    }
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    [self applySearchFilter:searchText];
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    self.isSearchEditing = NO;
    searchBar.text = @"";
    [searchBar setShowsCancelButton:NO animated:YES];
    [searchBar resignFirstResponder];
    [self applySearchFilter:@""];
    [self.tableView reloadSectionIndexTitles];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    if ([self.searchBar isFirstResponder]) {
        [self.searchBar resignFirstResponder];
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (self.isSearching) return 1;
    return self.sections ? (NSInteger)self.sections.count : 0;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.isSearching) {
        return self.filteredEntries ? (NSInteger)self.filteredEntries.count : 0;
    }
    if (section < 0 || section >= (NSInteger)self.sections.count) return 0;
    CM6ArtistSection *sec = [self.sections objectAtIndex:(NSUInteger)section];
    return (NSInteger)sec.entries.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    if (self.isSearching || section < 0 || section >= (NSInteger)self.sections.count) return 0.0f;
    CM6ArtistSection *sec = [self.sections objectAtIndex:(NSUInteger)section];
    return (sec.title.length > 0) ? 22.0f : 0.0f;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (self.isSearching || section < 0 || section >= (NSInteger)self.sections.count) return nil;
    CM6ArtistSection *sec = [self.sections objectAtIndex:(NSUInteger)section];
    if (sec.title.length == 0) return nil;
    return CM6BuildClassicSectionHeader(tableView.bounds.size.width, sec.title);
}

- (NSArray *)sectionIndexTitlesForTableView:(UITableView *)tableView {
    if (self.isSearching || self.isSearchEditing || !self.sectionIndexTitles || self.sectionIndexTitles.count < 2) return nil;
    NSMutableArray *titles = [NSMutableArray arrayWithCapacity:(self.sectionIndexTitles.count + 1)];
    [titles addObject:UITableViewIndexSearch];
    [titles addObjectsFromArray:self.sectionIndexTitles];
    return titles;
}

- (NSInteger)tableView:(UITableView *)tableView sectionForSectionIndexTitle:(NSString *)title atIndex:(NSInteger)index {
    if (index == 0) {
        [tableView setContentOffset:CGPointZero animated:YES];
        [self.searchBar becomeFirstResponder];
        return NSNotFound;
    }
    return index - 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 56.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *const kArtistReuse = @"CM6ArtistRowCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kArtistReuse];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kArtistReuse];
        cell.backgroundColor = self.rowBgColor;
        cell.contentView.backgroundColor = self.rowBgColor;
        cell.selectionStyle = UITableViewCellSelectionStyleBlue;

        UIView *topHi = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 0.5f)];
        topHi.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.78f];
        topHi.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [cell.contentView addSubview:topHi];

        UIImageView *av = [[UIImageView alloc] initWithFrame:CGRectMake(10.0f, 8.0f, 40.0f, 40.0f)];
        av.tag = 931;
        av.contentMode = UIViewContentModeScaleToFill;
        [cell.contentView addSubview:av];

        UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        tLbl.tag = 932;
        tLbl.backgroundColor = self.rowBgColor;
        tLbl.font = self.nameFont;
        tLbl.textColor = CM6ThemeTitleColor();
        tLbl.highlightedTextColor = [UIColor whiteColor];
        tLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        tLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        tLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [cell.contentView addSubview:tLbl];

        UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        sLbl.tag = 933;
        sLbl.backgroundColor = self.rowBgColor;
        sLbl.font = self.subFont;
        sLbl.textColor = CM6ThemeSubColor();
        sLbl.highlightedTextColor = [UIColor colorWithWhite:0.95f alpha:1.0f];
        sLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [cell.contentView addSubview:sLbl];

        UIImageView *chev = [[UIImageView alloc] initWithImage:CM6ChevronIconImage()];
        chev.tag = 934;
        [cell.contentView addSubview:chev];
    }

    CM6ArtistEntry *entry = [self entryForIndexPath:indexPath];
    CGFloat w = MAX(280.0f, tableView.bounds.size.width);
    BOOL hasIndexBar = (!self.isSearching && !self.isSearchEditing && self.sectionIndexTitles && self.sectionIndexTitles.count >= 2);
    CGFloat indexReserve = hasIndexBar ? 28.0f : 12.0f;
    CGFloat chevX = w - indexReserve - 10.0f;
    CGFloat textX = 60.0f;
    CGFloat textW = MAX(80.0f, chevX - textX - 8.0f);

    UIImageView *av = (UIImageView *)[cell.contentView viewWithTag:931];
    UILabel *tLbl = (UILabel *)[cell.contentView viewWithTag:932];
    UILabel *sLbl = (UILabel *)[cell.contentView viewWithTag:933];
    UIImageView *chev = (UIImageView *)[cell.contentView viewWithTag:934];

    tLbl.frame = CGRectMake(textX, 9.0f, textW, 21.0f);
    sLbl.frame = CGRectMake(textX, 31.0f, textW, 16.0f);
    chev.frame = CGRectMake(chevX, 21.0f, 8.0f, 13.0f);

    if (entry) {
        tLbl.text = entry.name;
        sLbl.text = entry.subtitle;
        NSString *bindKey = entry.bindKey;
        objc_setAssociatedObject(cell, &kCM6CellBindKey, bindKey, OBJC_ASSOCIATION_COPY_NONATOMIC);

        UIImage *cached = [[CM6MediaCache sharedCache] cachedAvatarForArtistItem:entry.avatarItem];
        if (cached) {
            av.image = cached;
        } else {
            av.image = CM6ArtistPlaceholderImage();
            __weak UITableViewCell *weakCell = cell;
            [[CM6MediaCache sharedCache] loadAvatarForArtistItem:entry.avatarItem coalesce:YES shouldDecode:^BOOL{
                UITableViewCell *sc = weakCell;
                if (!sc) return NO;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                return [bindKey isEqualToString:curKey];
            } completion:^(UIImage *img) {
                UITableViewCell *sc = weakCell;
                if (!sc) return;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                if (![bindKey isEqualToString:curKey]) return;
                UIImageView *curAv = (UIImageView *)[sc.contentView viewWithTag:931];
                if (curAv && img) curAv.image = img;
            }];
        }
    } else {
        tLbl.text = @"";
        sLbl.text = @"";
        av.image = CM6ArtistPlaceholderImage();
    }

    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self.searchBar isFirstResponder]) {
        [self.searchBar resignFirstResponder];
    }
    CM6ArtistEntry *entry = [self entryForIndexPath:indexPath];
    if (!entry) return;
    NSIndexPath *stockIP = [self stockIndexPathForArtistEntry:entry];
    UITableView *stv = self.stockTableView;
    if (stv && stockIP) {
        id del = stv.delegate;
        if (del && [del respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
            @try {
                [del tableView:stv didSelectRowAtIndexPath:stockIP];
            } @catch (NSException *e) {
            }
        }
    }
}

@end

// ============================================================================
// In-Process Classic Sleep Timer Manager (Zero Idle CPU)
// ============================================================================
static NSString *const kCM6SleepTimerChangedNotification = @"CM6SleepTimerChangedNotification";

@interface CM6SleepTimerManager : NSObject
@property (nonatomic, assign) NSInteger remainingSeconds;
@property (nonatomic, assign) BOOL isActive;
@property (nonatomic, strong) NSTimer *timer;
+ (CM6SleepTimerManager *)sharedManager;
- (void)startWithSeconds:(NSInteger)seconds;
- (void)startWithMinutes:(NSInteger)minutes;
- (void)cancel;
- (NSString *)formattedRemaining;
@end

@implementation CM6SleepTimerManager

+ (CM6SleepTimerManager *)sharedManager {
    static CM6SleepTimerManager *mgr = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        mgr = [[CM6SleepTimerManager alloc] init];
    });
    return mgr;
}

- (void)startWithSeconds:(NSInteger)seconds {
    [self cancel];
    if (seconds <= 0) return;
    self.remainingSeconds = seconds;
    self.isActive = YES;
    self.timer = [NSTimer timerWithTimeInterval:1.0
                                         target:self
                                       selector:@selector(onTick)
                                       userInfo:nil
                                        repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
    [[NSNotificationCenter defaultCenter] postNotificationName:kCM6SleepTimerChangedNotification object:self];
}

- (void)startWithMinutes:(NSInteger)minutes {
    [self startWithSeconds:(minutes * 60)];
}

- (void)cancel {
    [self.timer invalidate];
    self.timer = nil;
    self.remainingSeconds = 0;
    self.isActive = NO;
    [[NSNotificationCenter defaultCenter] postNotificationName:kCM6SleepTimerChangedNotification object:self];
}

- (void)onTick {
    if (!self.isActive) {
        [self cancel];
        return;
    }
    self.remainingSeconds--;
    if (self.remainingSeconds <= 0) {
        if (CM6PlayerIsPlaying()) {
            CM6PlayerTogglePlayPause();
        }
        [self cancel];
        return;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:kCM6SleepTimerChangedNotification object:self];
}

- (NSString *)formattedRemaining {
    NSInteger s = MAX(0, self.remainingSeconds);
    NSInteger hrs = s / 3600;
    NSInteger m = (s % 3600) / 60;
    NSInteger sec = s % 60;
    if (hrs > 0) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)hrs, (long)m, (long)sec];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)m, (long)sec];
}

@end

// ============================================================================
// Classic iOS 6 Custom Sleep Timer Wheel Sheet (UIDatePickerModeCountDownTimer)
// ============================================================================
@interface CM6CustomTimerSheetView : UIView
@property (nonatomic, strong) UIView *backdropView;
@property (nonatomic, strong) UIView *sheetView;
@property (nonatomic, strong) UIDatePicker *picker;
@property (nonatomic, copy) void (^onConfirmSeconds)(NSInteger seconds);
+ (void)presentInView:(UIView *)hostView onConfirm:(void (^)(NSInteger seconds))onConfirm;
@end

@implementation CM6CustomTimerSheetView

+ (void)presentInView:(UIView *)hostView onConfirm:(void (^)(NSInteger seconds))onConfirm {
    UIWindow *win = [[UIApplication sharedApplication] keyWindow];
    UIView *targetHost = win ? (UIView *)win : hostView;
    if (!targetHost) return;
    gCM6ModalSheetOpen = YES;
    CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
    if (bar) {
        bar.hidden = YES;
        [bar stopPolling];
    }
    CM6CustomTimerSheetView *v = [[CM6CustomTimerSheetView alloc] initWithFrame:targetHost.bounds];
    v.layer.zPosition = 120.0f;
    v.onConfirmSeconds = onConfirm;
    [targetHost addSubview:v];
    [targetHost bringSubviewToFront:v];
    [v showAnimated];
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        self.backgroundColor = [UIColor clearColor];

        self.backdropView = [[UIView alloc] initWithFrame:self.bounds];
        self.backdropView.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        self.backdropView.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.52f];
        self.backdropView.alpha = 0.0f;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onCancelTapped)];
        [self.backdropView addGestureRecognizer:tap];
        [self addSubview:self.backdropView];

        CGFloat w = MAX(320.0f, frame.size.width);
        CGFloat sheetH = 260.0f;
        self.sheetView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, frame.size.height, w, sheetH)];
        self.sheetView.backgroundColor = [UIColor colorWithRed:0.12f green:0.13f blue:0.15f alpha:1.0f];
        [self addSubview:self.sheetView];

        UIToolbar *tb = [[UIToolbar alloc] initWithFrame:CGRectMake(0.0f, 0.0f, w, 44.0f)];
        tb.barStyle = UIBarStyleBlackOpaque;
        UIBarButtonItem *cancelBtn = [[UIBarButtonItem alloc] initWithTitle:(CM6IsVietnamese() ? @"H\u1ee7y" : @"Cancel")
                                                                      style:UIBarButtonItemStyleBordered
                                                                     target:self
                                                                     action:@selector(onCancelTapped)];
        UIBarButtonItem *flex1 = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
        UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 170.0f, 24.0f)];
        tLbl.backgroundColor = [UIColor clearColor];
        tLbl.textAlignment = NSTextAlignmentCenter;
        tLbl.font = CM6ThemeTitleFont(15.0f);
        tLbl.textColor = [UIColor whiteColor];
        tLbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.7f];
        tLbl.shadowOffset = CGSizeMake(0.0f, -0.5f);
        tLbl.text = CM6IsVietnamese() ? @"Ch\u1ecdn th\u1eddi gian" : @"Custom Timer";
        UIBarButtonItem *titleItem = [[UIBarButtonItem alloc] initWithCustomView:tLbl];
        UIBarButtonItem *flex2 = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
        UIBarButtonItem *startBtn = [[UIBarButtonItem alloc] initWithTitle:(CM6IsVietnamese() ? @"B\u1eaft \u0111\u1ea7u" : @"Start")
                                                                     style:UIBarButtonItemStyleDone
                                                                    target:self
                                                                    action:@selector(onStartTapped)];
        [tb setItems:[NSArray arrayWithObjects:cancelBtn, flex1, titleItem, flex2, startBtn, nil] animated:NO];
        [self.sheetView addSubview:tb];

        self.picker = [[UIDatePicker alloc] initWithFrame:CGRectMake(0.0f, 44.0f, w, 216.0f)];
        self.picker.datePickerMode = UIDatePickerModeCountDownTimer;
        self.picker.minuteInterval = 1;
        self.picker.countDownDuration = 1200.0;
        [self.sheetView addSubview:self.picker];

        __weak UIDatePicker *weakPicker = self.picker;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIDatePicker *sp = weakPicker;
            if (sp) sp.countDownDuration = 1200.0;
        });
    }
    return self;
}

- (void)showAnimated {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat sheetH = 260.0f;
    self.sheetView.frame = CGRectMake(0.0f, h, w, sheetH);
    [UIView animateWithDuration:0.24 animations:^{
        self.backdropView.alpha = 1.0f;
        self.sheetView.frame = CGRectMake(0.0f, h - sheetH, w, sheetH);
    }];
}

- (void)dismissAnimated {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    [UIView animateWithDuration:0.20 animations:^{
        self.backdropView.alpha = 0.0f;
        self.sheetView.frame = CGRectMake(0.0f, h, w, 260.0f);
    } completion:^(BOOL finished) {
        [self removeFromSuperview];
        gCM6ModalSheetOpen = NO;
        CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
        if (bar) [bar refreshState];
    }];
}

- (void)onCancelTapped {
    [self dismissAnimated];
}

- (void)onStartTapped {
    NSTimeInterval dur = self.picker ? self.picker.countDownDuration : 1200.0;
    NSInteger mins = (NSInteger)floor(dur / 60.0 + 0.5);
    if (mins < 1) mins = 1;
    NSInteger secs = mins * 60;
    if (self.onConfirmSeconds) {
        self.onConfirmSeconds(secs);
    }
    [self dismissAnimated];
}

@end

// ============================================================================
// Stock-Faithful Classic iOS 6 More Dashboard ("Them")
// ============================================================================
@interface CM6MoreCategoryItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *badgeText;
@property (nonatomic, assign) NSInteger iconKind;
@property (nonatomic, assign) NSInteger stockRow;
@end

@implementation CM6MoreCategoryItem
@end

@interface CM6MoreTopSong : NSObject
@property (nonatomic, strong) MPMediaItem *item;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *pidKey;
@property (nonatomic, assign) NSUInteger playCount;
@end

@implementation CM6MoreTopSong
@end

@interface CM6MoreActionCell : UITableViewCell
@property (nonatomic, strong) UIImageView *tileView;
@property (nonatomic, strong) UILabel *titleLbl;
@property (nonatomic, strong) UILabel *subLbl;
@property (nonatomic, strong) UILabel *badgeLbl;
@end

@implementation CM6MoreActionCell

- (id)initWithReuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (self) {
        UIColor *bg = CM6ThemeRowBgColor();
        self.backgroundColor = bg;
        self.contentView.backgroundColor = bg;
        self.selectionStyle = UITableViewCellSelectionStyleBlue;
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

        UIView *topHi = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 0.5f)];
        topHi.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        topHi.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self.contentView addSubview:topHi];

        self.tileView = [[UIImageView alloc] initWithFrame:CGRectMake(12.0f, 9.0f, 34.0f, 34.0f)];
        self.tileView.contentMode = UIViewContentModeScaleToFill;
        [self.contentView addSubview:self.tileView];

        self.titleLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.titleLbl.backgroundColor = bg;
        self.titleLbl.font = CM6ThemeTitleFont(15.5f);
        self.titleLbl.textColor = CM6ThemeTitleColor();
        self.titleLbl.highlightedTextColor = [UIColor whiteColor];
        self.titleLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        self.titleLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.titleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:self.titleLbl];

        self.subLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.subLbl.backgroundColor = bg;
        self.subLbl.font = CM6ThemeSubFont(12.0f);
        self.subLbl.textColor = CM6ThemeSubColor();
        self.subLbl.highlightedTextColor = [UIColor colorWithWhite:0.95f alpha:1.0f];
        self.subLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:self.subLbl];

        self.badgeLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.badgeLbl.backgroundColor = CM6ThemeBadgeBgColor();
        self.badgeLbl.textColor = CM6ThemeBadgeTextColor();
        self.badgeLbl.highlightedTextColor = [UIColor whiteColor];
        self.badgeLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.75f];
        self.badgeLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.badgeLbl.font = CM6ThemeTitleFont(11.5f);
        self.badgeLbl.textAlignment = NSTextAlignmentCenter;
        self.badgeLbl.layer.cornerRadius = 10.0f;
        self.badgeLbl.layer.borderWidth = 0.5f;
        self.badgeLbl.layer.borderColor = CM6ThemeBadgeBorderColor().CGColor;
        self.badgeLbl.clipsToBounds = YES;
        self.badgeLbl.hidden = YES;
        [self.contentView addSubview:self.badgeLbl];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat cw = self.contentView.bounds.size.width;
    CGFloat ch = self.contentView.bounds.size.height;
    CGFloat totalW = self.bounds.size.width;
    if (cw < 40.0f || ch < 20.0f) return;

    CGFloat safeRight = cw - 8.0f;
    if (self.accessoryType == UITableViewCellAccessoryDisclosureIndicator && totalW > 100.0f) {
        safeRight = MIN(safeRight, totalW - 34.0f);
    }

    self.tileView.frame = CGRectMake(12.0f, floorf((float)((ch - 34.0f) * 0.5f)), 34.0f, 34.0f);

    CGFloat textRight = safeRight;
    if (!self.badgeLbl.hidden && self.badgeLbl.text.length > 0) {
        CGSize sz = [self.badgeLbl.text sizeWithFont:self.badgeLbl.font];
        CGFloat bw = ceilf((float)sz.width) + 14.0f;
        if (bw < 28.0f) bw = 28.0f;
        if (bw > 64.0f) bw = 64.0f;
        CGFloat bx = floorf((float)(safeRight - bw));
        self.badgeLbl.frame = CGRectMake(bx, floorf((float)((ch - 20.0f) * 0.5f)), bw, 20.0f);
        textRight = bx - 8.0f;
    }

    CGFloat textX = 56.0f;
    CGFloat textW = MAX(80.0f, textRight - textX);
    if (self.subLbl.text.length > 0) {
        self.titleLbl.frame = CGRectMake(textX, 7.0f, textW, 20.0f);
        self.subLbl.frame = CGRectMake(textX, 28.0f, textW, 16.0f);
        self.subLbl.hidden = NO;
    } else {
        self.titleLbl.frame = CGRectMake(textX, floorf((float)((ch - 20.0f) * 0.5f)), textW, 20.0f);
        self.subLbl.hidden = YES;
    }
}

@end

@interface CM6MoreTopSongCell : UITableViewCell
@property (nonatomic, strong) UILabel *rankLbl;
@property (nonatomic, strong) UIImageView *artView;
@property (nonatomic, strong) UILabel *titleLbl;
@property (nonatomic, strong) UILabel *artistLbl;
@property (nonatomic, strong) UILabel *playsBadgeLbl;
@end

@implementation CM6MoreTopSongCell

- (id)initWithReuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier];
    if (self) {
        UIColor *bg = CM6ThemeRowBgColor();
        self.backgroundColor = bg;
        self.contentView.backgroundColor = bg;
        self.selectionStyle = UITableViewCellSelectionStyleBlue;
        self.accessoryType = UITableViewCellAccessoryNone;

        UIView *topHi = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 0.5f)];
        topHi.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        topHi.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self.contentView addSubview:topHi];

        self.rankLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.rankLbl.backgroundColor = bg;
        self.rankLbl.font = CM6ThemeTitleFont(13.0f);
        self.rankLbl.textColor = CM6ThemeSubColor();
        self.rankLbl.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:self.rankLbl];

        self.artView = [[UIImageView alloc] initWithFrame:CGRectZero];
        self.artView.contentMode = UIViewContentModeScaleToFill;
        [self.contentView addSubview:self.artView];

        self.titleLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.titleLbl.backgroundColor = bg;
        self.titleLbl.font = CM6ThemeTitleFont(15.0f);
        self.titleLbl.textColor = CM6ThemeTitleColor();
        self.titleLbl.highlightedTextColor = [UIColor whiteColor];
        self.titleLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        self.titleLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.titleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:self.titleLbl];

        self.artistLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.artistLbl.backgroundColor = bg;
        self.artistLbl.font = CM6ThemeSubFont(12.0f);
        self.artistLbl.textColor = CM6ThemeSubColor();
        self.artistLbl.highlightedTextColor = [UIColor colorWithWhite:0.95f alpha:1.0f];
        self.artistLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:self.artistLbl];

        self.playsBadgeLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.playsBadgeLbl.backgroundColor = CM6ThemeBadgeBgColor();
        self.playsBadgeLbl.textColor = CM6ThemeBadgeTextColor();
        self.playsBadgeLbl.highlightedTextColor = [UIColor whiteColor];
        self.playsBadgeLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.75f];
        self.playsBadgeLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        self.playsBadgeLbl.font = CM6ThemeTitleFont(11.0f);
        self.playsBadgeLbl.textAlignment = NSTextAlignmentCenter;
        self.playsBadgeLbl.layer.cornerRadius = 9.0f;
        self.playsBadgeLbl.layer.borderWidth = 0.5f;
        self.playsBadgeLbl.layer.borderColor = CM6ThemeBadgeBorderColor().CGColor;
        self.playsBadgeLbl.clipsToBounds = YES;
        self.playsBadgeLbl.hidden = YES;
        [self.contentView addSubview:self.playsBadgeLbl];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat cw = self.contentView.bounds.size.width;
    CGFloat ch = self.contentView.bounds.size.height;
    if (cw < 60.0f || ch < 20.0f) return;

    self.rankLbl.frame = CGRectMake(6.0f, floorf((float)((ch - 20.0f) * 0.5f)), 20.0f, 20.0f);
    self.artView.frame = CGRectMake(30.0f, floorf((float)((ch - 36.0f) * 0.5f)), 36.0f, 36.0f);

    CGFloat rightEdge = cw - 12.0f;
    if (!self.playsBadgeLbl.hidden && self.playsBadgeLbl.text.length > 0) {
        CGSize sz = [self.playsBadgeLbl.text sizeWithFont:self.playsBadgeLbl.font];
        CGFloat bw = ceilf((float)sz.width) + 12.0f;
        if (bw < 26.0f) bw = 26.0f;
        if (bw > 66.0f) bw = 66.0f;
        CGFloat bx = floorf((float)(rightEdge - bw));
        self.playsBadgeLbl.frame = CGRectMake(bx, floorf((float)((ch - 18.0f) * 0.5f)), bw, 18.0f);
        rightEdge = bx - 8.0f;
    }

    CGFloat textX = 76.0f;
    CGFloat textW = MAX(80.0f, rightEdge - textX);
    self.titleLbl.frame = CGRectMake(textX, 7.0f, textW, 19.0f);
    self.artistLbl.frame = CGRectMake(textX, 27.0f, textW, 16.0f);
}

@end

@interface CM6MoreOverlayView : UIView <UITableViewDataSource, UITableViewDelegate, UIActionSheetDelegate>
@property (nonatomic, weak) UITableView *stockTableView;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *statsHeaderView;
@property (nonatomic, strong) CAGradientLayer *statsCardGradient;
@property (nonatomic, strong) UIView *statsCardBox;
@property (nonatomic, strong) NSArray *statValueLabels;
@property (nonatomic, strong) NSArray *statTitleLabels;
@property (nonatomic, strong) NSArray *categories;
@property (nonatomic, strong) NSArray *topSongs;
@property (nonatomic, assign) BOOL isLoadingData;
@property (nonatomic, assign) BOOL isRefreshingTopSongs;
@property (nonatomic, assign) BOOL playCountDirty;
@property (nonatomic, assign) CFTimeInterval lastTopRefreshTime;
- (void)reloadDashboardIfNeeded:(BOOL)force;
- (void)refreshTopSongsLightweight;
@end

@implementation CM6MoreOverlayView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        UIColor *bg = CM6ThemeRowBgColor();
        self.backgroundColor = bg;
        self.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        self.clipsToBounds = YES;

        CGFloat initW = MAX(320.0f, frame.size.width);
        CGFloat initH = MAX(100.0f, frame.size.height);

        self.tableView = [[UITableView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, initH) style:UITableViewStylePlain];
        self.tableView.backgroundColor = bg;
        self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
        self.tableView.separatorColor = CM6ThemeSepColor();
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        [self addSubview:self.tableView];

        // Classic brushed silver Library Overview stats card at top
        UIView *hdr = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, 82.0f)];
        hdr.backgroundColor = bg;

        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(10.0f, 10.0f, initW - 20.0f, 62.0f)];
        card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        card.layer.cornerRadius = 7.0f;
        card.layer.borderWidth = 0.75f;
        card.layer.borderColor = [UIColor colorWithWhite:0.70f alpha:1.0f].CGColor;
        card.clipsToBounds = YES;

        CAGradientLayer *cg = [CAGradientLayer layer];
        cg.frame = card.bounds;
        cg.colors = [NSArray arrayWithObjects:
            (id)[UIColor colorWithRed:0.975f green:0.980f blue:0.988f alpha:1.0f].CGColor,
            (id)[UIColor colorWithRed:0.895f green:0.905f blue:0.920f alpha:1.0f].CGColor,
            nil];
        [card.layer insertSublayer:cg atIndex:0];
        self.statsCardGradient = cg;
        self.statsCardBox = card;

        NSArray *colTitles = CM6IsVietnamese()
            ? [NSArray arrayWithObjects:@"B\u00e0i h\u00e1t", @"Album", @"Ngh\u1ec7 s\u0129", @"DS ph\u00e1t", nil]
            : [NSArray arrayWithObjects:@"Songs", @"Albums", @"Artists", @"Playlists", nil];
        NSMutableArray *valLbls = [NSMutableArray arrayWithCapacity:4];
        NSMutableArray *titLbls = [NSMutableArray arrayWithCapacity:4];

        CGFloat colW = floorf((float)((initW - 20.0f) / 4.0f));
        for (NSInteger i = 0; i < 4; i++) {
            CGFloat cx = i * colW;
            if (i > 0) {
                UIView *div = [[UIView alloc] initWithFrame:CGRectMake(cx, 11.0f, 0.5f, 40.0f)];
                div.tag = 960 + i;
                div.backgroundColor = [UIColor colorWithWhite:0.74f alpha:0.9f];
                [card addSubview:div];
            }
            UILabel *vLbl = [[UILabel alloc] initWithFrame:CGRectMake(cx + 2.0f, 10.0f, colW - 4.0f, 24.0f)];
            vLbl.backgroundColor = [UIColor clearColor];
            vLbl.textAlignment = NSTextAlignmentCenter;
            vLbl.font = CM6ThemeTitleFont(17.0f);
            vLbl.textColor = CM6ThemeTitleColor();
            vLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.85f];
            vLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
            vLbl.text = @"-";
            [card addSubview:vLbl];
            [valLbls addObject:vLbl];

            UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(cx + 2.0f, 35.0f, colW - 4.0f, 16.0f)];
            tLbl.backgroundColor = [UIColor clearColor];
            tLbl.textAlignment = NSTextAlignmentCenter;
            tLbl.font = CM6ThemeSubFont(11.0f);
            tLbl.textColor = CM6ThemeSubColor();
            tLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
            tLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
            tLbl.text = [colTitles objectAtIndex:(NSUInteger)i];
            [card addSubview:tLbl];
            [titLbls addObject:tLbl];
        }
        self.statValueLabels = valLbls;
        self.statTitleLabels = titLbls;

        [hdr addSubview:card];
        self.statsHeaderView = hdr;
        self.tableView.tableHeaderView = hdr;

        UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, initW, 44.0f)];
        footer.backgroundColor = bg;
        UILabel *fLbl = [[UILabel alloc] initWithFrame:CGRectMake(12.0f, 0.0f, initW - 24.0f, 44.0f)];
        fLbl.autoresizingMask = (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight);
        fLbl.backgroundColor = bg;
        fLbl.textAlignment = NSTextAlignmentCenter;
        fLbl.font = CM6ThemeSubFont(12.0f);
        fLbl.textColor = CM6ThemeSubColor();
        fLbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.80f];
        fLbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        fLbl.text = @"ClassicMusic6 \u2022 Designed by Nghia";
        [footer addSubview:fLbl];
        self.tableView.tableFooterView = footer;

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onSleepTimerChanged:) name:kCM6SleepTimerChangedNotification object:nil];
        [nc addObserver:self selector:@selector(onTrackDidChangeForPlays:) name:@"MPAVControllerItemChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onLibraryChanged:) name:MPMediaLibraryDidChangeNotification object:nil];
    }
    return self;
}

- (void)onTrackDidChangeForPlays:(NSNotification *)note {
    self.playCountDirty = YES;
    if (!self.hidden && self.window != nil) {
        __weak CM6MoreOverlayView *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CM6MoreOverlayView *ss = weakSelf;
            if (ss && !ss.hidden && ss.window != nil) {
                [ss refreshTopSongsLightweight];
            }
        });
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.tableView.frame = CGRectMake(0.0f, 0.0f, w, h);
    if (self.statsCardBox) {
        self.statsCardBox.frame = CGRectMake(10.0f, 10.0f, MAX(200.0f, w - 20.0f), 62.0f);
        self.statsCardGradient.frame = self.statsCardBox.bounds;
        CGFloat colW = floorf((float)(self.statsCardBox.bounds.size.width / 4.0f));
        for (NSInteger i = 0; i < 4; i++) {
            CGFloat cx = i * colW;
            UIView *div = [self.statsCardBox viewWithTag:(960 + i)];
            if (div) div.frame = CGRectMake(cx, 11.0f, 0.5f, 40.0f);
            if (i < (NSInteger)self.statValueLabels.count) {
                UILabel *vLbl = [self.statValueLabels objectAtIndex:(NSUInteger)i];
                vLbl.frame = CGRectMake(cx + 2.0f, 10.0f, colW - 4.0f, 24.0f);
            }
            if (i < (NSInteger)self.statTitleLabels.count) {
                UILabel *tLbl = [self.statTitleLabels objectAtIndex:(NSUInteger)i];
                tLbl.frame = CGRectMake(cx + 2.0f, 35.0f, colW - 4.0f, 16.0f);
            }
        }
    }
}

- (void)onLibraryChanged:(NSNotification *)note {
    [self reloadDashboardIfNeeded:YES];
}

- (void)onSleepTimerChanged:(NSNotification *)note {
    NSIndexPath *ip = [NSIndexPath indexPathForRow:1 inSection:1];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
    if ([cell isKindOfClass:[CM6MoreActionCell class]]) {
        [self configureSleepTimerCell:(CM6MoreActionCell *)cell];
    }
}

- (NSArray *)readStockMoreTitles {
    NSMutableArray *titles = [NSMutableArray array];
    UITableView *stv = self.stockTableView;
    if (stv && stv.dataSource && [stv numberOfSections] > 0) {
        NSInteger rows = [stv numberOfRowsInSection:0];
        for (NSInteger r = 0; r < rows && r < 12; r++) {
            NSString *t = nil;
            @try {
                UITableViewCell *c = [stv cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                if (!c && [stv.dataSource respondsToSelector:@selector(tableView:cellForRowAtIndexPath:)]) {
                    c = [stv.dataSource tableView:stv cellForRowAtIndexPath:[NSIndexPath indexPathForRow:r inSection:0]];
                }
                if (c && c.textLabel.text.length > 0) {
                    t = c.textLabel.text;
                }
            } @catch (NSException *e) {
            }
            if (t.length > 0) [titles addObject:t];
        }
    }
    if (titles.count == 0) {
        if (CM6IsVietnamese()) {
            [titles addObject:@"Lo\u1ea1i"];
            [titles addObject:@"Nh\u00e0 so\u1ea1n nh\u1ea1c"];
            [titles addObject:@"Tuy\u1ec3n t\u1eadp"];
        } else {
            [titles addObject:@"Genres"];
            [titles addObject:@"Composers"];
            [titles addObject:@"Compilations"];
        }
    }
    return titles;
}

+ (NSArray *)extractTopFiveFromSongs:(NSArray *)songs {
    if (!songs || songs.count == 0) return [NSArray array];
    NSMutableArray *candidates = [NSMutableArray arrayWithCapacity:6];
    for (MPMediaItem *it in songs) {
        id pcObj = [it valueForProperty:MPMediaItemPropertyPlayCount];
        NSUInteger pc = [pcObj isKindOfClass:[NSNumber class]] ? [(NSNumber *)pcObj unsignedIntegerValue] : 0;
        if (pc == 0 && candidates.count >= 5) continue;

        NSUInteger insertIdx = candidates.count;
        for (NSUInteger j = 0; j < candidates.count; j++) {
            CM6MoreTopSong *ex = [candidates objectAtIndex:j];
            if (pc > ex.playCount) {
                insertIdx = j;
                break;
            }
        }
        if (insertIdx < 5) {
            CM6MoreTopSong *ts = [[CM6MoreTopSong alloc] init];
            ts.item = it;
            id tObj = [it valueForProperty:MPMediaItemPropertyTitle];
            id aObj = [it valueForProperty:MPMediaItemPropertyArtist];
            id pObj = [it valueForProperty:MPMediaItemPropertyPersistentID];
            ts.title = ([tObj isKindOfClass:[NSString class]] && [(NSString *)tObj length] > 0) ? (NSString *)tObj : @"Unknown";
            ts.artist = ([aObj isKindOfClass:[NSString class]] && [(NSString *)aObj length] > 0) ? (NSString *)aObj : @"";
            ts.pidKey = pObj ? [NSString stringWithFormat:@"%@", pObj] : [NSString stringWithFormat:@"%p", it];
            ts.playCount = pc;
            [candidates insertObject:ts atIndex:insertIdx];
            if (candidates.count > 5) [candidates removeLastObject];
        }
    }
    return candidates;
}

+ (BOOL)topSongsArray:(NSArray *)a equalsTopSongsArray:(NSArray *)b {
    if (a.count != b.count) return NO;
    for (NSUInteger i = 0; i < a.count; i++) {
        CM6MoreTopSong *x = [a objectAtIndex:i];
        CM6MoreTopSong *y = [b objectAtIndex:i];
        if (x.playCount != y.playCount) return NO;
        if (x.pidKey != y.pidKey && ![x.pidKey isEqualToString:y.pidKey]) return NO;
    }
    return YES;
}

- (void)refreshTopSongsLightweight {
    if (self.isLoadingData || self.isRefreshingTopSongs) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (!self.playCountDirty && self.topSongs && (now - self.lastTopRefreshTime) < 2.0) {
        return;
    }
    self.isRefreshingTopSongs = YES;
    self.playCountDirty = NO;
    self.lastTopRefreshTime = now;

    __weak CM6MoreOverlayView *weakSelf = self;
    dispatch_async([CM6MediaCache sharedCache].mediaQueue, ^{
        @autoreleasepool {
            NSArray *freshTop = nil;
            @try {
                NSArray *songs = [[MPMediaQuery songsQuery] items];
                freshTop = [CM6MoreOverlayView extractTopFiveFromSongs:songs];
            } @catch (NSException *e) {
            }
            if (!freshTop) freshTop = [NSArray array];
            dispatch_async(dispatch_get_main_queue(), ^{
                CM6MoreOverlayView *ss = weakSelf;
                if (!ss) return;
                ss.isRefreshingTopSongs = NO;
                BOOL hadTop = (ss.topSongs && ss.topSongs.count > 0);
                BOOL hasTop = (freshTop.count > 0);
                if (![CM6MoreOverlayView topSongsArray:ss.topSongs equalsTopSongsArray:freshTop]) {
                    ss.topSongs = freshTop;
                    if (hadTop && hasTop && [ss.tableView numberOfSections] >= 3) {
                        [ss.tableView reloadSections:[NSIndexSet indexSetWithIndex:2] withRowAnimation:UITableViewRowAnimationNone];
                    } else {
                        [ss.tableView reloadData];
                    }
                }
            });
        }
    });
}

- (void)reloadDashboardIfNeeded:(BOOL)force {
    if (self.isLoadingData) return;
    if (!force && self.categories && self.categories.count > 0) return;
    self.isLoadingData = YES;

    NSArray *stockTitles = [self readStockMoreTitles];
    __weak CM6MoreOverlayView *weakSelf = self;

    dispatch_async([CM6MediaCache sharedCache].mediaQueue, ^{
        @autoreleasepool {
            NSUInteger songCount = 0;
            NSUInteger albumCount = 0;
            NSUInteger artistCount = 0;
            NSUInteger playlistCount = 0;
            NSUInteger genreCount = 0;
            NSUInteger composerCount = 0;
            NSUInteger compilationCount = 0;
            NSArray *topFive = [NSArray array];

            @try {
                // Single-pass library scan over songsQuery (~10x faster & cooler on iPhone 4S than 7 SQLite queries!)
                NSArray *songs = [[MPMediaQuery songsQuery] items];
                songCount = songs ? songs.count : 0;
                playlistCount = [[[MPMediaQuery playlistsQuery] collections] count];

                if (songCount > 0) {
                    NSMutableSet *albumIDs = [NSMutableSet set];
                    NSMutableSet *artistIDs = [NSMutableSet set];
                    NSMutableSet *genreIDs = [NSMutableSet set];
                    NSMutableSet *composers = [NSMutableSet set];
                    NSMutableSet *compAlbums = [NSMutableSet set];
                    NSMutableArray *candidates = [NSMutableArray arrayWithCapacity:6];

                    for (MPMediaItem *it in songs) {
                        id albID = [it valueForProperty:MPMediaItemPropertyAlbumPersistentID];
                        if (albID) [albumIDs addObject:albID];
                        id artID = [it valueForProperty:MPMediaItemPropertyArtistPersistentID];
                        if (artID) [artistIDs addObject:artID];
                        id genID = [it valueForProperty:MPMediaItemPropertyGenrePersistentID];
                        if (genID) [genreIDs addObject:genID];
                        id compObj = [it valueForProperty:MPMediaItemPropertyComposer];
                        if ([compObj isKindOfClass:[NSString class]] && [(NSString *)compObj length] > 0) {
                            [composers addObject:compObj];
                        }
                        id isComp = [it valueForProperty:MPMediaItemPropertyIsCompilation];
                        if ([isComp isKindOfClass:[NSNumber class]] && [(NSNumber *)isComp boolValue] && albID) {
                            [compAlbums addObject:albID];
                        }

                        id pcObj = [it valueForProperty:MPMediaItemPropertyPlayCount];
                        NSUInteger pc = [pcObj isKindOfClass:[NSNumber class]] ? [(NSNumber *)pcObj unsignedIntegerValue] : 0;
                        if (pc == 0 && candidates.count >= 5) continue;

                        NSUInteger insertIdx = candidates.count;
                        for (NSUInteger j = 0; j < candidates.count; j++) {
                            CM6MoreTopSong *ex = [candidates objectAtIndex:j];
                            if (pc > ex.playCount) {
                                insertIdx = j;
                                break;
                            }
                        }
                        if (insertIdx < 5) {
                            CM6MoreTopSong *ts = [[CM6MoreTopSong alloc] init];
                            ts.item = it;
                            id tObj = [it valueForProperty:MPMediaItemPropertyTitle];
                            id aObj = [it valueForProperty:MPMediaItemPropertyArtist];
                            id pObj = [it valueForProperty:MPMediaItemPropertyPersistentID];
                            ts.title = ([tObj isKindOfClass:[NSString class]] && [(NSString *)tObj length] > 0) ? (NSString *)tObj : @"Unknown";
                            ts.artist = ([aObj isKindOfClass:[NSString class]] && [(NSString *)aObj length] > 0) ? (NSString *)aObj : @"";
                            ts.pidKey = pObj ? [NSString stringWithFormat:@"%@", pObj] : [NSString stringWithFormat:@"%p", it];
                            ts.playCount = pc;
                            [candidates insertObject:ts atIndex:insertIdx];
                            if (candidates.count > 5) [candidates removeLastObject];
                        }
                    }

                    albumCount = albumIDs.count;
                    artistCount = artistIDs.count;
                    genreCount = genreIDs.count;
                    composerCount = composers.count;
                    compilationCount = compAlbums.count;
                    topFive = candidates;
                }
            } @catch (NSException *e) {
            }

            NSMutableArray *cats = [NSMutableArray arrayWithCapacity:stockTitles.count];
            for (NSUInteger i = 0; i < stockTitles.count; i++) {
                NSString *t = [stockTitles objectAtIndex:i];
                CM6MoreCategoryItem *ci = [[CM6MoreCategoryItem alloc] init];
                ci.title = t;
                ci.stockRow = (NSInteger)i;
                NSString *low = [t lowercaseString];
                if ([low rangeOfString:@"lo\u1ea1i"].location != NSNotFound || [low rangeOfString:@"genre"].location != NSNotFound) {
                    ci.iconKind = 0;
                    ci.badgeText = [NSString stringWithFormat:@"%lu", (unsigned long)genreCount];
                    ci.subtitle = CM6IsVietnamese()
                        ? [NSString stringWithFormat:@"%lu th\u1ec3 lo\u1ea1i nh\u1ea1c", (unsigned long)genreCount]
                        : [NSString stringWithFormat:@"%lu genres", (unsigned long)genreCount];
                } else if ([low rangeOfString:@"so\u1ea1n"].location != NSNotFound || [low rangeOfString:@"composer"].location != NSNotFound) {
                    ci.iconKind = 1;
                    ci.badgeText = [NSString stringWithFormat:@"%lu", (unsigned long)composerCount];
                    ci.subtitle = CM6IsVietnamese()
                        ? [NSString stringWithFormat:@"%lu nh\u00e0 so\u1ea1n nh\u1ea1c", (unsigned long)composerCount]
                        : [NSString stringWithFormat:@"%lu composers", (unsigned long)composerCount];
                } else if ([low rangeOfString:@"tuy\u1ec3n"].location != NSNotFound || [low rangeOfString:@"compil"].location != NSNotFound) {
                    ci.iconKind = 2;
                    ci.badgeText = [NSString stringWithFormat:@"%lu", (unsigned long)compilationCount];
                    ci.subtitle = CM6IsVietnamese()
                        ? [NSString stringWithFormat:@"%lu album tuy\u1ec3n t\u1eadp", (unsigned long)compilationCount]
                        : [NSString stringWithFormat:@"%lu compilations", (unsigned long)compilationCount];
                } else if ([low rangeOfString:@"album"].location != NSNotFound) {
                    ci.iconKind = 2;
                    ci.badgeText = [NSString stringWithFormat:@"%lu", (unsigned long)albumCount];
                    ci.subtitle = [NSString stringWithFormat:@"%lu album", (unsigned long)albumCount];
                } else if ([low rangeOfString:@"ngh\u1ec7 s\u0129"].location != NSNotFound || [low rangeOfString:@"ngh\u1ec7 s\u1ef9"].location != NSNotFound || [low rangeOfString:@"artist"].location != NSNotFound) {
                    ci.iconKind = 5;
                    ci.badgeText = [NSString stringWithFormat:@"%lu", (unsigned long)artistCount];
                    ci.subtitle = @"";
                } else {
                    ci.iconKind = 5;
                    ci.badgeText = @"";
                    ci.subtitle = @"";
                }
                [cats addObject:ci];
            }

            NSArray *statVals = [NSArray arrayWithObjects:
                [NSString stringWithFormat:@"%lu", (unsigned long)songCount],
                [NSString stringWithFormat:@"%lu", (unsigned long)albumCount],
                [NSString stringWithFormat:@"%lu", (unsigned long)artistCount],
                [NSString stringWithFormat:@"%lu", (unsigned long)playlistCount],
                nil];

            dispatch_async(dispatch_get_main_queue(), ^{
                CM6MoreOverlayView *ss = weakSelf;
                if (!ss) return;
                for (NSUInteger i = 0; i < 4 && i < ss.statValueLabels.count; i++) {
                    UILabel *vLbl = [ss.statValueLabels objectAtIndex:i];
                    vLbl.text = [statVals objectAtIndex:i];
                }
                ss.categories = cats;
                ss.topSongs = topFive;
                ss.lastTopRefreshTime = CACurrentMediaTime();
                ss.playCountDirty = NO;
                ss.isLoadingData = NO;
                [ss.tableView reloadData];
            });
        }
    });
}

- (void)configureSleepTimerCell:(CM6MoreActionCell *)cell {
    CM6SleepTimerManager *mgr = [CM6SleepTimerManager sharedManager];
    cell.tileView.image = CM6MoreTileIcon(4);
    cell.titleLbl.text = CM6IsVietnamese() ? @"H\u1eb9n gi\u1edd t\u1eaft nh\u1ea1c" : @"Sleep Timer";
    if (mgr.isActive) {
        NSString *rem = [mgr formattedRemaining];
        cell.subLbl.text = CM6IsVietnamese()
            ? [NSString stringWithFormat:@"T\u1ef1 \u0111\u1ed9ng d\u1eebng sau %@", rem]
            : [NSString stringWithFormat:@"Stops playback in %@", rem];
        cell.subLbl.textColor = CM6ThemeActiveBlueColor();
        cell.badgeLbl.text = rem;
        cell.badgeLbl.textColor = CM6ThemeActiveBlueColor();
        cell.badgeLbl.hidden = NO;
    } else {
        cell.subLbl.text = CM6IsVietnamese() ? @"T\u1eaft" : @"Off";
        cell.subLbl.textColor = CM6ThemeSubColor();
        cell.badgeLbl.text = @"";
        cell.badgeLbl.textColor = CM6ThemeBadgeTextColor();
        cell.badgeLbl.hidden = YES;
    }
    [cell setNeedsLayout];
}

- (void)switchToSongsTabIfPossible {
    UITabBarController *tbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
    if (!tbc || !tbc.viewControllers) return;
    NSArray *vcs = tbc.viewControllers;
    for (NSUInteger i = 0; i < vcs.count; i++) {
        UIViewController *vc = [vcs objectAtIndex:i];
        NSString *t = vc.tabBarItem.title;
        if (t.length == 0) t = vc.title;
        if (t.length > 0 &&
            ([t caseInsensitiveCompare:@"B\u00e0i h\u00e1t"] == NSOrderedSame ||
             [t caseInsensitiveCompare:@"Songs"] == NSOrderedSame)) {
            [tbc setSelectedIndex:i];
            return;
        }
    }
}

- (void)handleShuffleAllAction {
    CM6SongsOverlayView *songsOv = gCM6RootSongsOverlay;
    if (songsOv && songsOv.stockTableView) {
        [songsOv triggerShuffleAll];
        return;
    }
    if (CM6CurrentAVItem() != nil) {
        CM6PlayerSetShuffleType(1);
        if (!CM6PlayerIsPlaying()) CM6PlayerTogglePlayPause();
        CM6PlayerSkipBy(1);
        UITabBarController *tbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
        if (tbc) CM6TriggerNowPlayingInTabController(tbc);
        return;
    }
    gCM6PendingShuffleAll = YES;
    [self switchToSongsTabIfPossible];
}

- (void)handlePlayTopSong:(CM6MoreTopSong *)song {
    if (!song || song.pidKey.length == 0) return;
    CM6SongsOverlayView *songsOv = gCM6RootSongsOverlay;
    if (songsOv && [songsOv playSongByPIDKey:song.pidKey]) {
        return;
    }
    gCM6PendingPlayPIDKey = [song.pidKey copy];
    [self switchToSongsTabIfPossible];
}

- (void)presentSleepTimerSheet {
    BOOL active = [CM6SleepTimerManager sharedManager].isActive;
    NSString *title = CM6IsVietnamese() ? @"H\u1eb9n gi\u1edd t\u1eaft nh\u1ea1c" : @"Sleep Timer";
    NSString *cancel = CM6IsVietnamese() ? @"H\u1ee7y" : @"Cancel";
    NSString *stopTitle = active ? (CM6IsVietnamese() ? @"T\u1eaft h\u1eb9n gi\u1edd" : @"Turn Off Timer") : nil;
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:title
                                                       delegate:self
                                              cancelButtonTitle:nil
                                         destructiveButtonTitle:stopTitle
                                              otherButtonTitles:
                                                  (CM6IsVietnamese() ? @"15 ph\u00fat" : @"15 minutes"),
                                                  (CM6IsVietnamese() ? @"30 ph\u00fat" : @"30 minutes"),
                                                  (CM6IsVietnamese() ? @"45 ph\u00fat" : @"45 minutes"),
                                                  (CM6IsVietnamese() ? @"60 ph\u00fat" : @"60 minutes"),
                                                  (CM6IsVietnamese() ? @"T\u00f9y ch\u1ec9nh th\u1eddi gian..." : @"Custom Time..."),
                                                  nil];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:cancel];
    UITabBarController *tbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
    if (tbc && tbc.tabBar) {
        [sheet showFromTabBar:tbc.tabBar];
    } else {
        [sheet showInView:self];
    }
}

#pragma mark - UIActionSheetDelegate

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        [[CM6SleepTimerManager sharedManager] cancel];
        return;
    }
    NSInteger offset = (actionSheet.destructiveButtonIndex >= 0) ? 1 : 0;
    NSInteger choice = buttonIndex - offset;
    if (choice == 4) {
        UIView *host = self.window ? (UIView *)self.window : self;
        UITabBarController *tbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
        if (tbc && tbc.view) host = tbc.view;
        [CM6CustomTimerSheetView presentInView:host onConfirm:^(NSInteger seconds) {
            [[CM6SleepTimerManager sharedManager] startWithSeconds:seconds];
        }];
        return;
    }
    NSInteger mins = 0;
    if (choice == 0) mins = 15;
    else if (choice == 1) mins = 30;
    else if (choice == 2) mins = 45;
    else if (choice == 3) mins = 60;
    if (mins > 0) {
        [[CM6SleepTimerManager sharedManager] startWithMinutes:mins];
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (self.topSongs && self.topSongs.count > 0) ? 3 : 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return self.categories ? (NSInteger)self.categories.count : 0;
    if (section == 1) return 2;
    return self.topSongs ? (NSInteger)self.topSongs.count : 0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 22.0f;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    NSString *title = @"";
    if (section == 0) {
        title = CM6IsVietnamese() ? @"Danh m\u1ee5c" : @"Categories";
    } else if (section == 1) {
        title = CM6IsVietnamese() ? @"Ti\u1ec7n \u00edch ph\u00e1t nh\u1ea1c" : @"Playback Utilities";
    } else {
        title = CM6IsVietnamese() ? @"Nghe nhi\u1ec1u nh\u1ea5t" : @"Most Played";
    }
    return CM6BuildClassicSectionHeader(tableView.bounds.size.width, title);
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 52.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 || indexPath.section == 1) {
        static NSString *const kMoreActReuse = @"CM6MoreItemCell";
        CM6MoreActionCell *cell = (CM6MoreActionCell *)[tableView dequeueReusableCellWithIdentifier:kMoreActReuse];
        if (!cell) {
            cell = [[CM6MoreActionCell alloc] initWithReuseIdentifier:kMoreActReuse];
        }
        cell.subLbl.textColor = CM6ThemeSubColor();
        cell.badgeLbl.textColor = CM6ThemeBadgeTextColor();

        if (indexPath.section == 0) {
            CM6MoreCategoryItem *ci = (self.categories && indexPath.row < (NSInteger)self.categories.count)
                ? [self.categories objectAtIndex:(NSUInteger)indexPath.row]
                : nil;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.tileView.image = CM6MoreTileIcon(ci ? ci.iconKind : 5);
            cell.titleLbl.text = ci ? ci.title : @"";
            cell.subLbl.text = ci ? ci.subtitle : @"";
            if (ci && ci.badgeText.length > 0) {
                cell.badgeLbl.text = ci.badgeText;
                cell.badgeLbl.hidden = NO;
            } else {
                cell.badgeLbl.text = @"";
                cell.badgeLbl.hidden = YES;
            }
            [cell setNeedsLayout];
        } else if (indexPath.row == 0) {
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.tileView.image = CM6MoreTileIcon(3);
            cell.titleLbl.text = CM6IsVietnamese() ? @"Ph\u00e1t ng\u1eabu nhi\u00ean t\u1ea5t c\u1ea3" : @"Shuffle All Songs";
            cell.subLbl.text = CM6IsVietnamese() ? @"Tr\u1ed9n to\u00e0n b\u1ed9 th\u01b0 vi\u1ec7n nh\u1ea1c" : @"Play entire library in random order";
            cell.badgeLbl.text = @"";
            cell.badgeLbl.hidden = YES;
            [cell setNeedsLayout];
        } else {
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            [self configureSleepTimerCell:cell];
        }
        return cell;
    }

    static NSString *const kTopReuse = @"CM6MoreTopSongCell";
    CM6MoreTopSongCell *cell = (CM6MoreTopSongCell *)[tableView dequeueReusableCellWithIdentifier:kTopReuse];
    if (!cell) {
        cell = [[CM6MoreTopSongCell alloc] initWithReuseIdentifier:kTopReuse];
    }

    CM6MoreTopSong *ts = (self.topSongs && indexPath.row < (NSInteger)self.topSongs.count)
        ? [self.topSongs objectAtIndex:(NSUInteger)indexPath.row]
        : nil;
    cell.rankLbl.text = [NSString stringWithFormat:@"%ld", (long)(indexPath.row + 1)];
    if (ts) {
        cell.titleLbl.text = ts.title;
        cell.artistLbl.text = ts.artist;
        if (ts.playCount > 0) {
            cell.playsBadgeLbl.text = CM6IsVietnamese()
                ? [NSString stringWithFormat:@"%lu l\u01b0\u1ee3t", (unsigned long)ts.playCount]
                : [NSString stringWithFormat:@"%lu plays", (unsigned long)ts.playCount];
            cell.playsBadgeLbl.hidden = NO;
        } else {
            cell.playsBadgeLbl.text = @"";
            cell.playsBadgeLbl.hidden = YES;
        }
        [cell setNeedsLayout];

        NSString *bindKey = [NSString stringWithFormat:@"top_%@", ts.pidKey];
        objc_setAssociatedObject(cell, &kCM6CellBindKey, bindKey, OBJC_ASSOCIATION_COPY_NONATOMIC);
        UIImage *cached = [[CM6MediaCache sharedCache] cachedArtForSong:ts.item];
        if (cached) {
            cell.artView.image = cached;
        } else {
            cell.artView.image = CM6SongPlaceholderImage();
            __weak CM6MoreTopSongCell *weakCell = cell;
            [[CM6MediaCache sharedCache] loadArtForSong:ts.item coalesce:YES shouldDecode:^BOOL{
                CM6MoreTopSongCell *sc = weakCell;
                if (!sc) return NO;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                return [bindKey isEqualToString:curKey];
            } completion:^(UIImage *img) {
                CM6MoreTopSongCell *sc = weakCell;
                if (!sc) return;
                NSString *curKey = objc_getAssociatedObject(sc, &kCM6CellBindKey);
                if (![bindKey isEqualToString:curKey]) return;
                if (img) sc.artView.image = img;
            }];
        }
    } else {
        cell.titleLbl.text = @"";
        cell.artistLbl.text = @"";
        cell.artView.image = CM6SongPlaceholderImage();
        cell.playsBadgeLbl.hidden = YES;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (!self.categories || indexPath.row >= (NSInteger)self.categories.count) return;
        CM6MoreCategoryItem *ci = [self.categories objectAtIndex:(NSUInteger)indexPath.row];
        UITableView *stv = self.stockTableView;
        if (stv && stv.delegate && [stv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
            NSIndexPath *stockIP = [NSIndexPath indexPathForRow:ci.stockRow inSection:0];
            @try {
                [stv.delegate tableView:stv didSelectRowAtIndexPath:stockIP];
            } @catch (NSException *e) {
            }
        }
        return;
    }
    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            [self handleShuffleAllAction];
        } else {
            [self presentSleepTimerSheet];
        }
        return;
    }
    if (indexPath.section == 2 && self.topSongs && indexPath.row < (NSInteger)self.topSongs.count) {
        CM6MoreTopSong *ts = [self.topSongs objectAtIndex:(NSUInteger)indexPath.row];
        [self handlePlayTopSong:ts];
    }
}

@end

// ============================================================================
// Now Playing Back / Flip Info Overlay (Classic Dark-Graphite iOS 6 Card)
// Replaces the sparse stock IUNowPlayingPortraitBackViewController middle pane
// with rich song details, 5-star rating, sleep timer shortcut & related tracks.
// ============================================================================
static UIImage *CM6DarkSectionHeaderBgImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGFloat h = 22.0f;
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(1.0f, h), YES, 0.0f);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[8] = {
            0.19f, 0.21f, 0.24f, 1.0f,
            0.13f, 0.14f, 0.17f, 1.0f
        };
        CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
        CGContextDrawLinearGradient(ctx, grad, CGPointMake(0.0f, 0.0f), CGPointMake(0.0f, h), 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(cs);

        CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1.0f alpha:0.08f].CGColor);
        CGContextFillRect(ctx, CGRectMake(0.0f, 0.0f, 1.0f, 0.5f));
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0.0f alpha:0.55f].CGColor);
        CGContextFillRect(ctx, CGRectMake(0.0f, h - 1.0f, 1.0f, 1.0f));

        UIImage *raw = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        img = [raw resizableImageWithCapInsets:UIEdgeInsetsZero];
    });
    return img;
}

static UIView *CM6BuildDarkSectionHeader(CGFloat width, NSString *title) {
    CGFloat w = (width > 80.0f) ? width : 320.0f;
    UIView *hdr = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, w, 22.0f)];
    hdr.opaque = YES;
    hdr.backgroundColor = [UIColor colorWithRed:0.15f green:0.16f blue:0.19f alpha:1.0f];

    UIImageView *bg = [[UIImageView alloc] initWithFrame:hdr.bounds];
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    bg.image = CM6DarkSectionHeaderBgImage();
    [hdr addSubview:bg];

    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(12.0f, 0.0f, w - 24.0f, 22.0f)];
    lbl.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    lbl.backgroundColor = [UIColor clearColor];
    lbl.font = [UIFont boldSystemFontOfSize:12.0f];
    lbl.textColor = [UIColor colorWithRed:0.80f green:0.83f blue:0.88f alpha:1.0f];
    lbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.75f];
    lbl.shadowOffset = CGSizeMake(0.0f, -1.0f);
    lbl.text = title ? title : @"";
    [hdr addSubview:lbl];
    return hdr;
}

@interface CM6NPRelatedTrack : NSObject
@property (nonatomic, strong) MPMediaItem *item;
@property (nonatomic, copy) NSString *pidKey;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, assign) NSUInteger trackNumber;
@property (nonatomic, assign) double duration;
@end

@implementation CM6NPRelatedTrack
@end

@interface CM6NPInfoRow : NSObject
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *value;
@property (nonatomic, assign) BOOL isSleepTimer;
@end

@implementation CM6NPInfoRow
@end

static UIImage *CM6NPActivePlayIconImage(void) {
    static UIImage *img = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        img = CM6PlayIconImage([UIColor colorWithRed:0.35f green:0.72f blue:1.0f alpha:1.0f], CGSizeMake(11.0f, 12.0f));
    });
    return img;
}

@interface CM6NowPlayingInfoOverlayView : UIView <UITableViewDataSource, UITableViewDelegate, UIActionSheetDelegate>
@property (nonatomic, weak) UIViewController *ownerController;
@property (nonatomic, weak) UITableView *stockTableView;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *heroCard;
@property (nonatomic, strong) UIImageView *heroArtView;
@property (nonatomic, strong) UILabel *heroTitleLbl;
@property (nonatomic, strong) UILabel *heroArtistLbl;
@property (nonatomic, strong) UILabel *heroAlbumLbl;
@property (nonatomic, strong) UILabel *heroStarsLbl;
@property (nonatomic, strong) UILabel *heroFormatBadge;
@property (nonatomic, strong) NSArray *infoRows;
@property (nonatomic, strong) NSArray *relatedTracks;
@property (nonatomic, copy) NSString *relatedSectionTitle;
@property (nonatomic, assign) BOOL relatedIsAlbumMode;
@property (nonatomic, strong) NSNumber *relatedAlbumPID;
@property (nonatomic, strong) NSNumber *relatedArtistPID;
@property (nonatomic, assign) BOOL preserveScrollOnNextRefresh;
@property (nonatomic, copy) NSString *activePIDKey;
@property (nonatomic, assign) NSUInteger loadGeneration;
- (void)refreshTrackInfo;
@end

@implementation CM6NowPlayingInfoOverlayView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = YES;
        self.clipsToBounds = YES;
        self.backgroundColor = [UIColor colorWithRed:0.09f green:0.10f blue:0.12f alpha:1.0f];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        self.tableView = [[UITableView alloc] initWithFrame:self.bounds style:UITableViewStylePlain];
        self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.tableView.backgroundColor = [UIColor colorWithRed:0.09f green:0.10f blue:0.12f alpha:1.0f];
        self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
        self.tableView.separatorColor = [UIColor colorWithRed:0.18f green:0.20f blue:0.24f alpha:1.0f];
        self.tableView.indicatorStyle = UIScrollViewIndicatorStyleWhite;
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        self.tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 1.0f, 8.0f)];

        [self buildHeroHeader];
        self.tableView.tableHeaderView = self.heroCard;
        [self addSubview:self.tableView];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onTrackOrTimerChanged:) name:@"MPAVControllerItemChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(onSleepTimerUpdated:) name:kCM6SleepTimerChangedNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    self.tableView.dataSource = nil;
    self.tableView.delegate = nil;
}

- (void)buildHeroHeader {
    CGFloat w = MAX(320.0f, self.bounds.size.width);
    CGFloat h = 98.0f;
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, w, h)];
    card.opaque = YES;
    card.backgroundColor = [UIColor colorWithRed:0.12f green:0.13f blue:0.16f alpha:1.0f];

    // Subtle dark brushed top sheen & bottom border
    UIView *topSheen = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, w, 1.0f)];
    topSheen.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    topSheen.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.07f];
    [card addSubview:topSheen];

    UIView *botLine = [[UIView alloc] initWithFrame:CGRectMake(0.0f, h - 1.0f, w, 1.0f)];
    botLine.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    botLine.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.65f];
    [card addSubview:botLine];

    self.heroArtView = [[UIImageView alloc] initWithFrame:CGRectMake(12.0f, 15.0f, 68.0f, 68.0f)];
    self.heroArtView.contentMode = UIViewContentModeScaleAspectFill;
    self.heroArtView.clipsToBounds = YES;
    self.heroArtView.layer.cornerRadius = 5.0f;
    self.heroArtView.layer.borderWidth = 1.0f;
    self.heroArtView.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.14f].CGColor;
    self.heroArtView.image = CM6SongPlaceholderImage();
    [card addSubview:self.heroArtView];

    CGFloat tx = 92.0f;
    CGFloat tw = MAX(140.0f, w - tx - 12.0f);

    self.heroTitleLbl = [[UILabel alloc] initWithFrame:CGRectMake(tx, 14.0f, tw, 20.0f)];
    self.heroTitleLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.heroTitleLbl.backgroundColor = [UIColor clearColor];
    self.heroTitleLbl.font = [UIFont boldSystemFontOfSize:15.5f];
    self.heroTitleLbl.textColor = [UIColor whiteColor];
    self.heroTitleLbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.70f];
    self.heroTitleLbl.shadowOffset = CGSizeMake(0.0f, -1.0f);
    self.heroTitleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    [card addSubview:self.heroTitleLbl];

    self.heroArtistLbl = [[UILabel alloc] initWithFrame:CGRectMake(tx, 35.0f, tw, 17.0f)];
    self.heroArtistLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.heroArtistLbl.backgroundColor = [UIColor clearColor];
    self.heroArtistLbl.font = [UIFont systemFontOfSize:13.0f];
    self.heroArtistLbl.textColor = [UIColor colorWithRed:0.78f green:0.81f blue:0.86f alpha:1.0f];
    self.heroArtistLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    [card addSubview:self.heroArtistLbl];

    self.heroAlbumLbl = [[UILabel alloc] initWithFrame:CGRectMake(tx, 53.0f, tw, 15.0f)];
    self.heroAlbumLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.heroAlbumLbl.backgroundColor = [UIColor clearColor];
    self.heroAlbumLbl.font = [UIFont systemFontOfSize:11.5f];
    self.heroAlbumLbl.textColor = [UIColor colorWithRed:0.55f green:0.59f blue:0.65f alpha:1.0f];
    self.heroAlbumLbl.lineBreakMode = NSLineBreakByTruncatingTail;
    [card addSubview:self.heroAlbumLbl];

    self.heroStarsLbl = [[UILabel alloc] initWithFrame:CGRectMake(tx, 70.0f, 118.0f, 16.0f)];
    self.heroStarsLbl.backgroundColor = [UIColor clearColor];
    self.heroStarsLbl.font = [UIFont systemFontOfSize:13.0f];
    self.heroStarsLbl.textColor = [UIColor colorWithRed:0.95f green:0.79f blue:0.30f alpha:1.0f];
    [card addSubview:self.heroStarsLbl];

    self.heroFormatBadge = [[UILabel alloc] initWithFrame:CGRectMake(w - 58.0f, 70.0f, 46.0f, 16.0f)];
    self.heroFormatBadge.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.heroFormatBadge.backgroundColor = [UIColor colorWithRed:0.20f green:0.22f blue:0.27f alpha:1.0f];
    self.heroFormatBadge.font = [UIFont boldSystemFontOfSize:9.5f];
    self.heroFormatBadge.textColor = [UIColor colorWithRed:0.76f green:0.80f blue:0.87f alpha:1.0f];
    self.heroFormatBadge.textAlignment = NSTextAlignmentCenter;
    self.heroFormatBadge.layer.cornerRadius = 3.0f;
    self.heroFormatBadge.layer.borderWidth = 0.5f;
    self.heroFormatBadge.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.14f].CGColor;
    self.heroFormatBadge.clipsToBounds = YES;
    self.heroFormatBadge.hidden = YES;
    [card addSubview:self.heroFormatBadge];

    self.heroCard = card;
}

- (void)onTrackOrTimerChanged:(NSNotification *)note {
    if (self.hidden || !self.window) return;
    [self refreshTrackInfo];
}

- (void)onSleepTimerUpdated:(NSNotification *)note {
    if (self.hidden || !self.window) return;
    // Lightweight in-place update of only the Sleep Timer row (zero full table rebuild)
    NSUInteger count = self.infoRows ? self.infoRows.count : 0;
    for (NSUInteger i = 0; i < count; i++) {
        CM6NPInfoRow *row = [self.infoRows objectAtIndex:i];
        if (row.isSleepTimer) {
            CM6SleepTimerManager *mgr = [CM6SleepTimerManager sharedManager];
            row.value = mgr.isActive ? [mgr formattedRemaining] : (CM6IsVietnamese() ? @"T\u1eaft" : @"Off");
            NSIndexPath *ip = [NSIndexPath indexPathForRow:(NSInteger)i inSection:0];
            UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:ip];
            if (cell) {
                UILabel *vLbl = (UILabel *)[cell.contentView viewWithTag:912];
                if (vLbl) {
                    vLbl.text = row.value;
                    vLbl.textColor = mgr.isActive
                        ? [UIColor colorWithRed:0.35f green:0.72f blue:1.0f alpha:1.0f]
                        : [UIColor colorWithRed:0.65f green:0.69f blue:0.75f alpha:1.0f];
                }
            }
            break;
        }
    }
}

- (void)refreshTrackInfo {
    NSString *key = nil;
    NSString *title = nil;
    NSString *artist = nil;
    double duration = 0.0;
    MPMediaItem *mi = nil;
    CM6ReadCurrentTrackInfo(&key, &title, &artist, NULL, &duration, &mi);

    NSString *album = @"";
    NSString *genre = @"";
    NSUInteger playCount = 0;
    NSUInteger trackNum = 0;
    NSUInteger trackTotal = 0;
    NSUInteger rating = 0;
    NSInteger releaseYear = 0;
    NSString *formatTag = @"";
    NSString *pidKey = @"";
    NSNumber *albumPID = nil;
    NSNumber *artistPID = nil;

    if (mi) {
        id pObj = [mi valueForProperty:MPMediaItemPropertyPersistentID];
        if (pObj) pidKey = [NSString stringWithFormat:@"%@", pObj];

        id alObj = [mi valueForProperty:MPMediaItemPropertyAlbumTitle];
        if ([alObj isKindOfClass:[NSString class]]) album = (NSString *)alObj;

        id gObj = [mi valueForProperty:MPMediaItemPropertyGenre];
        if ([gObj isKindOfClass:[NSString class]]) genre = (NSString *)gObj;

        id pcObj = [mi valueForProperty:MPMediaItemPropertyPlayCount];
        if ([pcObj isKindOfClass:[NSNumber class]]) playCount = [(NSNumber *)pcObj unsignedIntegerValue];

        id tnObj = [mi valueForProperty:MPMediaItemPropertyAlbumTrackNumber];
        if ([tnObj isKindOfClass:[NSNumber class]]) trackNum = [(NSNumber *)tnObj unsignedIntegerValue];

        id tcObj = [mi valueForProperty:MPMediaItemPropertyAlbumTrackCount];
        if ([tcObj isKindOfClass:[NSNumber class]]) trackTotal = [(NSNumber *)tcObj unsignedIntegerValue];

        id rObj = [mi valueForProperty:MPMediaItemPropertyRating];
        if ([rObj isKindOfClass:[NSNumber class]]) rating = [(NSNumber *)rObj unsignedIntegerValue];

        id rdObj = [mi valueForProperty:MPMediaItemPropertyReleaseDate];
        if ([rdObj isKindOfClass:[NSDate class]]) {
            NSCalendar *cal = [NSCalendar currentCalendar];
            NSDateComponents *dc = [cal components:NSYearCalendarUnit fromDate:(NSDate *)rdObj];
            if (dc && dc.year > 1900 && dc.year < 2200) releaseYear = dc.year;
        }

        id uObj = [mi valueForProperty:MPMediaItemPropertyAssetURL];
        if ([uObj isKindOfClass:[NSURL class]]) {
            NSString *ext = [[(NSURL *)uObj pathExtension] uppercaseString];
            if (ext.length >= 2 && ext.length <= 5) formatTag = ext;
        }

        id apObj = [mi valueForProperty:MPMediaItemPropertyAlbumPersistentID];
        if ([apObj isKindOfClass:[NSNumber class]] && [(NSNumber *)apObj unsignedLongLongValue] != 0) {
            albumPID = (NSNumber *)apObj;
        }
        id arpObj = [mi valueForProperty:MPMediaItemPropertyArtistPersistentID];
        if ([arpObj isKindOfClass:[NSNumber class]] && [(NSNumber *)arpObj unsignedLongLongValue] != 0) {
            artistPID = (NSNumber *)arpObj;
        }
    }

    BOOL trackChanged = (pidKey.length > 0 && ![pidKey isEqualToString:self.activePIDKey]);
    self.activePIDKey = pidKey;
    self.relatedAlbumPID = albumPID;
    self.relatedArtistPID = artistPID;
    if (trackChanged && !self.preserveScrollOnNextRefresh) {
        [self.tableView setContentOffset:CGPointZero animated:NO];
    }
    self.preserveScrollOnNextRefresh = NO;

    BOOL vi = CM6IsVietnamese();
    self.heroTitleLbl.text = (title.length > 0) ? title : (vi ? @"Kh\u00f4ng c\u00f3 b\u00e0i h\u00e1t" : @"Not Playing");
    self.heroArtistLbl.text = (artist.length > 0) ? artist : (vi ? @"Ngh\u1ec7 s\u1ef9 kh\u00f4ng r\u00f5" : @"Unknown Artist");
    self.heroAlbumLbl.text = (album.length > 0) ? album : (vi ? @"Album \u0111\u01a1n" : @"Single");

    // 5-star visual string
    NSMutableString *stars = [NSMutableString stringWithCapacity:10];
    for (NSUInteger s = 1; s <= 5; s++) {
        if (s > 1) [stars appendString:@" "];
        [stars appendString:(s <= rating) ? @"\u2605" : @"\u2606"];
    }
    self.heroStarsLbl.text = stars;
    self.heroStarsLbl.textColor = (rating > 0)
        ? [UIColor colorWithRed:0.95f green:0.79f blue:0.30f alpha:1.0f]
        : [UIColor colorWithRed:0.44f green:0.47f blue:0.54f alpha:1.0f];

    if (formatTag.length > 0) {
        self.heroFormatBadge.text = formatTag;
        self.heroFormatBadge.hidden = NO;
    } else {
        self.heroFormatBadge.hidden = YES;
    }

    // Reuse already-cached large/small artwork with zero extra decode!
    if (mi) {
        UIImage *art = [[CM6MediaCache sharedCache] cachedLargeArtForSong:mi];
        if (!art) art = [[CM6MediaCache sharedCache] cachedArtForSong:mi];
        if (art) {
            self.heroArtView.image = art;
        } else {
            self.heroArtView.image = CM6SongPlaceholderImage();
            NSString *capPID = [pidKey copy];
            __weak CM6NowPlayingInfoOverlayView *weakSelf = self;
            [[CM6MediaCache sharedCache] loadLargeArtForSong:mi completion:^(UIImage *img) {
                CM6NowPlayingInfoOverlayView *ss = weakSelf;
                if (!ss || !img) return;
                if (capPID.length == 0 || [capPID isEqualToString:ss.activePIDKey]) {
                    ss.heroArtView.image = img;
                }
            }];
        }
    } else {
        self.heroArtView.image = CM6SongPlaceholderImage();
    }

    // Build crisp Track Info rows
    NSMutableArray *rows = [NSMutableArray array];
    if (artist.length > 0) {
        CM6NPInfoRow *r = [[CM6NPInfoRow alloc] init];
        r.label = vi ? @"Ngh\u1ec7 s\u1ef9" : @"Artist";
        r.value = artist;
        [rows addObject:r];
    }
    if (album.length > 0) {
        CM6NPInfoRow *r = [[CM6NPInfoRow alloc] init];
        r.label = @"Album";
        r.value = album;
        [rows addObject:r];
    }
    if (genre.length > 0) {
        CM6NPInfoRow *r = [[CM6NPInfoRow alloc] init];
        r.label = vi ? @"Th\u1ec3 lo\u1ea1i" : @"Genre";
        r.value = genre;
        [rows addObject:r];
    }
    if (duration > 0.5) {
        CM6NPInfoRow *r = [[CM6NPInfoRow alloc] init];
        r.label = vi ? @"Th\u1eddi l\u01b0\u1ee3ng" : @"Duration";
        r.value = CM6FormatTime(duration, NO);
        [rows addObject:r];
    }
    {
        CM6NPInfoRow *r = [[CM6NPInfoRow alloc] init];
        r.label = vi ? @"L\u01b0\u1ee3t nghe" : @"Play Count";
        r.value = vi
            ? [NSString stringWithFormat:@"%lu l\u01b0\u1ee3t", (unsigned long)playCount]
            : [NSString stringWithFormat:@"%lu %@", (unsigned long)playCount, (playCount == 1 ? @"play" : @"plays")];
        [rows addObject:r];
    }
    if (trackNum > 0) {
        CM6NPInfoRow *r = [[CM6NPInfoRow alloc] init];
        r.label = vi ? @"V\u1ecb tr\u00ed \u0111\u0129a" : @"Track";
        if (trackTotal >= trackNum && trackTotal > 0) {
            r.value = vi
                ? [NSString stringWithFormat:@"B\u00e0i %lu / %lu", (unsigned long)trackNum, (unsigned long)trackTotal]
                : [NSString stringWithFormat:@"%lu of %lu", (unsigned long)trackNum, (unsigned long)trackTotal];
        } else {
            r.value = vi
                ? [NSString stringWithFormat:@"B\u00e0i %lu", (unsigned long)trackNum]
                : [NSString stringWithFormat:@"Track %lu", (unsigned long)trackNum];
        }
        [rows addObject:r];
    }
    if (releaseYear > 1900) {
        CM6NPInfoRow *r = [[CM6NPInfoRow alloc] init];
        r.label = vi ? @"N\u0103m ph\u00e1t h\u00e0nh" : @"Year";
        r.value = [NSString stringWithFormat:@"%ld", (long)releaseYear];
        [rows addObject:r];
    }
    {
        CM6SleepTimerManager *mgr = [CM6SleepTimerManager sharedManager];
        CM6NPInfoRow *r = [[CM6NPInfoRow alloc] init];
        r.label = vi ? @"H\u1eb9n gi\u1edd t\u1eaft nh\u1ea1c" : @"Sleep Timer";
        r.value = mgr.isActive ? [mgr formattedRemaining] : (vi ? @"T\u1eaft" : @"Off");
        r.isSleepTimer = YES;
        [rows addObject:r];
    }

    self.infoRows = rows;
    [self.tableView reloadData];

    // Async load related tracks (same album if >1 track, else more songs by same artist!)
    self.loadGeneration++;
    NSUInteger gen = self.loadGeneration;
    NSString *capArtist = [artist copy];
    NSString *capAlbum = [album copy];
    __weak CM6NowPlayingInfoOverlayView *weakSelf = self;

    dispatch_async([CM6MediaCache sharedCache].mediaQueue, ^{
        @autoreleasepool {
            NSMutableArray *found = [NSMutableArray array];
            BOOL isAlbum = NO;
            NSString *secTitle = @"";

            @try {
                // 1. Try tracks in the same album first
                if (albumPID) {
                    MPMediaQuery *aq = [MPMediaQuery songsQuery];
                    MPMediaPropertyPredicate *ap = [MPMediaPropertyPredicate predicateWithValue:albumPID
                                                                                    forProperty:MPMediaItemPropertyAlbumPersistentID];
                    [aq addFilterPredicate:ap];
                    NSArray *albumItems = [aq items];
                    if (albumItems.count > 1) {
                        isAlbum = YES;
                        secTitle = vi
                            ? (capAlbum.length > 0 ? [NSString stringWithFormat:@"C\u00f9ng album \u2022 %lu b\u00e0i", (unsigned long)albumItems.count] : @"C\u00f9ng album")
                            : [NSString stringWithFormat:@"Same Album \u2022 %lu tracks", (unsigned long)albumItems.count];
                        // Sort by albumTrackNumber
                        NSArray *sorted = [albumItems sortedArrayUsingComparator:^NSComparisonResult(MPMediaItem *a, MPMediaItem *b) {
                            NSUInteger ta = [[a valueForProperty:MPMediaItemPropertyAlbumTrackNumber] unsignedIntegerValue];
                            NSUInteger tb = [[b valueForProperty:MPMediaItemPropertyAlbumTrackNumber] unsignedIntegerValue];
                            if (ta < tb) return NSOrderedAscending;
                            if (ta > tb) return NSOrderedDescending;
                            return NSOrderedSame;
                        }];
                        NSUInteger limit = MIN(sorted.count, (NSUInteger)25);
                        for (NSUInteger i = 0; i < limit; i++) {
                            MPMediaItem *it = [sorted objectAtIndex:i];
                            CM6NPRelatedTrack *rt = [[CM6NPRelatedTrack alloc] init];
                            rt.item = it;
                            id ipid = [it valueForProperty:MPMediaItemPropertyPersistentID];
                            rt.pidKey = ipid ? [NSString stringWithFormat:@"%@", ipid] : @"";
                            id ititle = [it valueForProperty:MPMediaItemPropertyTitle];
                            rt.title = [ititle isKindOfClass:[NSString class]] ? (NSString *)ititle : @"";
                            rt.subtitle = @"";
                            id itn = [it valueForProperty:MPMediaItemPropertyAlbumTrackNumber];
                            rt.trackNumber = [itn isKindOfClass:[NSNumber class]] ? [(NSNumber *)itn unsignedIntegerValue] : (i + 1);
                            id idur = [it valueForProperty:MPMediaItemPropertyPlaybackDuration];
                            rt.duration = [idur isKindOfClass:[NSNumber class]] ? [(NSNumber *)idur doubleValue] : 0.0;
                            [found addObject:rt];
                        }
                    }
                }

                // 2. Fallback: Single/1-song album -> load other songs by the same artist!
                if (found.count == 0 && artistPID) {
                    MPMediaQuery *rq = [MPMediaQuery songsQuery];
                    MPMediaPropertyPredicate *rp = [MPMediaPropertyPredicate predicateWithValue:artistPID
                                                                                    forProperty:MPMediaItemPropertyArtistPersistentID];
                    [rq addFilterPredicate:rp];
                    NSArray *artistItems = [rq items];
                    if (artistItems.count > 1) {
                        isAlbum = NO;
                        if (capArtist.length > 0) {
                            secTitle = vi
                                ? [NSString stringWithFormat:@"B\u00e0i kh\u00e1c c\u1ee7a %@", capArtist]
                                : [NSString stringWithFormat:@"More by %@", capArtist];
                        } else {
                            secTitle = vi ? @"C\u00f9ng ngh\u1ec7 s\u1ef9" : @"More by Artist";
                        }
                        NSUInteger limit = MIN(artistItems.count, (NSUInteger)20);
                        for (NSUInteger i = 0; i < limit; i++) {
                            MPMediaItem *it = [artistItems objectAtIndex:i];
                            CM6NPRelatedTrack *rt = [[CM6NPRelatedTrack alloc] init];
                            rt.item = it;
                            id ipid = [it valueForProperty:MPMediaItemPropertyPersistentID];
                            rt.pidKey = ipid ? [NSString stringWithFormat:@"%@", ipid] : @"";
                            id ititle = [it valueForProperty:MPMediaItemPropertyTitle];
                            rt.title = [ititle isKindOfClass:[NSString class]] ? (NSString *)ititle : @"";
                            id ialb = [it valueForProperty:MPMediaItemPropertyAlbumTitle];
                            rt.subtitle = [ialb isKindOfClass:[NSString class]] ? (NSString *)ialb : @"";
                            rt.trackNumber = i + 1;
                            id idur = [it valueForProperty:MPMediaItemPropertyPlaybackDuration];
                            rt.duration = [idur isKindOfClass:[NSNumber class]] ? [(NSNumber *)idur doubleValue] : 0.0;
                            [found addObject:rt];
                        }
                    }
                }
            } @catch (NSException *e) {
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                CM6NowPlayingInfoOverlayView *ss = weakSelf;
                if (!ss || ss.loadGeneration != gen) return;
                ss.relatedTracks = found;
                ss.relatedIsAlbumMode = isAlbum;
                ss.relatedSectionTitle = secTitle;
                [ss.tableView reloadData];
            });
        }
    });
}

- (void)presentSleepTimerSheet {
    BOOL active = [CM6SleepTimerManager sharedManager].isActive;
    BOOL vi = CM6IsVietnamese();
    NSString *title = vi ? @"H\u1eb9n gi\u1edd t\u1eaft nh\u1ea1c" : @"Sleep Timer";
    NSString *cancel = vi ? @"H\u1ee7y" : @"Cancel";
    NSString *stopTitle = active ? (vi ? @"T\u1eaft h\u1eb9n gi\u1edd" : @"Turn Off Timer") : nil;
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:title
                                                       delegate:self
                                              cancelButtonTitle:nil
                                         destructiveButtonTitle:stopTitle
                                              otherButtonTitles:
                                                  (vi ? @"15 ph\u00fat" : @"15 minutes"),
                                                  (vi ? @"30 ph\u00fat" : @"30 minutes"),
                                                  (vi ? @"45 ph\u00fat" : @"45 minutes"),
                                                  (vi ? @"60 ph\u00fat" : @"60 minutes"),
                                                  (vi ? @"T\u00f9y ch\u1ec9nh th\u1eddi gian..." : @"Custom Time..."),
                                                  nil];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:cancel];
    UIView *host = self.window ? (UIView *)self.window : self;
    [sheet showInView:host];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex) return;
    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        [[CM6SleepTimerManager sharedManager] cancel];
        return;
    }
    NSInteger offset = (actionSheet.destructiveButtonIndex >= 0) ? 1 : 0;
    NSInteger choice = buttonIndex - offset;
    if (choice == 4) {
        UIView *host = self.window ? (UIView *)self.window : self;
        [CM6CustomTimerSheetView presentInView:host onConfirm:^(NSInteger seconds) {
            [[CM6SleepTimerManager sharedManager] startWithSeconds:seconds];
        }];
        return;
    }
    NSInteger mins = 0;
    if (choice == 0) mins = 15;
    else if (choice == 1) mins = 30;
    else if (choice == 2) mins = 45;
    else if (choice == 3) mins = 60;
    if (mins > 0) {
        [[CM6SleepTimerManager sharedManager] startWithMinutes:mins];
    }
}

- (void)fallbackPlayRelatedViaSongsTab:(CM6NPRelatedTrack *)rt {
    if (!rt || rt.pidKey.length == 0) return;
    UINavigationController *myNav = self.ownerController ? self.ownerController.navigationController : nil;

    // 4A. Use already-attached root Songs overlay if on a different tab
    CM6SongsOverlayView *songsOv = gCM6RootSongsOverlay;
    if (songsOv) {
        UIViewController *songsVC = CM6FindViewControllerForView(songsOv);
        UINavigationController *songsNav = songsVC ? songsVC.navigationController : nil;
        if (!myNav || !songsNav || myNav != songsNav) {
            if ([songsOv playSongByPIDKey:rt.pidKey]) {
                if (songsNav) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        if (songsNav.viewControllers.count > 1) {
                            [songsNav popToRootViewControllerAnimated:NO];
                        }
                    });
                }
                return;
            }
        }
    }

    // 4B. Even if user never visited "Bai hat" tab yet, silently locate the Songs tab UITableView & select the exact track!
    UITabBarController *tbc = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
    if (!tbc || !tbc.viewControllers) return;
    UINavigationController *songsNav = nil;
    for (UIViewController *vc in tbc.viewControllers) {
        NSString *t = vc.tabBarItem.title;
        if (t.length == 0) t = vc.title;
        if (t.length > 0 &&
            ([t caseInsensitiveCompare:@"B\u00e0i h\u00e1t"] == NSOrderedSame ||
             [t caseInsensitiveCompare:@"Songs"] == NSOrderedSame)) {
            if ([vc isKindOfClass:[UINavigationController class]]) {
                songsNav = (UINavigationController *)vc;
            }
            break;
        }
    }
    if (!songsNav || songsNav == myNav || songsNav.viewControllers.count == 0) return;

    UIViewController *rootVC = [songsNav.viewControllers objectAtIndex:0];
    UIView *sv = rootVC.view;
    if (!sv) return;
    UITableView *songsStv = CM6FindStockTableViewInView(sv);
    if (!songsStv || !songsStv.delegate || ![songsStv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
        return;
    }
    if ([songsStv numberOfSections] == 0) {
        @try {
            [rootVC viewWillAppear:NO];
            [songsStv reloadData];
            [songsStv layoutIfNeeded];
        } @catch (NSException *e) {}
    }

    NSString *secTitle = nil;
    NSUInteger secRow = 0;
    NSUInteger origIdx = NSNotFound;
    @try {
        MPMediaQuery *sq = [MPMediaQuery songsQuery];
        NSArray *items = [sq items];
        NSArray *qSecs = [sq itemSections];
        NSUInteger total = items ? items.count : 0;
        for (NSUInteger i = 0; i < total; i++) {
            MPMediaItem *it = [items objectAtIndex:i];
            id pObj = [it valueForProperty:MPMediaItemPropertyPersistentID];
            NSString *k = pObj ? [NSString stringWithFormat:@"%@", pObj] : @"";
            if ([k isEqualToString:rt.pidKey]) {
                origIdx = i;
                break;
            }
        }
        if (origIdx != NSNotFound && qSecs) {
            for (MPMediaQuerySection *qs in qSecs) {
                if (origIdx >= qs.range.location && origIdx < qs.range.location + qs.range.length) {
                    secTitle = (qs.title.length > 0) ? qs.title : @"#";
                    secRow = origIdx - qs.range.location;
                    break;
                }
            }
        }
    } @catch (NSException *e) {}
    if (origIdx == NSNotFound) return;

    NSInteger tvSecs = [songsStv numberOfSections];
    if (tvSecs <= 0) return;
    NSString *hdr0 = CM6TableHeaderTitleForSection(songsStv, 0);
    BOOL hasShuffle = (tvSecs > 1 && hdr0.length == 0 && [songsStv numberOfRowsInSection:0] <= 2);
    NSInteger startSec = hasShuffle ? 1 : 0;

    NSIndexPath *targetIP = nil;
    if (secTitle.length > 0) {
        for (NSInteger s = startSec; s < tvSecs; s++) {
            NSString *hdr = CM6TableHeaderTitleForSection(songsStv, s);
            if (hdr.length > 0 && [hdr caseInsensitiveCompare:secTitle] == NSOrderedSame) {
                if ((NSInteger)secRow < [songsStv numberOfRowsInSection:s]) {
                    targetIP = [NSIndexPath indexPathForRow:(NSInteger)secRow inSection:s];
                }
                break;
            }
        }
    }
    if (!targetIP) {
        NSUInteger acc = 0;
        for (NSInteger s = startSec; s < tvSecs; s++) {
            NSInteger rows = [songsStv numberOfRowsInSection:s];
            if (origIdx >= acc && origIdx < acc + (NSUInteger)rows) {
                targetIP = [NSIndexPath indexPathForRow:(NSInteger)(origIdx - acc) inSection:s];
                break;
            }
            acc += (NSUInteger)rows;
        }
    }
    if (targetIP) {
        @try {
            [songsStv.delegate tableView:songsStv didSelectRowAtIndexPath:targetIP];
        } @catch (NSException *e) {}
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (songsNav.viewControllers.count > 1) {
                [songsNav popToRootViewControllerAnimated:NO];
            }
        });
    }
}

- (void)playRelatedTrack:(CM6NPRelatedTrack *)rt atRow:(NSInteger)row {
    if (!rt) return;
    if (rt.pidKey.length > 0 && [rt.pidKey isEqualToString:self.activePIDKey]) {
        CM6PlayerTogglePlayPause();
        return;
    }

    self.preserveScrollOnNextRefresh = YES;

    // 1. Native stock album tracklist tap (zero navigation push!)
    UITableView *stv = self.stockTableView;
    if (self.relatedIsAlbumMode && stv && stv.delegate &&
        [stv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)] &&
        [stv numberOfSections] > 0 && row < [stv numberOfRowsInSection:0]) {
        @try {
            [stv.delegate tableView:stv didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:row inSection:0]];
            return;
        } @catch (NSException *e) {
        }
    }

    // 2. Direct in-process queue jump via active MPAVController feeder (O(1), stays in Now Playing!)
    id p = CM6ActivePlayer();
    if (p && rt.item &&
        [p respondsToSelector:@selector(feeder)] &&
        [p respondsToSelector:@selector(currentIndex)]) {
        @try {
            id feeder = [p feeder];
            if (feeder && [feeder respondsToSelector:@selector(indexOfMediaItem:)]) {
                NSUInteger targetIdx = [feeder indexOfMediaItem:rt.item];
                NSUInteger curIdx = [p currentIndex];
                if (targetIdx != NSNotFound && curIdx != NSNotFound && targetIdx != curIdx) {
                    int delta = (int)((NSInteger)targetIdx - (NSInteger)curIdx);
                    CM6PlayerSkipBy(delta);
                    if (!CM6PlayerIsPlaying()) CM6PlayerTogglePlayPause();
                    return;
                }
            }
        } @catch (NSException *e) {
        }
    }

    // 3. Direct in-process MPMediaQueryQueueFeeder swap on active MPAVController!
    BOOL attemptedFeederReload = NO;
    if (p && rt.item && [p respondsToSelector:@selector(feeder)] &&
        [p respondsToSelector:@selector(reloadFeederWithStartQueueIndex:)]) {
        Method relMethod = class_getInstanceMethod([p class], @selector(reloadFeederWithStartQueueIndex:));
        if (relMethod != NULL && method_getNumberOfArguments(relMethod) == 3) {
            @try {
                id feeder = [p feeder];
                if (feeder && [feeder respondsToSelector:@selector(setQuery:)]) {
                    MPMediaQuery *targetQ = nil;
                    if (self.relatedIsAlbumMode && self.relatedAlbumPID) {
                        targetQ = [MPMediaQuery songsQuery];
                        [targetQ addFilterPredicate:[MPMediaPropertyPredicate predicateWithValue:self.relatedAlbumPID
                                                                                     forProperty:MPMediaItemPropertyAlbumPersistentID]];
                    } else if (self.relatedArtistPID) {
                        targetQ = [MPMediaQuery songsQuery];
                        [targetQ addFilterPredicate:[MPMediaPropertyPredicate predicateWithValue:self.relatedArtistPID
                                                                                     forProperty:MPMediaItemPropertyArtistPersistentID]];
                    }
                    if (targetQ) {
                        NSArray *qItems = [targetQ items];
                        NSUInteger qIdx = NSNotFound;
                        for (NSUInteger i = 0; i < qItems.count; i++) {
                            MPMediaItem *it = [qItems objectAtIndex:i];
                            id ipid = [it valueForProperty:MPMediaItemPropertyPersistentID];
                            NSString *k = ipid ? [NSString stringWithFormat:@"%@", ipid] : @"";
                            if ([k isEqualToString:rt.pidKey]) {
                                qIdx = i;
                                break;
                            }
                        }
                        if (qIdx != NSNotFound) {
                            [feeder setQuery:targetQ];
                            [p reloadFeederWithStartQueueIndex:(unsigned int)qIdx];
                            if (!CM6PlayerIsPlaying()) [p play];
                            attemptedFeederReload = YES;
                        }
                    }
                }
            } @catch (NSException *e) {
            }
        }
    }

    // 4. Verified fallback via Songs tab (guaranteed even when started from Playlist without ever opening Songs tab!)
    if (!attemptedFeederReload) {
        [self fallbackPlayRelatedViaSongsTab:rt];
    } else {
        __weak CM6NowPlayingInfoOverlayView *weakSelf = self;
        NSString *wantPID = [rt.pidKey copy];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.14 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            CM6NowPlayingInfoOverlayView *ss = weakSelf;
            if (!ss) return;
            MPMediaItem *curMI = nil;
            CM6ReadCurrentTrackInfo(NULL, NULL, NULL, NULL, NULL, &curMI);
            NSString *curPID = @"";
            if (curMI) {
                id cp = [curMI valueForProperty:MPMediaItemPropertyPersistentID];
                if (cp) curPID = [NSString stringWithFormat:@"%@", cp];
            }
            if (![curPID isEqualToString:wantPID]) {
                [ss fallbackPlayRelatedViaSongsTab:rt];
            } else {
                ss.preserveScrollOnNextRefresh = YES;
                [ss refreshTrackInfo];
            }
        });
    }
}

#pragma mark - UITableViewDataSource / Delegate

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (self.relatedTracks && self.relatedTracks.count > 0) ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return self.infoRows ? (NSInteger)self.infoRows.count : 0;
    return self.relatedTracks ? (NSInteger)self.relatedTracks.count : 0;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 22.0f;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section == 0) {
        NSString *t = CM6IsVietnamese() ? @"Th\u00f4ng tin b\u00e0i h\u00e1t" : @"Track Information";
        return CM6BuildDarkSectionHeader(tableView.bounds.size.width, t);
    }
    return CM6BuildDarkSectionHeader(tableView.bounds.size.width, self.relatedSectionTitle);
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return 34.0f;
    return self.relatedIsAlbumMode ? 38.0f : 44.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat w = MAX(280.0f, tableView.bounds.size.width);
    if (indexPath.section == 0) {
        static NSString *const kInfoReuse = @"CM6NPInfoCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kInfoReuse];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kInfoReuse];
            cell.backgroundColor = [UIColor colorWithRed:0.11f green:0.12f blue:0.15f alpha:1.0f];
            cell.contentView.backgroundColor = cell.backgroundColor;

            UIView *selBg = [[UIView alloc] initWithFrame:CGRectZero];
            selBg.backgroundColor = [UIColor colorWithRed:0.19f green:0.22f blue:0.28f alpha:1.0f];
            cell.selectedBackgroundView = selBg;

            UILabel *kLbl = [[UILabel alloc] initWithFrame:CGRectMake(12.0f, 0.0f, 114.0f, 34.0f)];
            kLbl.tag = 911;
            kLbl.backgroundColor = [UIColor clearColor];
            kLbl.font = [UIFont systemFontOfSize:12.5f];
            kLbl.textColor = [UIColor colorWithRed:0.58f green:0.62f blue:0.69f alpha:1.0f];
            [cell.contentView addSubview:kLbl];

            UILabel *vLbl = [[UILabel alloc] initWithFrame:CGRectMake(130.0f, 0.0f, w - 144.0f, 34.0f)];
            vLbl.tag = 912;
            vLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            vLbl.backgroundColor = [UIColor clearColor];
            vLbl.font = [UIFont boldSystemFontOfSize:13.0f];
            vLbl.textColor = [UIColor colorWithRed:0.93f green:0.95f blue:0.98f alpha:1.0f];
            vLbl.textAlignment = NSTextAlignmentRight;
            vLbl.lineBreakMode = NSLineBreakByTruncatingTail;
            [cell.contentView addSubview:vLbl];

            UILabel *chev = [[UILabel alloc] initWithFrame:CGRectMake(w - 22.0f, 0.0f, 12.0f, 34.0f)];
            chev.tag = 913;
            chev.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
            chev.backgroundColor = [UIColor clearColor];
            chev.font = [UIFont boldSystemFontOfSize:15.0f];
            chev.textColor = [UIColor colorWithRed:0.46f green:0.50f blue:0.57f alpha:1.0f];
            chev.textAlignment = NSTextAlignmentRight;
            chev.text = @"\u203A";
            [cell.contentView addSubview:chev];
        }

        CM6NPInfoRow *row = (self.infoRows && indexPath.row < (NSInteger)self.infoRows.count)
            ? [self.infoRows objectAtIndex:(NSUInteger)indexPath.row]
            : nil;
        UILabel *kLbl = (UILabel *)[cell.contentView viewWithTag:911];
        UILabel *vLbl = (UILabel *)[cell.contentView viewWithTag:912];
        UILabel *chev = (UILabel *)[cell.contentView viewWithTag:913];
        kLbl.text = row ? row.label : @"";
        vLbl.text = row ? row.value : @"";

        if (row && row.isSleepTimer) {
            BOOL active = [CM6SleepTimerManager sharedManager].isActive;
            cell.selectionStyle = UITableViewCellSelectionStyleGray;
            vLbl.textColor = active
                ? [UIColor colorWithRed:0.35f green:0.72f blue:1.0f alpha:1.0f]
                : [UIColor colorWithRed:0.65f green:0.69f blue:0.75f alpha:1.0f];
            vLbl.frame = CGRectMake(130.0f, 0.0f, w - 154.0f, 34.0f);
            chev.hidden = NO;
        } else {
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            vLbl.textColor = [UIColor colorWithRed:0.93f green:0.95f blue:0.98f alpha:1.0f];
            vLbl.frame = CGRectMake(130.0f, 0.0f, w - 142.0f, 34.0f);
            chev.hidden = YES;
        }
        return cell;
    }

    static NSString *const kRelReuse = @"CM6NPRelatedCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kRelReuse];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kRelReuse];
        cell.backgroundColor = [UIColor colorWithRed:0.10f green:0.11f blue:0.14f alpha:1.0f];
        cell.contentView.backgroundColor = cell.backgroundColor;

        UIView *selBg = [[UIView alloc] initWithFrame:CGRectZero];
        selBg.backgroundColor = [UIColor colorWithRed:0.19f green:0.22f blue:0.28f alpha:1.0f];
        cell.selectedBackgroundView = selBg;

        UILabel *idxLbl = [[UILabel alloc] initWithFrame:CGRectMake(10.0f, 0.0f, 26.0f, 38.0f)];
        idxLbl.tag = 921;
        idxLbl.backgroundColor = [UIColor clearColor];
        idxLbl.font = [UIFont boldSystemFontOfSize:12.5f];
        idxLbl.textAlignment = NSTextAlignmentCenter;
        [cell.contentView addSubview:idxLbl];

        UIImageView *playIco = [[UIImageView alloc] initWithImage:CM6NPActivePlayIconImage()];
        playIco.tag = 925;
        playIco.contentMode = UIViewContentModeCenter;
        playIco.hidden = YES;
        [cell.contentView addSubview:playIco];

        UILabel *tLbl = [[UILabel alloc] initWithFrame:CGRectMake(40.0f, 5.0f, w - 98.0f, 18.0f)];
        tLbl.tag = 922;
        tLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        tLbl.backgroundColor = [UIColor clearColor];
        tLbl.font = [UIFont boldSystemFontOfSize:13.5f];
        tLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [cell.contentView addSubview:tLbl];

        UILabel *sLbl = [[UILabel alloc] initWithFrame:CGRectMake(40.0f, 23.0f, w - 98.0f, 15.0f)];
        sLbl.tag = 923;
        sLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        sLbl.backgroundColor = [UIColor clearColor];
        sLbl.font = [UIFont systemFontOfSize:11.0f];
        sLbl.textColor = [UIColor colorWithRed:0.55f green:0.59f blue:0.66f alpha:1.0f];
        sLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        [cell.contentView addSubview:sLbl];

        UILabel *dLbl = [[UILabel alloc] initWithFrame:CGRectMake(w - 54.0f, 0.0f, 42.0f, 38.0f)];
        dLbl.tag = 924;
        dLbl.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        dLbl.backgroundColor = [UIColor clearColor];
        dLbl.font = [UIFont systemFontOfSize:12.0f];
        dLbl.textColor = [UIColor colorWithRed:0.58f green:0.62f blue:0.69f alpha:1.0f];
        dLbl.textAlignment = NSTextAlignmentRight;
        [cell.contentView addSubview:dLbl];
    }

    CM6NPRelatedTrack *rt = (self.relatedTracks && indexPath.row < (NSInteger)self.relatedTracks.count)
        ? [self.relatedTracks objectAtIndex:(NSUInteger)indexPath.row]
        : nil;
    BOOL isActive = (rt && rt.pidKey.length > 0 && [rt.pidKey isEqualToString:self.activePIDKey]);
    CGFloat rowH = self.relatedIsAlbumMode ? 38.0f : 44.0f;

    UILabel *idxLbl = (UILabel *)[cell.contentView viewWithTag:921];
    UIImageView *playIco = (UIImageView *)[cell.contentView viewWithTag:925];
    UILabel *tLbl = (UILabel *)[cell.contentView viewWithTag:922];
    UILabel *sLbl = (UILabel *)[cell.contentView viewWithTag:923];
    UILabel *dLbl = (UILabel *)[cell.contentView viewWithTag:924];

    idxLbl.frame = CGRectMake(10.0f, 0.0f, 26.0f, rowH);
    playIco.frame = CGRectMake(10.0f, 0.0f, 26.0f, rowH);
    dLbl.frame = CGRectMake(w - 54.0f, 0.0f, 42.0f, rowH);

    if (isActive) {
        idxLbl.hidden = YES;
        playIco.hidden = NO;
        tLbl.textColor = [UIColor colorWithRed:0.35f green:0.72f blue:1.0f alpha:1.0f];
    } else {
        idxLbl.hidden = NO;
        playIco.hidden = YES;
        idxLbl.text = rt ? [NSString stringWithFormat:@"%lu.", (unsigned long)rt.trackNumber] : @"";
        idxLbl.textColor = [UIColor colorWithRed:0.56f green:0.60f blue:0.67f alpha:1.0f];
        tLbl.textColor = [UIColor colorWithRed:0.93f green:0.95f blue:0.98f alpha:1.0f];
    }

    tLbl.text = rt ? rt.title : @"";
    dLbl.text = (rt && rt.duration > 0.5) ? CM6FormatTime(rt.duration, NO) : @"";

    if (!self.relatedIsAlbumMode && rt && rt.subtitle.length > 0) {
        tLbl.frame = CGRectMake(40.0f, 5.0f, w - 98.0f, 18.0f);
        sLbl.frame = CGRectMake(40.0f, 23.0f, w - 98.0f, 15.0f);
        sLbl.text = rt.subtitle;
        sLbl.hidden = NO;
    } else {
        tLbl.frame = CGRectMake(40.0f, 0.0f, w - 98.0f, rowH);
        sLbl.text = @"";
        sLbl.hidden = YES;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (self.infoRows && indexPath.row < (NSInteger)self.infoRows.count) {
            CM6NPInfoRow *row = [self.infoRows objectAtIndex:(NSUInteger)indexPath.row];
            if (row.isSleepTimer) {
                [self presentSleepTimerSheet];
            }
        }
        return;
    }
    if (indexPath.section == 1 && self.relatedTracks && indexPath.row < (NSInteger)self.relatedTracks.count) {
        CM6NPRelatedTrack *rt = [self.relatedTracks objectAtIndex:(NSUInteger)indexPath.row];
        [self playRelatedTrack:rt atRow:indexPath.row];
    }
}

@end

// ============================================================================
// Attachment Helpers & Multi-Class iPodUI Hook Installer
// ============================================================================
static char kCM6NowPlayingOverlayKey;
static char kCM6NowPlayingInfoOverlayKey;
static char kCM6MiniBarKey;
static __weak CM6NowPlayingOverlayView *gCM6ActiveNowPlayingOverlay = nil;
static BOOL gCM6MediaCfgHooksInited = NO;
static BOOL gCM6IUMediaCellHooked = NO;
static BOOL gCM6IUTableCellHooked = NO;
static NSMutableSet *gCM6HookedCellClasses = nil;
static NSMutableDictionary *gCM6OrigLayoutMap = nil;
static NSMutableDictionary *gCM6OrigSetCfgMap = nil;
static NSMutableDictionary *gCM6OrigSetCfgDispMap = nil;

static void *CM6LookupOrigIMP(NSDictionary *map, Class cls) {
    while (cls != Nil && cls != [NSObject class]) {
        NSValue *val = [map objectForKey:NSStringFromClass(cls)];
        if (val) return [val pointerValue];
        cls = class_getSuperclass(cls);
    }
    return NULL;
}

static void CM6DynCellLayout(__unsafe_unretained id self, SEL _cmd) {
    void *ptr = CM6LookupOrigIMP(gCM6OrigLayoutMap, [self class]);
    if (ptr) {
        void (*fn)(__unsafe_unretained id, SEL) = (void (*)(__unsafe_unretained id, SEL))ptr;
        fn(self, _cmd);
    }
    CM6EnhanceMediaCell((UITableViewCell *)self);
}

static void CM6DynCellSetCfg(__unsafe_unretained id self, SEL _cmd, id cfg) {
    void *ptr = CM6LookupOrigIMP(gCM6OrigSetCfgMap, [self class]);
    if (ptr) {
        void (*fn)(__unsafe_unretained id, SEL, id) = (void (*)(__unsafe_unretained id, SEL, id))ptr;
        fn(self, _cmd, cfg);
    }
    CM6EnhanceMediaCell((UITableViewCell *)self);
}

    void *ptr = CM6LookupOrigIMP(gCM6OrigSetCfgMap, [self class]);
    if (ptr) {
        void (*fn)(__unsafe_unretained id, SEL, id) = (void (*)(__unsafe_unretained id, SEL, id))ptr;
        fn(self, _cmd, cfg);
    }
    CM6EnhanceMediaCell((UITableViewCell *)self);
}

static void CM6DynCellSetCfgDisp(__unsafe_unretained id self, SEL _cmd, id cfg, BOOL needsDisplay) {
    void *ptr = CM6LookupOrigIMP(gCM6OrigSetCfgDispMap, [self class]);
    if (ptr) {
        void (*fn)(__unsafe_unretained id, SEL, id, BOOL) = (void (*)(__unsafe_unretained id, SEL, id, BOOL))ptr;
        fn(self, _cmd, cfg, needsDisplay);
    }
    CM6EnhanceMediaCell((UITableViewCell *)self);
}

static void CM6EnsureClassHooked(Class cls) {
    if (!cls || cls == [UITableViewCell class] || cls == [NSObject class]) return;
    NSString *cName = NSStringFromClass(cls);
    if (!cName || [cName hasPrefix:@"CM6"] || [cName hasPrefix:@"UI"]) return;
    if (!gCM6HookedCellClasses) {
        gCM6HookedCellClasses = [[NSMutableSet alloc] init];
        gCM6OrigLayoutMap = [[NSMutableDictionary alloc] init];
        gCM6OrigSetCfgMap = [[NSMutableDictionary alloc] init];
        gCM6OrigSetCfgDispMap = [[NSMutableDictionary alloc] init];
    }
    if ([gCM6HookedCellClasses containsObject:cName]) return;
    [gCM6HookedCellClasses addObject:cName];

    Class superCls = class_getSuperclass(cls);
    if (!superCls) return;

    if ([cls instancesRespondToSelector:@selector(layoutSubviews)] &&
        class_getMethodImplementation(cls, @selector(layoutSubviews)) != class_getMethodImplementation(superCls, @selector(layoutSubviews))) {
        IMP orig = NULL;
        MSHookMessageEx(cls, @selector(layoutSubviews), (IMP)CM6DynCellLayout, &orig);
        if (orig) [gCM6OrigLayoutMap setObject:[NSValue valueWithPointer:(void *)orig] forKey:cName];
    }
    if ([cls instancesRespondToSelector:@selector(setConfiguration:)] &&
        class_getMethodImplementation(cls, @selector(setConfiguration:)) != class_getMethodImplementation(superCls, @selector(setConfiguration:))) {
        IMP orig = NULL;
        MSHookMessageEx(cls, @selector(setConfiguration:), (IMP)CM6DynCellSetCfg, &orig);
        if (orig) [gCM6OrigSetCfgMap setObject:[NSValue valueWithPointer:(void *)orig] forKey:cName];
    }
    if ([cls instancesRespondToSelector:@selector(setConfiguration:needsDisplay:)] &&
        class_getMethodImplementation(cls, @selector(setConfiguration:needsDisplay:)) != class_getMethodImplementation(superCls, @selector(setConfiguration:needsDisplay:))) {
        IMP orig = NULL;
        MSHookMessageEx(cls, @selector(setConfiguration:needsDisplay:), (IMP)CM6DynCellSetCfgDisp, &orig);
        if (orig) [gCM6OrigSetCfgDispMap setObject:[NSValue valueWithPointer:(void *)orig] forKey:cName];
    }
}

static void CM6EnsureIPodUIHooksInstalled(void);

static void CM6EnhanceVisibleMediaCellsInView(UIView *root) {
    if (!root) return;
    if ([root isKindOfClass:[CM6LyricsView class]] ||
        [root isKindOfClass:[CM6NowPlayingOverlayView class]] ||
        [root isKindOfClass:[CM6SongsOverlayView class]] ||
        [root isKindOfClass:[CM6PlaylistsOverlayView class]] ||
        [root isKindOfClass:[CM6ArtistsOverlayView class]] ||
        [root isKindOfClass:[CM6MoreOverlayView class]] ||
        [root isKindOfClass:[CM6NowPlayingInfoOverlayView class]]) return;
    if ([root isKindOfClass:[UITableView class]]) {
        UITableView *tv = (UITableView *)root;
        if (CM6TableHasOwnOverlay(tv)) return;
        NSArray *cells = [tv visibleCells];
        for (UITableViewCell *cell in cells) {
            if (cell.reuseIdentifier && [cell.reuseIdentifier hasPrefix:@"CM6"]) continue;
            CM6EnsureClassHooked([cell class]);
            CM6EnhanceMediaCell(cell);
        }
        return;
    }
    for (UIView *sub in root.subviews) {
        CM6EnhanceVisibleMediaCellsInView(sub);
    }
}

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
    } else if ([vc.view.subviews lastObject] != ov) {
        [vc.view bringSubviewToFront:ov];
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
    } else {
        [ov refreshNowPlaying];
    }
}

static UITableView *CM6FindStockTableViewInView(UIView *root) {
    if (!root) return nil;
    if ([root isKindOfClass:[CM6SongsOverlayView class]] ||
        [root isKindOfClass:[CM6PlaylistsOverlayView class]] ||
        [root isKindOfClass:[CM6ArtistsOverlayView class]] ||
        [root isKindOfClass:[CM6MoreOverlayView class]] ||
        [root isKindOfClass:[CM6LyricsView class]] ||
        [root isKindOfClass:[CM6NowPlayingOverlayView class]] ||
        [root isKindOfClass:[CM6NowPlayingInfoOverlayView class]]) {
        return nil;
    }
    if ([root isKindOfClass:[UITableView class]]) {
        return (UITableView *)root;
    }
    for (UIView *sub in root.subviews) {
        UITableView *found = CM6FindStockTableViewInView(sub);
        if (found) return found;
    }
    return nil;
}

static void CM6AttachNowPlayingInfoOverlay(UIViewController *vc) {
    if (!CM6IsNowPlayingBackController(vc) || !vc.view) return;

    CM6NowPlayingInfoOverlayView *infoOv = objc_getAssociatedObject(vc, &kCM6NowPlayingInfoOverlayKey);
    if (!infoOv) {
        infoOv = [[CM6NowPlayingInfoOverlayView alloc] initWithFrame:CGRectZero];
        infoOv.ownerController = vc;
        objc_setAssociatedObject(vc, &kCM6NowPlayingInfoOverlayKey, infoOv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    infoOv.ownerController = vc;

    UITableView *stv = CM6FindStockTableViewInView(vc.view);
    if (stv) infoOv.stockTableView = stv;

    CGRect vb = vc.view.bounds;
    CGFloat topInset = 0.0f;
    UINavigationBar *nb = vc.navigationController ? vc.navigationController.navigationBar : nil;
    if (nb && !nb.hidden && nb.superview && vc.view.window) {
        CGRect nbRect = [vc.view convertRect:nb.frame fromView:nb.superview];
        CGFloat nbBottom = CGRectGetMaxY(nbRect);
        if (nbBottom > 20.0f && nbBottom < 110.0f) {
            topInset = nbBottom;
        }
    }
    if (topInset < 20.0f && vb.size.height >= 450.0f) {
        topInset = 64.0f;
    }

    CGFloat bottomReserve = (vb.size.height >= 400.0f) ? 96.0f : 0.0f;
    CGFloat minDockY = vb.size.height;
    for (UIView *sub in vc.view.subviews) {
        if (sub == infoOv || sub.hidden || sub.alpha < 0.05f) continue;
        CGRect sf = sub.frame;
        if (sf.size.height >= 36.0f && sf.size.height <= 135.0f &&
            CGRectGetMaxY(sf) >= vb.size.height - 6.0f &&
            sf.origin.y >= vb.size.height - 135.0f) {
            if (sf.origin.y < minDockY) {
                minDockY = sf.origin.y;
            }
        }
    }
    if (minDockY < vb.size.height - 40.0f && minDockY > topInset + 140.0f) {
        bottomReserve = vb.size.height - minDockY;
    }

    CGRect targetFrame = CGRectMake(0.0f, topInset, vb.size.width, MAX(140.0f, vb.size.height - topInset - bottomReserve));
    if (infoOv.superview != vc.view) {
        [vc.view addSubview:infoOv];
    } else if ([vc.view.subviews lastObject] != infoOv) {
        [vc.view bringSubviewToFront:infoOv];
    }
    if (!CGRectEqualToRect(infoOv.frame, targetFrame)) {
        infoOv.frame = targetFrame;
    }
    infoOv.hidden = NO;
    [infoOv refreshTrackInfo];
}

static BOOL CM6TitleMatchesSongsScreen(NSString *t) {
    if (t.length == 0) return NO;
    return ([t caseInsensitiveCompare:@"B\u00e0i h\u00e1t"] == NSOrderedSame ||
            [t caseInsensitiveCompare:@"Songs"] == NSOrderedSame ||
            [t rangeOfString:@"T\u1ea5t c\u1ea3 B\u00e0i h\u00e1t" options:NSCaseInsensitiveSearch].location != NSNotFound ||
            [t rangeOfString:@"All Songs" options:NSCaseInsensitiveSearch].location != NSNotFound);
}

static BOOL CM6TitleMatchesPlaylistsScreen(NSString *t) {
    if (t.length == 0) return NO;
    return ([t caseInsensitiveCompare:@"DS b\u00e0i h\u00e1t"] == NSOrderedSame ||
            [t caseInsensitiveCompare:@"Playlists"] == NSOrderedSame);
}

static BOOL CM6TitleMatchesArtistsScreen(NSString *t) {
    if (t.length == 0) return NO;
    return ([t caseInsensitiveCompare:@"Ngh\u1ec7 s\u1ef9"] == NSOrderedSame ||
            [t caseInsensitiveCompare:@"Ngh\u1ec7 s\u0129"] == NSOrderedSame ||
            [t caseInsensitiveCompare:@"Artists"] == NSOrderedSame);
}

static BOOL CM6TitleMatchesMoreScreen(NSString *t) {
    if (t.length == 0) return NO;
    return ([t caseInsensitiveCompare:@"Th\u00eam"] == NSOrderedSame ||
            [t caseInsensitiveCompare:@"More"] == NSOrderedSame);
}

static BOOL CM6TitleIsAlbumsScreen(NSString *t) {
    if (t.length == 0) return NO;
    return ([t caseInsensitiveCompare:@"Album"] == NSOrderedSame ||
            [t caseInsensitiveCompare:@"Albums"] == NSOrderedSame);
}

static MPMediaPlaylist *CM6FindPlaylistByName(NSString *name) {
    if (name.length == 0) return nil;
    @try {
        MPMediaQuery *pq = [MPMediaQuery playlistsQuery];
        NSArray *cols = [pq collections];
        for (MPMediaPlaylist *pl in cols) {
            if (![pl isKindOfClass:[MPMediaPlaylist class]]) continue;
            id nObj = [pl valueForProperty:MPMediaPlaylistPropertyName];
            if ([nObj isKindOfClass:[NSString class]] && [(NSString *)nObj caseInsensitiveCompare:name] == NSOrderedSame) {
                return pl;
            }
        }
    } @catch (NSException *e) {
    }
    return nil;
}

static BOOL CM6IsModalOrPickerController(UIViewController *vc, UINavigationController *nav, UITabBarController *mainTBC) {
    if (!vc) return YES;
    if (vc.presentingViewController != nil) return YES;
    if (nav && nav.presentingViewController != nil) return YES;
    if (vc.tabBarController && vc.tabBarController.presentingViewController != nil) return YES;
    if (mainTBC) {
        if (mainTBC.presentedViewController != nil) return YES;
        if (vc.tabBarController && vc.tabBarController != mainTBC) return YES;
    }
    NSString *cls = NSStringFromClass([vc class]);
    if (cls && ([cls rangeOfString:@"Picker" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [cls rangeOfString:@"MoreConfigure" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [cls rangeOfString:@"Edit" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [cls rangeOfString:@"Select" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
        return YES;
    }
    return NO;
}

static void CM6AttachSongsOverlayForController(UIViewController *vc) {
    if (!vc || !vc.view) return;
    if ([vc isKindOfClass:[UITabBarController class]] ||
        [vc isKindOfClass:[UINavigationController class]] ||
        CM6IsNowPlayingFrontController(vc) ||
        CM6IsNowPlayingBackController(vc)) {
        return;
    }

    UITabBarController *mainTBC = gCM6MiniPlayerBar ? gCM6MiniPlayerBar.ownerTabBarController : nil;
    UINavigationController *nav = vc.navigationController;
    NSString *vcCls = NSStringFromClass([vc class]);
    UITabBarController *tbc = vc.tabBarController;
    if (!tbc) tbc = mainTBC;
    if (!nav && tbc && [tbc.selectedViewController isKindOfClass:[UINavigationController class]]) {
        nav = (UINavigationController *)tbc.selectedViewController;
    }

    NSString *vcTitle = (vc.navigationItem.title.length > 0) ? vc.navigationItem.title : vc.title;
    NSString *navTitle = (nav && nav.navigationBar.topItem.title.length > 0) ? nav.navigationBar.topItem.title : nil;
    NSString *backTitle = (nav && nav.navigationBar.backItem.title.length > 0) ? nav.navigationBar.backItem.title : nil;
    NSString *tabTitle = (tbc && tbc.tabBar.selectedItem.title.length > 0) ? tbc.tabBar.selectedItem.title : nil;
    BOOL isAtTabRoot = (!nav || nav.viewControllers.count <= 1);
    NSString *activeTitle = vcTitle.length > 0 ? vcTitle : navTitle;

    NSString *navPrompt = vc.navigationItem.prompt;
    if (navPrompt.length == 0 && nav && nav.navigationBar.topItem.prompt.length > 0) {
        navPrompt = nav.navigationBar.topItem.prompt;
    }
    BOOL isModalOrPicker = CM6IsModalOrPickerController(vc, nav, mainTBC);
    BOOL hasAddPrompt = (navPrompt.length > 0);

    // ---- BRANCH 0: Modal / In-Tab Add-Songs Picker ("Them bai hat vao “A”." -> "Bai hat") ----
    if (isModalOrPicker || hasAddPrompt) {
        if (vcCls && [vcCls rangeOfString:@"MoreConfigure" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return;
        }
        BOOL isSongsPicker = !CM6TitleIsAlbumsScreen(vcTitle) &&
                             !CM6TitleIsAlbumsScreen(navTitle) &&
                             (CM6TitleMatchesSongsScreen(vcTitle) ||
                              CM6TitleMatchesSongsScreen(navTitle) ||
                              (isAtTabRoot && CM6TitleMatchesSongsScreen(tabTitle)));
        if (!isSongsPicker) {
            return;
        }
        if (nav && nav.topViewController && nav.topViewController != vc && vc.parentViewController != nav.topViewController) {
            return;
        }
        UITableView *pickerTV = CM6FindStockTableViewInView(vc.view);
        if (!pickerTV || !pickerTV.superview || pickerTV.frame.size.height < 160.0f) return;

        CM6SongsOverlayView *pOv = objc_getAssociatedObject(pickerTV, &kCM6SongsOverlayKey);
        if (!pOv) {
            pOv = [[CM6SongsOverlayView alloc] initWithFrame:pickerTV.frame];
            pOv.stockTableView = pickerTV;
            [pOv configureForPickerWithPrompt:navPrompt];
            objc_setAssociatedObject(pickerTV, &kCM6SongsOverlayKey, pOv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [pickerTV.superview addSubview:pOv];
        } else {
            pOv.stockTableView = pickerTV;
            [pOv configureForPickerWithPrompt:navPrompt];
            if (pOv.superview != pickerTV.superview) {
                [pickerTV.superview addSubview:pOv];
            }
        }
        if (!CGRectEqualToRect(pOv.frame, pickerTV.frame)) {
            pOv.frame = pickerTV.frame;
        }
        pOv.hidden = NO;
        if ([pickerTV.superview.subviews lastObject] != pOv) {
            [pickerTV.superview bringSubviewToFront:pOv];
        }
        [pOv reloadSongsIfNeeded:NO];
        return;
    }

    // Only check when vc is top of its nav stack (or standalone)
    if (nav && nav.topViewController && nav.topViewController != vc && vc.parentViewController != nav.topViewController) {
        return;
    }

    if (CM6TitleIsAlbumsScreen(vcTitle) || CM6TitleIsAlbumsScreen(navTitle)) {
        return;
    }

    UITableView *stockTV = CM6FindStockTableViewInView(vc.view);
    if (!stockTV || !stockTV.superview) return;
    if (stockTV.frame.size.height < 180.0f) return;
    if (vc.isEditing || stockTV.isEditing) {
        CM6SongsOverlayView *curSg = objc_getAssociatedObject(stockTV, &kCM6SongsOverlayKey);
        if (curSg && !curSg.suppressHideForInlineDelete) curSg.hidden = YES;
        CM6PlaylistsOverlayView *curPl = objc_getAssociatedObject(stockTV, &kCM6PlaylistsOverlayKey);
        if (curPl) curPl.hidden = YES;
        return;
    }

    // ---- BRANCH 1: Playlists Root Tab ("DS bai hat" / "Playlists") ----
    BOOL isPlaylistsRoot = isAtTabRoot &&
                           (CM6TitleMatchesPlaylistsScreen(vcTitle) ||
                            CM6TitleMatchesPlaylistsScreen(navTitle) ||
                            CM6TitleMatchesPlaylistsScreen(tabTitle));
    if (isPlaylistsRoot) {
        CM6PlaylistsOverlayView *plOv = objc_getAssociatedObject(stockTV, &kCM6PlaylistsOverlayKey);
        if (!plOv) {
            plOv = [[CM6PlaylistsOverlayView alloc] initWithFrame:stockTV.frame];
            plOv.stockTableView = stockTV;
            objc_setAssociatedObject(stockTV, &kCM6PlaylistsOverlayKey, plOv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [stockTV.superview addSubview:plOv];
        } else {
            plOv.stockTableView = stockTV;
            if (plOv.superview != stockTV.superview) {
                [stockTV.superview addSubview:plOv];
            }
        }
        if (!CGRectEqualToRect(plOv.frame, stockTV.frame)) {
            plOv.frame = stockTV.frame;
        }
        plOv.hidden = NO;
        if ([stockTV.superview.subviews lastObject] != plOv) {
            [stockTV.superview bringSubviewToFront:plOv];
        }
        NSInteger livePlRows = [plOv stockVisiblePlaylistRowCount];
        BOOL plCountChanged = (livePlRows >= 0 && plOv.playlists && livePlRows != (NSInteger)plOv.playlists.count);
        [plOv reloadPlaylistsIfNeeded:plCountChanged];
        return;
    }

    // ---- BRANCH 2: Artists Root Tab ("Nghe sy" / "Nghe si" / "Artists") ----
    BOOL isArtistsRoot = isAtTabRoot &&
                         (CM6TitleMatchesArtistsScreen(vcTitle) ||
                          CM6TitleMatchesArtistsScreen(navTitle) ||
                          CM6TitleMatchesArtistsScreen(tabTitle));
    if (isArtistsRoot) {
        CM6ArtistsOverlayView *arOv = objc_getAssociatedObject(stockTV, &kCM6ArtistsOverlayKey);
        if (!arOv) {
            arOv = [[CM6ArtistsOverlayView alloc] initWithFrame:stockTV.frame];
            arOv.stockTableView = stockTV;
            objc_setAssociatedObject(stockTV, &kCM6ArtistsOverlayKey, arOv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [stockTV.superview addSubview:arOv];
        } else {
            arOv.stockTableView = stockTV;
            if (arOv.superview != stockTV.superview) {
                [stockTV.superview addSubview:arOv];
            }
        }
        if (!CGRectEqualToRect(arOv.frame, stockTV.frame)) {
            arOv.frame = stockTV.frame;
        }
        arOv.hidden = NO;
        if ([stockTV.superview.subviews lastObject] != arOv) {
            [stockTV.superview bringSubviewToFront:arOv];
        }
        [arOv reloadArtistsIfNeeded:NO];
        return;
    }

    // ---- BRANCH 3: More Root Tab ("Them" / "More" / UIMoreListController) ----
    BOOL isMoreClass = (vcCls && [vcCls rangeOfString:@"MoreList" options:NSCaseInsensitiveSearch].location != NSNotFound);
    BOOL isMoreRoot = isMoreClass ||
                      (isAtTabRoot &&
                       (CM6TitleMatchesMoreScreen(vcTitle) ||
                        CM6TitleMatchesMoreScreen(navTitle) ||
                        CM6TitleMatchesMoreScreen(tabTitle)));
    if (isMoreRoot) {
        CM6MoreOverlayView *mOv = objc_getAssociatedObject(stockTV, &kCM6MoreOverlayKey);
        if (!mOv) {
            mOv = [[CM6MoreOverlayView alloc] initWithFrame:stockTV.frame];
            mOv.stockTableView = stockTV;
            objc_setAssociatedObject(stockTV, &kCM6MoreOverlayKey, mOv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [stockTV.superview addSubview:mOv];
        } else {
            mOv.stockTableView = stockTV;
            if (mOv.superview != stockTV.superview) {
                [stockTV.superview addSubview:mOv];
            }
        }
        if (!CGRectEqualToRect(mOv.frame, stockTV.frame)) {
            mOv.frame = stockTV.frame;
        }
        mOv.hidden = NO;
        if ([stockTV.superview.subviews lastObject] != mOv) {
            [stockTV.superview bringSubviewToFront:mOv];
        }
        [mOv reloadDashboardIfNeeded:NO];
        if (mOv.categories && mOv.categories.count > 0) {
            [mOv refreshTopSongsLightweight];
        }
        return;
    }

    // ---- BRANCH 4: Playlist Detail ("US-UK", "V-Pop", "Douyin", ...) ----
    MPMediaPlaylist *matchedPlaylist = nil;
    if (!isAtTabRoot &&
        (CM6TitleMatchesPlaylistsScreen(tabTitle) || CM6TitleMatchesPlaylistsScreen(backTitle)) &&
        activeTitle.length > 0 &&
        !CM6TitleMatchesPlaylistsScreen(activeTitle)) {
        matchedPlaylist = CM6FindPlaylistByName(activeTitle);
    }

    // ---- BRANCH 5: Songs Tab ("Bai hat" / "Songs" / "All Songs") ----
    BOOL isSongs = (matchedPlaylist != nil) ||
                   CM6TitleMatchesSongsScreen(vcTitle) ||
                   CM6TitleMatchesSongsScreen(navTitle) ||
                   (isAtTabRoot && CM6TitleMatchesSongsScreen(tabTitle));
    if (!isSongs) return;

    CM6SongsOverlayView *ov = objc_getAssociatedObject(stockTV, &kCM6SongsOverlayKey);
    BOOL needForceReload = NO;
    if (!ov) {
        ov = [[CM6SongsOverlayView alloc] initWithFrame:stockTV.frame];
        ov.stockTableView = stockTV;
        [ov configureForPlaylist:matchedPlaylist];
        objc_setAssociatedObject(stockTV, &kCM6SongsOverlayKey, ov, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [stockTV.superview addSubview:ov];
    } else {
        ov.stockTableView = stockTV;
        id oldPID = ov.targetPlaylist ? [ov.targetPlaylist valueForProperty:MPMediaPlaylistPropertyPersistentID] : nil;
        id newPID = matchedPlaylist ? [matchedPlaylist valueForProperty:MPMediaPlaylistPropertyPersistentID] : nil;
        BOOL playlistChanged = (oldPID == nil && newPID != nil) ||
                               (oldPID != nil && newPID == nil) ||
                               (oldPID != nil && newPID != nil && ![oldPID isEqual:newPID]);
        if (playlistChanged) {
            [ov configureForPlaylist:matchedPlaylist];
            needForceReload = YES;
        } else if (matchedPlaylist && ov.allEntries && matchedPlaylist.count != ov.allEntries.count) {
            needForceReload = YES;
        }
        if (ov.superview != stockTV.superview) {
            [stockTV.superview addSubview:ov];
        }
    }

    if (!CGRectEqualToRect(ov.frame, stockTV.frame)) {
        ov.frame = stockTV.frame;
    }
    ov.hidden = NO;
    if ([stockTV.superview.subviews lastObject] != ov) {
        [stockTV.superview bringSubviewToFront:ov];
    }
    if (!matchedPlaylist) {
        gCM6RootSongsOverlay = ov;
    }
    [ov reloadSongsIfNeeded:needForceReload];
    if (!matchedPlaylist && ov.allEntries && ov.allEntries.count > 0) {
        if (gCM6PendingShuffleAll) {
            gCM6PendingShuffleAll = NO;
            [ov triggerShuffleAll];
        } else if (gCM6PendingPlayPIDKey.length > 0) {
            NSString *pendingKey = [gCM6PendingPlayPIDKey copy];
            gCM6PendingPlayPIDKey = nil;
            [ov playSongByPIDKey:pendingKey];
        }
    }
}

static void CM6HideMoreOverlayForController(UIViewController *vc) {
    if (!vc || !vc.view) return;
    UITableView *stockTV = CM6FindStockTableViewInView(vc.view);
    if (!stockTV) return;
    CM6MoreOverlayView *mOv = objc_getAssociatedObject(stockTV, &kCM6MoreOverlayKey);
    if (mOv) mOv.hidden = YES;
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
    [tbc.view bringSubviewToFront:bar];
    gCM6MiniPlayerBar = bar;
    [bar startPolling];
    UIViewController *selVC = tbc.selectedViewController;
    if (selVC) {
        UIViewController *topVC = [selVC isKindOfClass:[UINavigationController class]]
            ? [(UINavigationController *)selVC topViewController]
            : selVC;
        CM6AttachSongsOverlayForController(topVC);
    }
}

// ============================================================================
// Hooks: UIViewController, UITabBarController & Universal UITableViewCell
// ============================================================================
static BOOL CM6IsOwnReuseIdentifier(NSString *rid) {
    return (rid.length >= 3 && [rid hasPrefix:@"CM6"]);
}

%hook UITableViewCell

- (void)layoutSubviews {
    %orig;
    if (!CM6IsOwnReuseIdentifier(self.reuseIdentifier) && !CM6IsInsideOwnOverlay(self)) {
        UITableView *tv = CM6FindTableViewForCell(self);
        if (!tv || !CM6TableHasOwnOverlay(tv)) {
            CM6EnsureClassHooked([self class]);
            CM6EnhanceMediaCell(self);
        }
    }
}

- (void)didMoveToSuperview {
    %orig;
    if (self.superview && !CM6IsOwnReuseIdentifier(self.reuseIdentifier) && !CM6IsInsideOwnOverlay(self)) {
        UITableView *tv = CM6FindTableViewForCell(self);
        if (!tv || !CM6TableHasOwnOverlay(tv)) {
            CM6EnhanceMediaCell(self);
        }
    }
}

- (void)prepareForReuse {
    %orig;
    if (!CM6IsOwnReuseIdentifier(self.reuseIdentifier) && !CM6IsInsideOwnOverlay(self)) {
        CM6ResetCellEnhancement(self);
    }
}

%end

%hook UIViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    CM6EnsureIPodUIHooksInstalled();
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
        CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
        if (bar) bar.hidden = YES;
        CM6AttachNowPlayingInfoOverlay(self);
    } else {
        CM6AttachSongsOverlayForController(self);
    }
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    CM6EnsureIPodUIHooksInstalled();
    if (CM6IsNowPlayingFrontController(self)) {
        CM6AttachNowPlayingOverlay(self, YES);
    } else if (CM6IsNowPlayingBackController(self)) {
        CM6AttachNowPlayingInfoOverlay(self);
    } else if ([self isKindOfClass:[UITabBarController class]]) {
        CM6AttachMiniPlayerBar((UITabBarController *)self);
    } else {
        if (!gCM6MiniPlayerBar && self.tabBarController) {
            CM6AttachMiniPlayerBar(self.tabBarController);
        }
        // Auto-exit native edit mode right when the Add Songs Picker dismisses back to Playlist Detail!
        NSNumber *autoFinish = objc_getAssociatedObject(self, &kCM6AutoFinishEditKey);
        if (autoFinish && [autoFinish boolValue] && self.isEditing && self.presentedViewController == nil) {
            objc_setAssociatedObject(self, &kCM6AutoFinishEditKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [self setEditing:NO animated:NO];
        }
        CM6AttachSongsOverlayForController(self);
        CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
        if (bar) [bar refreshState];
        CM6EnhanceVisibleMediaCellsInView(self.view);
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    if (CM6IsNowPlayingFrontController(self)) {
        CM6NowPlayingOverlayView *ov = objc_getAssociatedObject(self, &kCM6NowPlayingOverlayKey);
        if (ov) [ov stopTracking];
    } else if (CM6IsNowPlayingBackController(self)) {
        // Keep infoOv visible during the native iOS 6 3D flip-back animation (do NOT snap-hide or pop ov on top!)
        CM6NowPlayingOverlayView *ov = gCM6ActiveNowPlayingOverlay;
        if (ov && (!self.view || ![self.view isDescendantOfView:ov.superview])) {
            ov.hidden = NO;
            [ov refreshNowPlaying];
        }
        __weak UIViewController *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.62 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *ss = weakSelf;
            if (!ss || !ss.view || ss.view.window == nil) {
                if (ss) {
                    CM6NowPlayingInfoOverlayView *infoOv = objc_getAssociatedObject(ss, &kCM6NowPlayingInfoOverlayKey);
                    if (infoOv) infoOv.hidden = YES;
                }
                CM6NowPlayingOverlayView *frontOv = gCM6ActiveNowPlayingOverlay;
                if (frontOv && frontOv.window != nil) {
                    frontOv.hidden = NO;
                    [frontOv startTracking];
                }
            }
        });
    } else {
        CM6HideMoreOverlayForController(self);
    }
}

- (void)setEditing:(BOOL)editing animated:(BOOL)animated {
    %orig;
    if (!editing) {
        UIBarButtonItem *origRight = objc_getAssociatedObject(self, &kCM6SavedRightBarBtnKey);
        if (origRight) {
            self.navigationItem.rightBarButtonItem = origRight;
            objc_setAssociatedObject(self, &kCM6SavedRightBarBtnKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        __weak UIViewController *weakVC = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *svc = weakVC;
            if (!svc || !svc.view) return;
            UITableView *stv = CM6FindStockTableViewInView(svc.view);
            if (stv) {
                CM6SongsOverlayView *sgOv = objc_getAssociatedObject(stv, &kCM6SongsOverlayKey);
                if (sgOv && sgOv.suppressHideForInlineDelete) return;
            }
            CM6AttachSongsOverlayForController(svc);
            if (stv) {
                CM6SongsOverlayView *sgOv = objc_getAssociatedObject(stv, &kCM6SongsOverlayKey);
                if (sgOv && sgOv.targetPlaylist) {
                    NSNumber *pid = [sgOv.targetPlaylist valueForProperty:MPMediaPlaylistPropertyPersistentID];
                    MPMediaPlaylist *fresh = pid ? CM6FindPlaylistByPersistentID(pid) : nil;
                    [[CM6MediaCache sharedCache].playlistMosaicCache removeAllObjects];
                    [[CM6MediaCache sharedCache].playlistSubtitleCache removeAllObjects];
                    [[CM6MediaCache sharedCache].playlistCountCache removeAllObjects];
                    if (fresh) sgOv.targetPlaylist = fresh;
                    [sgOv configureForPlaylist:sgOv.targetPlaylist];
                    [sgOv reloadSongsIfNeeded:YES];
                }
            }
        });
    } else if (self.view) {
        UITableView *stv = CM6FindStockTableViewInView(self.view);
        if (stv) {
            CM6SongsOverlayView *sgOv = objc_getAssociatedObject(stv, &kCM6SongsOverlayKey);
            if (sgOv && !sgOv.suppressHideForInlineDelete) sgOv.hidden = YES;
        }
    }
}

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    if (CM6IsNowPlayingFrontController(self)) {
        CM6NowPlayingOverlayView *ov = objc_getAssociatedObject(self, &kCM6NowPlayingOverlayKey);
        if (ov && gCM6ActiveNowPlayingView == ov) {
            gCM6ActiveNowPlayingView = nil;
        }
        CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
        if (bar) [bar refreshState];
    } else if (CM6IsNowPlayingBackController(self)) {
        CM6NowPlayingInfoOverlayView *infoOv = objc_getAssociatedObject(self, &kCM6NowPlayingInfoOverlayKey);
        if (infoOv) infoOv.hidden = YES;
        CM6NowPlayingOverlayView *ov = gCM6ActiveNowPlayingOverlay;
        if (ov) {
            ov.hidden = NO;
            [ov startTracking];
        }
    }
}

%end

%hook UITabBarController

- (void)setSelectedViewController:(UIViewController *)selectedViewController {
    %orig;
    CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
    if (bar && bar.ownerTabBarController == self) {
        [bar refreshState];
    }
    if (selectedViewController) {
        UIViewController *topVC = [selectedViewController isKindOfClass:[UINavigationController class]]
            ? [(UINavigationController *)selectedViewController topViewController]
            : selectedViewController;
        CM6AttachSongsOverlayForController(topVC);
        if (selectedViewController.view) {
            CM6EnhanceVisibleMediaCellsInView(selectedViewController.view);
        }
    }
}

- (void)setSelectedIndex:(NSUInteger)selectedIndex {
    %orig;
    CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
    if (bar && bar.ownerTabBarController == self) {
        [bar refreshState];
    }
    UIViewController *selVC = self.selectedViewController;
    if (selVC) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *topVC = [selVC isKindOfClass:[UINavigationController class]]
                ? [(UINavigationController *)selVC topViewController]
                : selVC;
            CM6AttachSongsOverlayForController(topVC);
            if (selVC.view) CM6EnhanceVisibleMediaCellsInView(selVC.view);
            CM6MiniPlayerBar *b = gCM6MiniPlayerBar;
            if (b) [b refreshState];
        });
    }
}

%end

static UITextField *CM6FindTextFieldInView(UIView *root, int depth) {
    if (!root || depth > 5) return nil;
    if ([root isKindOfClass:[UITextField class]]) return (UITextField *)root;
    for (UIView *sub in root.subviews) {
        UITextField *hit = CM6FindTextFieldInView(sub, depth + 1);
        if (hit) return hit;
    }
    return nil;
}

static BOOL CM6ViewIsAncestorOf(UIView *possibleAnc, UIView *target) {
    if (!possibleAnc || !target || possibleAnc == target) return NO;
    UIView *cur = target.superview;
    int guard = 0;
    while (cur && guard < 8) {
        if (cur == possibleAnc) return YES;
        cur = cur.superview;
        guard++;
    }
    return NO;
}

%hook UIAlertView

- (void)layoutSubviews {
    %orig;
    // Modern-meets-Classic iOS 6 Pearl-Silver Alert Card
    // Completely removes stock dark-blue bubble AND the 2 black side bezel brackets behind UITextField!
    UIImageView *bgView = nil;
    NSMutableArray *buttons = [NSMutableArray array];
    UITextField *foundTF = CM6FindTextFieldInView(self, 0);

    for (UIView *sub in self.subviews) {
        if (sub.tag == 7401) continue;
        if ([sub isKindOfClass:[UIImageView class]]) {
            if (!bgView || (sub.bounds.size.width * sub.bounds.size.height > bgView.bounds.size.width * bgView.bounds.size.height)) {
                bgView = (UIImageView *)sub;
            }
            sub.hidden = YES;
        } else if ([sub isKindOfClass:[UILabel class]]) {
            UILabel *lbl = (UILabel *)sub;
            lbl.textColor = [UIColor colorWithRed:0.13f green:0.15f blue:0.18f alpha:1.0f];
            lbl.shadowColor = [UIColor colorWithWhite:1.0f alpha:0.90f];
            lbl.shadowOffset = CGSizeMake(0.0f, 0.5f);
        } else if ([sub isKindOfClass:[UIButton class]]) {
            [buttons addObject:sub];
        } else {
            NSString *cls = NSStringFromClass([sub class]);
            if (cls && [cls rangeOfString:@"Alert" options:NSCaseInsensitiveSearch].location != NSNotFound &&
                [cls rangeOfString:@"Button" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [buttons addObject:sub];
            } else if (sub == foundTF) {
                // Keep UITextField and its internal UIFieldEditor / placeholder label 100% visible!
            } else if (foundTF && CM6ViewIsAncestorOf(sub, foundTF)) {
                // Keep text-field ancestor visible, strip its dark border/bg & hide sibling black bezel views!
                sub.backgroundColor = [UIColor clearColor];
                sub.layer.borderWidth = 0.0f;
                for (UIView *child in sub.subviews) {
                    if (child != foundTF && !CM6ViewIsAncestorOf(child, foundTF)) {
                        child.hidden = YES;
                    }
                }
            } else if (foundTF && sub != foundTF) {
                // Hide any sibling stock dark frame / bezel container view (e.g. UITextField bezel wrapper)
                CGRect tfRect = [self convertRect:foundTF.bounds fromView:foundTF];
                if (CGRectIntersectsRect(CGRectInset(tfRect, -12.0f, -8.0f), sub.frame) ||
                    sub.frame.size.height <= 54.0f) {
                    sub.hidden = YES;
                }
            }
        }
    }

    if (foundTF) {
        // Strip every ancestor and internal rounded-rect bezel image so ZERO black side brackets remain!
        UIView *anc = foundTF.superview;
        int guard = 0;
        while (anc && anc != self && guard < 6) {
            anc.backgroundColor = [UIColor clearColor];
            anc.layer.borderWidth = 0.0f;
            for (UIView *sib in anc.subviews) {
                if (sib != foundTF && !CM6ViewIsAncestorOf(sib, foundTF)) {
                    sib.hidden = YES;
                }
            }
            anc = anc.superview;
            guard++;
        }
        for (UIView *tfSub in foundTF.subviews) {
            NSString *sc = NSStringFromClass([tfSub class]);
            if (sc && ([sc rangeOfString:@"Background" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                       [sc rangeOfString:@"Border" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
                tfSub.hidden = YES;
            } else {
                tfSub.hidden = NO;
            }
        }
        foundTF.background = nil;
        foundTF.disabledBackground = nil;
        foundTF.backgroundColor = [UIColor whiteColor];
        foundTF.textColor = [UIColor colorWithWhite:0.12f alpha:1.0f];
        foundTF.borderStyle = UITextBorderStyleNone;
        foundTF.layer.cornerRadius = 7.0f;
        foundTF.layer.borderWidth = 1.0f;
        foundTF.layer.borderColor = [UIColor colorWithRed:0.75f green:0.78f blue:0.83f alpha:1.0f].CGColor;
        foundTF.clipsToBounds = YES;
        if (!foundTF.leftView) {
            UIView *pad = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 10.0f, 20.0f)];
            foundTF.leftView = pad;
            foundTF.leftViewMode = UITextFieldViewModeAlways;
        }
    }

    CGRect refFrame = (bgView && bgView.bounds.size.width > 120.0f && bgView.bounds.size.height > 60.0f)
        ? bgView.frame
        : self.bounds;
    if (refFrame.size.width > 120.0f && refFrame.size.height > 60.0f) {
        UIImageView *card = (UIImageView *)[self viewWithTag:7401];
        if (!card) {
            card = [[UIImageView alloc] initWithImage:CM6AlertCardBgImage()];
            card.tag = 7401;
            card.userInteractionEnabled = NO;
            card.layer.shadowColor = [UIColor blackColor].CGColor;
            card.layer.shadowOpacity = 0.30f;
            card.layer.shadowRadius = 10.0f;
            card.layer.shadowOffset = CGSizeMake(0.0f, 4.0f);
            [self insertSubview:card atIndex:0];
        }
        CGRect cardRect = CGRectInset(refFrame, 1.0f, 1.0f);
        if (!CGRectEqualToRect(card.frame, cardRect)) {
            card.frame = cardRect;
            card.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:card.bounds cornerRadius:11.0f].CGPath;
        }
    }

    for (NSUInteger i = 0; i < buttons.count; i++) {
        id bObj = [buttons objectAtIndex:i];
        if (![bObj isKindOfClass:[UIButton class]]) continue;
        UIButton *btn = (UIButton *)bObj;
        NSString *bt = [btn titleForState:UIControlStateNormal];
        BOOL isCancel = (bt && ([bt caseInsensitiveCompare:@"H\u1ee7y"] == NSOrderedSame ||
                                [bt caseInsensitiveCompare:@"Cancel"] == NSOrderedSame));
        BOOL isPrimary = (!isCancel && (buttons.count == 1 || i == buttons.count - 1));
        int btnStyle = isPrimary ? 2 : 0;
        [btn setBackgroundImage:CM6StyledButtonBgImage(btnStyle, NO) forState:UIControlStateNormal];
        [btn setBackgroundImage:CM6StyledButtonBgImage(btnStyle, YES) forState:UIControlStateHighlighted];
        btn.clipsToBounds = NO;
        btn.layer.shadowColor = [UIColor blackColor].CGColor;
        btn.layer.shadowOpacity = isPrimary ? 0.16f : 0.08f;
        btn.layer.shadowRadius = 2.0f;
        btn.layer.shadowOffset = CGSizeMake(0.0f, 1.0f);
        if (btn.bounds.size.width > 20.0f && btn.bounds.size.height > 12.0f) {
            btn.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:btn.bounds cornerRadius:7.0f].CGPath;
        }
        if (isPrimary) {
            [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
            [btn setTitleColor:[UIColor colorWithWhite:0.90f alpha:1.0f] forState:UIControlStateHighlighted];
            [btn setTitleShadowColor:[UIColor colorWithWhite:0.0f alpha:0.45f] forState:UIControlStateNormal];
            btn.titleLabel.shadowOffset = CGSizeMake(0.0f, -0.5f);
        } else {
            [btn setTitleColor:[UIColor colorWithRed:0.18f green:0.20f blue:0.24f alpha:1.0f] forState:UIControlStateNormal];
            [btn setTitleColor:[UIColor colorWithWhite:0.10f alpha:1.0f] forState:UIControlStateHighlighted];
            [btn setTitleShadowColor:[UIColor colorWithWhite:1.0f alpha:0.85f] forState:UIControlStateNormal];
            btn.titleLabel.shadowOffset = CGSizeMake(0.0f, 0.5f);
        }
    }
}

%end

%hook UITableView

- (void)reloadData {
    %orig;
    if (!CM6IsInsideOwnOverlay(self) && !CM6TableHasOwnOverlay(self)) {
        __weak UITableView *weakTV = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            UITableView *st = weakTV;
            if (st && st.window && !CM6TableHasOwnOverlay(st)) {
                CM6EnhanceVisibleMediaCellsInView(st);
            }
        });
    }
}

%end

// ============================================================================
// Dynamic iPodUI & MediaPlayer Hooks (Installed Eagerly or Lazily on Load!)
// ============================================================================
%group MediaEntityCfgHooks

%hook IUMediaEntityCellConfiguration

- (void)configureForEntity:(id)entity query:(id)query entityIndex:(unsigned int)index entityCount:(unsigned int)count {
    %orig;
    if (entity) {
        objc_setAssociatedObject(self, &kCM6CfgEntityKey, entity, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

%end

%end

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

- (void)setConfiguration:(id)cfg needsDisplay:(BOOL)needsDisplay {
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

- (void)setConfiguration:(id)cfg needsDisplay:(BOOL)needsDisplay {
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

- (void)togglePlayback {
    CM6CapturePlayer(self);
    %orig;
}

- (void)setCurrentTime:(double)time {
    CM6CapturePlayer(self);
    %orig;
}

- (void)changePlaybackIndexBy:(int)delta {
    CM6CapturePlayer(self);
    %orig;
}

%end

%end

static void CM6EnsureIPodUIHooksInstalled(void) {
    if (!gCM6MediaCfgHooksInited) {
        Class cfgCls = objc_getClass("IUMediaEntityCellConfiguration");
        if (cfgCls != Nil && [cfgCls instancesRespondToSelector:@selector(configureForEntity:query:entityIndex:entityCount:)]) {
            gCM6MediaCfgHooksInited = YES;
            %init(MediaEntityCfgHooks);
        }
    }
    if (!gCM6IUMediaCellHooked) {
        Class iuMedia = objc_getClass("IUMediaTableCell");
        if (iuMedia != Nil) {
            gCM6IUMediaCellHooked = YES;
            if (!gCM6HookedCellClasses) gCM6HookedCellClasses = [NSMutableSet set];
            [gCM6HookedCellClasses addObject:@"IUMediaTableCell"];
            %init(IPodUIHooks);
        }
    }
    if (!gCM6IUTableCellHooked) {
        Class iuTable = objc_getClass("IUTableCell");
        if (iuTable != Nil) {
            gCM6IUTableCellHooked = YES;
            if (!gCM6HookedCellClasses) gCM6HookedCellClasses = [NSMutableSet set];
            [gCM6HookedCellClasses addObject:@"IUTableCell"];
            %init(IUTableCellFallbackHooks);
        }
    }
}

// ============================================================================
// Constructor: Initialize Proven Hooks + Real-Time Notification Capture
// ============================================================================
%ctor {
    %init;
    CM6EnsureIPodUIHooksInstalled();
    if (objc_getClass("MPAVController") != Nil) {
        %init(MPAVHooks);
    }

    // Pre-warm public songsQuery index in background so "Bai hat" thumbnails appear instantaneously
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[CM6MediaCache sharedCache] ensureSongIndexLoaded];
    });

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
    [nc addObserverForName:@"MPAVControllerRateDidChangeNotification"
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    CM6CapturePlayer(note.object);
                    CM6MiniPlayerBar *bar = gCM6MiniPlayerBar;
                    if (bar) [bar refreshState];
                }];
}
