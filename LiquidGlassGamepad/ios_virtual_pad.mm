extern "C" void ctrl_log(const char *fmt, ...);
#include <TargetConditionals.h>
#if TARGET_OS_IOS
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include <SDL.h>
#include <SDL_syswm.h>
extern "C" void pmenu_toggle(void);
extern "C" void mkb_add_touch_look(long dx, long dy);
extern "C" int pmenu_is_open(void);
#include <atomic>
#include <cstring>
#include <cmath>

static std::atomic<uint16_t> g_buttons{0};
static std::atomic<uint8_t> g_lt{0}, g_rt{0};
static std::atomic<int16_t> g_lx{0}, g_ly{0}, g_rx{0}, g_ry{0};
static std::atomic<uint32_t> g_packet{1};
static std::atomic<bool> g_active{true};

static float g_sensitivity = 1.0f;
static NSInteger g_layoutMode = 1;
static BOOL g_editMode = NO;

typedef NS_ENUM(NSInteger, VPadIconType) {
    VPadIconNone = 0, VPadIconFire, VPadIconScope, VPadIconReload,
    VPadIconStanceUp, VPadIconStanceDown, VPadIconLeanLeft, VPadIconLeanRight,
    VPadIconAction, VPadIconInventory, VPadIconVision, VPadIconOrder,
    VPadIconMap, VPadIconFireMode, VPadIconRegroup
};

static void (^g_onSelectControl)(UIView *ctrl) = nil;

@interface LiquidGlassButton : UIView
@property (nonatomic, copy) NSString *ctrlId;
@property (nonatomic, assign) uint16_t buttonMask;
@property (nonatomic, assign) BOOL isLT, isRT;
@property (nonatomic, assign) VPadIconType iconType;
@property (nonatomic, copy) void (^onTap)(void);
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) CALayer *innerRimLayer;
@property (nonatomic, strong) UILabel *titleLabel, *subLabel;
@property (nonatomic, strong) CAShapeLayer *iconLayer;
@property (nonatomic, strong) UITouch *activeTouch;
@property (nonatomic, assign) CGPoint dragStartCenter, dragStartTouch;
@end

@implementation LiquidGlassButton
- (instancetype)initWithFrame:(CGRect)frame ctrlId:(NSString *)cid title:(NSString *)title subTitle:(NSString *)sub icon:(VPadIconType)icon accent:(UIColor *)accent cornerRadius:(CGFloat)radius {
    (void)accent;
    if ((self = [super initWithFrame:frame])) {
        _ctrlId = cid; _iconType = icon;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = YES; self.multipleTouchEnabled = YES; self.alpha = 0.92;
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.35;
        self.layer.shadowRadius = 6.0;
        self.layer.shadowOffset = CGSizeMake(0, 2);

        _blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        _blurView.frame = self.bounds;
        _blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _blurView.layer.cornerRadius = radius; _blurView.clipsToBounds = YES; _blurView.userInteractionEnabled = NO;
        _blurView.layer.borderWidth = (icon == VPadIconFire) ? 1.75 : 1.25;
        _blurView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:(icon == VPadIconFire ? 0.52 : 0.36)].CGColor;
        [self addSubview:_blurView];

        UIView *tint = [[UIView alloc] initWithFrame:self.bounds];
        tint.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        tint.backgroundColor = [UIColor colorWithWhite:1.0 alpha:(icon == VPadIconFire ? 0.12 : 0.07)];
        tint.userInteractionEnabled = NO;
        [_blurView.contentView addSubview:tint];

        _innerRimLayer = [CALayer layer];
        _innerRimLayer.frame = CGRectInset(self.bounds, 2.5, 2.5);
        _innerRimLayer.cornerRadius = MAX(2.0, radius - 2.5);
        _innerRimLayer.borderWidth = 0.75;
        _innerRimLayer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
        [_blurView.contentView.layer addSublayer:_innerRimLayer];

        UIColor *whiteInk = [UIColor colorWithWhite:1.0 alpha:0.95];
        if (icon != VPadIconNone) {
            _iconLayer = [CAShapeLayer layer];
            _iconLayer.strokeColor = whiteInk.CGColor;
            _iconLayer.fillColor = [UIColor clearColor].CGColor;
            _iconLayer.lineWidth = (icon == VPadIconFire) ? 2.3 : 2.0;
            _iconLayer.lineCap = kCALineCapRound; _iconLayer.lineJoin = kCALineJoinRound;
            [self.layer addSublayer:_iconLayer];
            if (sub.length > 0) {
                _subLabel = [[UILabel alloc] initWithFrame:CGRectZero];
                _subLabel.text = sub; _subLabel.textAlignment = NSTextAlignmentCenter;
                _subLabel.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightSemibold];
                _subLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.65];
                [self addSubview:_subLabel];
            }
            [self updateIconPath];
        } else {
            _titleLabel = [[UILabel alloc] initWithFrame:self.bounds];
            _titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            _titleLabel.text = title; _titleLabel.textAlignment = NSTextAlignmentCenter;
            _titleLabel.font = [UIFont systemFontOfSize:(radius > 18 ? 15 : 12.5) weight:UIFontWeightBold];
            _titleLabel.textColor = whiteInk;
            [self addSubview:_titleLabel];
        }
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _innerRimLayer.frame = CGRectInset(self.bounds, 2.5, 2.5);
    _innerRimLayer.cornerRadius = MAX(2.0, _blurView.layer.cornerRadius - 2.5);
    if (_iconLayer) [self updateIconPath];
}

- (void)updateIconPath {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat cyOffset = _subLabel ? -3.5 : 0.0;
    CGFloat cx = w * 0.5, cy = h * 0.5 + cyOffset, s = MIN(w, h) * 0.255;
    if (_subLabel) _subLabel.frame = CGRectMake(2, h - 14, w - 4, 11);
    _iconLayer.frame = self.bounds;
    UIBezierPath *p = [UIBezierPath bezierPath];
    _iconLayer.fillColor = [UIColor clearColor].CGColor;

    switch (_iconType) {
        case VPadIconFire: {
            CGFloat bw = s * 0.56, bh = s * 1.15;
            [p moveToPoint:CGPointMake(cx - bw, cy + bh)]; [p addLineToPoint:CGPointMake(cx - bw, cy - bh * 0.15)];
            [p addQuadCurveToPoint:CGPointMake(cx, cy - bh * 1.15) controlPoint:CGPointMake(cx - bw, cy - bh * 0.75)];
            [p addQuadCurveToPoint:CGPointMake(cx + bw, cy - bh * 0.15) controlPoint:CGPointMake(cx + bw, cy - bh * 0.75)];
            [p addLineToPoint:CGPointMake(cx + bw, cy + bh)]; [p closePath];
            [p moveToPoint:CGPointMake(cx - bw, cy + bh * 0.58)]; [p addLineToPoint:CGPointMake(cx + bw, cy + bh * 0.58)];
            [p moveToPoint:CGPointMake(cx - bw, cy - bh * 0.10)]; [p addLineToPoint:CGPointMake(cx + bw, cy - bh * 0.10)];
            _iconLayer.fillColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
            break;
        }
        case VPadIconScope: {
            CGFloat r = s * 0.95;
            [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - r, cy - r, r * 2, r * 2)]];
            [p moveToPoint:CGPointMake(cx - r * 1.32, cy)]; [p addLineToPoint:CGPointMake(cx - r * 0.42, cy)];
            [p moveToPoint:CGPointMake(cx + r * 0.42, cy)]; [p addLineToPoint:CGPointMake(cx + r * 1.32, cy)];
            [p moveToPoint:CGPointMake(cx, cy - r * 1.32)]; [p addLineToPoint:CGPointMake(cx, cy - r * 0.42)];
            [p moveToPoint:CGPointMake(cx, cy + r * 0.42)]; [p addLineToPoint:CGPointMake(cx, cy + r * 1.32)];
            [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - 1.5, cy - 1.5, 3.0, 3.0)]];
            break;
        }
        case VPadIconReload: {
            CGFloat mw = s * 0.55, mh = s * 0.95, ar = s * 1.18;
            [p moveToPoint:CGPointMake(cx - mw * 0.7, cy - mh * 0.75)]; [p addLineToPoint:CGPointMake(cx + mw * 0.85, cy - mh * 0.75)];
            [p addLineToPoint:CGPointMake(cx + mw * 0.55, cy + mh * 0.85)]; [p addLineToPoint:CGPointMake(cx - mw * 1.0, cy + mh * 0.65)]; [p closePath];
            [p moveToPoint:CGPointMake(cx - ar * 0.85, cy - ar * 0.55)];
            [p addArcWithCenter:CGPointMake(cx, cy) radius:ar startAngle:(CGFloat)(M_PI * 1.18) endAngle:(CGFloat)(M_PI * 1.85) clockwise:YES];
            [p addLineToPoint:CGPointMake(cx + ar * 0.62, cy - ar * 0.78)];
            [p moveToPoint:CGPointMake(cx + ar * 0.88, cy - ar * 0.45)]; [p addLineToPoint:CGPointMake(cx + ar * 0.88, cy - ar * 0.82)];
            break;
        }
        case VPadIconStanceUp: {
            [p moveToPoint:CGPointMake(cx - s * 0.75, cy + s * 0.25)]; [p addLineToPoint:CGPointMake(cx, cy - s * 0.55)]; [p addLineToPoint:CGPointMake(cx + s * 0.75, cy + s * 0.25)];
            [p moveToPoint:CGPointMake(cx - s * 0.55, cy + s * 0.80)]; [p addLineToPoint:CGPointMake(cx, cy + s * 0.20)]; [p addLineToPoint:CGPointMake(cx + s * 0.55, cy + s * 0.80)];
            break;
        }
        case VPadIconStanceDown: {
            [p moveToPoint:CGPointMake(cx - s * 0.75, cy - s * 0.25)]; [p addLineToPoint:CGPointMake(cx, cy + s * 0.55)]; [p addLineToPoint:CGPointMake(cx + s * 0.75, cy - s * 0.25)];
            [p moveToPoint:CGPointMake(cx - s * 0.55, cy - s * 0.80)]; [p addLineToPoint:CGPointMake(cx, cy - s * 0.20)]; [p addLineToPoint:CGPointMake(cx + s * 0.55, cy - s * 0.80)];
            break;
        }
        case VPadIconLeanLeft: {
            [p moveToPoint:CGPointMake(cx + s * 0.55, cy + s * 0.75)]; [p addQuadCurveToPoint:CGPointMake(cx - s * 0.55, cy - s * 0.35) controlPoint:CGPointMake(cx + s * 0.45, cy - s * 0.25)];
            [p moveToPoint:CGPointMake(cx - s * 0.15, cy - s * 0.75)]; [p addLineToPoint:CGPointMake(cx - s * 0.65, cy - s * 0.35)]; [p addLineToPoint:CGPointMake(cx - s * 0.20, cy + s * 0.05)];
            break;
        }
        case VPadIconLeanRight: {
            [p moveToPoint:CGPointMake(cx - s * 0.55, cy + s * 0.75)]; [p addQuadCurveToPoint:CGPointMake(cx + s * 0.55, cy - s * 0.35) controlPoint:CGPointMake(cx - s * 0.45, cy - s * 0.25)];
            [p moveToPoint:CGPointMake(cx + s * 0.15, cy - s * 0.75)]; [p addLineToPoint:CGPointMake(cx + s * 0.65, cy - s * 0.35)]; [p addLineToPoint:CGPointMake(cx + s * 0.20, cy + s * 0.05)];
            break;
        }
        case VPadIconAction: {
            [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - s * 0.65, cy - s * 0.65, s * 1.3, s * 1.3) cornerRadius:4.0]];
            [p moveToPoint:CGPointMake(cx, cy - s * 0.32)]; [p addLineToPoint:CGPointMake(cx, cy + s * 0.32)];
            [p moveToPoint:CGPointMake(cx - s * 0.32, cy)]; [p addLineToPoint:CGPointMake(cx + s * 0.32, cy)];
            break;
        }
        case VPadIconInventory: {
            [p moveToPoint:CGPointMake(cx - s * 0.85, cy - s * 0.30)]; [p addLineToPoint:CGPointMake(cx + s * 0.85, cy - s * 0.30)]; [p addLineToPoint:CGPointMake(cx + s * 0.45, cy - s * 0.68)];
            [p moveToPoint:CGPointMake(cx + s * 0.85, cy + s * 0.30)]; [p addLineToPoint:CGPointMake(cx - s * 0.85, cy + s * 0.30)]; [p addLineToPoint:CGPointMake(cx - s * 0.45, cy + s * 0.68)];
            break;
        }
        case VPadIconVision: {
            [p moveToPoint:CGPointMake(cx - s * 1.0, cy)]; [p addQuadCurveToPoint:CGPointMake(cx + s * 1.0, cy) controlPoint:CGPointMake(cx, cy - s * 0.95)];
            [p addQuadCurveToPoint:CGPointMake(cx - s * 1.0, cy) controlPoint:CGPointMake(cx, cy + s * 0.95)];
            [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - s * 0.34, cy - s * 0.34, s * 0.68, s * 0.68)]];
            break;
        }
        case VPadIconOrder: {
            [p moveToPoint:CGPointMake(cx - s * 0.55, cy + s * 0.85)]; [p addLineToPoint:CGPointMake(cx - s * 0.55, cy - s * 0.85)];
            [p addLineToPoint:CGPointMake(cx + s * 0.75, cy - s * 0.45)]; [p addLineToPoint:CGPointMake(cx - s * 0.55, cy - s * 0.05)];
            break;
        }
        case VPadIconMap: {
            [p moveToPoint:CGPointMake(cx - s * 0.85, cy - s * 0.55)]; [p addLineToPoint:CGPointMake(cx - s * 0.28, cy - s * 0.75)];
            [p addLineToPoint:CGPointMake(cx + s * 0.28, cy - s * 0.55)]; [p addLineToPoint:CGPointMake(cx + s * 0.85, cy - s * 0.75)];
            [p addLineToPoint:CGPointMake(cx + s * 0.85, cy + s * 0.55)]; [p addLineToPoint:CGPointMake(cx + s * 0.28, cy + s * 0.75)];
            [p addLineToPoint:CGPointMake(cx - s * 0.28, cy + s * 0.55)]; [p addLineToPoint:CGPointMake(cx - s * 0.85, cy + s * 0.75)]; [p closePath];
            break;
        }
        case VPadIconFireMode: {
            for (int i = -1; i <= 1; i++) { CGFloat ox = cx + i * (s * 0.55); [p moveToPoint:CGPointMake(ox, cy - s * 0.65)]; [p addLineToPoint:CGPointMake(ox, cy + s * 0.65)]; }
            break;
        }
        case VPadIconRegroup: {
            [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - s * 0.65, cy - s * 0.65, s * 0.55, s * 0.55)]];
            [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx + s * 0.10, cy - s * 0.65, s * 0.55, s * 0.55)]];
            [p moveToPoint:CGPointMake(cx - s * 0.85, cy + s * 0.65)]; [p addQuadCurveToPoint:CGPointMake(cx - s * 0.05, cy + s * 0.65) controlPoint:CGPointMake(cx - s * 0.45, cy + s * 0.05)];
            [p moveToPoint:CGPointMake(cx + s * 0.05, cy + s * 0.65)]; [p addQuadCurveToPoint:CGPointMake(cx + s * 0.85, cy + s * 0.65) controlPoint:CGPointMake(cx + s * 0.45, cy + s * 0.05)];
            break;
        }
        default: break;
    }
    _iconLayer.path = p.CGPath;
}

static void ios_vpad_sync_keys(uint16_t btns, uint8_t lt, uint8_t rt, int16_t lx, int16_t ly);
- (void)setPressed:(BOOL)pressed {
    [UIView animateWithDuration:0.07 animations:^{
        self.transform = pressed ? CGAffineTransformMakeScale(0.91, 0.91) : CGAffineTransformIdentity;
        self.blurView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:(pressed ? 0.92 : (self.iconType == VPadIconFire ? 0.52 : 0.36))].CGColor;
        self.innerRimLayer.borderColor = [UIColor colorWithWhite:1.0 alpha:(pressed ? 0.45 : 0.18)].CGColor;
        self.alpha = pressed ? 1.0 : 0.92;
    }];
    if (pressed) {
        @try { UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:(_isRT ? UIImpactFeedbackStyleMedium : UIImpactFeedbackStyleLight)]; [gen prepare]; [gen impactOccurred]; } @catch (id e) {}
        if (_onTap) _onTap();
    }
    if (_isLT) g_lt.store(pressed ? 255 : 0);
    else if (_isRT) g_rt.store(pressed ? 255 : 0);
    else if (_buttonMask) {
        uint16_t mask = _buttonMask;
        if (pressed) {
            uint16_t nb = (uint16_t)(g_buttons.fetch_or(mask) | mask);
            ios_vpad_sync_keys(nb, g_lt.load(), g_rt.load(), g_lx.load(), g_ly.load());
        } else {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.09 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                uint16_t nb = (uint16_t)(g_buttons.fetch_and((uint16_t)~mask) & ~mask);
                ios_vpad_sync_keys(nb, g_lt.load(), g_rt.load(), g_lx.load(), g_ly.load());
                g_packet.fetch_add(1);
            });
        }
    }
    g_packet.fetch_add(1);
}
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e {
    if (g_editMode && _ctrlId) {
        UITouch *touch = [t anyObject]; self.dragStartCenter = self.center;
        self.dragStartTouch = [touch locationInView:self.superview];
        if (g_onSelectControl) g_onSelectControl(self);
        return;
    }
    if (!self.activeTouch) { self.activeTouch = [t anyObject]; [self setPressed:YES]; }
}
- (void)touchesMoved:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e {
    if (g_editMode && _ctrlId) {
        UITouch *touch = [t anyObject]; CGPoint pt = [touch locationInView:self.superview];
        self.center = CGPointMake(self.dragStartCenter.x + (pt.x - self.dragStartTouch.x), self.dragStartCenter.y + (pt.y - self.dragStartTouch.y));
        return;
    }
}
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (!g_editMode && self.activeTouch && [t containsObject:self.activeTouch]) { self.activeTouch = nil; [self setPressed:NO]; } }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (!g_editMode && self.activeTouch && [t containsObject:self.activeTouch]) { self.activeTouch = nil; [self setPressed:NO]; } }
@end

@interface LiquidGlassThumbstick : UIView
@property (nonatomic, copy) NSString *ctrlId;
@property (nonatomic, assign) BOOL isRightStick, isFloating;
@property (nonatomic, strong) UIVisualEffectView *baseView, *knobView;
@property (nonatomic, strong) UITouch *activeTouch;
@property (nonatomic, assign) CGPoint defaultCenter, dragStartCenter, dragStartTouch;
@end

@implementation LiquidGlassThumbstick
- (instancetype)initWithFrame:(CGRect)frame ctrlId:(NSString *)cid isRight:(BOOL)isRight floating:(BOOL)floating {
    if ((self = [super initWithFrame:frame])) {
        _ctrlId = cid; _isRightStick = isRight; _isFloating = floating; _defaultCenter = self.center;
        self.backgroundColor = [UIColor clearColor]; self.multipleTouchEnabled = YES;
        if (floating) self.alpha = 0.0;
        CGFloat size = frame.size.width;
        _baseView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        _baseView.frame = self.bounds; _baseView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _baseView.layer.cornerRadius = size * 0.5; _baseView.clipsToBounds = YES;
        _baseView.layer.borderWidth = 1.25; _baseView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.28].CGColor;
        _baseView.userInteractionEnabled = NO; [self addSubview:_baseView];

        CGFloat ks = size * 0.44;
        _knobView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialLight]];
        _knobView.frame = CGRectMake((size - ks) * 0.5, (size - ks) * 0.5, ks, ks);
        _knobView.layer.cornerRadius = ks * 0.5; _knobView.clipsToBounds = YES;
        _knobView.layer.borderWidth = 1.5; _knobView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.75].CGColor;
        _knobView.userInteractionEnabled = NO; [self addSubview:_knobView];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews]; CGFloat size = self.bounds.size.width; _baseView.layer.cornerRadius = size * 0.5;
    CGFloat ks = size * 0.44; if (!self.activeTouch) _knobView.frame = CGRectMake((size - ks) * 0.5, (size - ks) * 0.5, ks, ks);
    _knobView.layer.cornerRadius = ks * 0.5;
}
- (void)updateStickWithPoint:(CGPoint)pt {
    CGFloat r = self.bounds.size.width * 0.5, maxD = r * 0.72;
    CGFloat dx = pt.x - r, dy = pt.y - r, dist = hypot(dx, dy);
    if (dist > maxD) { dx = (dx / dist) * maxD; dy = (dy / dist) * maxD; }
    _knobView.center = CGPointMake(r + dx, r + dy);
    float nx = (float)(dx / maxD), ny = (float)(-dy / maxD);
    if (fabsf(nx) < 0.08f) nx = 0.0f;
    if (fabsf(ny) < 0.08f) ny = 0.0f;
    if (_isRightStick) {
        nx = fmaxf(-1.0f, fminf(1.0f, nx * g_sensitivity));
        ny = fmaxf(-1.0f, fminf(1.0f, ny * g_sensitivity));
        g_rx.store((int16_t)(nx * 32767.0f)); g_ry.store((int16_t)(ny * 32767.0f));
    } else {
        g_lx.store((int16_t)(nx * 32767.0f)); g_ly.store((int16_t)(ny * 32767.0f));
    }
    g_packet.fetch_add(1);
}
- (void)resetStick {
    CGFloat r = self.bounds.size.width * 0.5;
    [UIView animateWithDuration:0.12 animations:^{
        self.knobView.center = CGPointMake(r, r);
        if (self.isFloating && !g_editMode) { self.alpha = 0.0; self.center = self.defaultCenter; }
    }];
    if (_isRightStick) { g_rx.store(0); g_ry.store(0); } else { g_lx.store(0); g_ly.store(0); }
    g_packet.fetch_add(1);
}
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e {
    if (g_editMode) {
        UITouch *touch = [t anyObject]; self.dragStartCenter = self.center;
        self.dragStartTouch = [touch locationInView:self.superview];
        if (g_onSelectControl) g_onSelectControl(self);
        return;
    }
    if (!self.activeTouch) { self.activeTouch = [t anyObject]; [self updateStickWithPoint:[self.activeTouch locationInView:self]]; }
}
- (void)touchesMoved:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e {
    if (g_editMode) {
        UITouch *touch = [t anyObject]; CGPoint pt = [touch locationInView:self.superview];
        self.center = CGPointMake(self.dragStartCenter.x + (pt.x - self.dragStartTouch.x), self.dragStartCenter.y + (pt.y - self.dragStartTouch.y));
        self.defaultCenter = self.center; return;
    }
    if (self.activeTouch && [t containsObject:self.activeTouch]) [self updateStickWithPoint:[self.activeTouch locationInView:self]];
}
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (!g_editMode && self.activeTouch && [t containsObject:self.activeTouch]) { self.activeTouch = nil; [self resetStick]; } }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (!g_editMode && self.activeTouch && [t containsObject:self.activeTouch]) { self.activeTouch = nil; [self resetStick]; } }
@end

@interface FloatingStickZone : UIView
@property (nonatomic, weak) LiquidGlassThumbstick *stick;
@end
@implementation FloatingStickZone
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e {
    if (g_editMode || !self.stick || self.stick.activeTouch) return;
    UITouch *touch = [t anyObject]; CGPoint pt = [touch locationInView:self.superview];
    self.stick.center = pt; self.stick.alpha = 1.0; [self.stick touchesBegan:t withEvent:e];
}
- (void)touchesMoved:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (!g_editMode) [self.stick touchesMoved:t withEvent:e]; }
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (!g_editMode) [self.stick touchesEnded:t withEvent:e]; }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (!g_editMode) [self.stick touchesCancelled:t withEvent:e]; }
@end

@interface TouchDragCameraZone : UIView
@property (nonatomic, strong) UITouch *dragTouch;
@property (nonatomic, assign) CGPoint lastPt;
@end
@implementation TouchDragCameraZone
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (!g_editMode && !self.dragTouch) { self.dragTouch = [t anyObject]; self.lastPt = [self.dragTouch locationInView:self]; } }
- (void)touchesMoved:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e {
    if (!g_editMode && self.dragTouch && [t containsObject:self.dragTouch]) {
        CGPoint pt = [self.dragTouch locationInView:self];
        CGFloat dx = pt.x - self.lastPt.x, dy = pt.y - self.lastPt.y; self.lastPt = pt;
        long ldx = (long)lround((double)dx * (double)g_sensitivity * 2.2), ldy = (long)lround((double)dy * (double)g_sensitivity * 2.2);
        if (ldx != 0 || ldy != 0) mkb_add_touch_look(ldx, ldy);
    }
}
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (self.dragTouch && [t containsObject:self.dragTouch]) { self.dragTouch = nil; g_rx.store(0); g_ry.store(0); g_packet.fetch_add(1); } }
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e { if (self.dragTouch && [t containsObject:self.dragTouch]) { self.dragTouch = nil; g_rx.store(0); g_ry.store(0); g_packet.fetch_add(1); } }
@end

@interface PassthroughContainer : UIView
@end
@implementation PassthroughContainer
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (pmenu_is_open()) {
        UIView *hit = [super hitTest:point withEvent:event];
        return [hit isKindOfClass:[UIButton class]] ? hit : nil;
    }
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self) ? nil : hit;
}
@end

@interface VirtualPadController : NSObject
@property (nonatomic, weak) UIView *rootView;
@property (nonatomic, strong) UIView *overlay, *controlsContainer;
@property (nonatomic, strong) UIVisualEffectView *settingsPanel, *editBanner;
@property (nonatomic, weak) UIView *selectedControl;
@property (nonatomic, strong) UISlider *itemScaleSlider;
@property (nonatomic, strong) LiquidGlassButton *hideBtn;
@property (nonatomic, assign) BOOL controlsHidden;
- (void)rebuildControls;
@end

@implementation VirtualPadController
- (void)loadPrefs {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (![ud boolForKey:@"vpad_cod_layout_v3"]) {
        for (NSString *k in [[ud dictionaryRepresentation] allKeys]) {
            if ([k hasPrefix:@"vpad_frame_"]) [ud removeObjectForKey:k];
        }
        [ud setInteger:1 forKey:@"vpad_mode"];
        [ud setBool:YES forKey:@"vpad_cod_layout_v3"];
    }
    if ([ud objectForKey:@"vpad_mode"]) g_layoutMode = [ud integerForKey:@"vpad_mode"];
    if ([ud objectForKey:@"vpad_sens"]) g_sensitivity = [ud floatForKey:@"vpad_sens"];
}
- (void)saveCustomLayout {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    for (UIView *v in self.controlsContainer.subviews) {
        NSString *cid = nil;
        if ([v isKindOfClass:[LiquidGlassButton class]]) cid = ((LiquidGlassButton *)v).ctrlId;
        else if ([v isKindOfClass:[LiquidGlassThumbstick class]]) cid = ((LiquidGlassThumbstick *)v).ctrlId;
        if (cid) [ud setObject:NSStringFromCGRect(v.frame) forKey:[@"vpad_frame_" stringByAppendingString:cid]];
    }
}
- (CGRect)frameForId:(NSString *)cid defaultFrame:(CGRect)def {
    NSString *s = [[NSUserDefaults standardUserDefaults] stringForKey:[@"vpad_frame_" stringByAppendingString:cid]];
    return s ? CGRectFromString(s) : def;
}
- (void)resetCustomLayout {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    for (NSString *k in [[ud dictionaryRepresentation] allKeys]) {
        if ([k hasPrefix:@"vpad_frame_"]) [ud removeObjectForKey:k];
    }
    [self rebuildControls];
}
- (void)enterEditMode {
    g_editMode = YES; self.settingsPanel.hidden = YES; self.editBanner.hidden = NO;
    [self.overlay bringSubviewToFront:self.editBanner];
    for (UIView *v in self.controlsContainer.subviews) {
        if ([v isKindOfClass:[LiquidGlassButton class]] || [v isKindOfClass:[LiquidGlassThumbstick class]]) {
            v.layer.borderWidth = 1.5; v.layer.borderColor = [UIColor whiteColor].CGColor; v.alpha = 1.0;
        }
    }
}
- (void)exitEditMode {
    g_editMode = NO; self.editBanner.hidden = YES; self.selectedControl = nil;
    for (UIView *v in self.controlsContainer.subviews) {
        v.layer.borderWidth = 0;
        if ([v isKindOfClass:[LiquidGlassThumbstick class]] && ((LiquidGlassThumbstick *)v).isFloating) v.alpha = 0.0;
    }
    [self saveCustomLayout];
}
- (void)itemScaleChanged:(UISlider *)sl {
    if (!self.selectedControl) return;
    CGPoint c = self.selectedControl.center; CGFloat base = 56.0;
    if ([self.selectedControl isKindOfClass:[LiquidGlassThumbstick class]]) base = 142.0;
    else if ([self.selectedControl isKindOfClass:[LiquidGlassButton class]] && ((LiquidGlassButton *)self.selectedControl).isRT) base = 84.0;
    CGFloat sz = base * sl.value;
    self.selectedControl.bounds = CGRectMake(0, 0, sz, sz); self.selectedControl.center = c;
    if ([self.selectedControl isKindOfClass:[LiquidGlassButton class]]) {
        ((LiquidGlassButton *)self.selectedControl).blurView.layer.cornerRadius = sz * 0.5;
    }
}
- (void)modeChanged:(UISegmentedControl *)seg {
    g_layoutMode = (seg.selectedSegmentIndex == 0) ? 1 : 0;
    [[NSUserDefaults standardUserDefaults] setInteger:g_layoutMode forKey:@"vpad_mode"];
    [self rebuildControls];
}
- (void)sensChanged:(UISlider *)sl {
    g_sensitivity = sl.value; [[NSUserDefaults standardUserDefaults] setFloat:g_sensitivity forKey:@"vpad_sens"];
    UILabel *lbl = (UILabel *)[self.settingsPanel viewWithTag:903];
    if (lbl) lbl.text = [NSString stringWithFormat:@"Camera Sensitivity: %.2fx", g_sensitivity];
}
- (void)toggleSettings {
    if (g_editMode) [self exitEditMode];
    self.settingsPanel.hidden = !self.settingsPanel.hidden;
    if (!self.settingsPanel.hidden) [self.overlay bringSubviewToFront:self.settingsPanel];
}
- (void)toggleHide {
    if (g_editMode) [self exitEditMode];
    self.controlsHidden = !self.controlsHidden; self.controlsContainer.hidden = self.controlsHidden;
    self.settingsPanel.hidden = YES; self.hideBtn.titleLabel.text = self.controlsHidden ? @"Show" : @"Hide";
    self.hideBtn.alpha = self.controlsHidden ? 0.45 : 0.92;
}

- (void)setupInRoot:(UIView *)root {
    self.rootView = root; [self loadPrefs];
    CGFloat w = MAX(root.bounds.size.width, root.bounds.size.height), h = MIN(root.bounds.size.width, root.bounds.size.height);
    self.overlay = [[PassthroughContainer alloc] initWithFrame:CGRectMake(0, 0, w, h)];
    self.overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; self.overlay.multipleTouchEnabled = YES;

    self.controlsContainer = [[PassthroughContainer alloc] initWithFrame:self.overlay.bounds];
    self.controlsContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; self.controlsContainer.multipleTouchEnabled = YES;
    [self.overlay addSubview:self.controlsContainer];

    __weak typeof(self) weakSelf = self;
    g_onSelectControl = ^(UIView *ctrl) { weakSelf.selectedControl = ctrl; weakSelf.itemScaleSlider.value = 1.0f; };

    LiquidGlassButton *touchBtn = [[LiquidGlassButton alloc] initWithFrame:CGRectMake(w/2 - 74, 12, 66, 28) ctrlId:nil title:@"Touch" subTitle:nil icon:VPadIconNone accent:nil cornerRadius:11];
    touchBtn.onTap = ^{ [weakSelf toggleSettings]; }; [self.overlay addSubview:touchBtn];

    self.hideBtn = [[LiquidGlassButton alloc] initWithFrame:CGRectMake(w/2 + 8, 12, 66, 28) ctrlId:nil title:@"Hide" subTitle:nil icon:VPadIconNone accent:nil cornerRadius:11];
    self.hideBtn.onTap = ^{ [weakSelf toggleHide]; }; [self.overlay addSubview:self.hideBtn];

    CGFloat ew = 340, eh = 92;
    self.editBanner = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    self.editBanner.frame = CGRectMake((w - ew)/2, 48, ew, eh); self.editBanner.layer.cornerRadius = 18; self.editBanner.clipsToBounds = YES;
    self.editBanner.layer.borderWidth = 1.2; self.editBanner.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.6].CGColor; self.editBanner.hidden = YES;

    UILabel *el = [[UILabel alloc] initWithFrame:CGRectMake(14, 8, ew - 28, 18)];
    el.text = @"Drag any button • Tap & slide to resize"; el.textColor = [UIColor whiteColor]; el.font = [UIFont boldSystemFontOfSize:12];
    [self.editBanner.contentView addSubview:el];

    self.itemScaleSlider = [[UISlider alloc] initWithFrame:CGRectMake(14, 30, ew - 160, 26)];
    self.itemScaleSlider.minimumValue = 0.65f; self.itemScaleSlider.maximumValue = 1.60f; self.itemScaleSlider.value = 1.0f;
    [self.itemScaleSlider addTarget:self action:@selector(itemScaleChanged:) forControlEvents:UIControlEventValueChanged];
    [self.editBanner.contentView addSubview:self.itemScaleSlider];

    UIButton *resetBtn = [UIButton buttonWithType:UIButtonTypeSystem]; resetBtn.frame = CGRectMake(ew - 138, 28, 60, 30);
    [resetBtn setTitle:@"Reset" forState:UIControlStateNormal]; [resetBtn setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
    [resetBtn addTarget:self action:@selector(resetCustomLayout) forControlEvents:UIControlEventTouchUpInside]; [self.editBanner.contentView addSubview:resetBtn];

    UIButton *doneBtn = [UIButton buttonWithType:UIButtonTypeSystem]; doneBtn.frame = CGRectMake(ew - 72, 28, 60, 30);
    [doneBtn setTitle:@"OK" forState:UIControlStateNormal]; doneBtn.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    [doneBtn setTitleColor:[UIColor systemGreenColor] forState:UIControlStateNormal];
    [doneBtn addTarget:self action:@selector(exitEditMode) forControlEvents:UIControlEventTouchUpInside]; [self.editBanner.contentView addSubview:doneBtn];
    [self.overlay addSubview:self.editBanner];

    CGFloat pw = 310, ph = 205;
    self.settingsPanel = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    self.settingsPanel.frame = CGRectMake((w - pw)/2, 50, pw, ph); self.settingsPanel.layer.cornerRadius = 20; self.settingsPanel.clipsToBounds = YES;
    self.settingsPanel.layer.borderWidth = 1.2; self.settingsPanel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor; self.settingsPanel.hidden = YES;

    UIView *cv = self.settingsPanel.contentView;
    UILabel *l1 = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, pw - 32, 18)];
    l1.text = @"Camera Control Mode"; l1.textColor = [UIColor whiteColor]; l1.font = [UIFont boldSystemFontOfSize:13]; [cv addSubview:l1];

    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"Touch-Drag", @"Twin-Stick"]];
    seg.frame = CGRectMake(16, 34, pw - 32, 30); seg.selectedSegmentIndex = (g_layoutMode == 1) ? 0 : 1;
    [seg addTarget:self action:@selector(modeChanged:) forControlEvents:UIControlEventValueChanged]; [cv addSubview:seg];

    UILabel *l3 = [[UILabel alloc] initWithFrame:CGRectMake(16, 76, pw - 32, 18)]; l3.tag = 903;
    l3.text = [NSString stringWithFormat:@"Camera Sensitivity: %.2fx", g_sensitivity]; l3.textColor = [UIColor whiteColor]; l3.font = [UIFont boldSystemFontOfSize:13]; [cv addSubview:l3];

    UISlider *sens = [[UISlider alloc] initWithFrame:CGRectMake(16, 98, pw - 32, 28)];
    sens.minimumValue = 0.25f; sens.maximumValue = 15.0f; sens.value = fminf(15.0f, fmaxf(0.25f, g_sensitivity));
    [sens addTarget:self action:@selector(sensChanged:) forControlEvents:UIControlEventValueChanged]; [cv addSubview:sens];

    UIButton *editBtn = [UIButton buttonWithType:UIButtonTypeSystem]; editBtn.frame = CGRectMake(16, 144, pw - 32, 38);
    editBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15]; editBtn.layer.cornerRadius = 12;
    [editBtn setTitle:@"Customize Layout (Drag & Resize)" forState:UIControlStateNormal]; [editBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    editBtn.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [editBtn addTarget:self action:@selector(enterEditMode) forControlEvents:UIControlEventTouchUpInside]; [cv addSubview:editBtn];

    [self.overlay addSubview:self.settingsPanel];
    [self rebuildControls]; [root addSubview:self.overlay]; [root bringSubviewToFront:self.overlay];
}

- (void)rebuildControls {
    for (UIView *sub in [self.controlsContainer.subviews copy]) [sub removeFromSuperview];
    CGFloat w = self.controlsContainer.bounds.size.width, h = self.controlsContainer.bounds.size.height;
    CGFloat sc = fmaxf(0.84f, fminf(1.22f, MIN(w / 920.0f, h / 430.0f)));

    if (g_layoutMode == 1) {
        TouchDragCameraZone *dragZone = [[TouchDragCameraZone alloc] initWithFrame:CGRectMake(w * 0.42, 46, w * 0.58, h - 46)];
        [self.controlsContainer addSubview:dragZone];
    }

    CGFloat m = 24.0 * sc, ss = 136.0 * sc;
    CGRect lsFrame = [self frameForId:@"ls" defaultFrame:CGRectMake(m + 18 * sc, h - ss - m, ss, ss)];
    LiquidGlassThumbstick *leftStick = [[LiquidGlassThumbstick alloc] initWithFrame:lsFrame ctrlId:@"ls" isRight:NO floating:YES];
    FloatingStickZone *floatZone = [[FloatingStickZone alloc] initWithFrame:CGRectMake(0, 140 * sc, w * 0.42, h - 140 * sc)];
    floatZone.stick = leftStick; [self.controlsContainer addSubview:floatZone]; [self.controlsContainer addSubview:leftStick];

    if (g_layoutMode == 0) {
        CGFloat rs = ss * 0.86;
        CGRect rsFrame = [self frameForId:@"rs" defaultFrame:CGRectMake(w - rs - m - 110 * sc, h - rs - m, rs, rs)];
        [self.controlsContainer addSubview:[[LiquidGlassThumbstick alloc] initWithFrame:rsFrame ctrlId:@"rs" isRight:YES floating:NO]];
    }

    // LEVA STRANA: Sva 4 D-Pad dugmeta (Lean Left/Right + Stance Up/Down) uredno složena
    CGFloat dpSz = 48.0 * sc, dpGap = 8.0 * sc;
    CGFloat dpBaseX = m + 12.0 * sc, dpTopY = 54.0 * sc;

    LiquidGlassButton *dLt = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"dlt" defaultFrame:CGRectMake(dpBaseX, dpTopY + dpSz + dpGap, dpSz, dpSz)] ctrlId:@"dlt" title:nil subTitle:@"◀" icon:VPadIconLeanLeft accent:nil cornerRadius:dpSz * 0.34];
    dLt.buttonMask = 0x0004; [self.controlsContainer addSubview:dLt];

    LiquidGlassButton *dRt = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"drt" defaultFrame:CGRectMake(dpBaseX + (dpSz + dpGap) * 2, dpTopY + dpSz + dpGap, dpSz, dpSz)] ctrlId:@"drt" title:nil subTitle:@"▶" icon:VPadIconLeanRight accent:nil cornerRadius:dpSz * 0.34];
    dRt.buttonMask = 0x0008; [self.controlsContainer addSubview:dRt];

    LiquidGlassButton *dUp = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"dup" defaultFrame:CGRectMake(dpBaseX + dpSz + dpGap, dpTopY, dpSz, dpSz)] ctrlId:@"dup" title:nil subTitle:@"▲" icon:VPadIconStanceUp accent:nil cornerRadius:dpSz * 0.34];
    dUp.buttonMask = 0x0001; [self.controlsContainer addSubview:dUp];

    LiquidGlassButton *dDn = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"ddn" defaultFrame:CGRectMake(dpBaseX + dpSz + dpGap, dpTopY + (dpSz + dpGap) * 2, dpSz, dpSz)] ctrlId:@"ddn" title:nil subTitle:@"▼" icon:VPadIconStanceDown accent:nil cornerRadius:dpSz * 0.34];
    dDn.buttonMask = 0x0002; [self.controlsContainer addSubview:dDn];

    // DESNA STRANA: CoD Mobile monohromatski akcioni klaster (podignut iznad HUD-a za metke)
    CGFloat fireSz = 84.0 * sc, mainSz = 58.0 * sc, secSz = 50.0 * sc;
    CGFloat fireX = w - m - fireSz * 0.95, fireY = h - m - fireSz * 1.18;

    LiquidGlassButton *bRT = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"brt" defaultFrame:CGRectMake(fireX - fireSz/2, fireY - fireSz/2, fireSz, fireSz)] ctrlId:@"brt" title:nil subTitle:@"RT" icon:VPadIconFire accent:nil cornerRadius:fireSz/2];
    bRT.isRT = YES; [self.controlsContainer addSubview:bRT];

    CGFloat adsX = fireX - fireSz * 0.94, adsY = fireY - fireSz * 0.82;
    LiquidGlassButton *bR3 = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"br3" defaultFrame:CGRectMake(adsX - mainSz/2, adsY - mainSz/2, mainSz, mainSz)] ctrlId:@"br3" title:nil subTitle:@"RS" icon:VPadIconScope accent:nil cornerRadius:mainSz/2];
    bR3.buttonMask = 0x0080; [self.controlsContainer addSubview:bR3];

    CGFloat relX = fireX - fireSz * 1.16, relY = fireY + fireSz * 0.12;
    LiquidGlassButton *bA = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"ba" defaultFrame:CGRectMake(relX - mainSz/2, relY - mainSz/2, mainSz, mainSz)] ctrlId:@"ba" title:nil subTitle:@"A" icon:VPadIconReload accent:nil cornerRadius:mainSz/2];
    bA.buttonMask = 0x1000; [self.controlsContainer addSubview:bA];

    CGFloat actX = fireX + fireSz * 0.08, actY = fireY - fireSz * 1.06;
    LiquidGlassButton *bL3 = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"bl3" defaultFrame:CGRectMake(actX - secSz/2, actY - secSz/2, secSz, secSz)] ctrlId:@"bl3" title:nil subTitle:@"LS" icon:VPadIconAction accent:nil cornerRadius:secSz/2];
    bL3.buttonMask = 0x0040; [self.controlsContainer addSubview:bL3];

    CGFloat invX = relX - mainSz * 1.14, invY = relY + mainSz * 0.25;
    LiquidGlassButton *bB = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"bb" defaultFrame:CGRectMake(invX - secSz/2, invY - secSz/2, secSz, secSz)] ctrlId:@"bb" title:nil subTitle:@"B" icon:VPadIconInventory accent:nil cornerRadius:secSz/2];
    bB.buttonMask = 0x2000; [self.controlsContainer addSubview:bB];

    CGFloat ordX = adsX - mainSz * 0.22, ordY = adsY - mainSz * 1.12;
    LiquidGlassButton *bY = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"by" defaultFrame:CGRectMake(ordX - secSz/2, ordY - secSz/2, secSz, secSz)] ctrlId:@"by" title:nil subTitle:@"Y" icon:VPadIconOrder accent:nil cornerRadius:secSz/2];
    bY.buttonMask = 0x8000; [self.controlsContainer addSubview:bY];

    CGFloat visX = adsX - mainSz * 1.16, visY = adsY - mainSz * 0.16;
    LiquidGlassButton *bX = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"bx" defaultFrame:CGRectMake(visX - secSz/2, visY - secSz/2, secSz, secSz)] ctrlId:@"bx" title:nil subTitle:@"X" icon:VPadIconVision accent:nil cornerRadius:secSz/2];
    bX.buttonMask = 0x4000; [self.controlsContainer addSubview:bX];

    // GORNJA DESNA TRAKA: Map, Fire Mode, Regroup
    CGFloat topBtnSz = 46.0 * sc, topY = 54.0 * sc;
    LiquidGlassButton *bLT = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"blt" defaultFrame:CGRectMake(w - m - topBtnSz, topY, topBtnSz, topBtnSz)] ctrlId:@"blt" title:nil subTitle:@"LT" icon:VPadIconMap accent:nil cornerRadius:14];
    bLT.isLT = YES; [self.controlsContainer addSubview:bLT];
    LiquidGlassButton *bLB = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"blb" defaultFrame:CGRectMake(w - m - (topBtnSz + 8 * sc) * 2 + 8 * sc, topY, topBtnSz, topBtnSz)] ctrlId:@"blb" title:nil subTitle:@"LB" icon:VPadIconFireMode accent:nil cornerRadius:14];
    bLB.buttonMask = 0x0100; [self.controlsContainer addSubview:bLB];
    LiquidGlassButton *bRB = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"brb" defaultFrame:CGRectMake(w - m - (topBtnSz + 8 * sc) * 3 + 8 * sc, topY, topBtnSz, topBtnSz)] ctrlId:@"brb" title:nil subTitle:@"RB" icon:VPadIconRegroup accent:nil cornerRadius:14];
    bRB.buttonMask = 0x0200; [self.controlsContainer addSubview:bRB];

    LiquidGlassButton *bV = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"bv" defaultFrame:CGRectMake(w/2 - 130, 12, 46, 28)] ctrlId:@"bv" title:@"⧉" subTitle:nil icon:VPadIconNone accent:nil cornerRadius:10]; bV.buttonMask = 0x0020; [self.controlsContainer addSubview:bV];
    LiquidGlassButton *bM = [[LiquidGlassButton alloc] initWithFrame:[self frameForId:@"bm" defaultFrame:CGRectMake(w/2 + 84, 12, 46, 28)] ctrlId:@"bm" title:@"☰" subTitle:nil icon:VPadIconNone accent:nil cornerRadius:10]; bM.buttonMask = 0x0010; [self.controlsContainer addSubview:bM];

    UIButton *optBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    optBtn.frame = CGRectMake(w/2 + 138, 12, 50, 28);
    optBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16]; optBtn.layer.cornerRadius = 10;
    optBtn.layer.borderWidth = 1.0; optBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    [optBtn setTitle:@"OPT" forState:UIControlStateNormal]; [optBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    optBtn.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    [optBtn addTarget:self action:@selector(togglePortOptionsMenu) forControlEvents:UIControlEventTouchUpInside];
    [self.overlay addSubview:optBtn];
}
- (void)togglePortOptionsMenu { pmenu_toggle(); }
@end

static void gr2_ns_exception_handler(NSException *exception) {
    fprintf(stderr, "[OBJC-EXCEPTION] %s: %s\n%s\n", exception.name.UTF8String, exception.reason.UTF8String, exception.callStackSymbols.description.UTF8String);
    fflush(stderr);
}

static VirtualPadController *g_padCtrl = nil;
static UIWindowScene *g_activeWindowScene = nil;
static __weak UIWindow *g_sdlUIWindow = nil;

@interface GR2SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (strong, nonatomic) UIWindow *window;
@end

@implementation GR2SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if ([scene isKindOfClass:[UIWindowScene class]]) {
        g_activeWindowScene = (UIWindowScene *)scene;
        if (g_sdlUIWindow) { g_sdlUIWindow.windowScene = g_activeWindowScene; g_sdlUIWindow.frame = g_activeWindowScene.coordinateSpace.bounds; g_sdlUIWindow.hidden = NO; [g_sdlUIWindow makeKeyAndVisible]; }
    }
}
- (void)sceneDidBecomeActive:(UIScene *)scene {
    if ([scene isKindOfClass:[UIWindowScene class]]) {
        g_activeWindowScene = (UIWindowScene *)scene;
        if (g_sdlUIWindow) { g_sdlUIWindow.windowScene = g_activeWindowScene; g_sdlUIWindow.frame = g_activeWindowScene.coordinateSpace.bounds; g_sdlUIWindow.hidden = NO; [g_sdlUIWindow makeKeyAndVisible]; }
    }
}
@end

extern "C" void mkb_set_vk(int vk, int down);
static void ios_vpad_sync_keys(uint16_t btns, uint8_t lt, uint8_t rt, int16_t lx, int16_t ly) {
    mkb_set_vk(0x26, (btns & 0x0001) != 0);
    mkb_set_vk(0x28, (btns & 0x0002) != 0);
    mkb_set_vk(0x25, (btns & 0x0004) != 0);
    mkb_set_vk(0x27, (btns & 0x0008) != 0);
    mkb_set_vk(0x0D, ((btns & 0x0010) || (btns & 0x1000)) ? 1 : 0);
    mkb_set_vk(0x1B, ((btns & 0x0020) || (btns & 0x2000)) ? 1 : 0);
    mkb_set_vk(0x52, (btns & 0x1000) != 0);
    mkb_set_vk(0x46, (btns & 0x4000) != 0);
    mkb_set_vk(0x56, (btns & 0x8000) != 0);
    mkb_set_vk(0x45, (btns & 0x0100) != 0);
    mkb_set_vk(0x51, (btns & 0x0200) != 0);
    mkb_set_vk(0x4D, lt > 64);
    mkb_set_vk(0x20, rt > 64);
    mkb_set_vk(0x57, ly > 10000);
    mkb_set_vk(0x53, ly < -10000);
    mkb_set_vk(0x41, lx < -10000);
    mkb_set_vk(0x44, lx > 10000);
}
extern "C" int ios_vpad_active(void) { return 1; }

extern "C" void ios_vpad_fill_state(uint8_t state[16]) {
    uint32_t pkt = g_packet.load(); uint16_t btns = g_buttons.load();
    uint8_t lt = g_lt.load(), rt = g_rt.load();
    int16_t lx = g_lx.load(), ly = g_ly.load(), rx = g_rx.load(), ry = g_ry.load();
    std::memcpy(state, &pkt, 4); std::memcpy(state + 4, &btns, 2);
    state[6] = lt; state[7] = rt;
    std::memcpy(state + 8, &lx, 2); std::memcpy(state + 10, &ly, 2);
    std::memcpy(state + 12, &rx, 2); std::memcpy(state + 14, &ry, 2);
}

extern "C" void ios_vpad_attach_to_window(SDL_Window *win) {
    SDL_SysWMinfo wmi; SDL_VERSION(&wmi.version); UIWindow *sdlWin = nil;
    if (win && SDL_GetWindowWMInfo(win, &wmi) && wmi.subsystem == SDL_SYSWM_UIKIT) sdlWin = wmi.info.uikit.window;
    NSSetUncaughtExceptionHandler(&gr2_ns_exception_handler);
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIWindow *uiWin = sdlWin;
            if (!uiWin) {
                for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                    if ([sc isKindOfClass:[UIWindowScene class]]) {
                        UIWindowScene *ws = (UIWindowScene *)sc;
                        for (UIWindow *w in ws.windows) { if (w.isKeyWindow) { uiWin = w; break; } }
                        if (!uiWin && ws.windows.count > 0) uiWin = ws.windows.lastObject;
                        if (uiWin) break;
                    }
                }
            }
            if (!uiWin) uiWin = [UIApplication sharedApplication].windows.lastObject;
            UIView *root = uiWin.rootViewController ? uiWin.rootViewController.view : uiWin;
            if (!root) return;
            if (!g_padCtrl) { g_padCtrl = [[VirtualPadController alloc] init]; [g_padCtrl setupInRoot:root]; }
            else if (g_padCtrl.overlay.superview != root) { [root addSubview:g_padCtrl.overlay]; }
            g_padCtrl.overlay.frame = root.bounds;
            g_padCtrl.overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [root bringSubviewToFront:g_padCtrl.overlay];
            [NSTimer scheduledTimerWithTimeInterval:0.016 repeats:YES block:^(NSTimer * _Nonnull t) {
                (void)t; if (!g_padCtrl || !g_padCtrl.overlay) return;
                UIView *r = g_padCtrl.overlay.superview;
                if (r) {
                    if (!CGRectEqualToRect(g_padCtrl.overlay.frame, r.bounds)) {
                        g_padCtrl.overlay.frame = r.bounds;
                        if (g_padCtrl.controlsContainer) g_padCtrl.controlsContainer.frame = r.bounds;
                    }
                    [r bringSubviewToFront:g_padCtrl.overlay];
                }
            }];
        } @catch (NSException *ex) { fprintf(stderr, "[VPAD-EX] %s: %s\n", ex.name.UTF8String, ex.reason.UTF8String); fflush(stderr); }
    });
}

extern "C" void *ios_create_sdl_window_on_main(int w, int h) {
    __block SDL_Window *win = NULL;
    void (^blk)(void) = ^{
        SDL_SetHint(SDL_HINT_ORIENTATIONS, "LandscapeLeft LandscapeRight");
        SDL_SetHint(SDL_HINT_TOUCH_MOUSE_EVENTS, "0");
        SDL_SetHint(SDL_HINT_MOUSE_TOUCH_EVENTS, "0");
        win = SDL_CreateWindow("Ghost Recon 2", 0, 0, w, h, SDL_WINDOW_METAL | SDL_WINDOW_FULLSCREEN | SDL_WINDOW_ALLOW_HIGHDPI);
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *uw in ws.windows) { uw.backgroundColor = [UIColor clearColor]; [uw makeKeyAndVisible]; }
            }
        }
    };
    if ([NSThread isMainThread]) blk(); else dispatch_sync(dispatch_get_main_queue(), blk);
    return (void *)win;
}

extern "C" void *ios_create_metal_layer(SDL_Window *win) {
    __block void *layer = NULL;
    void (^blk)(void) = ^{
        SDL_MetalView mv = SDL_Metal_CreateView(win);
        layer = mv ? SDL_Metal_GetLayer(mv) : NULL;
        if (mv && layer) {
            UIView *mview = (__bridge UIView *)mv; CAMetalLayer *cl = (__bridge CAMetalLayer *)layer;
            UIWindow *ownWin = mview.window;
            if (ownWin) {
                g_sdlUIWindow = ownWin;
                if (!g_activeWindowScene) {
                    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                        if ([sc isKindOfClass:[UIWindowScene class]]) { g_activeWindowScene = (UIWindowScene *)sc; break; }
                    }
                }
                if (g_activeWindowScene && ownWin.windowScene != g_activeWindowScene) { ownWin.windowScene = g_activeWindowScene; ownWin.frame = g_activeWindowScene.coordinateSpace.bounds; }
                ownWin.hidden = NO; ownWin.alpha = 1.0; [ownWin makeKeyAndVisible];
                UIView *root = mview.superview ? mview.superview : (ownWin.rootViewController ? ownWin.rootViewController.view : ownWin);
                if (root) {
                    mview.frame = root.bounds; mview.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                    [root bringSubviewToFront:mview]; cl.frame = mview.bounds;
                    if (!g_padCtrl) { g_padCtrl = [[VirtualPadController alloc] init]; [g_padCtrl setupInRoot:root]; }
                    else if (g_padCtrl.overlay.superview != root) { [root addSubview:g_padCtrl.overlay]; }
                    if (g_padCtrl && g_padCtrl.overlay) { g_padCtrl.overlay.frame = root.bounds; g_padCtrl.overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [root bringSubviewToFront:g_padCtrl.overlay]; }
                }
            }
        }
    };
    if ([NSThread isMainThread]) blk(); else dispatch_sync(dispatch_get_main_queue(), blk);
    return layer;
}
#endif
