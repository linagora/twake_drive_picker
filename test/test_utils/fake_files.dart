import 'dart:io';
import 'dart:math';

base class FakeFiles extends IOOverrides {
  final Map<String, List<int>> contents = {};
  int reads = 0;

  @override
  File createFile(String path) => _FakeFile(this, path);
}

class _FakeFile implements File {
  _FakeFile(this._files, this.path);

  final FakeFiles _files;
  @override
  final String path;

  List<int> get _content =>
      _files.contents[path] ?? (throw const FileSystemException('missing'));

  @override
  Future<int> length() async => _content.length;

  @override
  Stream<List<int>> openRead([int? start, int? end]) async* {
    _files.reads++;
    final content = _content;
    yield content.sublist(
      min(start ?? 0, content.length),
      min(end ?? content.length, content.length),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
