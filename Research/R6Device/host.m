// Disposable guest experiment. No production store, no account, no identity hooks.
#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <dlfcn.h>
#import <stdlib.h>
#import <string.h>
#import <limits.h>
#import <QuartzCore/QuartzCore.h>

static NSString *const HostID = @"com.personal.launcher.r6lab";
static NSString *statePath(NSString *name) {
    NSString *root = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
    [[NSFileManager defaultManager] createDirectoryAtPath:root withIntermediateDirectories:YES attributes:nil error:nil];
    return [root stringByAppendingPathComponent:name];
}
static BOOL writeState(NSString *name, NSString *value) {
    return [value writeToFile:statePath(name) atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static NSString *readState(NSString *name) {
    return [NSString stringWithContentsOfFile:statePath(name) encoding:NSUTF8StringEncoding error:nil];
}
static BOOL isLab(void) {
    NSString *bid = NSBundle.mainBundle.bundleIdentifier ?: @"";
    return [bid isEqualToString:HostID] || [bid hasPrefix:[HostID stringByAppendingString:@"."]];
}
static BOOL runGuest(NSString *route, int argc, char **argv) {
    NSArray *parts = [route componentsSeparatedByString:@":"];
    if (!isLab() || parts.count != 2 || ![@[@"Translate",@"TetherCam"] containsObject:parts[0]] || ![@[@"load",@"entry"] containsObject:parts[1]]) { writeState(@"R6-last.txt", @"BLOCKED: invalid route or host ID"); return NO; }
    NSString *guest = parts[0];
    NSString *name = [guest isEqualToString:@"Translate"] ? @"PLTranslateCandidate" : @"PLTetherCandidate";
    NSURL *framework = [NSBundle.mainBundle.privateFrameworksURL URLByAppendingPathComponent:[name stringByAppendingString:@".framework"] isDirectory:YES];
    NSString *path = [[framework URLByAppendingPathComponent:name] path];
    NSDictionary *metadata = [NSDictionary dictionaryWithContentsOfURL:[framework URLByAppendingPathComponent:@"GuestEntry.plist"]];
    if (![metadata[@"guest"] isEqual:guest] || ![metadata[@"entry_offset"] isKindOfClass:NSNumber.class]) { writeState(@"R6-last.txt",@"FAIL: missing guest metadata"); return NO; }
    uint64_t off = [metadata[@"entry_offset"] unsignedLongLongValue];
    if (!writeState(@"R6-last.txt",[NSString stringWithFormat:@"%@ %@: before dlopen", guest, parts[1]])) return NO;
    void *h = dlopen(path.fileSystemRepresentation, RTLD_NOW|RTLD_LOCAL);
    if (!h) { const char *err=dlerror(); writeState(@"R6-last.txt",[NSString stringWithFormat:@"%@ FAIL dlopen: %s", guest,err?:"unknown"]); return NO; }
    if (!writeState(@"R6-last.txt",[NSString stringWithFormat:@"%@ PASS dlopen; checking image",guest])) return NO;
    const struct mach_header_64 *m = NULL;
    char expected[PATH_MAX], actual[PATH_MAX];
    if (realpath(path.fileSystemRepresentation,expected)) {
        for (uint32_t i=0;i<_dyld_image_count();i++) {
            const char *p = _dyld_get_image_name(i);
            if (p && realpath(p,actual) && !strcmp(expected,actual)) { m=(const void*)_dyld_get_image_header(i); break; }
        }
    }
    BOOL valid=NO;
    if(m && m->magic==MH_MAGIC_64 && m->filetype==MH_DYLIB && m->ncmds<=4096 && m->sizeofcmds<=1048576 && off%4==0) {
        const unsigned char *p=(const unsigned char*)(m+1), *end=p+m->sizeofcmds;
        for(uint32_t i=0;i<m->ncmds;i++) {
            if(end-p<8) { valid=NO; break; }
            const struct load_command *lc=(const void*)p;
            if(lc->cmdsize<8 || lc->cmdsize>(size_t)(end-p)) { valid=NO; break; }
            if(lc->cmd==LC_SEGMENT_64 && lc->cmdsize>=sizeof(struct segment_command_64)) {
                const struct segment_command_64 *s=(const void*)p;
                if(!strncmp(s->segname,"__TEXT",16) && s->fileoff==0 && (s->initprot&4) && off>=sizeof(*m)+m->sizeofcmds && off<s->filesize && off<s->vmsize) valid=YES;
            }
            p+=lc->cmdsize;
        }
        if(p!=end) valid=NO;
    }
    if(!valid) { writeState(@"R6-last.txt",[NSString stringWithFormat:@"%@ FAIL entry range",guest]); return NO; }
    if([parts[1] isEqualToString:@"load"]) { writeState(@"R6-last.txt",[NSString stringWithFormat:@"%@ PASS dlopen and entry range. UI NOT TESTED. Close lab completely before another trial.",guest]); return NO; }
    if(!writeState(@"R6-last.txt",[NSString stringWithFormat:@"%@ ENTRY STARTED; no completion claim. If crash, reopen lab.",guest])) return NO;
    int (*entry)(int,char**)=(void*)((uintptr_t)m+off);
    int result=entry(argc,argv);
    writeState(@"R6-last.txt",[NSString stringWithFormat:@"%@ entry returned %d (UI not verified)",guest,result]);
    return YES; // Never initialize a second UIApplication after entry returns.
}
// Only exact, non-parameterized URLs may select an already audited guest.
static NSString *routeForURL(NSURL *url) {
    NSString *s=url.absoluteString;
    if ([s isEqualToString:@"pllauncher-r9://open/translate"]) return @"Translate:entry";
    if ([s isEqualToString:@"pllauncher-r9://open/tethercam"]) return @"TetherCam:entry";
    return nil;
}
static NSString *routeForQuickAction(NSString *type) {
    if ([type isEqualToString:@"pllauncher.translate"]) return @"Translate:entry";
    if ([type isEqualToString:@"pllauncher.tethercam"]) return @"TetherCam:entry";
    return nil;
}
@interface LabController : UIViewController
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) UIStackView *diagnostics;
- (BOOL)selectRoute:(NSString *)route;
@end
@implementation LabController
- (UIButton *)button:(NSString *)title route:(NSString *)route action:(SEL)action {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.accessibilityIdentifier=route;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    return b;
}
- (UILabel *)label:(NSString *)value style:(UIFontTextStyle)style {
    UILabel *label=[UILabel new]; label.text=value; label.numberOfLines=0;
    label.font=[UIFont preferredFontForTextStyle:style];
    label.adjustsFontForContentSizeCategory=YES; return label;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor=UIColor.systemBackgroundColor;
    UIScrollView *scroll=[UIScrollView new]; scroll.translatesAutoresizingMaskIntoConstraints=NO; [self.view addSubview:scroll];
    UIStackView *stack=[UIStackView new]; stack.axis=UILayoutConstraintAxisVertical; stack.spacing=14; stack.translatesAutoresizingMaskIntoConstraints=NO; [scroll addSubview:stack];
    UILayoutGuide *safe=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],[scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],[scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],[scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],[stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:20],[stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-20],[stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:20],[stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-20],[stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-40]]];
    [stack addArrangedSubview:[self label:@"Personal Launcher" style:UIFontTextStyleLargeTitle]];
    [stack addArrangedSubview:[self label:@"Select an app, close Launcher in the app switcher, then reopen. Close and reopen again to return to this menu." style:UIFontTextStyleBody]];
    for(NSString *guest in @[@"Translate",@"TetherCam"]) {
        UIButton *b=[self button:guest route:[guest stringByAppendingString:@":entry"] action:@selector(selectApp:)];
        b.backgroundColor=UIColor.secondarySystemBackgroundColor; b.layer.cornerRadius=12;
        b.titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        [stack addArrangedSubview:b];
    }
    [stack addArrangedSubview:[self label:@"YouTube Plus — unavailable (review pending)" style:UIFontTextStyleFootnote]];
    self.status=[self label:@"" style:UIFontTextStyleBody]; [stack addArrangedSubview:self.status];
    NSString *pending=readState(@"R6-route.txt"); self.status.text=pending?[NSString stringWithFormat:@"Selected: %@. Close and reopen.",pending]:@"Ready to select an app.";
    [stack addArrangedSubview:[self button:@"Cancel selection" route:nil action:@selector(cancel)]];
    [stack addArrangedSubview:[self label:@"Home Screen shortcuts: copy a link, create a Shortcuts Open URLs action and Add to Home Screen. Links select the app for the next cold launch; use only from this menu." style:UIFontTextStyleFootnote]];
    [stack addArrangedSubview:[self button:@"Copy Translate shortcut URL" route:@"pllauncher-r9://open/translate" action:@selector(copyLink:)]];
    [stack addArrangedSubview:[self button:@"Copy TetherCam shortcut URL" route:@"pllauncher-r9://open/tethercam" action:@selector(copyLink:)]];
    [stack addArrangedSubview:[self button:@"Diagnostics" route:nil action:@selector(toggleDiagnostics)]];
    self.diagnostics=[UIStackView new]; self.diagnostics.axis=UILayoutConstraintAxisVertical; self.diagnostics.spacing=8; self.diagnostics.hidden=YES; [stack addArrangedSubview:self.diagnostics];
    [self.diagnostics addArrangedSubview:[self label:readState(@"R6-last.txt") ?: @"No trial yet" style:UIFontTextStyleFootnote]];
    [self.diagnostics addArrangedSubview:[self label:@"Experimental shared sandbox. Do not enter sensitive data. This is not app isolation." style:UIFontTextStyleFootnote]];
    for(NSString *route in @[@"Translate:load",@"Translate:entry",@"TetherCam:load",@"TetherCam:entry"]) {
        [self.diagnostics addArrangedSubview:[self button:route route:route action:@selector(arm:)]];
    }
}
- (BOOL)selectRoute:(NSString *)route {
    if (!route || ![@[@"Translate:entry",@"TetherCam:entry"] containsObject:route]) return NO;
    [self loadViewIfNeeded];
    BOOL ok=writeState(@"R6-route.txt",route);
    self.status.text=ok?[NSString stringWithFormat:@"Selected: %@. Close and reopen Launcher.",[route componentsSeparatedByString:@":"][0]]:@"FAIL writing route";
    return ok;
}
- (void)selectApp:(UIButton *)sender { [self selectRoute:sender.accessibilityIdentifier]; }
- (void)copyLink:(UIButton *)sender {
    NSString *s=sender.accessibilityIdentifier;
    if (!routeForURL([NSURL URLWithString:s])) return;
    UIPasteboard.generalPasteboard.string=s;
    self.status.text=[NSString stringWithFormat:@"Copied %@. Paste into Shortcuts > Open URLs.",s];
}
- (void)toggleDiagnostics { self.diagnostics.hidden=!self.diagnostics.hidden; }
- (void)arm:(UIButton*)sender {
    NSString *route=sender.accessibilityIdentifier;
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Arm next cold launch?" message:@"Use without personal data. Close this lab in app switcher then reopen." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Arm" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){ self.status.text=writeState(@"R6-route.txt",route)?[NSString stringWithFormat:@"Armed: %@. Force-close lab and reopen.",route]:@"FAIL writing route"; }]]; [self presentViewController:a animated:YES completion:nil];
}
- (void)cancel { NSError *err=nil; NSFileManager *fm=NSFileManager.defaultManager; NSString *path=statePath(@"R6-route.txt"); BOOL ok=![fm fileExistsAtPath:path] || [fm removeItemAtPath:path error:&err]; self.status.text=ok?@"Pending selection cancelled":@"FAIL cancelling selection"; }
@end
@interface LabDelegate : UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation LabDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options { self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds]; self.window.rootViewController=[LabController new]; [self.window makeKeyAndVisible];
    UIApplicationShortcutItem *item=options[UIApplicationLaunchOptionsShortcutItemKey];
    if (item) { NSString *route=routeForQuickAction(item.type); if (route) { [(LabController *)self.window.rootViewController selectRoute:route]; return NO; } }
    return YES;
}
- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options {
    NSString *route=routeForURL(url);
    if (!route || ![self.window.rootViewController isKindOfClass:LabController.class]) return NO;
    return [(LabController *)self.window.rootViewController selectRoute:route];
}
- (void)application:(UIApplication *)application performActionForShortcutItem:(UIApplicationShortcutItem *)item completionHandler:(void (^)(BOOL))completionHandler {
    NSString *route=routeForQuickAction(item.type);
    BOOL ok=route && [self.window.rootViewController isKindOfClass:LabController.class] && [(LabController *)self.window.rootViewController selectRoute:route];
    completionHandler(ok);
}
@end
int main(int argc,char **argv) {
    @autoreleasepool {
        if(!isLab()) return 2;
        NSString *route=readState(@"R6-route.txt");
        if(route) {
            // Consume before running: a crash never automatically retries.
            if([[NSFileManager defaultManager] removeItemAtPath:statePath(@"R6-route.txt") error:nil]) {
                if(runGuest(route,argc,argv)) return 0;
                // A failed/finished load still has initializers in this process. Do not initialize host UIKit in it.
                return 0;
            }
        }
        return UIApplicationMain(argc,argv,nil,NSStringFromClass(LabDelegate.class));
    }
}
