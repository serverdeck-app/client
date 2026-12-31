#pragma once

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Keep AppKit and the Flutter codec outside this bridge so its methods can be
// exercised with a synthetic selection on the main thread.
typedef NS_CLOSED_ENUM(NSInteger, SDFilesPanel) {
  SDFilesPanelIdle,
  SDFilesPanelOpen,
  SDFilesPanelSave,
  SDFilesPanelCancel,
};

typedef void (^SDFilesReply)(id _Nullable value, NSString *_Nullable error);

@interface SDFilesPort : NSObject
- (SDFilesPanel)handle:(NSString *)method
             arguments:(NSDictionary<NSString *, id> *)arguments
                 reply:(SDFilesReply)reply NS_SWIFT_NAME(handle(_:arguments:reply:));
- (void)selected:(nullable NSURL *)url NS_SWIFT_NAME(selected(_:));
@end

NS_ASSUME_NONNULL_END
