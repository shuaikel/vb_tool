import 'dart:io';

abstract interface class FileSetOperations {
  Future<bool> fileExists(String path);
  Future<List<int>> readFile(String path);
  Future<void> writeFile(String path, List<int> bytes);
  Future<void> createDirectory(String path);
  Future<void> rename(String source, String destination);
  Future<void> deleteFile(String path);
  Future<void> deleteDirectory(String path);
}

final class LocalFileSetOperations implements FileSetOperations {
  const LocalFileSetOperations();

  @override
  Future<void> createDirectory(String path) =>
      Directory(path).create(recursive: true);

  @override
  Future<void> deleteDirectory(String path) =>
      Directory(path).delete(recursive: true);

  @override
  Future<void> deleteFile(String path) => File(path).delete();

  @override
  Future<bool> fileExists(String path) => File(path).exists();

  @override
  Future<List<int>> readFile(String path) => File(path).readAsBytes();

  @override
  Future<void> rename(String source, String destination) async {
    await File(source).rename(destination);
  }

  @override
  Future<void> writeFile(String path, List<int> bytes) =>
      File(path).writeAsBytes(bytes, flush: true);
}
