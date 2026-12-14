#import "YSYDefines.h"

static NSString *YSYLogFilePath(void) {
    static NSString *path;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSURL *library = [[fm URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask] firstObject];
        if (!library) {
            library = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        }
        NSURL *dir = [library URLByAppendingPathComponent:@"Logs" isDirectory:YES];
        [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        path = [[dir URLByAppendingPathComponent:@"YSYIconCard.log"] path];
    });
    return path;
}

static NSDateFormatter *YSYLogFormatter(void) {
    static NSDateFormatter *formatter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
    });
    return formatter;
}

void YSYLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *body = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);

    NSLog(@"%@ %@", YSY_LOG_PREFIX, body);

    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.youbeast.iconcard.log", DISPATCH_QUEUE_SERIAL);
    });

    dispatch_async(queue, ^{
        NSString *path = YSYLogFilePath();
        NSFileManager *fm = [NSFileManager defaultManager];
        NSDictionary *attributes = [fm attributesOfItemAtPath:path error:NULL];
        if (attributes && [attributes fileSize] > (512 * 1024)) {
            [fm removeItemAtPath:path error:NULL];
        }
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [YSYLogFormatter() stringFromDate:[NSDate date]], body];
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
        if ([fm fileExistsAtPath:path]) {
            NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
            [handle seekToEndOfFile];
            [handle writeData:data];
            [handle closeFile];
        } else {
            [data writeToFile:path atomically:YES];
        }
    });
}
