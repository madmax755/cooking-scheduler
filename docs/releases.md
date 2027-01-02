# Simmer release checklist

Both Android and iOS use `com.maxkendall.simmer`. Confirm that you want this identifier and that it is available before creating store records. Changing it later can break the upgrade path.

## 1. Try the app without store accounts

- [ ] Open [Build](https://github.com/madmax755/cooking-scheduler/actions/workflows/ios.yml), select **Run workflow**, choose the platforms and leave **publish** and **stores** off.
- [ ] Download the Android APK from the **simmer-android** workflow artifact. Install it on a test phone. The AAB in this build is for build verification. The runner uses a temporary debug key, which can change between runs.
- [ ] For iOS, open the separate [iOS release run](https://github.com/madmax755/cooking-scheduler/actions/workflows/ios-release.yml). Its IPA is unsigned and needs signing before installation. For direct device testing use Xcode with a development team or a sideloading tool.
- [ ] In Settings, test a notification. Add a one-minute stovetop dish with one minute of rest. Choose **Serve at → Start now**, grant permissions, acknowledge the first step and lock your phone. Confirm an alert when cooking ends and another at serving time.
- [ ] Start a second meal, stop timers and confirm the cancelled alerts stay silent. Reopen the app and check your saved meal.

## 2. Set up Android publishing

Add values to [GitHub Actions repository secrets](https://github.com/madmax755/cooking-scheduler/settings/secrets/actions). Keep the original credentials and a backup outside Git. The four Android signing values are required for any published Android build.

- [ ] Create and securely back up an upload keystore for Simmer. One example using the JDK is `keytool -genkeypair -keystore ~/simmer-upload.jks -storetype JKS -alias simmer -keyalg RSA -keysize 3072 -validity 10000`. Enter the passwords interactively.
- [ ] Set `ANDROID_KEYSTORE_BASE64` to the base64-encoded file, `ANDROID_KEYSTORE_PASSWORD` to the store password, `ANDROID_KEY_ALIAS` to the key alias and `ANDROID_KEY_PASSWORD` to the key password.
- [ ] For Google Play, create the app in [Play Console](https://play.google.com/console/). Complete the account and app setup. Run **Build** with **android**, **publish** on and **stores** off when ready to post a public GitHub release. Use the signed AAB to set up the first internal test in Play Console.
- [ ] To automate subsequent internal uploads, give a dedicated service account access to this app's testing track and add the raw JSON key as `PLAY_SERVICE_ACCOUNT_JSON`. Configure internal testers in Play Console.

## 3. Set up iOS and TestFlight

- [ ] Register the bundle ID under [Apple Developer identifiers](https://developer.apple.com/account/resources/identifiers/list) and create its app record in [App Store Connect](https://appstoreconnect.apple.com/apps).
- [ ] Set `APPLE_TEAM_ID`. Create an App Store Connect team API key with the required app and signing permissions. Set `APP_STORE_CONNECT_API_KEY_BASE64` to the base64-encoded .p8 file, `APP_STORE_CONNECT_KEY_ID` to the key ID and `APP_STORE_CONNECT_ISSUER_ID` to the issuer ID.
- [ ] Supply the shared distribution identity through `IOS_DISTRIBUTION_P12_BASE64` and `IOS_DISTRIBUTION_P12_PASSWORD`. Optionally set `IOS_DISTRIBUTION_CERT_ID` to the App Store Connect certificate ID. The signing helper looks up the certificate by serial number when the ID is omitted.
- [ ] Optionally supply `IOS_PROVISIONING_PROFILE_BASE64` for the configured team and bundle ID. With no override, the signing helper uses App Store Connect to reuse an active App Store profile with the shared certificate and more than seven days remaining, or creates a matching profile. Cleanup removes local signing material from the runner.
- [ ] For a signing-only rehearsal, run [iOS TestFlight](https://github.com/madmax755/cooking-scheduler/actions/workflows/ios-testflight.yml) with **upload** off. The default profile flow uses the App Store Connect API key for rehearsals too.
- [ ] Enable **upload** only when ready for TestFlight. The TestFlight job returns after Apple accepts the upload. Check the [build status workflow](https://github.com/madmax755/cooking-scheduler/actions/workflows/asc-build-status.yml) until processing finishes. Complete any requested compliance details and add testers in App Store Connect.

## 4. Release a version

**Tests** runs analysis and Flutter tests on pull requests and on pushes to `main`. Website, docs and Markdown-only changes skip that workflow. Only use trusted commits for jobs with signing credentials. Changes to the default branch should go through a pull request.

**Build** accepts an explicit `vX.Y.Z` tag or computes a patch, minor or major bump from the latest version tag, falling back to the version in `pubspec.yaml`. Minor and patch components run from 0 to 99. The store build number is `2000 + X*10000 + Y*100 + Z`. Use a fresh version for each store upload.

Cut a release by tagging the intended commit from `main` and pushing that tag. For example, to follow `v1.0.2` (`12002`) with `v1.0.3` (`12003`):

```sh
git fetch origin
git tag -a v1.0.3 origin/main -m 'Simmer 1.0.3'
git push origin refs/tags/v1.0.3
```

The tag supplies the build name and store build number. The `+3` in `pubspec.yaml` does not set the store build number. Check Play Console before tagging to confirm the computed code is higher than existing codes.

| Trigger | Result |
| --- | --- |
| Push a stable `vX.Y.Z` tag | Builds the tagged commit, creates or updates its GitHub Release, publishes the signed AAB to Play internal as a completed release, and starts the TestFlight upload |
| Publish a stable GitHub Release for a `vX.Y.Z` tag | Runs the same builds and uploads for the tagged commit |
| Push a prerelease tag or publish a GitHub prerelease | Skips the release builds and store uploads |
| Manual, publish off | Workflow artifacts only |
| Manual, publish on | Public GitHub release and the selected assets, replacing same-named files |
| Manual, publish and stores on | Also requests Play internal and TestFlight uploads for selected platforms with configured credentials |

Use one automatic entry point per version. **Build** creates releases with GitHub's workflow token, so its own release publication does not trigger a second run. If an independent publication or retry runs for the same version, the Play job fails before uploading a reused code, and App Store Connect rejects a duplicate TestFlight build. The Play job also rejects codes below those already on Play.

The unsigned iOS build starts alongside Android. **iOS TestFlight** starts after the GitHub Release job succeeds. Check its result separately in Actions, then verify processing in App Store Connect and availability on Play internal before inviting testers. Missing store credentials fail automatic releases and retain the skip behavior for manual **Build** runs. Manual **stores** defaults to off. The workflow writes only to Play internal and uploads the signed iOS build to TestFlight without submitting it for App Store review.
