<img src="assets/timer.svg" width="58" alt="">

# Simmer

[![Tests](https://github.com/madmax755/cooking-scheduler/actions/workflows/tests.yml/badge.svg)](https://github.com/madmax755/cooking-scheduler/actions/workflows/tests.yml)

Simmer is a Flutter meal planner for Android and iOS. Choose a serving time, add your dishes, and get a timeline that includes prep, preheating, cooking, temperature changes and resting. Start timers to schedule local notifications for the whole meal.

## Plan dinner

1. Try the editable Sunday Roast or open the book icon and choose **New meal**.
2. In **Settings**, set the number of ovens, preheat time, time to change temperature and preferred units.
3. Add each dish with its cooking method and times. Use **No cook** for prep-only dishes.
4. Choose **Serve at** to set a date and time or start now. Check **Timeline** for the step list or expandable chart.
5. Tap **Start timers** and allow notifications. On Android, allow alarms and reminders when prompted. **Stop timers** cancels the pending notifications and unlocks the plan for editing.

## Scheduling assumptions

- The planner works backwards from the deadline. It tries up to 5,000 oven bookings to reduce waiting after resting. Large menus may have a better arrangement.
- Same-temperature dishes can share an oven. Check that they fit. Prep and non-oven appliances can run concurrently. Check that you have enough burners, equipment and hands.
- Times and temperatures in the example are illustrative. Use your own recipe.
- Meals and timer progress stay on the device. One meal can run at a time. Steps due together share a notification. On iOS the planner checks for at most 64 future notification times.
- Use **Settings → Test notification** to check sound. Device notification settings, power management and Focus modes can affect delivery. Test a short meal with the phone locked before relying on it.

## Website

The [Simmer website](https://simmer.maxkendall.com/) has timing guides, downloads and the privacy policy. The static site lives in [site/](site/).

## Development

Use Flutter 3.50.4, the version pinned in CI. Android builds use SDK platform 37.0. iOS builds require Xcode on macOS.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter run
```

Run `flutter build apk --release` for an installable Android build. Without a local signing configuration, it uses your Android debug key. A different signing key requires uninstalling the previous build, which removes local data.

See the [release checklist](docs/releases.md) for the workflows, credentials and first device test.

## Credits

- [DM Sans](assets/fonts/DMSans-LICENSE.txt) and [Fraunces](assets/fonts/Fraunces-LICENSE.txt) are bundled under the SIL Open Font License.
- The [dish illustration sheet](assets/dishes.png) was made with the built-in image generation tool. See the [illustration prompt](docs/artwork.md).
- The release helpers under `tool/` and workflow conventions were adapted from [Fall Line](https://github.com/madmax755/fall-line). See the [license for the adapted tooling](tool/LICENSE).
