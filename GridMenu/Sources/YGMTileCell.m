#import "YGMTileCell.h"
#import "YGMDefines.h"
#import "YGMAssets.h"

@interface YGMTileCell ()
@property (nonatomic, strong) UIImageView *artView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong, readwrite) YGMAppItem *appItem;
@property (nonatomic, strong) UIContextMenuInteraction *menuInteraction;
@end

@implementation YGMTileCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];

        _artView = [[UIImageView alloc] init];
        _artView.contentMode = UIViewContentModeScaleAspectFit;
        _artView.userInteractionEnabled = NO;
        [self.contentView addSubview:_artView];

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        _iconView.clipsToBounds = YES;
        _iconView.layer.cornerCurve = kCACornerCurveContinuous;
        _iconView.layer.borderWidth = 0.8;
        _iconView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
        _iconView.userInteractionEnabled = NO;
        [self.contentView addSubview:_iconView];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
        _nameLabel.textColor = YGMHexColor(kYGMPaperText, 1.0);
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_nameLabel];
    }
    return self;
}

- (void)attachContextMenuDelegate:(id<UIContextMenuInteractionDelegate>)delegate {
    // UIContextMenuInteraction.delegate 是只读属性，复用单元格时直接重建交互
    if (self.menuInteraction) {
        if (self.menuInteraction.delegate == delegate) {
            return;
        }
        [self.contentView removeInteraction:self.menuInteraction];
        self.menuInteraction = nil;
    }
    self.menuInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:delegate];
    [self.contentView addInteraction:self.menuInteraction];
}

- (void)configureWithApp:(YGMAppItem *)app characterIndex:(NSUInteger)charIndex showName:(BOOL)showName {
    self.appItem = app;
    self.artView.image = YGMAssetImage(charIndex);
    self.iconView.image = app.icon;
    self.nameLabel.text = app.name;
    self.nameLabel.hidden = !showName;
    [self setNeedsLayout];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.artView.image = nil;
    self.iconView.image = nil;
    self.nameLabel.text = nil;
    self.alpha = 1.0;
    self.transform = CGAffineTransformIdentity;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = MIN(self.contentView.bounds.size.width, self.contentView.bounds.size.height);
    CGFloat x = floor((self.contentView.bounds.size.width - w) / 2.0);
    self.artView.frame = CGRectMake(x, 0, w, w);

    CGFloat slotW = w * kYGMSlotW;
    CGFloat slotH = w * kYGMSlotH;
    self.iconView.frame = CGRectMake(x + w * kYGMSlotX, w * kYGMSlotY, slotW, slotH);
    self.iconView.layer.cornerRadius = slotW * kYGMSlotCornerRatio;

    self.nameLabel.frame = CGRectMake(0, w + 4.0, self.contentView.bounds.size.width, 17.0);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    // 交给系统长按抬升预览，这里只做轻微变淡，避免和系统动画叠加缩放
    [UIView animateWithDuration:0.12 animations:^{
        self.alpha = highlighted ? 0.88 : 1.0;
    }];
}

@end