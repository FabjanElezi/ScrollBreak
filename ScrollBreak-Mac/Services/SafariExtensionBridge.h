#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Objective-C bridge around `SFSafariExtensionManager` to safely hop its XPC callback
/// onto the main queue without tripping Swift 6's `NS_SWIFT_UI_ACTOR` executor assertion.
@interface SafariExtensionBridge : NSObject

+ (void)queryExtensionStateForIdentifier:(NSString *)identifier
                              completion:(void (^)(BOOL isEnabled, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
