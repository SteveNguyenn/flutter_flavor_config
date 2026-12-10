#import "./include/flutter_flavor_config/FlutterFlavorConfigPlugin.h"

#if SWIFT_PACKAGE
// Swift Package Manager cannot run a build script, so the app writes this file into its bundle.
static NSDictionary *FlavorConfigEnv(void) {
    static NSDictionary *env;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *url = [NSBundle.mainBundle URLForResource:@"flutter_flavor_config" withExtension:@"json"];
        NSError *error = nil;
        NSData *data = url ? [NSData dataWithContentsOfURL:url options:0 error:&error] : nil;
        id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&error] : nil;
        if (url == nil) {
            NSLog(@"flutter_flavor_config: flutter_flavor_config.json is not in the app bundle, see doc/IOS.md");
            json = @{};
        } else if (![json isKindOfClass:NSDictionary.class]) {
            NSLog(@"flutter_flavor_config: cannot read flutter_flavor_config.json: %@", error ?: @"not a JSON object");
            json = @{};
        }
        env = json;
    });
    return env;
}
#else
#import "GeneratedDotEnv.m" // written during build by BuildDotenvConfig.ruby

static NSDictionary *FlavorConfigEnv(void) {
    return DOT_ENV
}
#endif

@implementation FlutterFlavorConfigPlugin
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  FlutterMethodChannel* channel = [FlutterMethodChannel
      methodChannelWithName:@"flutter_flavor_config"
            binaryMessenger:[registrar messenger]];
  FlutterFlavorConfigPlugin* instance = [[FlutterFlavorConfigPlugin alloc] init];
  [registrar addMethodCallDelegate:instance channel:channel];
}

+ (NSDictionary *)env {
    return FlavorConfigEnv();
}

+ (NSString *)envFor: (NSString *)key {
    NSString *value = (NSString *)[self.env objectForKey:key];
    return value;
}

- (NSDictionary *)constantsToExport {
    return FlavorConfigEnv();
}

- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
  if ([@"loadEnvVariables" isEqualToString:call.method]) {
      result(FlavorConfigEnv());
  } else {
    result(FlutterMethodNotImplemented);
  }
}

@end
