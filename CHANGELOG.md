## 2.0.0

### Breaking changes

Builds that used to pass with wrong or empty values now fail. Before upgrading, check that:

- every env file named by `.envfile`, `ENVFILE`, `defaultEnvFile` or `envConfigFiles` exists
- iOS non-debug builds have at least one variable
- Android non-debug variants listed in `envConfigFiles` do not point to an empty file
- your Android app turns on `buildFeatures.buildConfig` (AGP 8+) and `resValues` (AGP 9+)

### Changes

- iOS: add Swift Package Manager support (Flutter 3.44+). Apps using it need a Run Script phase, see `doc/IOS.md`
- iOS: the CocoaPods build no longer prints env values to the build log
- Android: remove the `package` attribute from the plugin manifest
- Android: `dotenv.gradle` uses the `androidComponents` variant API (AGP 7+)
- Android: `dotenv.gradle` adds the R8 rule for the app's `BuildConfig`, apps no longer need to add it

## 1.0.0

- Clean up logs
- Add Documetation