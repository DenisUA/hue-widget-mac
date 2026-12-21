# Mac App Store release checklist

Current release candidate: 1.0.0 (build 13), not yet signed or tested. This checklist is not a declaration of readiness. Do not submit or tag a public release until the open gates have been verified.

## Prepared in this repository
- [x] English [listing](LISTING.md), provisional metadata and keywords.
- [x] [Privacy policy](../../PRIVACY.md) and [support guide](../../SUPPORT.md).
- [x] [Review notes and hardware video script](REVIEW.md).
- [x] [Screenshot plan](SCREENSHOTS.md).
- [x] MIT source license and developer install guide.
- [x] Privacy manifest with local UserDefaults usage declared as CA92.1; linked to both app and widget resources. Confirm on a real build.
- [x] Privacy/support links in Settings; confirm on a real build.

## Owner decisions / account setup
- [x] Original app icon chosen (graphite tile, three warm gradient bars).
- [ ] Approve name and obtain any necessary permissions for use of Hue branding/API. Confirm title availability in App Store Connect. MIT covers the source, not third-party trademarks.
- [x] Owner confirmed existing paid FTL organization account.
- [ ] Select FTL in Xcode and verify roles, membership and current agreements. The free Personal Team cannot publish.
- [x] Public support email selected: hobbies.glides-2z@icloud.com.
- [ ] Confirm seller name, copyright holder and any legally required support address/phone; verify support contact information and privacy policy link without GitHub sign-in.
- [ ] Choose free or paid and distribution territories. If paid, complete applicable commercial agreements, banking and tax forms. Confirm EU DSA trader status; if applicable provide verified contact details. Do not commit these details without explicit permission.
- [ ] Create the macOS app record with bundle ID me.fasterthanlight.huewidget, SKU hue-widget-mac and English (U.S.). Register the extension ID and shared Keychain access group under the paid team. The production ID is now used by default in Xcode; the local install script keeps a separate development ID. Confirm actual registration of both app and extension in the FTL team before upload.
- [ ] Complete age-rating questionnaire, content rights questions, app privacy declaration and export-compliance questionnaire.

## Engineering gates (maintainer)
- [x] Prepared 1024 px icon master from approved artwork and macOS asset catalog; added category LSApplicationCategoryType (public.app-category.utilities). Verify compiled icon on Mac.
- [x] Candidate version 1.0.0 / 13 set in both app and widget.
- [ ] Verify store distribution separately from Xcode development builds.
- [ ] Audit privacy manifest and required-reason APIs across all embedded targets; validate app/archive and privacy report. Current app/extension use standard local preferences for version and recent command state, no collection or tracking. Proposed App Privacy answer: **Data Not Collected**, subject to final binary audit and Apple's definition. Support communications initiated outside the app are separate.
- [ ] Review TLS implementation: HTTPS through URLSession, SHA-256 fingerprint using CryptoKit, system Keychain. Disclose encryption in the export questionnaire; only set ITSAppUsesNonExemptEncryption after confirming exemption and territory-specific documentation requirements.
- [ ] Check App Store SDK/Xcode submission requirements at upload time. Build Release archive with current approved SDK. Verify sandbox, outgoing network, local-network usage text, Bonjour service, shared Keychain access entitlement, framework signing, and embedded WidgetKit extension. Verify universal architectures and macOS 14 compatibility before claiming them.
- [x] MIT license added to app resources; verify bundled license in signed archive.
- [ ] Developer refresh/install shell scripts are development-only. They must not be packaged, invoked at runtime, or required after a store update. Use only Apple's installation and update pipeline.
- [ ] Evaluate IPv6-only review compatibility (current bridge discovery and validation use private IPv4; cannot claim IPv6-only support). Seek clarification or implement compatibility if required.
- [ ] Review initial pairing security (trust-on-first-use); confirm trusted-network guidance, strict certificate mismatch and redirect handling. Do not weaken TLS or expose bridge publicly.
- [ ] Consider an explicit offline interactive demo mode for review if Apple cannot test with real hardware. Gallery snapshots alone are insufficient for interactive testing.
- [ ] Run unit tests, render checks and CI for all required targets. Test signed builds on a real Mac with hardware.

## Acceptance tests on physical Macs
- [ ] Fresh install without Xcode or a pre-existing widget, launch and allow/deny/re-enable local-network permission.
- [ ] Pair real bridge; verify discovery, manual IP, correct names/icons, mixed white/color gradient lights, unavailable bridge behavior.
- [ ] Power toggles both ways; +/- one tick at a time, zero turns off; direct tick buttons; rapid taps and external Hue changes; no stale brightness rollback.
- [ ] Medium and large gallery thumbnails, independent selected rooms across multiple widgets, icon changes propagate, sleep/wake, and launch at login opt-in/out.
- [ ] Menu bar panel continuous dimming, position under menu bar icon, keyboard accessibility, multiple screens, foreground/background behavior.
- [ ] Offline cached state, reconnect, wrong certificate rejection, bridge IP update and Forget. Test routed VPN separately if advertising away-from-home use.
- [ ] Upgrade using signed distribution flow, without refresh script; verify only supported widget sizes, extension version and preserved pairing.
- [ ] Install and pair on another household Mac with no Xcode. Prefer TestFlight on the spouse's Mac before public release.

## Store submission
- [ ] Capture real product screenshots according to the screenshot plan and record physical review video.
- [ ] Upload screenshots, metadata, URLs and review notes; supply private review contact and hardware video attachment.
- [ ] In Xcode, select paid Team, use Product > Archive with the HueWidget scheme, then Organizer > Distribute App > App Store Connect. Validate and upload. Choose the processed build.
- [ ] Complete export compliance, privacy and age rating details. Submit via Add for Review > Submit for Review.
- [ ] After approval, manually release. Verify the public listing and install on another Mac. Tag the matching Git commit and publish GitHub release notes.

## Official references
- https://developer.apple.com/programs/
- https://developer.apple.com/app-store/review/guidelines/
- https://developer.apple.com/help/app-review/before-submitting-for-review/complete-review/
- https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/
- https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
- https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/
- https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype
- https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/
- https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/
- https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/
