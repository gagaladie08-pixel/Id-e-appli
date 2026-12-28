import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Enregistrement des exports dans un dossier visible par l'utilisateur.
///
/// Sur Android, le fichier est écrit via MediaStore dans
/// `Téléchargements/Sonotheque/` (visible dans l'application Fichiers) par un
/// petit canal natif embarqué dans `MainActivity`. Sur iOS (ou si le canal
/// n'est pas disponible), on retombe sur le dossier Documents de l'application,
/// qui est exposé dans l'app Fichiers grâce à `UIFileSharingEnabled`.
class SaveService {
  static const MethodChannel _channel = MethodChannel('sonotheque/save');

  /// Renvoie le chemin lisible (« Téléchargements/Sonotheque/… ») ou `null`
  /// si la plateforme ne sait pas écrire dans Téléchargements.
  static Future<String?> saveToDownloads(
    String fileName,
    String mimeType,
    Uint8List bytes,
  ) async {
    try {
      final location = await _channel.invokeMethod<String>('saveToDownloads', <String, dynamic>{
        'name': fileName,
        'mime': mimeType,
        'bytes': bytes,
      });
      return location;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
