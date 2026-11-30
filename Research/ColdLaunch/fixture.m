/* Self-authored UIKit application lifecycle probe, not a generic IPA loader. */
#import <UIKit/UIKit.h>
static NSString *PLStatePath;
static NSString *PLResource;
@interface PLR5Controller : UIViewController
@property(nonatomic,strong) UILabel *label;
@property(nonatomic) NSInteger counter;
@property(nonatomic) NSUInteger appearances;
@property(nonatomic) NSUInteger activeCount;
@property(nonatomic) NSUInteger backgroundCount;
@property(nonatomic,copy) NSString *failure;
- (void)refresh;
@end
@implementation PLR5Controller
- (void)loadView {
    UIView *root = [UIView new]; root.backgroundColor = UIColor.systemBackgroundColor;
    self.label = [UILabel new]; self.label.numberOfLines = 0;
    self.label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"Increase and save" forState:UIControlStateNormal];
    [button addTarget:self action:@selector(increase) forControlEvents:UIControlEventTouchUpInside];
    UILabel *hint = [UILabel new]; hint.numberOfLines = 0;
    hint.text = @"To return: close this app in the app switcher, then open Personal Launcher again.";
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.label,button,hint]];
    stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 20; stack.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.leadingAnchor constant:24],[stack.trailingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.trailingAnchor constant:-24],[stack.topAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.topAnchor constant:24]]];
    self.view = root;
    if ([[NSFileManager defaultManager] fileExistsAtPath:PLStatePath]) {
        NSData *data = [NSData dataWithContentsOfFile:PLStatePath];
        id record = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        if (![record isKindOfClass:NSDictionary.class] || ![record[@"counter"] isKindOfClass:NSNumber.class] || ![record[@"note"] isEqual:@"r5-cold"] || [record[@"counter"] integerValue]<0 || [record[@"counter"] integerValue]>1000000) self.failure=@"FAIL: saved data invalid; not overwritten";
        else self.counter=[record[@"counter"] integerValue];
    }
    [self refresh];
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; self.appearances++; [self refresh]; }
- (void)refresh {
    self.label.text = [NSString stringWithFormat:@"R5 UIKit cold launch\nUIApplicationDelegate: didFinishLaunching\nResource: %@\nviewDidAppear: %lu\nDidBecomeActive: %lu\nDidEnterBackground: %lu\nCounter: %ld\n%@",PLResource,(unsigned long)self.appearances,(unsigned long)self.activeCount,(unsigned long)self.backgroundCount,(long)self.counter,self.failure ?: @"Ready"];
}
- (void)increase {
    if (self.failure || self.counter>=1000000) return;
    NSError *error=nil; NSInteger next=self.counter+1;
    NSData *encoded=[NSJSONSerialization dataWithJSONObject:@{@"counter":@(next),@"note":@"r5-cold"} options:0 error:&error];
    if (!encoded || ![[NSFileManager defaultManager] createDirectoryAtPath:PLStatePath.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error] || ![encoded writeToFile:PLStatePath options:NSDataWritingAtomic error:&error]) self.failure=error.localizedDescription ?: @"Save failed";
    else self.counter=next;
    [self refresh];
}
@end
@interface PLR5Delegate : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) PLR5Controller *controller;
@end
@implementation PLR5Delegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    (void)application; (void)launchOptions;
    self.controller=[PLR5Controller new];
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController=self.controller; [self.window makeKeyAndVisible]; return YES;
}
- (void)applicationDidBecomeActive:(UIApplication *)application { (void)application; self.controller.activeCount++; [self.controller refresh]; }
- (void)applicationDidEnterBackground:(UIApplication *)application { (void)application; self.controller.backgroundCount++; [self.controller refresh]; }
@end
__attribute__((visibility("default"))) int pl_r5_marker(void) { return 0x5235; }
__attribute__((visibility("default"))) int pl_r5_prepare(const char *state) {
    if (![NSThread isMainThread] || !state) return 1;
    NSString *path=[NSString stringWithUTF8String:state];
    if (![path.lastPathComponent isEqual:@"state.json"] || ![path.stringByDeletingLastPathComponent.lastPathComponent isEqual:@"r5-cold"]) return 2;
    NSBundle *bundle=[NSBundle bundleForClass:PLR5Delegate.class];
    NSURL *expected=[NSBundle.mainBundle.privateFrameworksURL URLByAppendingPathComponent:@"PLColdProbe.framework" isDirectory:YES];
    if (![bundle.bundleURL.URLByResolvingSymlinksInPath.path.stringByStandardizingPath isEqual:expected.URLByResolvingSymlinksInPath.path.stringByStandardizingPath] || ![[bundle objectForInfoDictionaryKey:@"PLFixtureIdentity"] isEqual:@"pl-r5-cold-v1"]) return 3;
    NSURL *url=[bundle URLForResource:@"R5Marker" withExtension:@"txt"];
    NSString *text=url ? [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:NULL] : nil;
    PLResource=[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (![PLResource isEqual:@"R5_RESOURCE_OK"]) return 4;
    PLStatePath=path; return 0;
}
__attribute__((visibility("default"))) int pl_r5_start(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(PLR5Delegate.class)); }
}
/* This executable is only used as the controlled conversion input. The host calls
   the same lifecycle function after supplying an explicit path through prepare. */
int main(int argc, char **argv) { return pl_r5_start(argc,argv); }
