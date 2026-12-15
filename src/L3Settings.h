#pragma once

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <math.h>
#import <notify.h>

#define L3_NOTIFY "com.ning.liquid3d.changed"
#define L3_DOMAIN CFSTR("com.ning.liquid3d")
#define L3_SNAPSHOT @"/var/mobile/Library/Accessibility/com.ning.liquid3d.plist"

typedef struct {
    BOOL enabled, hideSeparators, glow, pill;
    CGFloat radius, transparency;
} L3Config;

static inline NSDictionary *L3Preferences(void) {
    CFPreferencesAppSynchronize(L3_DOMAIN);
    return CFBridgingRelease(CFPreferencesCopyMultiple(NULL, L3_DOMAIN,
        kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
}

static inline CGFloat L3Number(id value, CGFloat fallback, CGFloat upper) {
    if (![value isKindOfClass:[NSNumber class]]) return fallback;
    CGFloat n = [value doubleValue];
    return isfinite(n) ? MIN(upper, MAX(0.0, n)) : fallback;
}

static inline L3Config L3ConfigFromValues(NSDictionary *values) {
    L3Config config = {
        L3Number(values[@"Enabled"], 1, 1) != 0,
        L3Number(values[@"HideSeparators"], 1, 1) != 0,
        L3Number(values[@"Glow"], 1, 1) != 0,
        L3Number(values[@"Pill"], 1, 1) != 0,
        L3Number(values[@"CornerRadius"], 20, 44),
        L3Number(values[@"Transparency"], 25, 100)
    };
    return config;
}

static inline L3Config L3ReadConfig(void) {
    // A host app may see an empty, container-local preferences domain.
    NSDictionary *values = L3Preferences();
    if (!values.count) {
        NSURL *url = [NSURL fileURLWithPath:L3_SNAPSHOT];
        values = [NSDictionary dictionaryWithContentsOfURL:url error:NULL];
    }
    return L3ConfigFromValues(values);
}
