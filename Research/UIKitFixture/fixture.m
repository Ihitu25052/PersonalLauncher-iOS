/* Self-authored R4 UIKit fixture. Not a general guest loader. */
#import <UIKit/UIKit.h>
#include <stdint.h>

@interface PLR4FixtureController : UIViewController
@property(nonatomic,copy) NSString *instanceID;
@property(nonatomic,copy) NSString *statePath;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic) NSInteger counter;
@property(nonatomic) NSUInteger appearances;
@property(nonatomic,copy) NSString *resourceText;
@property(nonatomic,copy) NSString *failure;
@end
@implementation PLR4FixtureController
- (void)loadView {
    UIView *root = [UIView new]; root.backgroundColor = UIColor.systemBackgroundColor;
    self.status = [UILabel new]; self.status.numberOfLines = 0;
    self.status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"Increase and save" forState:UIControlStateNormal];
    [button addTarget:self action:@selector(increase) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.status,button]];
    stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 20;
    stack.translatesAutoresizingMaskIntoConstraints = NO; [root addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.leadingAnchor constant:24], [stack.trailingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.trailingAnchor constant:-24], [stack.topAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.topAnchor constant:24]]];
    self.view = root;
    [self refresh];
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; self.appearances++; [self refresh]; }
- (void)refresh {
    self.status.text = [NSString stringWithFormat:@"R4 UIKit fixture %@\nResource: %@\nviewDidAppear: %lu\nCounter: %ld\n%@",self.instanceID,self.resourceText,(unsigned long)self.appearances,(long)self.counter,self.failure ?: @"Ready"];
}
- (void)increase {
    if (self.failure || self.counter >= 1000000) return;
    NSError *error = nil;
    NSInteger next = self.counter + 1;
    NSDictionary *record = @{@"counter":@(next),@"note":self.instanceID};
    NSData *encoded = [NSJSONSerialization dataWithJSONObject:record options:0 error:&error];
    NSString *parent = [self.statePath stringByDeletingLastPathComponent];
    if (!encoded || ![[NSFileManager defaultManager] createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:&error] || ![encoded writeToFile:self.statePath options:NSDataWritingAtomic error:&error]) {
        self.failure = error.localizedDescription ?: @"Save failed";
    } else { self.counter = next; }
    [self refresh];
}
@end
__attribute__((visibility("default"))) int pl_r4_marker(void) { return 0x5234; }
/* Only this known fixture, with a fixed two-ID allowlist and explicit host-supplied path. */
__attribute__((visibility("default"))) void *pl_r4_create(const char *identifier, const char *path) {
    if (![NSThread isMainThread] || !identifier || !path) return NULL;
    NSString *ident = [NSString stringWithUTF8String:identifier], *state = [NSString stringWithUTF8String:path];
    if (!ident || !state || ![@[@"r4-ui-a",@"r4-ui-b"] containsObject:ident] || ![state.lastPathComponent isEqual:@"state.json"] || ![[state stringByDeletingLastPathComponent].lastPathComponent isEqual:ident]) return NULL;
    NSBundle *bundle = [NSBundle bundleForClass:PLR4FixtureController.class];
    NSURL *resource = [bundle URLForResource:@"R4Marker" withExtension:@"txt"];
    NSString *text = resource ? [NSString stringWithContentsOfURL:resource encoding:NSUTF8StringEncoding error:NULL] : nil;
    PLR4FixtureController *vc = [PLR4FixtureController new];
    vc.instanceID = ident; vc.statePath = state;
    vc.resourceText = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"MISSING";
    if (![bundle.bundleIdentifier isEqual:@"com.personal.launcher.proof.pluikitprobe"] || ![vc.resourceText isEqual:@"R4_RESOURCE_OK"]) vc.failure = @"FAIL: resource or bundle identity";
    if ([[NSFileManager defaultManager] fileExistsAtPath:state]) {
        NSData *data = [NSData dataWithContentsOfFile:state];
        id record = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        if (![record isKindOfClass:NSDictionary.class] || ![record[@"counter"] isKindOfClass:NSNumber.class] || ![record[@"note"] isEqual:ident] || [record[@"counter"] integerValue] < 0 || [record[@"counter"] integerValue] > 1000000) vc.failure = @"FAIL: invalid saved data (not overwritten)";
        else vc.counter = [record[@"counter"] integerValue];
    }
    return (__bridge_retained void *)vc;
}
/* Distinct from UIKit application main; no second UIApplicationMain. */
int main(int argc, char **argv) { (void)argv; return (argc ^ 0x52) + 4; }
