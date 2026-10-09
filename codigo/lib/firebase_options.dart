import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    return web; 
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: "AIzaSyA7xszG7x6AAk7ZwX4cC5EGROBfGTe49tM",
    authDomain: "mingle-16493.firebaseapp.com",
    projectId: "mingle-16493",
    storageBucket: "mingle-16493.firebasestorage.app",
    messagingSenderId: "403253900488",
    appId: "1:403253900488:web:47831ba93eb8185e3161fd",
    measurementId: "G-WLQ30NRFVD"
  );
}
