#import "SafariExtensionBridge.h"
#import <SafariServices/SafariServices.h>

@implementation SafariExtensionBridge

+ (void)queryExtensionStateForIdentifier:(NSString *)identifier
                              completion:(void (^)(BOOL isEnabled, NSError * _Nullable error))completion {
    [SFSafariExtensionManager getStateOfSafariExtensionWithIdentifier:identifier
                                                    completionHandler:^(SFSafariExtensionState * _Nullable state, NSError * _Nullable error) {
        BOOL enabled = (state != nil) ? state.isEnabled : NO;
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(enabled, error);
        });
    }];
}

@end
