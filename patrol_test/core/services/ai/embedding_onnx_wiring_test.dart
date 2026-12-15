import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:trovara/core/repository/interfaces/embedding_repository.dart';
import 'package:trovara/core/services/ai/_providers/onnx_embedding_provider.dart';
import 'package:trovara/core/services/ai/embedding_service.dart';
import 'package:trovara/core/services/ai/on_device_model_manifest.dart';
import 'package:trovara/core/services/ai/on_device_model_service.dart';
import 'package:trovara/models/note.dart';
import 'package:trovara/models/note_embedding.dart';

import '../../test_support.dart';

class _StubEmbeddingRepo implements IEmbeddingRepository {
  final List<NoteEmbedding> _items = [];

  @override
  Future<void> initialize() async {}
  @override
  Future<void> saveEmbedding(NoteEmbedding embedding) async => _items.add(embedding);
  @override
  Future<void> saveEmbeddings(List<NoteEmbedding> embeddings) async => _items.addAll(embeddings);
  @override
  List<NoteEmbedding> getEmbeddingsByNoteId(int noteId) => _items.where((e) => e.noteId == noteId).toList();
  @override
  List<NoteEmbedding> getAllEmbeddings() => List.unmodifiable(_items);
  @override
  Future<void> deleteByNoteId(int noteId) async => _items.removeWhere((e) => e.noteId == noteId);
  @override
  Future<void> deleteAll() async => _items.clear();
  @override
  int get totalEmbeddings => _items.length;
  @override
  void dispose() {}
}

class _FakeOnnxProvider extends OnnxEmbeddingProvider {
  bool? lastIsQuery;
  bool disposed = false;

  _FakeOnnxProvider()
    : super(
        encoderPath: '/tmp/encoder.onnx',
        tokenizerPath: '/tmp/tokenizer.spm',
        embeddingDim: OnDeviceModelManifest.embeddingDim,
      );

  @override
  Future<List<double>?> embed(String text, {required bool isQuery}) async {
    lastIsQuery = isQuery;
    return [1.0, 0.0, 0.0];
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  group('EmbeddingService ONNX wiring', () {
    patrolTest('isAvailable tracks ONNX provider readiness and routes query vs passage', ($) async {
      final repo = _StubEmbeddingRepo();
      final fakeOnnx = _FakeOnnxProvider();
      final service = EmbeddingService(
        embeddingRepository: repo,
        provider: EmbeddingProvider.onnx,
        apiKey: '',
        modelName: EmbeddingService.defaultOnnxEmbeddingModel,
        onnxProvider: fakeOnnx,
      );

      expect(service.isAvailable, isFalse);
      await service.initialize();
      expect(service.isAvailable, isTrue);

      final queryVec = await service.embedQuery('morning routine');
      expect(queryVec, [1.0, 0.0, 0.0]);
      expect(fakeOnnx.lastIsQuery, isTrue);

      final note = Note(title: 'Morning', contentJson: '[{"insert":"Walk outside\\n"}]')..id = 42;
      await service.embedNote(note);
      expect(fakeOnnx.lastIsQuery, isFalse);
      expect(repo.getEmbeddingsByNoteId(42), isNotEmpty);

      await service.deactivateOnnx();
      expect(fakeOnnx.disposed, isTrue);
      expect(service.isAvailable, isFalse);
    });

    patrolTest('OnDeviceModelService.tryLoadLocal and deleteModel manage disk state', ($) async {
      await $.tester.runAsync(() async {
        final tempDir = await Directory.systemTemp.createTemp('trovara_onnx_test_');
        final modelService = OnDeviceModelService(docsDirResolver: () async => tempDir);
        try {
          expect(await modelService.tryLoadLocal(), isFalse);
          expect(modelService.isReady, isFalse);

          final versionDir = Directory(p.join(tempDir.path, 'embedding_models', OnDeviceModelManifest.version));
          await versionDir.create(recursive: true);
          await File(p.join(versionDir.path, 'encoder.onnx')).writeAsBytes([1, 2, 3]);
          await File(p.join(versionDir.path, 'tokenizer.spm')).writeAsBytes([4, 5, 6]);

          expect(await modelService.tryLoadLocal(), isTrue);
          expect(modelService.isReady, isTrue);

          await modelService.deleteModel();
          expect(modelService.isReady, isFalse);
          expect(await versionDir.exists(), isFalse);
        } finally {
          modelService.dispose();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      });
    });
  });
}
