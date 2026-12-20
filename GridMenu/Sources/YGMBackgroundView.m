#import "YGMBackgroundView.h"
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#import "YGMDefines.h"

@interface YGMBackgroundView ()
@property (nonatomic, strong) UIView *scrimView;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) AVQueuePlayer *queuePlayer;
@property (nonatomic, strong) AVPlayerLooper *looper;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, copy) NSString *currentKind;
@end

@implementation YGMBackgroundView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.clipsToBounds = YES;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        _scrimAlpha = 0.35;
        _playbackActive = YES;
        _scrimView = [[UIView alloc] initWithFrame:self.bounds];
        _scrimView.userInteractionEnabled = NO;
        _scrimView.backgroundColor = YGMHexColor(kYGMPaperBG, _scrimAlpha);
        [self addSubview:_scrimView];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(onAppBackground) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [nc addObserver:self selector:@selector(onAppForeground) name:UIApplicationWillEnterForegroundNotification object:nil];
        [nc addObserver:self selector:@selector(onAppForeground) name:UIApplicationDidBecomeActiveNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_queuePlayer pause];
    _playerLayer.player = nil;
    _looper = nil;
    _queuePlayer = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.scrimView.frame = self.bounds;
    self.imageView.frame = self.bounds;
    self.playerLayer.frame = self.bounds;
}

#pragma mark - 状态

- (void)setScrimAlpha:(CGFloat)scrimAlpha {
    if (scrimAlpha < 0.0) scrimAlpha = 0.0;
    if (scrimAlpha > 0.8) scrimAlpha = 0.8;
    _scrimAlpha = scrimAlpha;
    self.scrimView.backgroundColor = YGMHexColor(kYGMPaperBG, scrimAlpha);
}

- (void)setPlaybackActive:(BOOL)active {
    _playbackActive = active;
    if (!self.queuePlayer) {
        return;
    }
    if (active && self.window && !self.hidden) {
        [self.queuePlayer play];
    } else {
        [self.queuePlayer pause];
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.queuePlayer) {
        return;
    }
    if (self.window && self.playbackActive && !self.hidden) {
        [self.queuePlayer play];
    } else {
        [self.queuePlayer pause];
    }
}

- (void)onAppBackground {
    [self.queuePlayer pause];
}

- (void)onAppForeground {
    if (self.queuePlayer && self.playbackActive && self.window && !self.hidden) {
        [self.queuePlayer play];
    }
}

- (void)teardown {
    [self.queuePlayer pause];
    self.playerLayer.player = nil;
    [self.playerLayer removeFromSuperlayer];
    self.playerLayer = nil;
    self.looper = nil;
    self.queuePlayer = nil;
    self.imageView.image = nil;
    [self.imageView removeFromSuperview];
    self.imageView = nil;
    self.currentKind = nil;
}

#pragma mark - 加载

- (BOOL)loadBackgroundAtPath:(NSString *)path kind:(NSString *)kind {
    [self teardown];
    if (path.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        return NO;
    }
    if ([kind isEqualToString:@"video"]) {
        NSURL *url = [NSURL fileURLWithPath:path];
        AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
        if (!item) {
            YGMLog(@"背景视频创建失败：%@", path.lastPathComponent);
            return NO;
        }
        AVQueuePlayer *player = [AVQueuePlayer queuePlayerWithItems:@[item]];
        player.muted = YES;
        player.volume = 0.0;
        player.actionAtItemEnd = AVPlayerActionAtItemEndAdvance;
        if (@available(iOS 10.0, *)) {
            player.automaticallyWaitsToMinimizeStalling = NO;
        }
        AVPlayerLooper *looper = [AVPlayerLooper playerLooperWithPlayer:player templateItem:item];
        AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
        layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        layer.frame = self.bounds;
        [self.layer insertSublayer:layer atIndex:0];

        self.queuePlayer = player;
        self.looper = looper;
        self.playerLayer = layer;
        self.currentKind = @"video";
        if (self.playbackActive && self.window && !self.hidden) {
            [player play];
        }
        YGMLog(@"已加载背景视频：%@（静音循环）", path.lastPathComponent);
        return YES;
    }

    BOOL gif = [kind isEqualToString:@"gif"];
    UIImage *image = gif ? [self decodeAnimatedGIFAtPath:path maxPixel:700 maxFrames:72]
                         : [self decodeStaticImageAtPath:path maxPixel:2048];
    if (!image) {
        YGMLog(@"背景图片解码失败：%@", path.lastPathComponent);
        return NO;
    }
    UIImageView *iv = [[UIImageView alloc] initWithFrame:self.bounds];
    iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.clipsToBounds = YES;
    iv.userInteractionEnabled = NO;
    iv.image = image;
    [self insertSubview:iv belowSubview:self.scrimView];
    self.imageView = iv;
    self.currentKind = gif ? @"gif" : @"image";
    YGMLog(@"已加载背景%@：%@（%@）", gif ? @"GIF" : @"图片", path.lastPathComponent,
           gif ? [NSString stringWithFormat:@"%lu 帧", (unsigned long)image.images.count] : [NSString stringWithFormat:@"%.0fx%.0f", image.size.width, image.size.height]);
    return YES;
}

#pragma mark - 图片 / GIF 解码

- (UIImage *)decodeStaticImageAtPath:(NSString *)path maxPixel:(CGFloat)maxPixel {
    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!src) {
        return nil;
    }
    NSDictionary *opts = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize : @(maxPixel),
        (id)kCGImageSourceCreateThumbnailWithTransform : @YES,
        (id)kCGImageSourceShouldCacheImmediately : @YES,
    };
    CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)opts);
    CFRelease(src);
    if (!cg) {
        return nil;
    }
    UIImage *image = [UIImage imageWithCGImage:cg scale:1.0 orientation:UIImageOrientationUp];
    CGImageRelease(cg);
    return image;
}

- (UIImage *)decodeAnimatedGIFAtPath:(NSString *)path maxPixel:(CGFloat)maxPixel maxFrames:(NSUInteger)maxFrames {
    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!src) {
        return nil;
    }
    size_t count = CGImageSourceGetCount(src);
    if (count <= 1) {
        CFRelease(src);
        return [self decodeStaticImageAtPath:path maxPixel:2048];
    }
    NSUInteger stride = (NSUInteger)MAX(1.0, ceil((double)count / (double)MAX((NSUInteger)1, maxFrames)));
    NSMutableArray<UIImage *> *frames = [NSMutableArray array];
    NSTimeInterval total = 0.0;
    NSDictionary *opts = @{
        (id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize : @(maxPixel),
        (id)kCGImageSourceCreateThumbnailWithTransform : @YES,
        (id)kCGImageSourceShouldCacheImmediately : @YES,
    };
    for (size_t i = 0; i < count; i += stride) {
        CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, i, (__bridge CFDictionaryRef)opts);
        if (!cg) {
            continue;
        }
        UIImage *frame = [UIImage imageWithCGImage:cg scale:1.0 orientation:UIImageOrientationUp];
        CGImageRelease(cg);
        if (!frame) {
            continue;
        }
        NSTimeInterval delay = 0.08;
        NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, i, NULL));
        NSDictionary *gifDict = props != nil ? props[(NSString *)kCGImagePropertyGIFDictionary] : nil;
        if ([gifDict isKindOfClass:[NSDictionary class]]) {
            NSNumber *d = gifDict[(NSString *)kCGImagePropertyGIFUnclampedDelayTime];
            if (!d) {
                d = gifDict[(NSString *)kCGImagePropertyGIFDelayTime];
            }
            if ([d isKindOfClass:[NSNumber class]] && d.doubleValue > 0.01) {
                delay = d.doubleValue;
            }
        }
        delay = MAX(0.02, MIN(0.2, delay * (double)stride));
        [frames addObject:frame];
        total += delay;
    }
    CFRelease(src);
    if (frames.count == 0) {
        return nil;
    }
    if (frames.count == 1) {
        return frames.firstObject;
    }
    return [UIImage animatedImageWithImages:frames duration:MAX(0.1, total)];
}

@end