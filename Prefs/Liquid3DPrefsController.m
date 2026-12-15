#import <UIKit/UIKit.h>
#import "../src/L3Settings.h"

@interface PSSpecifier : NSObject
- (id)propertyForKey:(NSString *)key;
@end

@interface PSListController : UIViewController {
    NSArray *_specifiers;
}
- (NSArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
@end

@interface Liquid3DPrefsController : PSListController
@property(nonatomic,strong) NSMutableDictionary *pageValues;
@end

// Only mirror these six values, never unrelated domain contents.
static NSDictionary *L3SettingsValues(void) {
    L3Config c = L3ConfigFromValues(L3Preferences());
    return @{@"Enabled": @(c.enabled), @"HideSeparators": @(c.hideSeparators),
             @"Glow": @(c.glow), @"Pill": @(c.pill),
             @"CornerRadius": @(c.radius), @"Transparency": @(c.transparency)};
}

@implementation Liquid3DPrefsController
- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}

- (NSMutableDictionary *)currentValues {
    if (!_pageValues) _pageValues = [L3SettingsValues() mutableCopy];
    return _pageValues;
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    _pageValues = nil;
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    return key ? [self currentValues][key] : [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key || ![value isKindOfClass:[NSNumber class]]) return;
    NSMutableDictionary *values = [self currentValues];
    if (!values[key]) return;
    if ([key isEqualToString:@"CornerRadius"]) value = @(L3Number(value, 20, 44));
    else if ([key isEqualToString:@"Transparency"]) value = @(L3Number(value, 25, 100));
    else value = @([value boolValue]);
    if ([values[key] isEqual:value]) return;
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, L3_DOMAIN);
    if (!CFPreferencesAppSynchronize(L3_DOMAIN)) return;
    values[key] = value;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:values
        format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    [data writeToFile:L3_SNAPSHOT atomically:YES];
    notify_post(L3_NOTIFY);
}
@end
