## What changes

<!-- The user-visible change and why. Link the feature-matrix rows it affects. -->

## Checks

<!-- Say which you ran; see docs/testing.md. Leave unchecked what you did not run. -->

- [ ] Offline: `make test` and `make phone-build` pass
- [ ] Kit gallery: the affected pages in light and dark (`make gallery-sweep PAGES="…"`)
- [ ] On an iOS 6 device: <!-- model and iOS version -->
- [ ] Live, short and paced, with my own account: <!-- what, how many requests -->

## Screenshots

<!-- English interface. No personal content, tokens or device identifiers. -->

## Checklist

- [ ] Built only from the kit in `ios/ui`; new strings in English and Russian
- [ ] `docs/feature-map.json` updated and `docs/feature-matrix.md` regenerated if a feature's status changed
- [ ] Nothing copied or decompiled from the official app
- [ ] Commits follow CONTRIBUTING.md (`<area>: <summary>`)
