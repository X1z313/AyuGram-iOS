#import <BuildConfig/BuildConfig.h>

#include <errno.h>
#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>

static NSString *telegramApplicationSecretKey = @"telegramApplicationSecretKey_v3";
API_AVAILABLE(ios(10))
@interface LocalPrivateKey : NSObject {
    SecKeyRef _privateKey;
    SecKeyRef _publicKey;
}

- (NSData * _Nullable)encrypt:(NSData * _Nonnull)data;
- (NSData * _Nullable)decrypt:(NSData * _Nonnull)data cancelled:(bool *)cancelled;

@end

@implementation LocalPrivateKey

- (instancetype _Nonnull)initWithPrivateKey:(SecKeyRef)privateKey publicKey:(SecKeyRef)publicKey {
    self = [super init];
    if (self != nil) {
        _privateKey = (SecKeyRef)CFRetain(privateKey);
        _publicKey = (SecKeyRef)CFRetain(publicKey);
    }
    return self;
}

- (void)dealloc {
    CFRelease(_privateKey);
    CFRelease(_publicKey);
}

- (NSData * _Nullable)getPublicKey {
    NSData *result = CFBridgingRelease(SecKeyCopyExternalRepresentation(_publicKey, nil));
    return result;
}

- (NSData * _Nullable)encrypt:(NSData * _Nonnull)data {
    if (data.length % 16 != 0) {
        return nil;
    }
    
    CFErrorRef error = NULL;
    NSData *cipherText = (NSData *)CFBridgingRelease(SecKeyCreateEncryptedData(_publicKey, kSecKeyAlgorithmECIESEncryptionCofactorX963SHA256AESGCM, (__bridge CFDataRef)data, &error));
    
    if (!cipherText) {
        __unused NSError *err = CFBridgingRelease(error);
        return nil;
    }
    
    return cipherText;
}

- (NSData * _Nullable)decrypt:(NSData * _Nonnull)data cancelled:(bool *)cancelled {    
    CFErrorRef error = NULL;
    NSData *plainText = (NSData *)CFBridgingRelease(SecKeyCreateDecryptedData(_privateKey, kSecKeyAlgorithmECIESEncryptionCofactorX963SHA256AESGCM, (__bridge CFDataRef)data, &error));
    
    if (!plainText) {
        __unused NSError *err = CFBridgingRelease(error);
        if (err.code == -2) {
            if (cancelled) {
                *cancelled = true;
            }
        }
        return nil;
    }
    
    return plainText;
}

@end

@interface BuildConfig () {
    NSData * _Nullable _bundleData;
    int32_t _apiId;
    NSString * _Nonnull _apiHash;
    NSMutableDictionary * _Nonnull _dataDict;
}

@end

static NSString *const AppGroupResolutionSourceBundle = @"bundle";
static NSString *const AppGroupResolutionSourceUnavailable = @"unavailable";

// Candidate observed in a supplied signing result. Its per-target authorization and data
// ownership are not established by this source, so it must never be selected automatically.
static NSString *const AppGroupFallbackIdentifier = @"group.a8f9a973c8d7418e.1";

static bool AppGroupContainerIsAvailable(NSString *identifier) {
    if (identifier.length == 0) {
        return false;
    }
    return [[NSFileManager defaultManager] containerURLForSecurityApplicationGroupIdentifier:identifier] != nil;
}

@interface AppGroupResolution ()

- (instancetype)initWithIdentifier:(NSString *)identifier source:(NSString *)source bundleCandidate:(NSString *)bundleCandidate bundleCandidateContainerAvailable:(bool)bundleCandidateContainerAvailable fallbackEvaluated:(bool)fallbackEvaluated fallbackContainerAvailable:(bool)fallbackContainerAvailable;

@end

@implementation AppGroupResolution

- (instancetype)initWithIdentifier:(NSString *)identifier source:(NSString *)source bundleCandidate:(NSString *)bundleCandidate bundleCandidateContainerAvailable:(bool)bundleCandidateContainerAvailable fallbackEvaluated:(bool)fallbackEvaluated fallbackContainerAvailable:(bool)fallbackContainerAvailable {
    self = [super init];
    if (self != nil) {
        _identifier = [identifier copy];
        _source = [source copy];
        _bundleCandidate = [bundleCandidate copy];
        _bundleCandidateContainerAvailable = bundleCandidateContainerAvailable;
        _fallbackEvaluated = fallbackEvaluated;
        _fallbackContainerAvailable = fallbackContainerAvailable;
    }
    return self;
}

- (bool)isBundleDerived {
    return [_source isEqualToString:AppGroupResolutionSourceBundle];
}

- (bool)containerAvailable {
    return ![_source isEqualToString:AppGroupResolutionSourceUnavailable];
}

@end

@implementation DeviceSpecificEncryptionParameters

- (instancetype)initWithKey:(NSData * _Nonnull)key salt:(NSData * _Nonnull)salt {
    self = [super init];
    if (self != nil) {
        _key = key;
        _salt = salt;
    }
    return self;
}

@end

static BOOL FileExistsForSafetyCheck(NSString *path, BOOL *stateAvailable) {
    NSError *error = nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:&error];
    if (attributes != nil) {
        *stateAvailable = YES;
        return YES;
    }

    BOOL missingPath = ([error.domain isEqualToString:NSPOSIXErrorDomain] && error.code == ENOENT)
        || ([error.domain isEqualToString:NSCocoaErrorDomain]
            && (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError));
    *stateAvailable = missingPath;
    return !missingPath;
}

static BOOL AccountManagerHasPersistedData(NSString *rootPath, BOOL *stateAvailable) {
    NSString *metadataPath = [rootPath stringByAppendingPathComponent:@"accounts-metadata"];
    BOOL metadataStateAvailable = NO;
    BOOL metadataExists = FileExistsForSafetyCheck(metadataPath, &metadataStateAvailable);
    if (!metadataStateAvailable) {
        *stateAvailable = NO;
        return YES;
    }
    if (metadataExists) {
        NSError *attributesError = nil;
        NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:metadataPath error:&attributesError];
        if (attributes == nil || ![attributes[NSFileType] isEqualToString:NSFileTypeDirectory]) {
            *stateAvailable = attributes != nil;
            return YES;
        }

        // AccountManager persists its account list atomically and stores legacy records in
        // ValueBox's db/db_sqlite file set. Do not treat an empty metadata directory as data.
        NSArray<NSString *> *statePaths = @[
            [metadataPath stringByAppendingPathComponent:@"atomic-state"],
            [metadataPath stringByAppendingPathComponent:@"db/db_sqlite"],
            [metadataPath stringByAppendingPathComponent:@"db/db_sqlite-wal"],
            [metadataPath stringByAppendingPathComponent:@"db/db_sqlite-shm"],
            [metadataPath stringByAppendingPathComponent:@"db/db_sqlite-open-failures"]
        ];
        for (NSString *path in statePaths) {
            BOOL pathStateAvailable = NO;
            if (FileExistsForSafetyCheck(path, &pathStateAvailable)) {
                *stateAvailable = pathStateAvailable;
                return YES;
            }
            if (!pathStateAvailable) {
                *stateAvailable = NO;
                return YES;
            }
        }
    }

    // AccountManager stores each account under accountRecordIdPathName(id), which is
    // "account-<id>". A root account directory is persisted account data even if metadata
    // is missing or damaged; never generate a replacement key over it.
    NSError *contentsError = nil;
    NSArray<NSString *> *rootContents = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:rootPath error:&contentsError];
    if (rootContents == nil) {
        *stateAvailable = NO;
        return YES;
    }
    for (NSString *name in rootContents) {
        if ([name hasPrefix:@"account-"]) {
            *stateAvailable = YES;
            return YES;
        }
    }
    *stateAvailable = YES;
    return NO;
}

@implementation BuildConfig

+ (NSString *)bundleId {
    NSDictionary *query = [NSDictionary dictionaryWithObjectsAndKeys:
        (__bridge NSString *)kSecClassGenericPassword, (__bridge NSString *)kSecClass,
        @"bundleSeedID", kSecAttrAccount,
        @"", kSecAttrService,
        (id)kCFBooleanTrue, kSecReturnAttributes,
    nil];
    CFDictionaryRef result = nil;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, (CFTypeRef *)&result);
    if (status == errSecItemNotFound) {
        status = SecItemAdd((__bridge CFDictionaryRef)query, (CFTypeRef *)&result);
    }
    if (status != errSecSuccess) {
        return nil;
    }
    NSString *accessGroup = [(__bridge NSDictionary *)result objectForKey:(__bridge NSString *)kSecAttrAccessGroup];
    NSArray *components = [accessGroup componentsSeparatedByString:@"."];
    NSString *bundleSeedID = [[components objectEnumerator] nextObject];
    CFRelease(result);
    return bundleSeedID;
}

+ (instancetype _Nonnull)sharedBuildConfig {
    static BuildConfig *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[BuildConfig alloc] init];
    });
    return instance;
}

- (instancetype _Nonnull)initWithBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    self = [super init];
    if (self != nil) {
        _apiId = APP_CONFIG_API_ID;
        _apiHash = @(APP_CONFIG_API_HASH);
        
        _dataDict = [[NSMutableDictionary alloc] init];
        
        if (baseAppBundleId != nil) {
            _dataDict[@"bundleId"] = baseAppBundleId;
        }
    }
    return self;
}

- (NSData * _Nullable)bundleDataWithAppToken:(NSData * _Nullable)appToken tokenType:(NSString * _Nullable)tokenType tokenEnvironment:(NSString * _Nullable)tokenEnvironment signatureDict:(NSDictionary * _Nullable)signatureDict {
    NSMutableDictionary *dataDict = [[NSMutableDictionary alloc] initWithDictionary:_dataDict];
    if (appToken != nil) {
        dataDict[@"device_token"] = [appToken base64EncodedStringWithOptions:0];
        if (tokenType != nil) {
            dataDict[@"device_token_type"] = tokenType;
        }
        if (tokenEnvironment != nil) {
            dataDict[@"device_token_environment"] = tokenEnvironment;
        }
    }
    float tzOffset = [[NSTimeZone systemTimeZone] secondsFromGMT];
    dataDict[@"tz_offset"] = @((int)tzOffset);
    if (signatureDict != nil) {
        for (id<NSCopying> key in signatureDict.allKeys) {
            dataDict[key] = signatureDict[key];
        }
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:dataDict options:0 error:nil];
    return data;
}

- (int32_t)apiId {
    return _apiId;
}

- (NSString * _Nonnull)apiHash {
    return _apiHash;
}

- (bool)isInternalBuild {
    return APP_CONFIG_IS_INTERNAL_BUILD;
}

- (bool)isAppStoreBuild {
    return APP_CONFIG_IS_APPSTORE_BUILD;
}

- (int64_t)appStoreId {
    return APP_CONFIG_APPSTORE_ID;
}

- (NSString *)appSpecificUrlScheme {
    return @(APP_SPECIFIC_URL_SCHEME);
}

- (bool)isICloudEnabled {
    return APP_CONFIG_IS_ICLOUD_ENABLED;
}

- (bool)isSiriEnabled {
    return APP_CONFIG_IS_SIRI_ENABLED;
}

+ (NSString * _Nullable)bundleSeedId {
    NSDictionary *query = [NSDictionary dictionaryWithObjectsAndKeys:
       (__bridge NSString *)kSecClassGenericPassword, (__bridge NSString *)kSecClass,
       @"bundleSeedID", kSecAttrAccount,
       @"", kSecAttrService,
       (id)kCFBooleanTrue, kSecReturnAttributes,
    nil];
    CFDictionaryRef result = nil;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, (CFTypeRef *)&result);
    if (status == errSecItemNotFound) {
        status = SecItemAdd((__bridge CFDictionaryRef)query, (CFTypeRef *)&result);
    }
    if (status != errSecSuccess) {
        return nil;
    }
    NSString *accessGroup = [(__bridge NSDictionary *)result objectForKey:(__bridge NSString *)kSecAttrAccessGroup];
    NSArray *components = [accessGroup componentsSeparatedByString:@"."];
    NSString *bundleSeedID = [[components objectEnumerator] nextObject];
    CFRelease(result);
    return bundleSeedID;
}

+ (AppGroupResolution * _Nonnull)resolveAppGroupForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    NSString *bundleCandidate = [@"group." stringByAppendingString:baseAppBundleId];
    if (AppGroupContainerIsAvailable(bundleCandidate)) {
        return [[AppGroupResolution alloc] initWithIdentifier:bundleCandidate source:AppGroupResolutionSourceBundle bundleCandidate:bundleCandidate bundleCandidateContainerAvailable:true fallbackEvaluated:false fallbackContainerAvailable:false];
    }
    BOOL fallbackContainerAvailable = AppGroupContainerIsAvailable(AppGroupFallbackIdentifier);
    NSLog(@"ERROR APP_GROUP_FALLBACK_REFUSED candidate=%@ containerAvailable=%@", AppGroupFallbackIdentifier, fallbackContainerAvailable ? @"yes" : @"no");
    // A container being visible to this process does not prove that every target is entitled
    // to it or that it contains only this app's data.
    return [[AppGroupResolution alloc] initWithIdentifier:bundleCandidate source:AppGroupResolutionSourceUnavailable bundleCandidate:bundleCandidate bundleCandidateContainerAvailable:false fallbackEvaluated:true fallbackContainerAvailable:fallbackContainerAvailable];
}

+ (NSString * _Nonnull)appGroupIdentifierForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    return [self resolveAppGroupForBaseAppBundleId:baseAppBundleId].identifier;
}

+ (NSString * _Nullable)keychainAccessGroupForAppGroupIdentifier:(NSString * _Nonnull)appGroupIdentifier {
    NSString *prefix = @"group.";
    if (![appGroupIdentifier hasPrefix:prefix] || appGroupIdentifier.length <= prefix.length) {
        return nil;
    }
    return [self keychainAccessGroupForBaseAppBundleId:[appGroupIdentifier substringFromIndex:prefix.length]];
}

+ (NSString * _Nullable)keychainAccessGroupForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    NSString *bundleSeedId = [self bundleSeedId];
    if (bundleSeedId.length == 0 || baseAppBundleId.length == 0) {
        return nil;
    }
    return [bundleSeedId stringByAppendingFormat:@".%@", baseAppBundleId];
}

+ (NSData * _Nullable)applicationSecretTag:(bool)isCheckKey {
    if (isCheckKey) {
        return [[telegramApplicationSecretKey stringByAppendingString:@"_check"] dataUsingEncoding:NSUTF8StringEncoding];
    } else {
        return [telegramApplicationSecretKey dataUsingEncoding:NSUTF8StringEncoding];
    }
}

+ (LocalPrivateKey * _Nullable)getApplicationSecretKey:(NSString * _Nonnull)baseAppBundleId isCheckKey:(bool)isCheckKey API_AVAILABLE(ios(10)) {
    NSString *bundleSeedId = [self bundleSeedId];
    if (bundleSeedId == nil) {
        return nil;
    }
    
    NSData *applicationTag = [self applicationSecretTag:isCheckKey];
    NSString *accessGroup = [bundleSeedId stringByAppendingFormat:@".%@", baseAppBundleId];
    
    NSDictionary *query = @{
        (id)kSecClass: (id)kSecClassKey,
        (id)kSecAttrApplicationTag: applicationTag,
        (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom,
        (id)kSecAttrAccessGroup: (id)accessGroup,
        (id)kSecReturnRef: @YES
    };
    SecKeyRef privateKey = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, (CFTypeRef *)&privateKey);
    if (status != errSecSuccess) {
        return nil;
    }
    
    SecKeyRef publicKey = SecKeyCopyPublicKey(privateKey);
    if (!publicKey) {
        if (privateKey) {
            CFRelease(privateKey);
        }
        return nil;
    }
    
    LocalPrivateKey *result = [[LocalPrivateKey alloc] initWithPrivateKey:privateKey publicKey:publicKey];
    
    if (publicKey) {
        CFRelease(publicKey);
    }
    if (privateKey) {
        CFRelease(privateKey);
    }
    
    return result;
}

+ (bool)removeApplicationSecretKey:(NSString * _Nonnull)baseAppBundleId isCheckKey:(bool)isCheckKey API_AVAILABLE(ios(10)) {
    NSString *bundleSeedId = [self bundleSeedId];
    if (bundleSeedId == nil) {
        return nil;
    }
    
    NSData *applicationTag = [self applicationSecretTag:isCheckKey];
    NSString *accessGroup = [bundleSeedId stringByAppendingFormat:@".%@", baseAppBundleId];
    
    NSDictionary *query = @{
        (id)kSecClass: (id)kSecClassKey,
        (id)kSecAttrApplicationTag: applicationTag,
        (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom,
        (id)kSecAttrAccessGroup: (id)accessGroup
    };
    OSStatus status = SecItemDelete((__bridge CFDictionaryRef)query);
    if (status != errSecSuccess) {
        return false;
    }
    return true;
}

+ (LocalPrivateKey * _Nullable)addApplicationSecretKey:(NSString * _Nonnull)baseAppBundleId isCheckKey:(bool)isCheckKey API_AVAILABLE(ios(10)) {
    NSString *bundleSeedId = [self bundleSeedId];
    if (bundleSeedId == nil) {
        return nil;
    }
    
    NSData *applicationTag = [self applicationSecretTag:isCheckKey];
    NSString *accessGroup = [bundleSeedId stringByAppendingFormat:@".%@", baseAppBundleId];
    
    SecAccessControlRef access;
    if (isCheckKey) {
        access = SecAccessControlCreateWithFlags(kCFAllocatorDefault, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, kSecAccessControlPrivateKeyUsage, NULL);
    } else {
        access = SecAccessControlCreateWithFlags(kCFAllocatorDefault, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, kSecAccessControlUserPresence | kSecAccessControlPrivateKeyUsage, NULL);
    }
    NSDictionary *attributes = @{
        (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom,
        (id)kSecAttrKeySizeInBits: @256,
        (id)kSecAttrTokenID: (id)kSecAttrTokenIDSecureEnclave,
        (id)kSecPrivateKeyAttrs: @{
            (id)kSecAttrIsPermanent: @YES,
            (id)kSecAttrApplicationTag: applicationTag,
            (id)kSecAttrAccessControl: (__bridge id)access,
            (id)kSecAttrAccessGroup: (id)accessGroup,
        },
    };
    
    CFErrorRef error = NULL;
    SecKeyRef privateKey = SecKeyCreateRandomKey((__bridge CFDictionaryRef)attributes, &error);
    if (!privateKey) {
        if (access) {
            CFRelease(access);
        }
        
        __unused NSError *err = CFBridgingRelease(error);
        return nil;
    }
    
    SecKeyRef publicKey = SecKeyCopyPublicKey(privateKey);
    if (!publicKey) {
        if (privateKey) {
            CFRelease(privateKey);
        }
        if (access) {
            CFRelease(access);
        }
        
        __unused NSError *err = CFBridgingRelease(error);
        return nil;
    }
    
    LocalPrivateKey *result = [[LocalPrivateKey alloc] initWithPrivateKey:privateKey publicKey:publicKey];
    
    if (publicKey) {
        CFRelease(publicKey);
    }
    if (privateKey) {
        CFRelease(privateKey);
    }
    if (access) {
        CFRelease(access);
    }
    
    return result;
}

+ (DeviceSpecificEncryptionParameters * _Nullable)deviceSpecificEncryptionParameters:(NSString * _Nonnull)rootPath baseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    CFAbsoluteTime startTime = CFAbsoluteTimeGetCurrent();
    
    NSError *rootPathError = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:rootPath withIntermediateDirectories:YES attributes:nil error:&rootPathError]) {
        NSLog(@"ERROR TEMPKEY_ROOT_UNAVAILABLE");
        return nil;
    }

    NSString *filePath = [rootPath stringByAppendingPathComponent:@".tempkey"];
    //NSString *encryptedPath = [rootPath stringByAppendingPathComponent:@".tempkeyEncrypted"];
    
    // The app and its extensions (notification service, widget, intents) derive the key
    // independently. Two processes that both find no key (or both find a 32-byte key that
    // still needs a salt) would each generate different random material and the last
    // writer would win, leaving the other's freshly keyed database unreadable. Serialize
    // the read-generate-write sequence with an advisory lock held across the whole step.
    NSString *lockPath = [rootPath stringByAppendingPathComponent:@".tempkey.lock"];
    // Bounded: if the lock is not acquired, an existing 48-byte key may still be read,
    // but no key may be generated or upgraded without the lock.
    int lockFd = open([lockPath fileSystemRepresentation], O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR);
    BOOL locked = NO;
    if (lockFd >= 0) {
        for (int attempt = 0; attempt < 100; attempt++) {
            if (flock(lockFd, LOCK_EX | LOCK_NB) == 0) {
                locked = YES;
                break;
            }
            if (errno != EWOULDBLOCK) {
                break;
            }
            usleep(20 * 1000);
        }
        if (!locked) {
            NSLog(@"ERROR TEMPKEY_LOCK_UNAVAILABLE");
        }
    }
    
    BOOL keyStateAvailable = NO;
    BOOL keyFileExists = FileExistsForSafetyCheck(filePath, &keyStateAvailable);
    NSData *currentData = keyFileExists ? [NSData dataWithContentsOfFile:filePath] : nil;
    if (keyFileExists && currentData == nil) {
        keyStateAvailable = NO;
    }
    NSData *resultData = nil;
    if (!keyStateAvailable) {
        NSLog(@"ERROR TEMPKEY_STATE_UNAVAILABLE");
    } else if (currentData.length == 32 + 16) {
        resultData = currentData;
    } else if (currentData != nil && currentData.length != 32) {
        NSLog(@"ERROR TEMPKEY_FORMAT_INVALID");
    } else if (locked) {
        BOOL databaseStateAvailable = YES;
        BOOL hasDatabase = NO;
        if (currentData.length != 32) {
            hasDatabase = AccountManagerHasPersistedData(rootPath, &databaseStateAvailable);
        }
        if (databaseStateAvailable && (currentData.length == 32 || (!keyFileExists && !hasDatabase))) {
            NSMutableData *randomData = [[NSMutableData alloc] initWithLength:32 + 16];
            if (SecRandomCopyBytes(kSecRandomDefault, randomData.length, randomData.mutableBytes) != errSecSuccess) {
                // This buffer becomes the database key and is persisted; it must never
                // be left at the all-zero contents initWithLength: gave it. arc4random_buf
                // cannot fail.
                arc4random_buf(randomData.mutableBytes, randomData.length);
            }
            if (currentData.length == 32) {
                [currentData getBytes:randomData.mutableBytes length:32];
            }
            resultData = randomData;
        } else if (!databaseStateAvailable) {
            NSLog(@"ERROR TEMPKEY_DATABASE_STATE_UNAVAILABLE");
        } else if (hasDatabase) {
            NSLog(@"ERROR TEMPKEY_MISSING_FOR_EXISTING_DATABASE");
        }
    } else if (keyStateAvailable && currentData.length != 32 + 16) {
        NSLog(@"ERROR TEMPKEY_LOCK_REQUIRED");
    }

    if (resultData != nil && currentData.length != 32 + 16) {
        // Atomic: a reader that does not take the lock must never see a torn key.
        if (![resultData writeToFile:filePath atomically:true]) {
            NSLog(@"ERROR TEMPKEY_WRITE_FAILED");
            resultData = nil;
        }
    }
    
    if (lockFd >= 0) {
        if (locked) {
            flock(lockFd, LOCK_UN);
        }
        close(lockFd);
    }
    
    /*if (@available(iOS 11, *)) {
        NSData *currentEncryptedData = [NSData dataWithContentsOfFile:encryptedPath];
        
        LocalPrivateKey *localPrivateKey = [self getLocalPrivateKey:baseAppBundleId];
        
        if (localPrivateKey == nil) {
            localPrivateKey = [self addLocalPrivateKey:baseAppBundleId];
        }
    
        if (localPrivateKey != nil) {
            if (currentEncryptedData != nil) {
                NSData *decryptedData = [localPrivateKey decrypt:currentEncryptedData];
                
                if (![resultData isEqualToData:decryptedData]) {
                    NSData *encryptedData = [localPrivateKey encrypt:resultData];
                    [encryptedData writeToFile:encryptedPath atomically:false];
                    //assert(false);
                }
            } else {
                NSData *encryptedData = [localPrivateKey encrypt:resultData];
                [encryptedData writeToFile:encryptedPath atomically:false];
            }
        }
    }*/
    
    CFAbsoluteTime endTime = CFAbsoluteTimeGetCurrent();
    NSLog(@"deviceSpecificEncryptionParameters took %f ms", (endTime - startTime) * 1000.0);
    
    if (resultData == nil) {
        return nil;
    }

    NSData *key = [resultData subdataWithRange:NSMakeRange(0, 32)];
    NSData *salt = [resultData subdataWithRange:NSMakeRange(32, 16)];
    return [[DeviceSpecificEncryptionParameters alloc] initWithKey:key salt:salt];
}

+ (dispatch_queue_t)encryptionQueue {
    static dispatch_queue_t instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = dispatch_queue_create("encryptionQueue", 0);
    });
    return instance;
}

+ (void)getHardwareEncryptionAvailableWithBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^)(NSData * _Nullable))completion {
    dispatch_async([self encryptionQueue], ^{
        LocalPrivateKey *checkKey = [self getApplicationSecretKey:baseAppBundleId isCheckKey:true];
        if (checkKey != nil) {
            NSData *sampleData = [checkKey encrypt:[NSData data]];
            if (sampleData == nil) {
                [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
                [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
            } else {
                NSData *decryptedData = [checkKey decrypt:sampleData cancelled: nil];
                if (decryptedData == nil) {
                    [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
                    [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
                }
            }
        } else {
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
        }
        
        LocalPrivateKey *privateKey = [self getApplicationSecretKey:baseAppBundleId isCheckKey:false];
        if (privateKey == nil) {
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
            privateKey = [self addApplicationSecretKey:baseAppBundleId isCheckKey:false];
            privateKey = [self addApplicationSecretKey:baseAppBundleId isCheckKey:true];
        }
        completion([privateKey getPublicKey]);
    });
}

+ (void)encryptApplicationSecret:(NSData * _Nonnull)secret baseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^)(NSData * _Nullable, NSData * _Nullable))completion {
    dispatch_async([self encryptionQueue], ^{
        LocalPrivateKey *privateKey = [self getApplicationSecretKey:baseAppBundleId isCheckKey:false];
        if (privateKey == nil) {
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
            privateKey = [self addApplicationSecretKey:baseAppBundleId isCheckKey:false];
            privateKey = [self addApplicationSecretKey:baseAppBundleId isCheckKey:true];
        }
        if (privateKey == nil) {
            completion(nil, nil);
            return;
        }
        NSData *result = [privateKey encrypt:secret];
        completion(result, [privateKey getPublicKey]);
    });
}

+ (void)decryptApplicationSecret:(NSData * _Nonnull)secret publicKey:(NSData * _Nonnull)publicKey baseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^)(NSData * _Nullable, bool))completion {
    dispatch_async([self encryptionQueue], ^{
        LocalPrivateKey *privateKey = [self getApplicationSecretKey:baseAppBundleId isCheckKey:false];
        if (privateKey == nil) {
            completion(nil, false);
            return;
        }
        if (privateKey == nil) {
            completion(nil, false);
            return;
        }
        NSData *currentPublicKey = [privateKey getPublicKey];
        if (currentPublicKey == nil) {
            completion(nil, false);
            return;
        }
        if (![publicKey isEqualToData:currentPublicKey]) {
            completion(nil, false);
            return;
        }
        bool cancelled = false;
        NSData *result = [privateKey decrypt:secret cancelled:&cancelled];
        completion(result, cancelled);
    });
}

@end
