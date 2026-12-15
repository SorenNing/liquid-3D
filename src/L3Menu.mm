#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <string.h>

extern "C" void *L3CreatePlatter(void);
static IMP radiusOrig, contentOrig, addedOrig;
static id ReadObject(id receiver, const char *name);
static CGFloat Radius(CGRect b) {
    return CGRectIsEmpty(b) ? 20 : MIN(20.0, .5*MIN(b.size.width,b.size.height));
}
static CGFloat MenuRadius(UIView *v,SEL cmd) {
    if (UIAccessibilityIsReduceTransparencyEnabled()) return ((CGFloat(*)(id,SEL))radiusOrig)(v,cmd);
    return Radius(v.bounds);
}
static UIView *Part(UIView *host, const char *name) {
    id obj = ReadObject(host,name);
    if (!obj && host) {
        NSString *key = [@"_" stringByAppendingString:[NSString stringWithUTF8String:name]];
        Ivar ivar = class_getInstanceVariable(object_getClass(host),key.UTF8String);
        if (ivar && ivar_getTypeEncoding(ivar) && *ivar_getTypeEncoding(ivar)=='@') obj = object_getIvar(host,ivar);
    }
    if (![obj isKindOfClass:UIView.class] || obj == host || ![obj isDescendantOfView:host]) return nil;
    return obj;
}
static Class listClass;
static char stateKey, pillKey, lastKey;
static IMP layoutOrig, windowOrig, gestureOrig, cellLayoutOrig, highlightOrig, selectedOrig, reuseOrig, onOrig, offOrig;

@interface L3MenuState : NSObject
@property(nonatomic,strong) UIView *glass;
@property(nonatomic,strong) NSHashTable<UIView *> *muted;
@property(nonatomic,strong) UIColor *background;
@property(nonatomic,copy) CALayerCornerCurve curve;
@property(nonatomic) CGFloat radius, applied;
@property(nonatomic) BOOL styled, pending, iconLogged;
@property(nonatomic) NSInteger route;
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
static BOOL ContainsContent(UIView *v,unsigned depth) {
    if (!depth || [v isKindOfClass:UIControl.class] || [v isKindOfClass:UIScrollView.class] ||
        [v isKindOfClass:UICollectionReusableView.class] || [v isKindOfClass:UILabel.class] ||
        [v isKindOfClass:listClass] || v.isAccessibilityElement) return YES;
    for (UIView *child in v.subviews)
        if (ContainsContent(child,depth-1)) return YES;
    return NO;
}
// Visit only the background branches. An effect hosting menu content must stay visible.
static void Collect(UIView *v, UIView *list, L3MenuState *s, UIView *bg, UIView *obscuring,
                    NSMutableSet<UIView *> *found, unsigned depth) {
    if (!depth || v == s.glass || v == s.light || [v isKindOfClass:listClass] ||
        [v isKindOfClass:UIControl.class] || [v isKindOfClass:UIScrollView.class] ||
        [v isKindOfClass:UICollectionReusableView.class]) return;
    BOOL named = v == bg || v == obscuring;
    BOOL effect = [v isKindOfClass:UIVisualEffectView.class];
    BOOL backing = [NSStringFromClass(v.class) isEqualToString:@"_UIVisualEffectBackdropView"];
    if (named || effect || backing) {
        CGRect r = [v convertRect:v.bounds toView:list];
        CGRect overlap = CGRectIntersection(list.bounds,r);
        if (named || (overlap.size.width >= list.bounds.size.width*.85 && overlap.size.height >= list.bounds.size.height*.85)) {
            if (!ContainsContent(v,10)) { [found addObject:v]; return; }
        }
    }
    for (UIView *child in v.subviews) Collect(child,list,s,bg,obscuring,found,depth-1);
}
static void Reconcile(L3MenuState *s, NSSet<UIView *> *found) {
    for (UIView *old in s.muted.allObjects) {
        if ([found containsObject:old]) continue;
        if (old.hidden) old.hidden = NO;
        [s.muted removeObject:old];
    }
    for (UIView *v in found) {
        if (v.hidden) continue;
        [s.muted addObject:v]; v.hidden = YES;
    }
}
static void Restore(UIView *list,L3MenuState *s) {
    Reconcile(s,nil);
    if (s.styled) {
        if (list.layer.cornerRadius == s.applied) list.layer.cornerRadius = s.radius;
        if ([list.layer.cornerCurve isEqual:kCACornerCurveCircular]) list.layer.cornerCurve = s.curve;
        if ([list.backgroundColor isEqual:UIColor.clearColor]) list.backgroundColor = s.background;
        s.styled = NO;
    }
    [s.glass removeFromSuperview]; s.glass = nil;
}
static void Refresh(UIView *list) {
    if (!NSThread.isMainThread) return;
    L3MenuState *s = State(list);
    if (s.busy) return;
    if (!list.window) {
        if (!s) return;
        s.busy = YES;
        Restore(list,s);
        [s.light removeFromSuperview]; s.light = nil; s.spot = nil;
        for (UIView *pill in s.pills.allObjects) {
            [pill.layer removeAllAnimations]; pill.alpha = 0; [pill removeFromSuperview];
        }
        objc_setAssociatedObject(list, &stateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!s) {
        s = [L3MenuState new]; s.pills = [NSHashTable weakObjectsHashTable];
        s.muted = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(list,&stateKey,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    s.busy = YES;
    CGRect b = list.bounds;
    if (s.light) { s.light.frame = b; s.light.layer.cornerRadius = Radius(b); }
    BOOL reduced = UIAccessibilityIsReduceTransparencyEnabled();
    if (!reduced && b.size.width > 2 && b.size.height > 2 && b.size.width <= 1500 && b.size.height <= 2048 &&
        isfinite(b.origin.x) && isfinite(b.origin.y)) {
        if (!s.glass) s.glass = (__bridge_transfer UIView *)L3CreatePlatter();
        UIView *glass = s.glass;
        if (glass && glass.superview != list) [list insertSubview:glass atIndex:0];
        if (glass && list.subviews.firstObject != glass) [list sendSubviewToBack:glass];
        if (glass && !CGRectEqualToRect(glass.frame,b)) glass.frame = b;
        [glass layoutIfNeeded];
        if (glass.window == list.window && glass.superview == list && !glass.hidden && glass.alpha > 0) {
            if (!s.styled) {
                s.background = list.backgroundColor; s.radius = list.layer.cornerRadius;
                s.curve = list.layer.cornerCurve; s.styled = YES;
            }
            s.applied = Radius(b);
            if (list.layer.cornerRadius != s.applied) list.layer.cornerRadius = s.applied;
            if (![list.layer.cornerCurve isEqual:kCACornerCurveCircular]) list.layer.cornerCurve = kCACornerCurveCircular;
            if (![list.backgroundColor isEqual:UIColor.clearColor]) list.backgroundColor = UIColor.clearColor;
            UIView *bg = Part(list,"bgView"), *obscuring = Part(list,"obscuringMaterialView");
            NSMutableSet *found = [NSMutableSet set];
            for (UIView *v in list.subviews) Collect(v,list,s,bg,obscuring,found,5);
            Reconcile(s,found);
        } else Restore(list,s);
    } else Restore(list,s);
    NSInteger route = s.styled ? (s.muted.count ? 1 : 2) : (reduced ? 3 : 4);
    if (route != s.route) {
        s.route = route;
        NSLog(@"[Liquid3D] route=%@ muted=%lu",(@[@"",@"platter",@"platter-no-background",@"reduced",@"waiting"])[route],(unsigned long)s.muted.count);
    }
    s.busy = NO;
}
static void Added(UIView *list,SEL cmd,UIView *child) {
    ((void(*)(id,SEL,id))addedOrig)(list,cmd,child);
    L3MenuState *s = State(list);
    if (!s || s.busy || s.pending || child == s.light || child == s.glass || !list.window) return;
    s.pending = YES;
    __weak UIView *weakList = list;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *view = weakList;
        s.pending = NO;
        if (view && State(view) == s) Refresh(view);
    });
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
        && g.numberOfTouches && s && list.window;
    if (last != s || !tracking) Fade(last.light, NO, .16, .34);
    if (!tracking) {
        objc_setAssociatedObject(menu,&lastKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (last != s) objc_setAssociatedObject(menu,&lastKey,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!s.light) {
        UIView *v = Decoration(); v.frame = list.bounds; v.clipsToBounds = YES;
        v.layer.cornerRadius = Radius(list.bounds); v.layer.cornerCurve = kCACornerCurveCircular;
        CAGradientLayer *spot = [CAGradientLayer layer];
        spot.type = kCAGradientLayerRadial;
        spot.bounds = CGRectMake(0,0,230,230);
        spot.startPoint = CGPointMake(.5,.5); spot.endPoint = CGPointMake(1,1);
        spot.colors = @[(id)[UIColor colorWithWhite:1 alpha:.34].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
        [v.layer addSublayer:spot];
        s.light = v; s.spot = spot;
        [list addSubview:v];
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
static BOOL Visible(UIView *v) {
    return v && !v.hidden && v.alpha > .01 && !CGRectIsEmpty(v.bounds);
}
static void ContentLayout(UIView *row,SEL cmd) {
    ((void(*)(id,SEL))contentOrig)(row,cmd);
    L3MenuState *s = Owner(row);
    if (!s || !row.window || Visible(Part(row,"securePasteButtonSlotView"))) return;
    UIView *icon = Part(row,"iconView");
    if (!Visible(icon)) icon = Part(row,"iconImageView");
    UIView *title = Part(row,"labelStackView");
    if (!Visible(title)) title = Part(row,"titleLabel");
    if (!Visible(icon)) {
        UIView *candidate = Part(row,"trailingImageView");
        if (![candidate isKindOfClass:UIImageView.class] || !((UIImageView *)candidate).image ||
            candidate.bounds.size.width < 14 || Visible(Part(row,"accessoryButton"))) return;
        icon = candidate;
    }
    if (!Visible(icon) || !Visible(title) || icon == title || [icon isDescendantOfView:title] ||
        [title isDescendantOfView:icon] || [icon isKindOfClass:UIControl.class] ||
        !CGAffineTransformIsIdentity(icon.transform) || !CGAffineTransformIsIdentity(title.transform)) return;
    if ([icon isKindOfClass:UIImageView.class] && !((UIImageView *)icon).image) return;
    CGRect b=row.bounds, i=[icon convertRect:icon.bounds toView:row], t=[title convertRect:title.bounds toView:row];
    if (i.size.width > 48 || i.size.height > 48 || CGRectIsEmpty(b)) return;
    CGFloat left=CGRectGetMinX(b)+16, right=CGRectGetMaxX(b)-16;
    const char *parts[]={"leadingImageView","decorationImageView","trailingView","accessoryButton","trailingImageView"};
    for (auto name : parts) {
        UIView *v=Part(row,name);
        if (!Visible(v) || v==icon || v==title || [v isDescendantOfView:icon] || [icon isDescendantOfView:v] || [v isDescendantOfView:title]) continue;
        if ([v isKindOfClass:UIImageView.class] && !((UIImageView *)v).image) continue;
        CGRect r=[v convertRect:v.bounds toView:row];
        if (CGRectGetMidX(r) < CGRectGetMidX(b)) left=MAX(left,CGRectGetMaxX(r)+6);
        else right=MIN(right,CGRectGetMinX(r)-6);
    }
    i.origin.x = left;
    t.origin.x = CGRectGetMaxX(i)+12;
    t.size.width = right-t.origin.x;
    if (t.size.width < 36 || !isfinite(t.size.width)) return;
    CGRect a=[row convertRect:i toView:icon.superview], d=[row convertRect:t toView:title.superview];
    if ((icon.superview.clipsToBounds && !CGRectContainsRect(icon.superview.bounds,a)) ||
        (title.superview.clipsToBounds && !CGRectContainsRect(title.superview.bounds,d))) return;
    if (!CGRectEqualToRect(icon.frame,a)) icon.frame=a;
    if (!CGRectEqualToRect(title.frame,d)) title.frame=d;
    if (!s.iconLogged) { s.iconLogged=YES; NSLog(@"[Liquid3D] icon=left"); }
}
static void Pill(UICollectionViewCell *cell, BOOL show) {
    UIView *pill = objc_getAssociatedObject(cell,&pillKey);
    L3MenuState *s = Owner(cell);
    if (!s || !cell.window || !show) {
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
    if (!s || ![path isKindOfClass:NSIndexPath.class] || path.length != 2) return;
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

// Install only on the named menu classes, never on an inherited method's owner.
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
        Install(listClass,@selector(didAddSubview:),'@',(IMP)Added,&addedOrig);
        SEL radius = sel_registerName("_clampedCornerRadius");
        Method method = class_getInstanceMethod(listClass,radius);
        if (method && method_getNumberOfArguments(method)==2 && method_getTypeEncoding(method)[0]==@encode(CGFloat)[0] && !radiusOrig) {
            radiusOrig = method_getImplementation(method);
            if (radiusOrig && radiusOrig != (IMP)MenuRadius)
                class_replaceMethod(listClass,radius,(IMP)MenuRadius,method_getTypeEncoding(method));
        }
        Class content = NSClassFromString(@"_UIContextMenuCellContentView");
        if ([content isSubclassOfClass:UIView.class])
            Install(content,@selector(layoutSubviews),0,(IMP)ContentLayout,&contentOrig);
        NSLog(@"[Liquid3D] ready list=%d content=%d",layoutOrig!=nullptr,contentOrig!=nullptr);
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
