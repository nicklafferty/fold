# Releasing Fold

Fold builds for Apple silicon on macOS 26. The tag sets both bundle versions. The app keeps its original bundle identifier, Keychain service and support folder.

## Prepare every release

Use the fold-release project skill for a full release. Review changes since the previous tag. Check every affected command, setting and shortcut against the app. Update the homepage, model FAQ, interactive examples, help articles and timeline together. For a fix with unchanged instructions, verify the existing guide and link it. Check the actual signed download size.

Edit website/public/docs/*.md in Fold by connecting this repository and choosing website/public/docs/ as the content folder. Keep each filename stable for links. Use an existing guide as a template with a title, section, order and Swift source. Explain what it is, how it works in numbered steps and why it helps. Use the shared selectable HTML and CSS demos in all three themes.

## Update the timeline for every release

Set the default version in build.sh and prepend one dated entry to website/releases.json. Include an array of related guide filenames without extensions as the sixth field, for example `["write", "inline-diff"]`. Set VERSION to the new version and run the following before committing the app, guides and tracked website changes.

```sh
node website/release.mjs "$VERSION"
node website/release.mjs "$VERSION" --check
```

The full app build, release notes, site check and deployment regenerate /docs, /llms.txt, /llms-full.txt and /fold-manual.md. These generated files stay out of Git. A missing guide reference or malformed article stops the build. The release check rejects stale pages and uses the same text for GitHub. After publishing from either workflow, deploy with website/publish.sh from the tagged checkout.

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
git tag -a "v$VERSION" -m "Fold $VERSION"
git push origin "v$VERSION"
```

Check [Actions](https://github.com/nicklafferty/fold/actions). The release job signs the build, submits it to Apple, staples and validates the ticket, checks Gatekeeper and publishes Fold.zip and SHA256SUMS with generated notes. A failed job can be rerun after correcting missing credentials. Verify the download on a clean Mac with `shasum -a 256 -c SHA256SUMS` and open the extracted app.

To test packaging locally without publishing, use `VERSION=0.2.0 SIGN_IDENTITY="Developer ID Application: …" ./build.sh` then `NOTARY_PROFILE=your-keychain-profile ./notarize.sh`.

## Website

Run `website/publish.sh` to validate and deploy the static site. Only public/ is uploaded. The site checks GitHub for the latest stable Fold.zip on load and falls back to the latest stable download URL.

For a docs-only update, merge the Markdown changes and publish from the updated main checkout with the current stable version. Run `node website/docs.mjs` for a local preview. Verify the deployed homepage, /changelog, /docs, the relevant guide anchors, Markdown files and both agent exports against the build. Test search, interactive examples and narrow layouts in Midnight, Paper and Studio.

## Install locally after publishing

For both signing paths, run `Tools/install-release.sh "$VERSION"` on the signing Mac after publishing and checking the website. The installer downloads the GitHub assets, validates the checksum, signing identity, version and notarization, then requests a normal quit. If Fold stays open, resolve the open dialog before retrying. It keeps a backup beside the install in a temporary folder. Verify the running build and open a draft. Report the release URL, live site checks and installed version.

## Feature previews

Add a button with `data-view` and one matching `data-preview` panel in website/public/index.html, in the same order. Add a caption in site.js. Use the shared classes in previews.css and the generated theme variables. Keep the first panel visible and mark the others hidden. Use sample copy without personal data. Update the relevant panel when the native layout changes.

The full checkout build and release generator run website/previews.mjs using Node.js. They validate tab coverage and sync preview-colors.css from Look.swift and Highlights.swift. Commit that stylesheet when colors change. Release notes and deployment reject stale colors. Check narrow and wide views in each theme, including dragging across text to select it, opening a preview and closing it with Escape. The gallery needs no screenshot export. Keep the standalone README and social images and native visual regression fixtures separate.

## Changelog screenshots

Prefer a selectable HTML example for new UI releases. Use the fifth field of the release entry to identify the example and render it in website/release.mjs, following the Nearby example. Keep historical before and after images unchanged. For a native capture, use a sanitized fixture from Tests/Visual/Baselines. Put the PNGs in website/public/releases/VERSION/ and include the following fifth field in the release entry.

* For a new feature, use `[["feature", "Describe the new screen"]]` and feature.png.
* For a changed screen, use `[["before", "Describe the previous screen"], ["after", "Describe the updated screen"]]` with before.png and after.png. Export the previous version with `git show vPREVIOUS:Tests/Visual/Baselines/STATE.png > website/public/releases/VERSION/before.png` and copy the current baseline to after.png.
* For a release without visible changes, use `"no-ui"`.

Inspect the images for private content before publishing. Run the generator before committing. The release check validates the filenames, labels and PNG headers. Keep previous screenshots in their version folders.

All changelog captures use Midnight, including both sides of every comparison. Re-render historical views from their original tags using the Midnight appearance when the baseline uses another theme. The release generator checks each PNG for Midnight canvas or rail colors and rejects light screenshots. Verify that each thumbnail opens in the modal, the arrow keys switch between versions and Escape restores focus to the thumbnail.

### Google Search Console

For signed builds, put the dedicated Fold Desktop app download from Google Cloud project fold-519221 at ~/Library/Application Support/Fold/Google/desktop.json or point FOLD_GOOGLE_CLIENT_JSON at it. Keep the input outside Git. Local ad hoc builds without it support manual import.

Google Desktop credentials are public client configuration. Anyone can extract the ID and Desktop client secret from the app. Never use web credentials, a personal project or user tokens. The packager validates the project and copies only the two Desktop fields. Verify Fold.app/Contents/Resources/FoldGoogle.json exists before distribution. Confirm Google audience, verification and read-only Search Console access before advertising public availability.

For optional CI signing, store the dedicated Desktop JSON in the FOLD_GOOGLE_DESKTOP_JSON repository secret. Run `python3 Tests/google-package.py` to check field filtering and stale resource removal.
