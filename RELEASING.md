# Releasing Fold

Fold builds for Apple silicon on macOS 26. The tag sets both bundle versions. The app keeps its original bundle identifier, Keychain service and support folder.

## Update the timeline for every release

Set the default version in build.sh and prepend one dated entry to website/releases.json. Run `node website/release.mjs 0.6.2` with the new version and commit the generated website along with the app. The release check rejects stale pages and uses the same text for GitHub. After publishing from either workflow, deploy with website/publish.sh from the tagged checkout.

## Local release using the existing Developer ID

Use a clean main checkout on the signing Mac. Run `./test.sh` and `./visual-tests.sh` first. Choose the SHA-1 fingerprint for your Developer ID Application identity from `security find-identity -v -p codesigning`. Set SIGN_IDENTITY to that fingerprint and NOTARY_PROFILE to your saved notarytool profile. Keep the repository variable FOLD_SIGN_IN_CI unset for local releases.

```sh
export VERSION=0.6.2 # replace with the next version
: "${SIGN_IDENTITY:?select a Developer ID}" "${NOTARY_PROFILE:?select a Keychain profile}"
export SIGN_IDENTITY NOTARY_PROFILE
./build.sh && ./notarize.sh
```

After Gatekeeper accepts the stapled app, verify the zip and publish from the same commit.

```sh
(cd dist && shasum -a 256 -c SHA256SUMS)
node website/release.mjs "$VERSION" --notes > dist/notes.md
git tag -a "v$VERSION" -m "Fold $VERSION"
git push origin "v$VERSION"
gh release create "v$VERSION" dist/Fold.zip dist/SHA256SUMS --verify-tag --notes-file dist/notes.md --title "Fold $VERSION"
website/publish.sh
```

## Optional GitHub Actions setup

In the Fold repository under Settings → Secrets and variables → Actions, add these five repository secrets. Plink’s repository secrets are separate. Never commit credentials.

* `MACOS_CERT_P12` contains a base64-encoded Developer ID Application certificate and private key exported from Keychain Access as a password-protected .p12. Use `base64 -i cert.p12 | pbcopy`.
* `MACOS_CERT_PASSWORD` unlocks that export.
* `APPLE_ID` is the Apple developer account email.
* `APPLE_TEAM_ID` must match the signing identity.
* `APPLE_APP_PASSWORD` is an app-specific password for notarization.

Restrict creation of v* tags to trusted maintainers. The release workflow signs code from the tagged commit.

Set the repository Actions variable `FOLD_SIGN_IN_CI` to `true` only after configuring all five secrets. This enables automatic publishing for subsequent version tags.

## Publish with Actions

Review the changes since the last tag. From a clean, pushed main checkout, run the local integration and visual tests on the development Mac. Replace the example version with a new patch, minor or major version.

```sh
./test.sh && ./visual-tests.sh
node website/release.mjs "$VERSION" --notes > dist/notes.md
git tag -a v0.2.0 -m 'Fold 0.2.0'
git push origin v0.2.0
```

Check [Actions](https://github.com/nicklafferty/fold/actions). The release job signs the build, submits it to Apple, staples and validates the ticket, checks Gatekeeper and publishes Fold.zip and SHA256SUMS with generated notes. A failed job can be rerun after correcting missing credentials. Verify the download on a clean Mac with `shasum -a 256 -c SHA256SUMS` and open the extracted app.

To test packaging locally without publishing, use `VERSION=0.2.0 SIGN_IDENTITY="Developer ID Application: …" ./build.sh` then `NOTARY_PROFILE=your-keychain-profile ./notarize.sh`.

## Website

Run `cd website && wrangler deploy` with the authenticated Cloudflare account to update the static site. Only public/ is uploaded. The site checks GitHub for the latest stable Fold.zip on load. If the API cannot respond, the button uses the latest stable download URL. No website deploy is required for a release.

To refresh the product tour, use the published Growth Circuit Markdown and the existing local Astro setup. Review all five images in .build/tour before copying them to website/public. The sample revision and voice scores use temporary data.

```sh
mkdir -p .build
git -C ../growth-circuit show HEAD:src/content/blog/how-ai-pilled-marketers-use-ai.md > .build/article.md
Tests/Visual/compile.sh
SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC .build/visual/capture --tour
```

## Changelog screenshots

For each UI release, use a sanitized fixture from Tests/Visual/Baselines. Put the PNGs in website/public/releases/VERSION/ and include the following fifth field in the release entry.

* For a new feature, use `[["feature", "Describe the new screen"]]` and feature.png.
* For a changed screen, use `[["before", "Describe the previous screen"], ["after", "Describe the updated screen"]]` with before.png and after.png. Export the previous version with `git show vPREVIOUS:Tests/Visual/Baselines/STATE.png > website/public/releases/VERSION/before.png` and copy the current baseline to after.png.
* For a release without visible changes, use `"no-ui"`.

Inspect the images for private content before publishing. Run the generator before committing. The release check validates the filenames, labels and PNG headers. Keep previous screenshots in their version folders.

## Retina gallery

Use the released Swift sources with the approved Growth Circuit article in `.build/article.md`. Set `FOLD_IMAGE_TOUR` to a private folder with sanitized `before.png` and `after.jpg` chart fixtures. Run `bash website/screenshots.sh`. This renders 2× full windows and 3× small panels, including a separate WebKit capture for Split. The site chooser uses 2× at its native display size. Inspect the output before publishing. The deploy script rejects missing or undersized images. Regression baselines remain at 1×.

For the homepage, capture the smallest native view that demonstrates the feature. Inline diff uses the suggestion and its three actions, Evals uses the comparison grid with model names, and Write uses the editor with its color key. Keep full windows for features that depend on the surrounding layout, such as Split. The social preview uses the full editor in `fold-editor.png`. Check the close-ups at phone and desktop widths, including text wrapping, all four highlight colors and the names of all three models.

All changelog captures use Midnight, including both sides of every comparison. Re-render historical views from their original tags using the Midnight appearance when the baseline uses another theme. The release generator checks each PNG for Midnight canvas or rail colors and rejects light screenshots. Verify that each thumbnail opens in the modal, the arrow keys switch between versions and Escape restores focus to the thumbnail.
