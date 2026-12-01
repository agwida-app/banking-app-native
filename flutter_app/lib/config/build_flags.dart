/// Set only for the Google Play build (`--dart-define=PLAY_STORE=true`, see
/// .github/workflows/build-flutter-aab.yml).
///
/// Google Play requires digital subscriptions sold inside the app to use
/// Google Play Billing, so the Play build has no in-app checkout, prices or
/// "buy" offers: subscriptions there are activated with a code (or are
/// already active from the website). The web app and the self-distributed
/// APK keep the Ezone Pay checkout. Turning this back on is just dropping the
/// define — but only once in-app payment there complies with Play policy.
const bool kPlayStoreBuild = bool.fromEnvironment('PLAY_STORE');
