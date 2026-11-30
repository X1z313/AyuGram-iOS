#import <Foundation/Foundation.h>

@interface DeviceSpecificEncryptionParameters : NSObject

@property (nonatomic, strong) NSData * _Nonnull key;
@property (nonatomic, strong) NSData * _Nonnull salt;

@end

/// Result of choosing the App Group used by every target of the app.
///
/// `identifier` is always a value the callers may use. When no container could be obtained
/// for any candidate, `source` is "unavailable" and `identifier` is the bundle-derived name,
/// so callers keep failing exactly as they did before (nothing is faked).
@interface AppGroupResolution : NSObject

@property (nonatomic, strong, readonly) NSString * _Nonnull identifier;
/// "bundle" or "unavailable".
@property (nonatomic, strong, readonly) NSString * _Nonnull source;
@property (nonatomic, strong, readonly) NSString * _Nonnull bundleCandidate;
@property (nonatomic, readonly) bool bundleCandidateContainerAvailable;
/// False when the fallback group was not consulted (the bundle-derived group already worked).
@property (nonatomic, readonly) bool fallbackEvaluated;
@property (nonatomic, readonly) bool fallbackContainerAvailable;
/// True when the group is `group.<bundle id>`, i.e. exclusive to this app.
@property (nonatomic, readonly) bool isBundleDerived;
@property (nonatomic, readonly) bool containerAvailable;

@end

@interface BuildConfig : NSObject

- (instancetype _Nonnull)initWithBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId;

@property (nonatomic, readonly) int32_t apiId;
@property (nonatomic, strong, readonly) NSString * _Nonnull apiHash;
@property (nonatomic, readonly) bool isInternalBuild;
@property (nonatomic, readonly) bool isAppStoreBuild;
@property (nonatomic, readonly) int64_t appStoreId;
@property (nonatomic, strong, readonly) NSString * _Nonnull appSpecificUrlScheme;
@property (nonatomic, readonly) bool isICloudEnabled;
@property (nonatomic, readonly) bool isSiriEnabled;

+ (NSString * _Nullable)keychainAccessGroupForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId NS_SWIFT_NAME(keychainAccessGroup(baseAppBundleId:));

/// Private Keychain group that matches an App Group: "<team seed>.<group without the "group." prefix>".
/// For `group.<bundle id>` this equals `keychainAccessGroup(baseAppBundleId:)`.
+ (NSString * _Nullable)keychainAccessGroupForAppGroupIdentifier:(NSString * _Nonnull)appGroupIdentifier NS_SWIFT_NAME(keychainAccessGroup(appGroupIdentifier:));

/// Uses `group.<bundle id>` when available. A shared fallback is reported as unavailable until
/// its per-target entitlements and data ownership have been verified.
+ (AppGroupResolution * _Nonnull)resolveAppGroupForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId NS_SWIFT_NAME(resolveAppGroup(baseAppBundleId:));
+ (NSString * _Nonnull)appGroupIdentifierForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId NS_SWIFT_NAME(appGroupIdentifier(baseAppBundleId:));

+ (DeviceSpecificEncryptionParameters * _Nullable)deviceSpecificEncryptionParameters:(NSString * _Nonnull)rootPath baseAppBundleId:(NSString * _Nonnull)baseAppBundleId;
- (NSData * _Nullable)bundleDataWithAppToken:(NSData * _Nullable)appToken tokenType:(NSString * _Nullable)tokenType tokenEnvironment:(NSString * _Nullable)tokenEnvironment signatureDict:(NSDictionary * _Nullable)signatureDict;

+ (void)getHardwareEncryptionAvailableWithBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^ _Nonnull)(NSData * _Nullable))completion;
+ (void)encryptApplicationSecret:(NSData * _Nonnull)secret baseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^ _Nonnull)(NSData * _Nullable, NSData * _Nullable))completion;
+ (void)decryptApplicationSecret:(NSData * _Nonnull)secret publicKey:(NSData * _Nonnull)publicKey baseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^ _Nonnull)(NSData * _Nullable, bool))completion;

@end
