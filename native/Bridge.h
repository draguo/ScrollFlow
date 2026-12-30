#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>
#include <unistd.h>
// One atomic 32-bit message per write, private anonymous pipes only.
enum {
    Enabled=1, Mouse=2, Pad=4, Vertical=8, Horizontal=16, FixedStep=32, Hide=64,
    StepShift=8, StepMask=31<<8, Login=1<<16, NeedsAX=1<<18,
    Failed=1<<19, Active=1<<20, Approval=1<<21, Demo=1<<22,
    Reset=1<<24, Authorize=1<<25, Quit=1<<26, Refresh=1<<27, Show=1<<28,
    ClosePanel=1<<29
};
uint32_t prefs_update(uint32_t current, uint32_t action);
uint32_t engine_apply(uint32_t state);
void engine_stop(void);
uint64_t stress_events(void);
void run_panel(BOOL demo);
void listenPipe(NSFileHandle *pipe, void (^handler)(uint32_t), void (^closed)(void));
void sendWord(NSFileHandle *pipe, uint32_t value);
uint64_t footprint(void);
NSFileHandle *claimSession(BOOL *wasRunning,BOOL test);
BOOL startEco(NSFileHandle *session, uint32_t options, BOOL test);
void runEco(BOOL test);
