import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

class PhotoPickException implements Exception {
  const PhotoPickException(this.code);

  final String code;

  @override
  String toString() => 'PhotoPickException($code)';
}

class PickedPhoto {
  const PickedPhoto({required this.bytes, required this.filename});

  final Uint8List bytes;
  final String filename;
}

abstract class PhotoPicker {
  Future<PickedPhoto?> pickFromCamera();
  Future<List<PickedPhoto>> pickFromGallery({int? limit});
  Future<List<PickedPhoto>> retrieveLostData();
}

class DevicePhotoPicker implements PhotoPicker {
  DevicePhotoPicker([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  static const double maxPhotoWidth = 2000;
  static const int photoQuality = 85;

  final ImagePicker _picker;

  @override
  Future<PickedPhoto?> pickFromCamera() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: maxPhotoWidth,
        imageQuality: photoQuality,
        requestFullMetadata: false,
      );
      if (file == null) {
        return null;
      }
      return _readFile(file);
    } on PlatformException catch (error) {
      throw PhotoPickException(error.code);
    }
  }

  @override
  Future<List<PickedPhoto>> pickFromGallery({int? limit}) async {
    if (limit != null && limit <= 0) {
      return const <PickedPhoto>[];
    }
    try {
      if (limit == 1) {
        final file = await _picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: maxPhotoWidth,
          imageQuality: photoQuality,
          requestFullMetadata: false,
        );
        if (file == null) {
          return const <PickedPhoto>[];
        }
        return <PickedPhoto>[await _readFile(file)];
      }
      final files = await _picker.pickMultiImage(
        maxWidth: maxPhotoWidth,
        imageQuality: photoQuality,
        requestFullMetadata: false,
      );
      final selected = limit == null ? files : files.take(limit);
      final result = <PickedPhoto>[];
      for (final file in selected) {
        result.add(await _readFile(file));
      }
      return result;
    } on PlatformException catch (error) {
      throw PhotoPickException(error.code);
    }
  }

  @override
  Future<List<PickedPhoto>> retrieveLostData() async {
    try {
      final response = await _picker.retrieveLostData();
      if (response.isEmpty) {
        return const <PickedPhoto>[];
      }
      final files = response.files;
      if (files != null && files.isNotEmpty) {
        final result = <PickedPhoto>[];
        for (final file in files) {
          result.add(await _readFile(file));
        }
        return result;
      }
      final single = response.file;
      if (single != null) {
        return <PickedPhoto>[await _readFile(single)];
      }
      return const <PickedPhoto>[];
    } on Object {
      return const <PickedPhoto>[];
    }
  }

  Future<PickedPhoto> _readFile(XFile file) async {
    final bytes = await file.readAsBytes();
    final name = file.name.isEmpty ? 'photo.jpg' : file.name;
    return PickedPhoto(bytes: bytes, filename: name);
  }
}
