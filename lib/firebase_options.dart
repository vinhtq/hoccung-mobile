// Firebase settings for push notifications (lib/state/push.dart), copied from the files the
// Firebase console gives (android/app/google-services.json, ios/Runner/GoogleService-Info.plist).
// These identify the app to Firebase; they are not secrets (the server key stays on the server).
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

FirebaseOptions? get firebaseOptions => switch (defaultTargetPlatform) {
  TargetPlatform.android => const FirebaseOptions(
    apiKey: 'AIzaSyBRAbjui8p-OAAVQSqWlakdlMEvgJU4-GQ',
    appId: '1:402524798931:android:5947f4415cfdb363bcf926',
    messagingSenderId: '402524798931',
    projectId: 'hoccung',
    storageBucket: 'hoccung.firebasestorage.app',
  ),
  TargetPlatform.iOS => const FirebaseOptions(
    apiKey: 'AIzaSyBPIdIkEu83QXhR-IMNH03OXzTAA57dfh8',
    appId: '1:402524798931:ios:5682bba46cc23c51bcf926',
    messagingSenderId: '402524798931',
    projectId: 'hoccung',
    storageBucket: 'hoccung.firebasestorage.app',
    iosBundleId: 'com.hoccung',
  ),
  _ => null,
};
