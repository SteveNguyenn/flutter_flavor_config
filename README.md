# Config Variables for your Flutter apps

Plugin that exposes environment variables to your Dart code in Flutter as well as to your native code in iOS and Android.

Inspired by [react-native-config](https://github.com/luggit/react-native-config)

## Basic Usage

Create a new file `.env` in the root of your Flutter app:

```
API_URL=https://myapi.com
FABRIC_ID=abcdefgh
```

load all environment variables in `main.dart`

```dart
import 'package:flutter_flavor_config/flutter_flavor_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized(); // Required by FlutterFlavorConfig
  await FlutterFlavorConfig.loadEnvVariables();

  runApp(MyApp());
}
```

Now you can access your environment variables anywhere in your app.

```dart
import 'package:flutter_flavor_config/flutter_flavor_config.dart';

FlutterFlavorConfig.get('FABRIC_ID') // returns 'abcdefgh'
```

Keep in mind this module doesn't obfuscate or encrypt secrets for packaging, so **do not store sensitive keys in `.env`**. It's [basically impossible to prevent users from reverse engineering mobile app secrets](https://rammic.github.io/2015/07/28/hiding-secrets-in-android-apps/), so design your app (and APIs) with that in mind.

<br/>

### Load Environment Variables in Swift

First import the plugin
```Swift
import flutter_flavor_config
```
Then you can use the .env Variable, replace `ENV_API_KEY` with yours.
```Swift
flutter_flavor_config.FlutterFlavorConfigPlugin.env(for: "ENV_API_KEY")
```


## Getting Started

Add the plugin to your `pubspec.yaml`:

```yaml
dependencies:
  flutter_flavor_config:
    git:
      url: https://github.com/SteveNguyenn/flutter_flavor_config.git
```

### Android

Follow the guide that matches your `android/app` build file:

- `build.gradle.kts` (Kotlin DSL): [Android Kotlin DSL Setup Guide](./doc/ANDROID_KTS.md)
- `build.gradle` (Groovy): [Android Setup Guide](./doc/ANDROID.md)

From AGP 8 your app has to turn on `buildFeatures.buildConfig`, and from AGP 9 `resValues` too.

### iOS

- CocoaPods needs no additional setup.
- Swift Package Manager needs Flutter 3.44 or newer and one Run Script phase, see [Swift Package Manager](./doc/IOS.md#swift-package-manager).

For advanced usage refer to the [iOS Setup Guide](./doc/IOS.md).

## Upgrading to 2.0.0

Builds that used to pass with wrong or empty values now fail:

- an env file you selected (`.envfile`, `ENVFILE`, `defaultEnvFile` or `envConfigFiles`) does not exist
- an iOS non-debug build has no variables
- an Android non-debug variant listed in `envConfigFiles` points to an empty file
- an Android app has `buildConfig` or `resValues` turned off

See the [CHANGELOG](./CHANGELOG.md) for all changes.

## Testing

Whenever you need to use `FlutterFlavorConfig` in your tests, simply use the method `loadValueForTesting`

```dart
import 'package:flutter_flavor_config/flutter_flavor_config.dart';

void main() {
  FlutterFlavorConfig.loadValueForTesting({'BASE_URL': 'https://www.mockurl.com'});
  
  test('mock http client test', () {
    final client = HttpClient(
      baseUrl: FlutterFlavorConfig.get('BASE_URL')
    );
  });
}
```
