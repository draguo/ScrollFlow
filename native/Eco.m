// On closing Settings the front end hands an exclusive, per-user lock to
// an identical signed executable. This process never instantiates NSApplication.
#import "Bridge.h"
#import <ApplicationServices/ApplicationServices.h>
#import <sys/file.h>
#import <sys/stat.h>
#import <poll.h>

// Flock is inherited across dup/exec. Only the lock holder can start a tap.
// An ordinary file change wakes the background instance to hand it back.
// Nothing from the file is interpreted, and its contents are never executed.
NSFileHandle *claimSession(BOOL *wasRunning,BOOL test) {
    NSString *name=test?@"local.scrollflow.test.lock":@"local.scrollflow.lock";
    NSString *path=[NSTemporaryDirectory() stringByAppendingPathComponent:name];
    int fd=open(path.fileSystemRepresentation,O_CREAT|O_RDWR|O_NOFOLLOW|O_CLOEXEC,0600);
    if(fd<0)return nil;
    struct stat st;
    if(fstat(fd,&st) || !S_ISREG(st.st_mode) || st.st_uid!=geteuid() || st.st_nlink!=1){
        close(fd);return nil;
    }
    for(int i=0;i<80;i++){
        if(flock(fd,LOCK_EX|LOCK_NB)==0)
            return [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
        if(errno!=EWOULDBLOCK)break;
        *wasRunning=YES;
        if(i%5==0 && pwrite(fd,".",1,0)!=1)break;
        usleep(25000);
    }
    close(fd);return nil;
}

BOOL startEco(NSFileHandle *session,uint32_t options,BOOL test){
    NSTask *child=[NSTask new];
    child.executableURL=NSBundle.mainBundle.executableURL;
    child.arguments=@[test?@"--eco-benchmark":@"--eco",@(options).stringValue];
    NSPipe *ready=[NSPipe pipe];
    child.standardInput=session;
    child.standardOutput=ready;
    NSError *error=nil;
    if(![child launchAndReturnError:&error]){
        fprintf(stderr,"Cannot launch core: %s\n",error.localizedDescription.UTF8String);
        return NO;
    }
    struct pollfd p={ready.fileHandleForReading.fileDescriptor,POLLIN,0};
    uint32_t result=0;
    if(poll(&p,1,2500)>0 && read(p.fd,&result,sizeof(result))==sizeof(result) && result==1)return YES;
    if(child.running)[child terminate];
    [child waitUntilExit];
    return NO;
}

static uint32_t updateCore(uint32_t options,BOOL test) {
    uint32_t flags=options;
    if(!AXIsProcessTrusted())flags|=NeedsAX;
    if(test)flags|=Demo;
    return flags|engine_apply(flags);
}

void runEco(BOOL test){
    // Standard input is the private lock passed by NSTask, not a command stream.
    struct stat st;
    NSString *lockName=test?@"local.scrollflow.test.lock":@"local.scrollflow.lock";
    NSString *lockPath=[NSTemporaryDirectory() stringByAppendingPathComponent:lockName];
    struct stat expected;
    if(lstat(lockPath.fileSystemRepresentation,&expected) || fstat(STDIN_FILENO,&st)
       || st.st_dev!=expected.st_dev || st.st_ino!=expected.st_ino
       || !S_ISREG(st.st_mode) || st.st_uid!=geteuid()
       || flock(STDIN_FILENO,LOCK_EX|LOCK_NB)!=0)return;
    NSArray<NSString *> *args=NSProcessInfo.processInfo.arguments;
    if(args.count!=3)return;
    uint32_t options=prefs_update(args[2].intValue,0);
    if(!(options&Hide))return;
    dispatch_source_t wake=dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE,STDIN_FILENO,
        DISPATCH_VNODE_WRITE|DISPATCH_VNODE_DELETE|DISPATCH_VNODE_RENAME,dispatch_get_main_queue());
    if(!wake)return;
    dispatch_source_set_event_handler(wake,^{
        engine_stop();
        CFRunLoopStop(CFRunLoopGetMain());
    });
    dispatch_resume(wake);
    NSNotificationCenter *nc=NSWorkspace.sharedWorkspace.notificationCenter;
    [nc addObserverForName:NSWorkspaceDidWakeNotification object:nil
                     queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){
        @autoreleasepool {
            engine_stop();
            updateCore(options,test);
        }
    }];
    uint32_t status=updateCore(options,test);
    if(!test && (status&Enabled) && (status&(NeedsAX|Failed)))return;
    sendWord(NSFileHandle.fileHandleWithStandardOutput,1);
    close(STDOUT_FILENO);
    if(test){
        fprintf(stderr,"eco core pid=%d before=%.3f MiB\n",getpid(),footprint()/1048576.);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
            @autoreleasepool{
                uint64_t passed=stress_events();
                fprintf(stderr,"offline events=%llu / 100000\n",passed);
            }
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            fprintf(stderr,"eco core after=%.3f MiB\n",footprint()/1048576.);
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            CFRunLoopStop(CFRunLoopGetMain());
        });
    }
    // ARC must keep the file watcher alive until the run loop stops.
    CFRunLoopRun();
    dispatch_source_cancel(wake);
    engine_stop();
}
