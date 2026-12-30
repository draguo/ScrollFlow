#import "Bridge.h"

@interface Canvas : NSView
@end
@implementation Canvas
- (BOOL)isFlipped{return YES;}
- (void)drawRect:(NSRect)rect {
    [NSColor.windowBackgroundColor setFill]; NSRectFill(self.bounds);
    NSRect groups[]={NSMakeRect(20,90,386,98),NSMakeRect(20,202,386,112),NSMakeRect(20,328,386,112)};
    for(int i=0;i<3;i++){
        NSBezierPath *box=[NSBezierPath bezierPathWithRoundedRect:groups[i] xRadius:11 yRadius:11];
        [NSColor.controlBackgroundColor setFill]; [box fill];
        [NSColor.separatorColor setStroke]; box.lineWidth=.5; [box stroke];
    }
    [NSColor.separatorColor setFill];
    NSRectFillUsingOperation(NSMakeRect(36,139,354,.5),NSCompositingOperationSourceOver);
    NSRectFillUsingOperation(NSMakeRect(36,374,354,.5),NSCompositingOperationSourceOver);
}
@end

@interface Panel : NSObject<NSApplicationDelegate,NSWindowDelegate>
@property NSWindow *window;
@property NSView *view;
@property NSFileHandle *outgoing;
@property NSMutableDictionary<NSNumber *,NSControl *> *controls;
@property NSTextField *status,*value,*loginLabel;
@property NSButton *authorize;
@property NSSlider *step;
@property BOOL demo;
@property uint32_t current;
@end

@implementation Panel
- (NSTextField *)text:(NSString *)title x:(int)x y:(int)y w:(int)w size:(CGFloat)size bold:(BOOL)bold {
    NSTextField *field=[NSTextField labelWithString:title];
    field.font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];
    field.textColor=bold?NSColor.labelColor:NSColor.secondaryLabelColor;
    field.frame=NSMakeRect(x,y,w,ceil(size*1.6)+2);
    [self.view addSubview:field];
    return field;
}
- (void)control:(NSControl *)control tag:(int)tag {
    control.tag=tag;control.target=self;control.action=@selector(performChange:);
    self.controls[@(tag)]=control;
    [self.view addSubview:control];
}
- (void)toggle:(int)tag label:(NSString *)label y:(int)y {
    NSSwitch *s=[NSSwitch new];
    s.frame=NSMakeRect(350,y,40,25);
    [s setAccessibilityLabel:label];
    [self control:s tag:tag];
}
- (void)check:(int)tag label:(NSString *)label x:(int)x y:(int)y {
    NSButton *b=[NSButton checkboxWithTitle:label target:nil action:NULL];
    b.frame=NSMakeRect(x,y,110,24);
    [self control:b tag:tag];
}
- (NSButton *)button:(NSString *)label tag:(int)tag x:(int)x y:(int)y width:(int)width {
    NSButton *button=[NSButton buttonWithTitle:label target:nil action:NULL];
    button.frame=NSMakeRect(x,y,width,32);
    [self control:button tag:tag];
    return button;
}
- (void)build {
    self.controls=[NSMutableDictionary dictionary];
    NSRect rect=NSMakeRect(0,0,426,504);
    self.window=[[NSWindow alloc] initWithContentRect:rect styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable
                                              backing:NSBackingStoreBuffered defer:NO];
    self.window.releasedWhenClosed=NO;self.window.delegate=self;
    self.window.title=@"ScrollFlow 设置";
    self.window.restorable=NO;
    [self.window center];
    self.view=[[Canvas alloc] initWithFrame:rect];
    self.window.contentView=self.view;
    NSImageView *mark=[NSImageView imageViewWithImage:[NSImage imageNamed:@"Mark"]];
    mark.frame=NSMakeRect(16,16,55,55);mark.imageScaling=NSImageScaleProportionallyUpOrDown;
    [self.view addSubview:mark];
    [self text:@"滚动反转" x:78 y:21 w:175 size:18 bold:YES];
    self.status=[self text:@"" x:78 y:50 w:260 size:12 bold:NO];
    self.authorize=[self button:@"授权…" tag:Authorize x:257 y:17 width:76];
    [self toggle:Enabled label:@"启用滚动反转" y:28];

    [self text:@"反转设备" x:36 y:105 w:90 size:13 bold:YES];
    [self check:Mouse label:@"鼠标滚轮" x:145 y:102];
    [self check:Pad label:@"触控板" x:281 y:102];
    [self text:@"反转方向" x:36 y:154 w:90 size:13 bold:YES];
    [self check:Vertical label:@"垂直" x:145 y:151];
    [self check:Horizontal label:@"水平" x:281 y:151];

    [self text:@"固定滚轮步长" x:36 y:216 w:180 size:13 bold:YES];
    [self toggle:FixedStep label:@"固定滚轮步长" y:213];
    [self text:@"仅用于普通滚轮，关闭后保留系统加速度。" x:36 y:239 w:350 size:12 bold:NO];
    self.step=[NSSlider sliderWithValue:2 minValue:1 maxValue:20 target:self action:@selector(performChange:)];
    self.step.frame=NSMakeRect(34,269,291,25);
    self.step.continuous=YES;
    [self.step setAccessibilityLabel:@"每格滚动行数"];
    [self.view addSubview:self.step];
    self.value=[self text:@"2 行" x:328 y:271 w:60 size:13 bold:YES];
    self.value.alignment=NSTextAlignmentRight;

    self.loginLabel=[self text:@"登录时自动启动" x:36 y:342 w:300 size:13 bold:YES];
    [self toggle:Login label:@"登录时自动启动" y:339];
    [self text:@"低内存模式" x:36 y:386 w:200 size:13 bold:YES];
    [self text:@"关窗后隐藏图标，双击应用重新打开设置。" x:36 y:408 w:352 size:12 bold:NO];
    [self toggle:Hide label:@"低内存模式" y:383];
    [self button:@"重置滚动设置" tag:Reset x:14 y:455 width:128];
    [self button:@"退出应用" tag:Quit x:226 y:455 width:100];
    NSButton *done=[self button:@"完成" tag:ClosePanel x:326 y:455 width:86];
    done.keyEquivalent=@"\r";
    NSMenu *main=[NSMenu new],*app=[NSMenu new];
    NSMenuItem *root=[NSMenuItem new];[main addItem:root];root.submenu=app;
    [app addItemWithTitle:@"关闭设置" action:@selector(performClose:) keyEquivalent:@"w"].target=self.window;
    [app addItemWithTitle:@"退出 ScrollFlow" action:@selector(quitAll:) keyEquivalent:@"q"].target=self;
    NSApp.mainMenu=main;
}
- (void)update:(uint32_t)state {
    self.current=state;
    for(NSNumber *tag in self.controls){
        int bit=tag.intValue;
        if(bit>Login)continue;
        id button=self.controls[tag];
        [button setState:(state&bit)?NSControlStateValueOn:NSControlStateValueOff];
    }
    self.controls[@(Login)].enabled=!self.demo;
    self.loginLabel.stringValue=(state&Approval)?@"登录启动待批准 · 点右侧打开系统设置":@"登录时自动启动";
    int n=(state&StepMask)>>StepShift;
    self.step.integerValue=n;
    self.step.enabled=(state&FixedStep) && (state&Mouse);
    self.value.stringValue=(state&FixedStep)?[NSString stringWithFormat:@"%d 行",n]:@"系统";
    self.value.textColor=self.step.enabled?NSColor.controlAccentColor:NSColor.secondaryLabelColor;
    self.authorize.hidden=!(state&(NeedsAX|Failed));
    self.authorize.title=(state&NeedsAX)?@"授权…":@"重试";
    NSString *msg;
    if(self.demo)msg=@"离线测试中，未接管系统滚动";
    else if(!(state&Enabled))msg=@"已暂停";
    else if(state&NeedsAX)msg=@"请允许 ScrollFlow 使用辅助功能";
    else if(state&Failed)msg=@"未能启动监听，请检查权限后重试";
    else if(!(state&(Mouse|Pad)))msg=@"请选择要反转的设备";
    else if(!(state&(Vertical|Horizontal)))msg=@"请选择要反转的方向";
    else msg=@"正在运行 · 更改即时生效";
    self.status.stringValue=msg;
    self.status.textColor=(state&Active) && state&(Mouse|Pad) && state&(Vertical|Horizontal)?NSColor.systemGreenColor:NSColor.secondaryLabelColor;
}
- (void)performChange:(NSControl *)sender {
    uint32_t action=(uint32_t)sender.tag;
    if(sender==self.step)action=((uint32_t)lround(self.step.doubleValue))<<StepShift;
    if(action==ClosePanel){[self.window close];return;}
    if(action==Authorize && !(self.current&NeedsAX))action=Refresh;
    sendWord(self.outgoing,action);
}
- (void)quitAll:(id)sender {sendWord(self.outgoing,Quit);}
- (void)windowWillClose:(NSNotification *)n {[NSApp terminate:nil];}
- (void)windowDidBecomeKey:(NSNotification *)n {sendWord(self.outgoing,Refresh);}
- (void)present {
    [NSApp activateIgnoringOtherApps:YES];
    [self.window makeKeyAndOrderFront:nil];
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)flag {
    [self present];return NO;
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    self.outgoing=NSFileHandle.fileHandleWithStandardOutput;
    [self build];
    listenPipe(NSFileHandle.fileHandleWithStandardInput,^(uint32_t state){
        if(state==ClosePanel){[(NSButton *)self.controls[@(ClosePanel)] performClick:nil];return;}
        if(state==Show){[self present];return;}
        BOOL first=!self.current;
        [self update:state];
        if(first)[self present];
    },^{[NSApp terminate:nil];});
    if(self.demo) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,1200*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            fprintf(stderr,"panel pid=%d phys_footprint=%.2f MiB visible=%d state=%x\n",getpid(),footprint()/1048576.,self.window.visible,self.current);
            NSString *out=NSProcessInfo.processInfo.environment[@"SCROLLFLOW_PREVIEW"];
            if(out){
                NSBitmapImageRep *rep=[self.view bitmapImageRepForCachingDisplayInRect:self.view.bounds];
                [self.view cacheDisplayInRect:self.view.bounds toBitmapImageRep:rep];
                [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:out atomically:YES];
            }
            self.step.integerValue=5;
            [self performChange:self.step];
            [(NSButton *)self.controls[@(Pad)] performClick:nil];
        });
    }
}
@end
void run_panel(BOOL demo) {
    __attribute__((objc_precise_lifetime)) Panel *delegate=[Panel new];
    delegate.demo=demo;
    NSApp.delegate=delegate;
    [NSApp run];
}
