## Unreleased

- iOS: add Swift Package Manager support. Apps using it need a Run Script phase, see `doc/IOS.md`
- iOS: the build now stops with a clear message when the env file selected by `.envfile` or `ENVFILE` is missing
- iOS (SPM): non-debug builds stop when no variables are found; escapes such as `\u00e9` decode the same way as with CocoaPods
- Android: a build now fails when the env file chosen for it is missing, or when a non-debug variant listed in `envConfigFiles` has an empty one
- iOS: non-debug CocoaPods builds also stop when no variables are found
- Android: the build stops when `buildFeatures.buildConfig` or `resValues` is off, instead of dropping the values
- iOS: the CocoaPods build no longer prints env values to the build log
- Android: remove the `package` attribute from the plugin manifest
- Android: `dotenv.gradle` uses the `androidComponents` variant API (AGP 7+)
- Android: `dotenv.gradle` adds the R8 rule for the app's `BuildConfig`, apps no longer need to add it

## 1.0.0

- Clean up logs
- Add Documetation