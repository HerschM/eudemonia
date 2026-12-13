import 'package:eudaemonia/features/models/domain/model_catalogue.dart';
import 'package:eudaemonia/features/synthesis/domain/synthesis_model_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ModelCatalogue data', () {
    // Until 2026-12-13 every file had this one address. Since the user's own second source (Round 8,
    // decision 16, answer `r8-05`: "yes I have hashilabs.org bought and hosted via cloudfare itself", the
    // bucket and the domain set up by the user on 2026-12-13) it is the first of two.
    test('the first address of every file is https and pinned to a 40-hex revision', () {
      final pinned = RegExp(r'^https://huggingface\.co/[^/]+/[^/]+/resolve/[0-9a-f]{40}/[^/]+$');
      for (final model in ModelCatalogue.all) {
        for (final file in model.files) {
          expect(pinned.hasMatch(file.urls.first), isTrue, reason: file.urls.first);
        }
      }
    });

    test('the second address of every file is the copy on models.hashilabs.org: the same file name under the '
        'first eight characters of the same revision', () {
      final source = RegExp(r'^https://huggingface\.co/[^/]+/[^/]+/resolve/([0-9a-f]{40})/([^/]+)$');
      final copy = RegExp(r'^https://models\.hashilabs\.org/([a-z0-9.\-]+)/([0-9a-f]{8})/([^/]+)$');
      for (final model in ModelCatalogue.all) {
        for (final file in model.files) {
          expect(file.urls, hasLength(2), reason: file.relativePath);
          final first = source.firstMatch(file.urls[0])!;
          final second = copy.firstMatch(file.urls[1]);
          expect(second, isNotNull, reason: file.urls[1]);
          expect(second!.group(1), model.id, reason: 'the folder is the model\'s id: ${file.urls[1]}');
          expect(second.group(2), first.group(1)!.substring(0, 8), reason: 'the same revision: ${file.urls[1]}');
          expect(second.group(3), first.group(2), reason: 'the same file name: ${file.urls[1]}');
        }
      }
    });

    test('every file has at least one address, every address is https and none repeats within a file', () {
      for (final model in ModelCatalogue.all) {
        for (final file in model.files) {
          expect(file.urls, isNotEmpty, reason: file.relativePath);
          for (final url in file.urls) {
            expect(url.startsWith('https://'), isTrue, reason: '${file.relativePath}: $url');
          }
          expect(file.urls.toSet().length, file.urls.length, reason: '${file.relativePath} repeats an address');
        }
      }
    });

    test('every sha256 is 64 lower-case hex characters and every size is positive', () {
      final hex = RegExp(r'^[0-9a-f]{64}$');
      for (final model in ModelCatalogue.all) {
        for (final file in model.files) {
          expect(hex.hasMatch(file.sha256), isTrue, reason: file.relativePath);
          expect(file.sizeBytes, greaterThan(0), reason: file.relativePath);
        }
      }
    });

    test('relative paths and ids are unique across the catalogue', () {
      final paths = [for (final m in ModelCatalogue.all) ...m.files.map((f) => f.relativePath)];
      expect(paths.toSet().length, paths.length);
      final ids = ModelCatalogue.all.map((m) => m.id).toList();
      expect(ids.toSet().length, ids.length);
    });

    // User decision 2026-11-28: "let's have parakeet v2 itself as default STT for now. and let's remove the
    // option of parakeet v3 since we've not tested the european languages model writing cleanup."
    test('the speech model has four files and totals their sizes', () {
      expect(ModelCatalogue.parakeetV2.files, hasLength(4));
      expect(ModelCatalogue.parakeetV2.totalBytes, 652282309 + 7257753 + 1739080 + 9384);
      expect(ModelCatalogue.parakeetV2.kind, ModelKind.speech);
      expect(ModelCatalogue.parakeetV2.profile, isNull);
    });

    // User decision 2026-11-28 (see above): v3 was removed, v2 is the only speech model.
    test('exactly one speech model is offered: Parakeet v2, English only, with its quality line', () {
      expect(ModelCatalogue.speechModels, [ModelCatalogue.parakeetV2]);
      expect(ModelCatalogue.all.where((m) => m.kind == ModelKind.speech), [ModelCatalogue.parakeetV2]);
      expect(ModelCatalogue.byId('parakeet-tdt-0.6b-v3-int8'), isNull);
      expect(ModelCatalogue.parakeetV2.id, 'parakeet-tdt-0.6b-v2-int8');
      expect(ModelCatalogue.parakeetV2.displayName, contains('English'));
      expect(ModelCatalogue.parakeetV2.qualityLine, 'English only. The most accurate for English.');
      for (final model in ModelCatalogue.speechModels) {
        expect(model.kind, ModelKind.speech);
        expect(model.profile, isNull);
        expect(model.files.map((f) => f.relativePath.split('/').last),
            ['encoder.int8.onnx', 'decoder.int8.onnx', 'joiner.int8.onnx', 'tokens.txt']);
        expect(ModelCatalogue.byId(model.id), model);
      }
    });

    test('the speech model keeps its files in its own directory', () {
      expect(ModelCatalogue.parakeetV2.directory, 'parakeet-v2');
      for (final model in ModelCatalogue.speechModels) {
        expect(model.files.every((f) => f.relativePath.startsWith('${model.directory}/')), isTrue);
      }
      expect(ModelCatalogue.qwen3_4b.directory, '', reason: 'a file at the top level has no directory');
    });

    test('v2 is pinned to one commit of its repository and carries the verified hashes', () {
      const repo = 'https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8/resolve/'
          '84b478d541cdbf0c296a7ab5f1e20a6f8f998114';
      // The second address of each: the user's own copy (Round 8, answer `r8-05`, in place since 2026-12-13).
      const copy = 'https://models.hashilabs.org/parakeet-tdt-0.6b-v2-int8/84b478d5';
      expect({for (final f in ModelCatalogue.parakeetV2.files) f.relativePath: f.urls}, {
        'parakeet-v2/encoder.int8.onnx': ['$repo/encoder.int8.onnx', '$copy/encoder.int8.onnx'],
        'parakeet-v2/decoder.int8.onnx': ['$repo/decoder.int8.onnx', '$copy/decoder.int8.onnx'],
        'parakeet-v2/joiner.int8.onnx': ['$repo/joiner.int8.onnx', '$copy/joiner.int8.onnx'],
        'parakeet-v2/tokens.txt': ['$repo/tokens.txt', '$copy/tokens.txt'],
      });
      expect({for (final f in ModelCatalogue.parakeetV2.files) f.relativePath: f.sha256}, {
        'parakeet-v2/encoder.int8.onnx': '92a10bd9c23936ea0566c29f963bc57c2a5df4261b6a8921c39abea66557ca8b',
        'parakeet-v2/decoder.int8.onnx': '4d097bae3bac5c96018d5293ba39f1b657296102b142affda40378f38b020f41',
        'parakeet-v2/joiner.int8.onnx': '77a29f3e5ac7d37074e0af465391b80f314015d5b97f0f90c6c7767f1d56f428',
        'parakeet-v2/tokens.txt': 'ec182b70dd42113aff6c5372c75cac58c952443eb22322f57bbd7f53977d497d',
      });
      expect(ModelCatalogue.parakeetV2.totalBytes, 652282309 + 7257753 + 1739080 + 9384);
    });

    test('the writing models have their copies as second addresses', () {
      expect(ModelCatalogue.qwen3_4b.files.single.urls.last,
          'https://models.hashilabs.org/qwen3-4b/22c9fc8a/Qwen3-4B-Q4_K_M.gguf');
      expect(ModelCatalogue.qwen3_1_7b.files.single.urls.last,
          'https://models.hashilabs.org/qwen3-1.7b/d7f544ee/Qwen3-1.7B-Q4_K_M.gguf');
    });

    test('language models carry the profile that loads their file', () {
      for (final model in ModelCatalogue.languageModels) {
        expect(model.kind, ModelKind.language);
        expect(model.files, hasLength(1));
        expect(model.profile!.modelFileName, model.files.single.relativePath);
      }
      expect(ModelCatalogue.qwen3_4b.profile, SynthesisModelProfile.qwen3_4b);
      expect(ModelCatalogue.qwen3_1_7b.profile, SynthesisModelProfile.qwen3_1_7b);
    });

    // User decision 2026-12-09 (second review of 40 sessions: "you can proceed with finishing whatever
    // is pending"), after 2026-12-07 `b-shape` and `c-small`: both Qwen3 models write the checklist
    // note; only the 4B gives each subject its own note, the 1.7B groups by folder and time.
    test('the shipped writing models are bound to the checklist form; only the 4B files by subject', () {
      final big = ModelCatalogue.qwen3_4b.profile!;
      final small = ModelCatalogue.qwen3_1_7b.profile!;
      expect(big.noteStyle, NoteStyle.checklist);
      expect(big.subjectNotes, isTrue);
      expect(small.noteStyle, NoteStyle.checklist);
      expect(small.subjectNotes, isFalse);
      expect(big.writeWordLimit, 500);
      expect(small.writeWordLimit, 400);
    });

    test('byId finds a model or returns null', () {
      expect(ModelCatalogue.byId('qwen3-4b'), ModelCatalogue.qwen3_4b);
      expect(ModelCatalogue.byId('nope'), isNull);
      expect(ModelCatalogue.byId(null), isNull);
    });
  });

  group('ModelCatalogue rules', () {
    test('both language models are offered to everyone, the 4B first', () {
      expect(ModelCatalogue.languageModels, [ModelCatalogue.qwen3_4b, ModelCatalogue.qwen3_1_7b]);
    });

    // User decisions 2026-12-07 `c-small` ("keeps today's grouping and its description says so") and
    // 2026-12-09: the description gained its last sentence; the two before it are unchanged.
    test('the 1.7B carries a quality note, which says it groups by folder and time, and keeps its memory requirement', () {
      final small = ModelCatalogue.qwen3_1_7b;
      expect(small.qualityLine, startsWith(
          'Smaller and faster, for phones with 6 GB of memory. Notes are less tidy and can miss a detail now and then.'));
      expect(
          small.qualityLine,
          'Smaller and faster, for phones with 6 GB of memory. Notes are less tidy and can miss a detail now and then. '
          'It groups thoughts by folder and time, while the larger model also gives each subject its own note.');
      expect(small.memoryLine, 'Uses about 1.8 GB of memory while writing (estimate)');
      expect(small.minDeviceRamMb, 5200);
      expect(small.requiredNominalGb, 6);
    });

    test('a model fits when the phone has at least its requirement', () {
      expect(ModelCatalogue.fitsDevice(ModelCatalogue.qwen3_4b, 7600), isTrue);
      expect(ModelCatalogue.fitsDevice(ModelCatalogue.qwen3_4b, 7000), isTrue);
      expect(ModelCatalogue.fitsDevice(ModelCatalogue.qwen3_4b, 6999), isFalse);
      expect(ModelCatalogue.fitsDevice(ModelCatalogue.qwen3_1_7b, 5600), isTrue);
    });

    test('unknown memory fits only a model with no requirement', () {
      expect(ModelCatalogue.fitsDevice(ModelCatalogue.qwen3_4b, null), isFalse);
      expect(ModelCatalogue.fitsDevice(ModelCatalogue.parakeetV2, null), isTrue);
    });

    // Round 8, decision 18: "(Recommended)" next to Qwen3 4B for phones with 8 GB of memory or more.
    test('the 4B is the recommended writing model on a phone that fits it, and nothing else is recommended', () {
      expect(ModelCatalogue.recommendedLanguageModel(7000), ModelCatalogue.qwen3_4b);
      expect(ModelCatalogue.recommendedLanguageModel(7600), ModelCatalogue.qwen3_4b);
      expect(ModelCatalogue.recommendedLanguageModel(12000), ModelCatalogue.qwen3_4b);
      expect(ModelCatalogue.recommendedLanguageModel(6999), isNull);
      expect(ModelCatalogue.recommendedLanguageModel(5600), isNull, reason: 'not decided for smaller phones');
      expect(ModelCatalogue.recommendedLanguageModel(0), isNull);
      expect(ModelCatalogue.recommendedLanguageModel(null), isNull);
    });

    test('the recommendation follows the fit rule of the catalogue itself', () {
      for (final ram in [null, 0, 3600, 5200, 5600, 6999, 7000, 7600, 8192, 16000]) {
        expect(ModelCatalogue.recommendedLanguageModel(ram) != null,
            ModelCatalogue.fitsDevice(ModelCatalogue.qwen3_4b, ram),
            reason: 'ram $ram');
      }
    });

    test('nominalGb rounds the reported megabytes up to whole gigabytes', () {
      expect(ModelCatalogue.nominalGb(7600), 8);
      expect(ModelCatalogue.nominalGb(8192), 8);
      expect(ModelCatalogue.nominalGb(8193), 9);
      expect(ModelCatalogue.nominalGb(5600), 6);
      expect(ModelCatalogue.nominalGb(1), 1);
    });

    test('smallestRequirementGb is the smallest requirement, or null for no models', () {
      expect(ModelCatalogue.smallestRequirementGb([ModelCatalogue.qwen3_4b]), 8);
      expect(ModelCatalogue.smallestRequirementGb([ModelCatalogue.qwen3_4b, ModelCatalogue.qwen3_1_7b]), 6);
      expect(ModelCatalogue.smallestRequirementGb(const []), isNull);
    });
  });
}
