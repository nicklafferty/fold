# Releasing Fold

Fold builds for Apple silicon on macOS 26. The tag sets both bundle versions. The app keeps its original bundle identifier, Keychain service and support folder.

## One-time setup

In the Fold repository under Settings → Secrets and variables → Actions, add these five repository secrets. Plink’s repository secrets are separate. Never commit credentials.

* `MACOS_CERT_P12` contains a base64-encoded Developer ID Application certificate and private key exported from Keychain Access as a password-protected .p12. Use `base64 -i cert.p12 | pbcopy`.
* `MACOS_CERT_PASSWORD` unlocks that export.
* `APPLE_ID` is the Apple developer account email.
* `APPLE_TEAM_ID` must match the signing identity.
* `APPLE_APP_PASSWORD` is an app-specific password for notarization.

Restrict creation of v* tags to trusted maintainers. The release workflow signs code from the tagged commit.

## Publish

Review the changes since the last tag. From a clean, pushed main checkout, run the local integration and visual tests on the development Mac. Replace the example version with a new patch, minor or major version.

```sh
./test.sh && ./visual-tests.sh
git tag -a v0.1.0 -m 'Fold 0.1.0'
git push origin v0.1.0
```

Check [Actions](https://github.com/nicklafferty/fold/actions). The release job signs the build, submits it to Apple, staples and validates the ticket, checks Gatekeeper and publishes Fold.zip and SHA256SUMS with generated notes. A failed job can be rerun after correcting missing credentials. Verify the download on a clean Mac with `shasum -a 256 -c SHA256SUMS` and open the extracted app.

To test packaging locally without publishing, use `VERSION=0.1.0 SIGN_IDENTITY="Developer ID Application: …" ./build.sh` then `NOTARY_PROFILE=your-keychain-profile ./notarize.sh`.

## Website

Run `cd website && wrangler deploy` with the authenticated Cloudflare account to update the static site. Only public/ is uploaded. The site checks GitHub for the latest stable Fold.zip on load. If no release is available or GitHub cannot respond, visitors see source instructions. No website deploy is required for a release.
