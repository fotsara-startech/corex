import 'dart:async';
import 'dart:io';

/// Desktop / mobile : une resolution DNS suffit a savoir si le reseau
/// repond. C'est gratuit et cela ne touche jamais Firestore.
Future<bool> probeNetwork() async {
  try {
    final result = await InternetAddress.lookup('firestore.googleapis.com')
        .timeout(const Duration(seconds: 5));
    return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
  } on SocketException {
    return false;
  } on TimeoutException {
    return false;
  } catch (_) {
    return false;
  }
}
