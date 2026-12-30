#import "Bridge.h"
#import <ApplicationServices/ApplicationServices.h>
#import <mach/mach.h>

uint64_t footprint(void) {
    task_vm_info_data_t vm={0};
    mach_msg_type_number_t count=TASK_VM_INFO_COUNT;
    if(task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&vm,&count)!=KERN_SUCCESS) return 0;
    return vm.phys_footprint;
}

void sendWord(NSFileHandle *pipe,uint32_t word) {
    if (!pipe) return;
    ssize_t result;
    do { result=write(pipe.fileDescriptor,&word,sizeof word); } while(result==-1 && errno==EINTR);
}

// UI <-> controller use two private pipes. EOF closes the child if its
// controller quits or crashes. Reads may combine or split message frames.
void listenPipe(NSFileHandle *pipe,void (^handler)(uint32_t),void (^closed)(void)) {
    NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
    __block __weak id observer;
    __block uint32_t word=0;
    __block int offset=0;
    observer=[center addObserverForName:NSFileHandleReadCompletionNotification object:pipe
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){
            NSData *data=n.userInfo[NSFileHandleNotificationDataItem];
            if(!data.length){
                [NSNotificationCenter.defaultCenter removeObserver:observer]; observer=nil;
                closed(); return;
            }
            const uint8_t *bytes=data.bytes;
            for(NSUInteger i=0;i<data.length;i++){
                ((uint8_t *)&word)[offset++]=bytes[i];
                if(offset==4){offset=0; handler(word);}
            }
            [pipe readInBackgroundAndNotify];
        }];
    [pipe readInBackgroundAndNotify];
}

static void after(double seconds,void (^action)(void)){
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,seconds*NSEC_PER_SEC),dispatch_get_main_queue(),action);
}
static NSString *const key=@"ScrollOptionsV1";


// Draw the existing two arrows as a monochrome template, avoiding PNG decode.
static NSImage *arrows(void) {
    NSImage *image=[NSImage imageWithSize:NSMakeSize(18,18) flipped:NO drawingHandler:^BOOL(NSRect dst) {
        CGContextRef ctx=NSGraphicsContext.currentContext.CGContext;
        CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx,dst.origin.x,dst.origin.y);
        CGContextScaleCTM(ctx,dst.size.width/100,dst.size.height/100);
        CGContextSetGrayStrokeColor(ctx,0,1);
        CGContextSetLineWidth(ctx,9);
        CGContextSetLineCap(ctx,kCGLineCapRound);
        CGContextSetLineJoin(ctx,kCGLineJoinRound);
        for(int i=0;i<2;++i){
            CGContextMoveToPoint(ctx,31,16);
            CGContextAddLineToPoint(ctx,31,84);
            CGContextMoveToPoint(ctx,12,65);
            CGContextAddLineToPoint(ctx,31,84);
            CGContextAddLineToPoint(ctx,50,65);
            CGContextStrokePath(ctx);
            CGContextTranslateCTM(ctx,100,100);
            CGContextRotateCTM(ctx,M_PI);
        }
        CGContextRestoreGState(ctx);
        return YES;
    }];
    image.template=YES;
    return image;
}

@interface Controller : NSObject<NSApplicationDelegate, NSMenuDelegate>
@property NSStatusItem *item;
@property NSFileHandle *session;
@property BOOL quitting;
@property NSTask *panel;
@property NSFileHandle *toPanel;
@property NSTimer *retry;
@property uint32_t options, state;
@property BOOL demo, prompted;
@end

@implementation Controller

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    BOOL returning=NO;
    if(!self.demo){
        self.session=claimSession(&returning,NO);
        if(!self.session){[NSApp terminate:nil];return;}
    }
    NSNumber *saved=self.demo?nil:[NSUserDefaults.standardUserDefaults objectForKey:key];
    self.options=prefs_update(saved.unsignedIntValue,saved?0:Reset);
    if(!saved && !self.demo){
        // Keep the menu bar visible on first launch.
        [NSUserDefaults.standardUserDefaults setInteger:self.options forKey:key];
    }
    NSNotificationCenter *nc=NSWorkspace.sharedWorkspace.notificationCenter;
    [nc addObserver:self selector:@selector(wake:) name:NSWorkspaceDidWakeNotification object:nil];
    [self refresh];
    if(self.demo){[self benchmark];}
    else if(!saved || returning || ((self.options&Enabled) && (self.state&(NeedsAX|Failed)))){
        [self settings:nil];
    }else if(self.options&Hide){
        NSAppleEventDescriptor *launch=NSAppleEventManager.sharedAppleEventManager.currentAppleEvent;
        if([launch paramDescriptorForKeyword:keyAEPropData].enumCodeValue==keyAELaunchedAsLogInItem
           || [launch paramDescriptorForKeyword:keyAELaunchedAsLogInItem]){
            [self enterEco];return;
        }
        [self settings:nil];
    }
}
- (void)wake:(id)sender {engine_stop(); [self refresh];}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    [self settings:nil]; return NO;
}
- (void)applicationWillTerminate:(NSNotification *)n {
    self.quitting=YES;
    engine_stop();
    [self.retry invalidate];
    [self.toPanel closeFile];
}
- (void)refresh {
    uint32_t next=self.options;
    if(self.demo)next|=Demo;
    if(!self.demo && !AXIsProcessTrusted())next|=NeedsAX;
    if(self.panel && !self.demo){
        SMAppServiceStatus status=SMAppService.mainAppService.status;
        if(status==SMAppServiceStatusEnabled)next|=Login;
        if(status==SMAppServiceStatusRequiresApproval)next|=Approval;
    }
    next|=engine_apply(next);
    self.state=next;
    if(self.panel && !self.retry && (next&(NeedsAX|Approval|Failed))) {
        self.retry=[NSTimer scheduledTimerWithTimeInterval:2 target:self selector:@selector(recheck:) userInfo:nil repeats:YES];
        self.retry.tolerance=0.4;
    } else if(!self.panel || !(next&(NeedsAX|Approval|Failed))) {
        [self.retry invalidate]; self.retry=nil;
    }
    if(next&Hide){
        if(self.item){[NSStatusBar.systemStatusBar removeStatusItem:self.item]; self.item=nil;}
    }else {
        if(!self.item){
            self.item=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
            NSImage *img=arrows();
            self.item.button.image=img;
            if(!img) self.item.button.title=@"⇅";
            self.item.menu=[[NSMenu alloc] initWithTitle:@"ScrollFlow"];
            self.item.menu.delegate=self;
        }
        self.item.button.alphaValue=(next&(Active|Demo))?1.0:0.52;
        self.item.button.toolTip=[@"ScrollFlow · " stringByAppendingString:self.statusText];
    }
    sendWord(self.toPanel,self.state);
}
- (void)recheck:(id)sender {
    [self refresh];
}
- (NSString *)statusText {
    if(self.demo)return @"离线测试";
    if(!(self.state&Enabled))return @"已暂停";
    if(self.state&NeedsAX)return @"需要辅助功能权限";
    if(self.state&Failed)return @"监听失败，请重试";
    if(!(self.state&(Mouse|Pad)) || !(self.state&(Vertical|Horizontal)))return @"没有选中设备或方向";
    return @"正在运行";
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [self refresh];
    [menu removeAllItems];
    [menu addItemWithTitle:[@"ScrollFlow  ·  " stringByAppendingString:self.statusText] action:NULL keyEquivalent:@""];
    [menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *toggle=[menu addItemWithTitle:@"启用滚动反转" action:@selector(toggle:) keyEquivalent:@""];
    toggle.target=self;
    toggle.state=(self.options&Enabled)?NSControlStateValueOn:NSControlStateValueOff;
    [menu addItemWithTitle:@"设置…" action:@selector(settings:) keyEquivalent:@","].target=self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"退出 ScrollFlow" action:@selector(terminate:) keyEquivalent:@"q"].target=NSApp;
}
- (void)toggle:(id)sender {[self change:Enabled];}
- (void)change:(uint32_t)action {
    switch(action){
        case Quit:self.quitting=YES;[NSApp terminate:nil];return;
        case Refresh:break;
        case Authorize:{
            if(self.demo)break;
            if(!self.prompted && !AXIsProcessTrusted()){
                self.prompted=YES;
                AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES});
            }else{
                [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
            }
            break;
        }
        case Login:{
            if(self.demo)break;
            SMAppService *service=SMAppService.mainAppService;
            NSError *err=nil;
            if(service.status==SMAppServiceStatusEnabled)[service unregisterAndReturnError:&err];
            else if(service.status==SMAppServiceStatusRequiresApproval)[SMAppService openSystemSettingsLoginItems];
            else [service registerAndReturnError:&err];
            if(err){[NSApp activateIgnoringOtherApps:YES]; [[NSAlert alertWithError:err] runModal];}
            break;
        }
        default:
            // Reset only the scroll profile. Icon visibility and login are separate.
            self.options=prefs_update(self.options,action) | (action==Reset ? (self.options&Hide) : 0);
            if(!self.demo)[NSUserDefaults.standardUserDefaults setInteger:self.options forKey:key];
    }
    [self refresh];
}
- (void)settings:(id)sender {
    if(self.panel.running){[self refresh];sendWord(self.toPanel,Show);return;}
    NSTask *child=[NSTask new];
    child.executableURL=NSBundle.mainBundle.executableURL;
    child.arguments=@[self.demo?@"--demo-panel":@"--panel"];
    NSPipe *input=[NSPipe pipe], *output=[NSPipe pipe];
    child.standardInput=input;
    child.standardOutput=output;
    NSError *err=nil;
    if(![child launchAndReturnError:&err]){[[NSAlert alertWithError:err] runModal];return;}
    self.panel=child;
    self.toPanel=input.fileHandleForWriting;
    __weak Controller *weakSelf=self;
    listenPipe(output.fileHandleForReading,^(uint32_t action){
        if(weakSelf.panel==child)[weakSelf change:action];
    },^{
        if(weakSelf.panel!=child)return;
        weakSelf.panel=nil; weakSelf.toPanel=nil;
        if(weakSelf.quitting)return;
        if(!weakSelf.demo && (weakSelf.options&Hide)){
            [weakSelf enterEco];
        }else [weakSelf refresh];
    });
    [self refresh];
}
- (void)enterEco {
    if(self.demo || self.quitting)return;
    [self.retry invalidate];self.retry=nil;
    if(!(self.options&Enabled) || !AXIsProcessTrusted()){
        [NSApp terminate:nil];return;
    }
    [NSUserDefaults.standardUserDefaults synchronize];
    engine_stop();
    if(startEco(self.session,self.options,NO)){
        self.quitting=YES;
        [NSApp terminate:nil];return;
    }
    // If macOS refuses the hand-off, keep a reachable menu and restore the tap.
    self.options&=~Hide;
    [NSUserDefaults.standardUserDefaults setInteger:self.options forKey:key];
    [self refresh];
    NSAlert *alert=[NSAlert new];
    alert.messageText=@"暂时无法启用低内存模式";
    alert.informativeText=@"已恢复菜单栏。请检查辅助功能权限后再试。";
    [alert runModal];
}
- (void)sample:(const char *)label {
    fprintf(stderr,"%-18s pid=%d phys_footprint=%.2f MiB panel=%d\n",label,getpid(),footprint()/1048576.,self.panel.processIdentifier);
}
- (void)benchmark {
    // The demo never installs a system tap or writes user defaults.
    after(2,^{[self sample:"idle"];});
    after(3,^{
        uint64_t passed=stress_events();
        fprintf(stderr,"offline CoreGraphics checks: %llu / 100000\n",passed);
    });
    after(4,^{[self sample:"after events"];[self menuNeedsUpdate:self.item.menu];[self settings:nil];});
    after(7,^{
        [self sample:"panel open"];
        fprintf(stderr,"slider + checkbox round trip: %s\n",self.options==(((prefs_update(0,Reset)^Pad)&~StepMask) | (5<<StepShift))?"PASS":"FAIL");
        [self change:Reset];
    });
    after(8,^{sendWord(self.toPanel,ClosePanel);});
    after(10,^{[self sample:"panel closed"];[self settings:nil];});
    after(12,^{sendWord(self.toPanel,ClosePanel);});
    after(14,^{[self sample:"closed twice"];[self change:Hide];});
    after(16,^{[self sample:"hidden"];[NSApp terminate:nil];});
}
@end

void run_app(int mode){
    @autoreleasepool{
        if(mode==4 || mode==5){
            if(mode==5 && NSProcessInfo.processInfo.arguments.count==2){
                BOOL returning=NO;
                NSFileHandle *lock=claimSession(&returning,YES);
                if(!lock || !startEco(lock,prefs_update(0,Reset)|Hide,YES)){
                    fprintf(stderr,"eco test launch failed\n");exit(1);
                }
            }else runEco(mode==5);
            return;
        }
        @autoreleasepool {
            [NSApplication sharedApplication];
            [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        }
        if(mode==1 || mode==3){run_panel(mode==3);return;}
        __attribute__((objc_precise_lifetime)) Controller *controller=[Controller new];
        controller.demo=mode==2;
        NSApp.delegate=controller;
        [NSApp run];
    }
}
