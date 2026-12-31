import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

/// Minimal example showing the shortest way to download a model and transcribe
/// a WAV file with `tinyasr_flutter`.
///
/// Run with:
/// ```bash
/// flutter run -t lib/simple_main.dart
/// ```
void main() => runApp(const MaterialApp(home: SimpleTinyAsrPage()));

class SimpleTinyAsrPage extends StatefulWidget {
  const SimpleTinyAsrPage({super.key});

  @override
  State<SimpleTinyAsrPage> createState() => _SimpleTinyAsrPageState();
}

class _SimpleTinyAsrPageState extends State<SimpleTinyAsrPage> {
  TinyAsrEngine? _engine;
  String _output = 'Tap "Load Persian Model" to start.';
  bool _busy = false;

  @override
  void dispose() {
    _engine?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _output = 'Downloading & loading Persian model...';
    });
    try {
      final files = await TinyAsrModelDownloader().ensure(TinyAsrModels.fa);
      _engine = await TinyAsrEngine.load(
        asrPath: files.asrPath,
        vadPath: files.vadPath,
      );
      setState(() => _output = 'Model ready! Pick a WAV file to transcribe.');
    } catch (e) {
      setState(() => _output = 'Error: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _transcribe() async {
    final engine = _engine;
    if (engine == null) return;
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['wav'],
      withData: true,
    );
    final Uint8List? bytes = picked?.files.single.bytes;
    if (bytes == null) return;

    setState(() {
      _busy = true;
      _output = 'Transcribing...';
    });
    try {
      final result = await engine.transcribeWav(
        bytes,
        language: 'fa',
        normalize: true,
      );
      setState(() => _output = result.text);
    } catch (e) {
      setState(() => _output = 'Error: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('TinyASR Simple Example')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              onPressed: _busy ? null : _load,
              child: const Text('Load Persian Model'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: (_busy || _engine == null) ? null : _transcribe,
              child: const Text('Pick & Transcribe WAV'),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: SingleChildScrollView(child: SelectableText(_output)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
