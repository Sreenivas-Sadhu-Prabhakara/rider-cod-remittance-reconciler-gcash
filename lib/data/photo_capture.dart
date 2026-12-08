import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Takes a proof-of-delivery photo and keeps it on this phone; returns its
/// path, or `null` if the rider cancelled.
typedef TakePhoto = Future<String?> Function(String tracking);

/// The real camera. The picked file lands in a cache folder the system may
/// clear, so it is copied into the app's own documents folder.
Future<String?> takePhotoWithCamera(String tracking) async {
  final shot = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: 1280,
    imageQuality: 70,
  );
  if (shot == null) return null;
  final dir = Directory(
    '${(await getApplicationDocumentsDirectory()).path}/pod',
  );
  await dir.create(recursive: true);
  final safe = tracking.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_');
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final dest = '${dir.path}/$safe-$stamp.jpg';
  await File(shot.path).copy(dest);
  return dest;
}
