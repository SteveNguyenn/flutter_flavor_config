With CocoaPods and Swift Package Manager alike, the build stops when the file selected by `.envfile` or `ENVFILE`
does not exist, and a non-debug build also stops when there are no variables at all.

## Swift Package Manager

Skip this section if your app uses CocoaPods.

Swift Package Manager needs Flutter 3.44 or newer. On an older Flutter, keep using CocoaPods.

Do not put secrets in your env files. The values ship inside the app, and with Swift Package Manager they sit in
a plain JSON file that anyone with the app package can read.

Swift Package Manager cannot run the plugin's build script, so your app has to run it:

1. In Xcode, select the `Runner` target > Build Phases > `+` > New Run Script Phase.
2. Paste the script below.
3. Uncheck **Based on dependency analysis**, so changes to your env file are picked up on every build.
4. Make sure **User Script Sandboxing** (Build Settings) is `No`.

```sh
"$SRCROOT"/Flutter/ephemeral/Packages/.packages/flutter_flavor_config*/Scripts/build_dotenv_json.rb "$SRCROOT/" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/flutter_flavor_config.json"
```

The env file is chosen the same way as with CocoaPods (`ios/.envfile`, then `ENVFILE`, then `.env`).
Without this phase the app still builds, but all variables are empty.

In Swift, `import flutter_flavor_config` and call `FlutterFlavorConfigPlugin.env(for: "API_URL")`.

For the `Info.plist` steps below, a Swift Package Manager app has no `.symlinks` folder. Use this path in the pre-action instead:

```sh
"${SRCROOT}"/Flutter/ephemeral/Packages/.packages/flutter_flavor_config*/../Classes/BuildXCConfig.rb "${SRCROOT}/" "${SRCROOT}/Flutter/tmp.xcconfig"
```

## iOS Advanced Setup

With CocoaPods, no additional setup is required if you are only reading env variables from Obj-C/Swift code.

Read variables declared in `.env` from your Obj-C classes like:

```objective-c
// import header
#import "FlutterFlavorConfigPlugin.h"

// then read individual keys like:
NSString *apiUrl = [FlutterFlavorConfigPlugin envFor:@"API_URL"];

// or just fetch the whole config
NSDictionary *config = [FlutterFlavorConfigPlugin env];
```

### Availability in Build settings and Info.plist

Extra steps are required if you are reading env varibles from your `info.plist` file

1. Under `Runner/Flutter`:
   ![img](./pic1.png)
   You need to add the following code to both `Debug.xcconfig` and `Release.xcconfig`

   ```objective-c
   #include? "tmp.xcconfig"
   ```

   It is also recommended to add this file to gitignore
   ```
   **/ios/Flutter/tmp.xcconfig
   ```


2. In the Xcode menu, go to Product > Scheme > Edit Scheme
   ![img](./pic2.png)

3. under Build > Pre-actions you need to add 2 new run script actions with the following code:
   ![img](./pic3.png)

   ```
   echo ".env" > ${SRCROOT}/.envfile
   ```

   ```
   ${SRCROOT}/.symlinks/plugins/flutter_flavor_config/ios/Classes/BuildXCConfig.rb ${SRCROOT}/ ${SRCROOT}/Flutter/tmp.xcconfig
   ```

4. Make sure you select `Runner` from the `Provide build settings from` dropdown

   Your finished scripts should l ook like this:
   ![img](./pic5.png)

5. By default, you should only need to do this for the runner scheme if you only have one environment.

This should now create a `tmp.xcconfig` file which can be accessed by `info.plist`

### Different environments

The basic idea in iOS is to have one scheme per environment file, so you can easily alternate between them.

Start by creating a new scheme:

- In the Xcode menu, go to Product > Scheme > Edit Scheme
- Click Duplicate Scheme on the bottom
- Give it a proper name on the top left. For instance: "Myapp (staging)"

#### NOTE
You need to make sure that your scheme name matches the `flavor` name which you defined on the flutter side of things
eg. `flutter run ios --flavor develop`

Then edit the newly created scheme to make it use a different env file. From the same "manage scheme" window:

In the Xcode menu, go to Product > Scheme > Manage Schemes > select your scheme > Click edit

- Follow steps 3 and 4 again for each scheme and replace you env files

```
echo ".env.staging" > ${SRCROOT}/.envfile   # replace .env.staging for your file
```

This is still a bit experimental and dirty – let us know if you have a better idea on how to make iOS use different configurations opening a pull request or issue!
