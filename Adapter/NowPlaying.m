// Loaded into /usr/bin/perl (see nowplaying.pl). Since macOS 15.4 the private
// MediaRemote framework only answers Apple-signed processes, so the app cannot
// ask it directly. Prints one JSON object per line; reads commands from stdin.
#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*InfoFn)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*PlayingFn)(dispatch_queue_t, void (^)(Boolean));
typedef void (*ClientFn)(dispatch_queue_t, void (^)(id));
typedef CFStringRef (*ClientStringFn)(id);
typedef void (*RegisterFn)(dispatch_queue_t);
typedef Boolean (*CommandFn)(int, CFDictionaryRef);
typedef void (*SeekFn)(double);

static InfoFn getInfo; static PlayingFn getPlaying; static ClientFn getClient;
static ClientStringFn clientBundle, clientParent;
static CommandFn sendCommand; static SeekFn setElapsed;
static dispatch_queue_t queue;
static NSString *lastArtKey;
static BOOL pending;

// Live streams report an endless duration, which JSON cannot hold.
static NSNumber *finite(id value) {
    return [value isKindOfClass:NSNumber.class] && isfinite([value doubleValue]) ? value : @0;
}

static void emit(NSDictionary *object) {
    if (![NSJSONSerialization isValidJSONObject:object]) return;
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!data) return;
    fwrite(data.bytes, 1, data.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void refresh(void) {
    getInfo(queue, ^(CFDictionaryRef raw) {
        NSDictionary *info = [(__bridge NSDictionary *)raw copy];
        NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
        if (title.length == 0) { lastArtKey = nil; emit(@{@"empty": @YES}); return; }
        getPlaying(queue, ^(Boolean playing) {
            getClient(queue, ^(id client) {
                NSMutableDictionary *out = [NSMutableDictionary dictionary];
                out[@"title"] = title;
                out[@"artist"] = info[@"kMRMediaRemoteNowPlayingInfoArtist"] ?: @"";
                out[@"album"] = info[@"kMRMediaRemoteNowPlayingInfoAlbum"] ?: @"";
                out[@"duration"] = finite(info[@"kMRMediaRemoteNowPlayingInfoDuration"]);
                out[@"elapsed"] = finite(info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"]);
                NSDate *stamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                if ([stamp isKindOfClass:NSDate.class]) out[@"timestamp"] = @(stamp.timeIntervalSince1970);
                out[@"playing"] = @((BOOL)playing);
                if (client) {
                    NSString *parent = clientParent ? (__bridge NSString *)clientParent(client) : nil;
                    NSString *bundle = clientBundle ? (__bridge NSString *)clientBundle(client) : nil;
                    NSString *best = parent.length ? parent : bundle;
                    if (best) out[@"bundle"] = best;
                }
                NSData *art = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                NSString *key = [NSString stringWithFormat:@"%@|%@|%lu", title, out[@"artist"], (unsigned long)art.length];
                if (![key isEqualToString:lastArtKey]) {
                    lastArtKey = key;
                    out[@"artwork"] = [art isKindOfClass:NSData.class] ? [art base64EncodedStringWithOptions:0] : @"";
                }
                emit(out);
            });
        });
    });
}

static void scheduleRefresh(void) {
    dispatch_async(queue, ^{
        if (pending) return;
        pending = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 80 * NSEC_PER_MSEC), queue, ^{ pending = NO; refresh(); });
    });
}

__attribute__((visibility("default"))) void freedot_run(void) {
    @autoreleasepool {
        void *mr = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
        getInfo = (InfoFn)dlsym(mr, "MRMediaRemoteGetNowPlayingInfo");
        getPlaying = (PlayingFn)dlsym(mr, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        getClient = (ClientFn)dlsym(mr, "MRMediaRemoteGetNowPlayingClient");
        clientBundle = (ClientStringFn)dlsym(mr, "MRNowPlayingClientGetBundleIdentifier");
        clientParent = (ClientStringFn)dlsym(mr, "MRNowPlayingClientGetParentAppBundleIdentifier");
        sendCommand = (CommandFn)dlsym(mr, "MRMediaRemoteSendCommand");
        setElapsed = (SeekFn)dlsym(mr, "MRMediaRemoteSetElapsedTime");
        RegisterFn reg = (RegisterFn)dlsym(mr, "MRMediaRemoteRegisterForNowPlayingNotifications");
        if (!getInfo || !getPlaying || !getClient || !reg) { emit(@{@"error": @"MediaRemote unavailable"}); return; }

        queue = dispatch_queue_create("freedot.nowplaying", DISPATCH_QUEUE_SERIAL);
        reg(queue);
        for (NSString *name in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                                 @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                                 @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil
                                                        usingBlock:^(NSNotification *n) { scheduleRefresh(); }];
        }
        scheduleRefresh();

        // stdin closes when the app quits or crashes, which ends this helper too.
        [NSThread detachNewThreadWithBlock:^{
            char line[128];
            while (fgets(line, sizeof line, stdin)) {
                double value = 0;
                if (sscanf(line, "cmd %lf", &value) == 1 && sendCommand) sendCommand((int)value, NULL);
                else if (sscanf(line, "seek %lf", &value) == 1 && setElapsed) setElapsed(value);
                scheduleRefresh();
            }
            exit(0);
        }];
        CFRunLoopRun();
    }
}
