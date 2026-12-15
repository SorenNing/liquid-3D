#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <string.h>

extern "C" void *L3CopyMaterial(void);
static Class listClass;
static char stateKey, pillKey, lastKey;
static IMP layoutOrig, windowOrig, gestureOrig, cellLayoutOrig, highlightOrig, selectedOrig, reuseOrig, onOrig, offOrig;

@interface L3MenuState : NSObject
@property(nonatomic,weak) UIVisualEffectView *target;
@property(nonatomic,strong) UIVisualEffect *stock, *installed;
@property(nonatomic,strong) UIView *light;
@property(nonatomic,strong) CAGradientLayer *spot;
@property(nonatomic,strong) NSHashTable<UIView *> *pills;
@property(nonatomic,weak) UIView *active;
@property(nonatomic) BOOL busy;
@end
@implementation L3MenuState
@end

static L3MenuState *State(UIView *list) {
    return objc_getAssociatedObject(list, &stateKey);
}
static UIView *Decoration(void) {
    UIView *v = [UIView new];
    v.userInteractionEnabled = NO;
    v.accessibilityElementsHidden = YES;
    v.alpha = 0;
    return v;
}
static void Fade(UIView *v, BOOL show, double inTime, double outTime) {
    CGFloat alpha = show ? 1 : 0;
    if (!v || v.alpha == alpha) return;
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : (show ? inTime : outTime)
                          delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ v.alpha = alpha; } completion:nil];
}
static BOOL Fills(UIView *view, UIView *list) {
    CGRect a = [view convertRect:view.bounds toView:list], b = list.bounds;
    return !CGRectIsEmpty(a) && fabs(CGRectGetMinX(a)-CGRectGetMinX(b)) <= 2 &&
        fabs(CGRectGetMaxX(a)-CGRectGetMaxX(b)) <= 2 && fabs(CGRectGetMinY(a)-CGRectGetMinY(b)) <= 2 &&
        fabs(CGRectGetMaxY(a)-CGRectGetMaxY(b)) <= 2;
}
// Only the list's own background, optionally inside a full-size plain wrapper.
// Never walk into cells, scrolling content, previews, or another menu.
static UIVisualEffectView *Backdrop(UIView *list) {
    if (!list.window || CGRectIsEmpty(list.bounds) || UIAccessibilityIsReduceTransparencyEnabled()) return nil;
    UIVisualEffectView *result = nil;
    for (UIView *child in list.subviews) {
        if (child.hidden || child.alpha <= 0 || !Fills(child, list)) continue;
        NSArray *candidates = [child isMemberOfClass:UIView.class] ? child.subviews : @[child];
        for (UIView *item in candidates) {
            if (![item isKindOfClass:UIVisualEffectView.class] || item.hidden || item.alpha <= 0 || !Fills(item,list)) continue;
            UIVisualEffectView *fx = (UIVisualEffectView *)item;
            if (![fx.effect isKindOfClass:UIBlurEffect.class]) continue;
            if (result) return nil;
            result = fx;
        }
    }
    return result;
}
static void Restore(L3MenuState *s) {
    UIVisualEffectView *fx = s.target;
    if (fx && s.installed && [fx.effect isEqual:s.installed]) fx.effect = s.stock;
    s.stock = nil; s.installed = nil; s.target = nil;
    [s.light removeFromSuperview]; s.light = nil; s.spot = nil;
    for (UIView *pill in s.pills.allObjects) {
        [pill.layer removeAllAnimations]; pill.alpha = 0; [pill removeFromSuperview];
    }
    [s.pills removeAllObjects]; s.active = nil;
}
static void Refresh(UIView *list) {
    L3MenuState *s = State(list);
    if (s.busy || !NSThread.isMainThread) return;
    UIVisualEffectView *fx = Backdrop(list);
    if (!s && !fx) return;
    if (!s) {
        s = [L3MenuState new]; s.pills = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(list, &stateKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    s.busy = YES;
    if (!fx || fx != s.target) Restore(s);
    if (fx && (!s.installed || ![fx.effect isEqual:s.installed])) {
        UIBlurEffect *material = (__bridge_transfer UIBlurEffect *)L3CopyMaterial();
        if (material) {
            s.stock = fx.effect; s.target = fx;
            [UIView performWithoutAnimation:^{ fx.effect = material; }];
            s.installed = fx.effect;
        } else Restore(s);
    }
    if (s.light) {
        s.light.frame = list.bounds;
        CALayer *shape = fx.layer.cornerRadius > 0 ? fx.layer : list.layer;
        s.light.layer.cornerCurve = shape.cornerCurve;
        s.light.layer.cornerRadius = shape.cornerRadius;
    }
    s.busy = NO;
    if (!list.window) objc_setAssociatedObject(list, &stateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void Layout(UIView *v, SEL cmd) {
    ((void(*)(id,SEL))layoutOrig)(v,cmd); Refresh(v);
}
static void Window(UIView *v, SEL cmd) {
    ((void(*)(id,SEL))windowOrig)(v,cmd); Refresh(v);
}

static id ReadObject(id receiver, const char *name) {
    if (!receiver) return nil;
    SEL sel = sel_registerName(name);
    Method m = class_getInstanceMethod(object_getClass(receiver),sel);
    if (!m || method_getNumberOfArguments(m) != 2 || method_getTypeEncoding(m)[0] != '@') return nil;
    return ((id(*)(id,SEL))objc_msgSend)(receiver,sel);
}
static void Gesture(UIView *menu, SEL cmd, UIGestureRecognizer *g) {
    ((void(*)(id,SEL,id))gestureOrig)(menu,cmd,g);
    if (![g isKindOfClass:UIGestureRecognizer.class]) return;
    UIView *list = ReadObject(menu,"currentListView");
    L3MenuState *last = objc_getAssociatedObject(menu,&lastKey);
    L3MenuState *s = [list isKindOfClass:listClass] ? State(list) : nil;
    BOOL tracking = (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged)
        && g.numberOfTouches && s.installed && list.window;
    if (last != s || !tracking) Fade(last.light, NO, .16, .34);
    if (!tracking) {
        objc_setAssociatedObject(menu,&lastKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (last != s) objc_setAssociatedObject(menu,&lastKey,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!s.light) {
        UIView *v = Decoration(); v.frame = list.bounds; v.clipsToBounds = YES;
        CALayer *shape = s.target.layer.cornerRadius > 0 ? s.target.layer : list.layer;
        v.layer.cornerRadius = shape.cornerRadius; v.layer.cornerCurve = shape.cornerCurve;
        CAGradientLayer *spot = [CAGradientLayer layer];
        spot.type = kCAGradientLayerRadial;
        spot.bounds = CGRectMake(0,0,230,230);
        spot.startPoint = CGPointMake(.5,.5); spot.endPoint = CGPointMake(1,1);
        spot.colors = @[(id)[UIColor colorWithWhite:1 alpha:.34].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
        [v.layer addSublayer:spot];
        s.light = v; s.spot = spot;
        UIView *base = s.target.superview == list ? s.target : s.target.superview;
        if (base && base.superview == list) [list insertSubview:v aboveSubview:base];
        else { s.light = nil; s.spot = nil; return; }
    }
    CGPoint p = [g locationInView:s.light];
    if (!isfinite(p.x) || !isfinite(p.y)) return;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    s.spot.position = p;
    [CATransaction commit];
    Fade(s.light,YES,.16,.34);
}

static L3MenuState *Owner(UIView *cell) {
    for (UIView *v=cell.superview; v; v=v.superview)
        if ([v isKindOfClass:listClass]) return State(v);
    return nil;
}
static void Pill(UICollectionViewCell *cell, BOOL show) {
    UIView *pill = objc_getAssociatedObject(cell,&pillKey);
    L3MenuState *s = Owner(cell);
    if (!s.installed || !cell.window || !show) {
        Fade(pill, NO, .08, .20); return;
    }
    UIView *host = cell.contentView;
    if (host.bounds.size.width <= 12 || host.bounds.size.height <= 5) return;
    if (!pill) {
        pill = Decoration(); pill.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:.14];
        objc_setAssociatedObject(cell,&pillKey,pill,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (pill.superview != host) {
        [s.pills addObject:pill]; [host insertSubview:pill atIndex:0];
    }
    pill.frame = CGRectInset(host.bounds,6,2.5);
    pill.layer.cornerRadius = MIN(pill.bounds.size.height,pill.bounds.size.width)*.5;
    Fade(pill, YES, .08, .20);
}
static void SyncCell(UICollectionViewCell *cell) {
    Pill(cell,cell.highlighted || cell.selected || Owner(cell).active == cell);
}
static void CellLayout(UICollectionViewCell *cell,SEL cmd) {
    ((void(*)(id,SEL))cellLayoutOrig)(cell,cmd); SyncCell(cell);
}
static void Highlight(UICollectionViewCell *cell,SEL cmd,BOOL value) {
    ((void(*)(id,SEL,BOOL))highlightOrig)(cell,cmd,value); SyncCell(cell);
}
static void SelectCell(UICollectionViewCell *cell,SEL cmd,BOOL value) {
    ((void(*)(id,SEL,BOOL))selectedOrig)(cell,cmd,value); SyncCell(cell);
}
static void Reuse(UICollectionViewCell *cell, SEL cmd) {
    L3MenuState *s = Owner(cell);
    if (s.active == cell) s.active = nil;
    ((void(*)(id,SEL))reuseOrig)(cell,cmd);
    UIView *pill = objc_getAssociatedObject(cell,&pillKey);
    [pill.layer removeAllAnimations]; [pill removeFromSuperview];
    objc_setAssociatedObject(cell,&pillKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void RowEvent(UIView *list, SEL cmd, NSIndexPath *path, BOOL on) {
    ((void(*)(id,SEL,id))(on ? onOrig : offOrig))(list,cmd,path);
    L3MenuState *s = State(list);
    if (!s.installed || ![path isKindOfClass:NSIndexPath.class] || path.length != 2) return;
    UICollectionView *cv = ReadObject(list,"collectionView");
    if (![cv isKindOfClass:UICollectionView.class] || ![cv isDescendantOfView:list]) return;
    UICollectionViewCell *cell = [cv cellForItemAtIndexPath:path];
    if (![cell isKindOfClass:NSClassFromString(@"_UIContextMenuCell")] || Owner(cell) != s) return;
    if (on) {
        if (s.active != cell) Pill((UICollectionViewCell *)s.active, NO);
        s.active = cell;
    } else if (s.active == cell) s.active = nil;
    Pill(cell,on);
}
static void StartRow(UIView *v,SEL cmd,NSIndexPath *p) { RowEvent(v,cmd,p,YES); }
static void EndRow(UIView *v,SEL cmd,NSIndexPath *p) { RowEvent(v,cmd,p,NO); }

// Install only on these three leaf classes, never on an inherited method's owner.
static bool Matches(Class cls, SEL sel, char argument) {
    Method m = cls ? class_getInstanceMethod(cls,sel) : nullptr;
    if (!m || method_getNumberOfArguments(m) != (argument ? 3u : 2u)) return false;
    char code[16] = {};
    method_getReturnType(m,code,sizeof(code));
    if (code[0] != 'v') return false;
    if (!argument) return true;
    method_getArgumentType(m,2,code,sizeof(code));
    return code[0] == argument;
}
static void Install(Class cls,SEL sel,char argument,IMP next,IMP *saved) {
    if (*saved || !Matches(cls,sel,argument)) return;
    Method m = class_getInstanceMethod(cls,sel);
    IMP previous = method_getImplementation(m);
    if (!previous || previous == next) return;
    *saved = previous;
    class_replaceMethod(cls,sel,next,method_getTypeEncoding(m));
}
static void Setup(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        listClass = NSClassFromString(@"_UIContextMenuListView");
        if (![listClass isSubclassOfClass:UIView.class] || !Matches(listClass,@selector(layoutSubviews),0)
            || !Matches(listClass,@selector(didMoveToWindow),0)) return;
        Install(listClass,@selector(layoutSubviews),0,(IMP)Layout,&layoutOrig);
        Install(listClass,@selector(didMoveToWindow),0,(IMP)Window,&windowOrig);
        Class menu = NSClassFromString(@"_UIContextMenuView");
        if ([menu isSubclassOfClass:UIView.class])
            Install(menu,sel_registerName("_handleSelectionGesture:"),'@',(IMP)Gesture,&gestureOrig);
        Class cell = NSClassFromString(@"_UIContextMenuCell");
        if (![cell isSubclassOfClass:UICollectionViewCell.class]) return;
        Install(cell,@selector(prepareForReuse),0,(IMP)Reuse,&reuseOrig);
        if (!reuseOrig) return;
        Install(cell,@selector(layoutSubviews),0,(IMP)CellLayout,&cellLayoutOrig);
        Install(cell,@selector(setHighlighted:),@encode(BOOL)[0],(IMP)Highlight,&highlightOrig);
        Install(cell,@selector(setSelected:),@encode(BOOL)[0],(IMP)SelectCell,&selectedOrig);
        SEL on = sel_registerName("highlightItemAtIndexPath:");
        SEL off = sel_registerName("unHighlightItemAtIndexPath:");
        if (Matches(listClass,on,'@') && Matches(listClass,off,'@')) {
            Install(listClass,on,'@',(IMP)StartRow,&onOrig);
            Install(listClass,off,'@',(IMP)EndRow,&offOrig);
        }
    });
}
__attribute__((constructor)) static void L3Initialize(void) {
    @autoreleasepool {
        NSBundle *bundle = NSBundle.mainBundle;
        if (![bundle.bundleIdentifier isEqualToString:@"com.apple.springboard"] &&
            ![bundle.bundlePath.pathExtension isEqualToString:@"app"]) return;
        dispatch_async(dispatch_get_main_queue(), ^{ Setup(); });
    }
}
