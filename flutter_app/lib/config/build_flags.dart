/// Set for the app-store builds: Google Play and the App Store
/// (`--dart-define=PLAY_STORE=true`, see .github/workflows/build-flutter-aab.yml
/// and build-flutter-ios.yml).
///
/// Both stores require digital subscriptions sold inside the app to use their
/// own billing, so store builds have no in-app checkout, prices or
/// "buy" offers: subscriptions there are activated with a code (or are
/// already active from the website). The web app and the self-distributed
/// APK keep the Ezone Pay checkout. Turning this back on is just dropping the
/// define — but only once in-app payment there complies with Play policy.
const bool kPlayStoreBuild = bool.fromEnvironment('PLAY_STORE');
