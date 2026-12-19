// File generated manually from the Firebase console config for the
// agwida-39e21 project (Android app: com.agwida.bankingapp).
// Android, iOS and web apps of the Firebase project agwida-39e21.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  // Same Firebase web app as the old web version (app.bitaqatak.ly).
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCejK9lGAsHuvg-j3uLqStqAR3QBRe2t5k',
    appId: '1:464547131895:web:56fd49ab2718d908003ef2',
    messagingSenderId: '464547131895',
    projectId: 'agwida-39e21',
    authDomain: 'agwida-39e21.firebaseapp.com',
    storageBucket: 'agwida-39e21.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCYwCdxIRV5qvSjiJab9xRLeNdRY8AT-Tw',
    appId: '1:464547131895:android:511e01873c0e59c1003ef2',
    messagingSenderId: '464547131895',
    projectId: 'agwida-39e21',
    storageBucket: 'agwida-39e21.firebasestorage.app',
  );

  // iOS app registered in Firebase (bundle ID com.agwida.bankingapp).
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCJoK4nMMnVYMMZZefM6i_NaCWapP4tWVs',
    appId: '1:464547131895:ios:024decf6ceff0f33003ef2',
    messagingSenderId: '464547131895',
    projectId: 'agwida-39e21',
    storageBucket: 'agwida-39e21.firebasestorage.app',
    iosBundleId: 'com.agwida.bankingapp',
  );
}
