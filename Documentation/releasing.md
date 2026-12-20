# Releasing Accompanist (Mac and Windows) and publishing updates

Pushing a version tag builds the Mac and Windows apps on GitHub and publishes them as one GitHub Release:

```bash
git tag v0.2.0
git push origin v0.2.0
```

That is the whole release. People get it three ways, with nothing else to do:

- **New people**: the website's download buttons go to `accompanist.app/download/mac` and `/download/windows`, which Cloudflare forwards (`Frontend/website/_redirects`) to the newest release's file. The browser just downloads it; visitors never see GitHub, and the website does not need redeploying for a new version.
- **People who have the app**: it checks for a newer release each time it starts and shows "Accompanist 0.2.0 is out" with a **Download** button. On a Mac they drag the new app over the old one; on Windows they run the new installer, which closes and replaces the old one. Scores and settings stay.
- **The release page** (`github.com/Accompanist-Guild/hu-accompany/releases`) lists every version with install instructions (`.github/release-notes.md`).

## Before the first release (once)

At **Settings > Secrets and variables > Actions** on GitHub, set:

| Name | Kind | Value |
|---|---|---|
| `SERVER_URL` | Variable | `https://hu-accompany-u4wd4ohuga-uc.a.run.app` (the deployed backend; must start with `https://`). Unset, the app only looks for a server on the local network, which is no use to someone who downloads it. |
| `APP_KEY` | **Secret** | The server's `APP_API_KEY` (`Backend/deployment/setup.sh` prints how to read it). It ends up inside the downloadable apps, so anyone can extract it: it keeps casual traffic out, and the server's rate limits are the real protection. |
| `PRIVACY_POLICY_URL`, `TERMS_OF_SERVICE_URL`, `SUPPORT_EMAIL` | Variables | Optional. Unset, the app uses the server's own `/privacy` and `/terms` pages and support@accompanist.app. |
| `TALK_MODE` | Variable | Leave unset for now. `true` includes Talk mode, which runs on Gemini and ElevenLabs and costs money per use; the release notes say it is not included, so edit them if you turn it on. |

Then try the whole pipeline without publishing anything: **Actions > Release > Run workflow**. It builds and checks both apps and leaves them as downloads on the run page. Install each one on a real computer and play a few notes before pushing the first tag.

## Signing the Mac app (needs the Apple Developer Program)

With these five secrets set, the macOS job signs the app with your Developer ID, has Apple notarize the `.dmg`, and
staples the result to it (`Setup/release_scripts/sign_macos.sh`), so it opens like any other app: no "Apple could not verify"
warning. Without them it builds unsigned, as before. Set them at the same place as `APP_KEY`, all as **Secrets**.

| Name | What it is | How to get it |
|---|---|---|
| `MACOS_CERT_P12_BASE64` | Your "Developer ID Application" certificate with its private key | Xcode > Settings > Accounts > your team > Manage Certificates > **+** > Developer ID Application (only the account holder can). Then Keychain Access > My Certificates > *Developer ID Application: …* > right-click > Export > `.p12`, with a password. In Terminal: `base64 -i Certificates.p12 \| pbcopy`, and paste. |
| `MACOS_CERT_PASSWORD` | The password you gave the `.p12` | |
| `NOTARY_KEY_P8_BASE64` | An App Store Connect API key, which notarizes | appstoreconnect.apple.com > Users and Access > Integrations > App Store Connect API > Team Keys > **+**, access *Developer*. Download the `.p8` (Apple lets you download it only once), then `base64 -i AuthKey_XXXXXXXXXX.p8 \| pbcopy`, and paste. |
| `NOTARY_KEY_ID` | That key's Key ID | In the keys table, e.g. `XXXXXXXXXX` |
| `NOTARY_ISSUER_ID` | Your team's Issuer ID | Above the keys table (a long id with dashes) |

Keep the `.p12` and `.p8` somewhere safe (a password manager) and delete the copies in Downloads: anyone with them can
sign apps as you. The certificate lasts 5 years; when it is renewed, update the first two secrets.

Then try it with **Actions > Release > Run workflow**: the **Sign the .dmg and have Apple notarize it** step waits for
Apple (usually a few minutes), and the check step fails unless macOS rates both the app and the `.dmg` "Notarized
Developer ID". Download the `.dmg` from the run page and open it: no warning.

## The App Store (iPhone and iPad)

The **Release iOS** workflow (`.github/workflows/release-ios.yml`, with `Frontend/app/ios/fastlane`) builds the app,
signs it, uploads it, waits for Apple to process it (it is then on TestFlight), sends the listing text
(`Frontend/app/ios/fastlane/metadata`) and screenshots (`Frontend/app/ios/fastlane/screenshots`), and, when asked, submits it
for review. Once Apple approves it, it goes live by itself.

### Once, after Apple confirms the enrollment (about 30 minutes, in a browser)

Apple has no way to do these from a script.

1. **API key.** appstoreconnect.apple.com > Users and Access > Integrations > App Store Connect API > Team Keys >
   **+**. Name it "GitHub releases" and give it the **Admin** role: the workflow uses it to upload and submit, and Xcode
   uses it to make the signing certificates itself. Download the `.p8` (only possible once) and note its Key ID and
   the Issuer ID above the table. The same key can notarize the Mac app: put the same three values in the
   `NOTARY_KEY_*` secrets.
2. **Register the app's ID.** developer.apple.com/account > Certificates, Identifiers & Profiles > Identifiers > **+**
   > App IDs > App. Description "Accompanist", Bundle ID **Explicit** `app.accompanist`, no capabilities. Register.
3. **Create the app.** App Store Connect > Apps > **+** > New App: platform iOS, name **Accompanist** (if taken,
   something like "Accompanist: Sheet Music"; update `metadata/en-US/name.txt` to match), primary language English
   (U.S.), bundle ID `app.accompanist`, SKU `accompanist-ios`, full access.
4. **On the app's page in App Store Connect:**
   - **App Privacy:** Get Started, and answer as in `Documentation/app_store/submission-checklist.md`, section 2. Publish.
   - **Pricing and Availability:** Free. Countries: all, or fewer (see `legal-and-shipping.md`, Step 7).
   - **App Information > Age Rating:** answer the questionnaire; for this release every content question is "None"
     or "No", which gives 4+.
   - **Business > Agreements:** accept anything pending (the free-apps agreement comes with the membership).
   - If you offer the app in the EU: the Digital Services Act trader status (App Information).
5. **A demo account for App Review:** create it in the app, against the live server (e.g. `appreview@accompanist.app`),
   and keep it.
6. **GitHub, Settings > Secrets and variables > Actions:**

   | Name | Kind | Value |
   |---|---|---|
   | `ASC_KEY_ID`, `ASC_ISSUER_ID` | Secrets | From step 1 |
   | `ASC_KEY_P8_BASE64` | Secret | `base64 -i AuthKey_XXXXXXXXXX.p8 \| pbcopy`, then paste |
   | `APPLE_TEAM_ID` | Variable | developer.apple.com/account > Membership details > Team ID |
   | `APP_STORE_SELLER_NAME` | Secret | The account holder's legal name (the copyright line; the same as `LEGAL_PUBLISHER` on the server) |
   | `REVIEW_FIRST_NAME`, `REVIEW_LAST_NAME`, `REVIEW_PHONE`, `REVIEW_EMAIL` | Secrets | Who App Review contacts with questions (phone with country code, e.g. `+1 555 123 4567`) |
   | `REVIEW_DEMO_USER`, `REVIEW_DEMO_PASSWORD` | Secrets | The demo account from step 5 |
   | `IOS_SUBMIT_ON_TAG` | Variable | Optional: `true` to submit every version tag for review too |

   `SERVER_URL` and `APP_KEY` are the ones the Mac and Windows apps already use.

### Each release

**Actions > Release iOS > Run workflow**, and tick **Submit for review** (or leave it unticked to only upload to
TestFlight and update the listing). It takes 30-60 minutes, most of it Apple processing the build. App Store Connect
then says *Waiting for Review*; review usually takes a day or two, and Apple emails the result. The version is the one
in `Frontend/app/pubspec.yaml` (or the tag), so raise it for each release; the build number counts up by itself.

To refresh the screenshots after the screens change: `Setup/release_scripts/app_store_screenshots.sh` (on a Mac with Xcode's iOS
platform), then commit `Frontend/app/ios/fastlane/screenshots`.

If the run fails, its log names the step. The usual first-time causes: the app record or App Privacy answers are
missing (step 3 or 4), an agreement is waiting in App Store Connect, or the name was already taken.

## Publishing an update

1. Make the changes, and check them: `cd Frontend/app && flutter analyze && flutter test`.
2. Raise `version:` in `Frontend/app/pubspec.yaml` (for example `0.1.0+1` to `0.2.0+2`). The tag decides the released version; this keeps manual runs and local builds numbered sensibly.
3. Commit, push, then tag that commit with the new version and push the tag (above).
4. Watch the **Release** run under Actions (about 30 to 45 minutes; the jobs run side by side). When it is green, the release is live.

Rules for the version number:

- It must go up. The apps only offer a version higher than their own, compared like `1.2.3`.
- `v1.2.3-beta.1` is published as a **pre-release**: it is on the releases page for testers, but the website and the apps' update check ignore it.
- A broken release is fixed by releasing a higher version. Re-running a tag's workflow replaces its files, but people who already downloaded it keep what they have.

If the change also touched the server (`Backend/`), deploy it first, so the new apps never meet an old server: `Backend/deployment/update.sh` (new code only; the server's settings stay as they are). If it touched the website (`Frontend/website/`), deploy that with `Frontend/website/deploy.sh`.

## What the workflow does (`.github/workflows/release.yml`)

1. `ci.yml` runs `flutter analyze` and `flutter test`. If either fails, nothing is built.
2. **macOS** (on a Mac runner): builds a universal app (Intel and Apple silicon, with the Rust audio engine compiled in), packs `Accompanist-macos.dmg` (`Setup/release_scripts/package_macos_dmg.sh`), and checks it: signature intact, both CPU types present, microphone permission present, the version number right, and the app still running 10 seconds after starting with its Rust engine found.
3. **Windows** (on a Windows runner): runs `integration_test/simple_test.dart` on Windows (the app starts and its Rust engine loads), builds the app, adds the Visual C++ runtime beside it, checks the engine, score viewer and audio libraries are all there, makes `Accompanist-windows-setup.exe` with Inno Setup (`Setup/release_scripts/windows_installer.iss`), then installs it silently and checks the installed app starts and stays running.
4. **Publish** (tags only): creates the release with both files and `SHA256SUMS.txt`.

Every build gets `UPDATE_FEED` (GitHub's "latest release" address), which is what turns the update check on. Builds made any other way, including the App Store build, never check: Apple delivers App Store updates and does not allow pointing people elsewhere.

## What these builds are, and are not

- **Signing.** The Mac app is signed and notarized once the secrets above are set; until then macOS shows a warning the first time. The Windows installer is not signed, so SmartScreen says it "protected your PC"; removing that needs a code-signing certificate (or Azure Trusted Signing) and a signing step before the installer is made, and SmartScreen also relaxes as a signed app gets downloaded more. The release notes and the website say how to get past whichever warnings are left.
- **Updates are offered, not installed.** The app says a new version is out and downloads it; the person installs it. Installing silently in the background (Sparkle on the Mac, for example) needs the apps to be signed first.
- **Windows needs WebView2** to show scores. Windows 11 has it, and Windows 10 gets it with Microsoft Edge; without it the score view says to install it.
- **Needs a server.** Hum mode, the library and the quiz talk to the backend (`SERVER_URL`). The website's demo reads the same library through the server's public score routes.
- **Bundle ID is `app.accompanist`** on the Mac, and the Windows installer's `AppId` is fixed in `Setup/release_scripts/windows_installer.iss`. Never change either: the system would treat the new app as a different one, so updates would install beside the old app and leave its data behind.

## Why Flutter is pinned

`flutter pub get` and `flutter build` on a different Flutter version re-resolve some packages and can raise the macOS minimum version by themselves. That happened here (10.15 to 12.0). Both workflows use 3.47.2 so the build matches what was tested. To upgrade, change the version in both workflow files together, then build locally and commit whatever Flutter changes.
