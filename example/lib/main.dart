import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  runApp(const TinyAsrExampleApp());
}

/// Professional multi-platform demo for `tinyasr_flutter`.
///
/// For the shortest possible usage example, see `lib/simple_main.dart`.
class TinyAsrExampleApp extends StatelessWidget {
  const TinyAsrExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TinyASR Studio',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0F766E),
        useMaterial3: true,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF14B8A6),
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: const TinyAsrHomePage(),
    );
  }
}

class _LanguagePreset {
  const _LanguagePreset({
    required this.code,
    required this.label,
    required this.nativeLabel,
    required this.model,
  });

  final String code;
  final String label;
  final String nativeLabel;
  final TinyAsrModel model;
}

const List<_LanguagePreset> _featuredPresets = [
  _LanguagePreset(
    code: 'fa',
    label: 'Persian',
    nativeLabel: 'فارسی',
    model: TinyAsrModels.fa,
  ),
  _LanguagePreset(
    code: 'en',
    label: 'English',
    nativeLabel: 'English',
    model: TinyAsrModels.en,
  ),
  _LanguagePreset(
    code: 'de',
    label: 'German',
    nativeLabel: 'Deutsch',
    model: TinyAsrModels.frDe,
  ),
];

const Set<String> _rtlLanguages = {'fa', 'ar', 'he', 'ur', 'ku', 'ps'};

class TinyAsrHomePage extends StatefulWidget {
  const TinyAsrHomePage({super.key});

  @override
  State<TinyAsrHomePage> createState() => _TinyAsrHomePageState();
}

class _TinyAsrHomePageState extends State<TinyAsrHomePage> {
  final TinyAsrModelDownloader _downloader = TinyAsrModelDownloader();
  final AudioRecorder _recorder = AudioRecorder();

  TinyAsrModel _selectedModel = TinyAsrModels.fa;
  String _selectedLanguage = 'fa';

  TinyAsrEngine? _engine;
  String? _loadedModelId;

  TinyAsrStream? _stream;
  StreamSubscription<Uint8List>? _micSub;
  StreamSubscription<TinyAsrPartialResult>? _partialSub;

  bool _busy = false;
  bool _recording = false;
  TinyAsrDownloadProgress? _downloadProgress;
  String _status = 'Select a language and load its model to begin.';
  String? _error;

  String _committedText = '';
  String _partialText = '';
  List<TinyAsrWord> _words = const [];
  Duration? _lastElapsed;
  Duration? _lastAudioDuration;
  String? _lastSourceLabel;

  Set<String> _cachedIds = const {};
  int _cacheBytes = 0;

  bool get _isRtl => _rtlLanguages.contains(_selectedLanguage.toLowerCase());
  bool get _isModelLoaded =>
      _engine != null && _loadedModelId == _selectedModel.id;

  @override
  void initState() {
    super.initState();
    _refreshCacheInfo();
  }

  @override
  void dispose() {
    _stopRecording(discard: true);
    _engine?.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _refreshCacheInfo() async {
    try {
      final ids = await _downloader.listCachedModelIds();
      final bytes = await _downloader.cachedSizeBytes();
      if (!mounted) return;
      setState(() {
        _cachedIds = ids.toSet();
        _cacheBytes = bytes;
      });
    } catch (_) {
      // Non-fatal on environments without storage access.
    }
  }

  void _selectModel(TinyAsrModel model, {String? preferredLanguage}) {
    if (_busy || _recording) return;
    setState(() {
      _selectedModel = model;
      _selectedLanguage = preferredLanguage ?? model.defaultLanguage;
      _error = null;
      if (_loadedModelId != model.id) {
        _status =
            'Selected ${model.displayName} ($_selectedLanguage). Tap Load Model.';
      }
    });
  }

  Future<void> _loadModel() async {
    if (_busy || _recording) return;
    setState(() {
      _busy = true;
      _error = null;
      _downloadProgress = null;
      _status = 'Preparing ${_selectedModel.displayName}...';
    });
    try {
      final files = await _downloader.ensure(
        _selectedModel,
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = p;
            final mb = (p.receivedBytes / (1024 * 1024)).toStringAsFixed(1);
            final totalMb = p.totalBytes != null
                ? (p.totalBytes! / (1024 * 1024)).toStringAsFixed(1)
                : '?';
            _status = '${p.stage}: ${p.fileName} ($mb / $totalMb MB)';
          });
        },
      );

      await _engine?.dispose();
      _engine = null;
      _loadedModelId = null;

      if (mounted) {
        setState(() {
          _status = 'Loading TinyASR engine (${_selectedModel.id})...';
        });
      }

      final engine = await TinyAsrEngine.load(
        asrPath: files.asrPath,
        vadPath: files.vadPath,
        threads: kIsWeb ? 1 : 2,
      );

      if (!mounted) {
        await engine.dispose();
        return;
      }

      setState(() {
        _engine = engine;
        _loadedModelId = _selectedModel.id;
        _downloadProgress = null;
        _status =
            'Ready • ${_selectedModel.displayName} (v${engine.nativeVersion}, ${engine.backendName})';
      });
      await _refreshCacheInfo();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _status = 'Failed to load model.';
        _downloadProgress = null;
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _deleteSelectedModel() async {
    if (_busy || _recording) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_loadedModelId == _selectedModel.id) {
        await _engine?.dispose();
        _engine = null;
        _loadedModelId = null;
      }
      await _downloader.deleteModel(_selectedModel);
      await _refreshCacheInfo();
      if (!mounted) return;
      setState(() {
        _status = 'Deleted cached model ${_selectedModel.id}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearAllCache() async {
    if (_busy || _recording) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _engine?.dispose();
      _engine = null;
      _loadedModelId = null;
      await _downloader.clearCache();
      await _refreshCacheInfo();
      if (!mounted) return;
      setState(() {
        _status = 'Cleared all cached models.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _transcribeWavFile() async {
    final engine = _engine;
    if (engine == null || _busy || _recording) return;

    setState(() {
      _error = null;
    });

    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['wav'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) {
        return;
      }
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() {
          _error = 'Could not read bytes from ${file.name}.';
        });
        return;
      }

      setState(() {
        _busy = true;
        _status = 'Transcribing ${file.name} ($_selectedLanguage)...';
      });

      final pcm = TinyAsrWav.decodeAndNormalize(bytes);
      final result = await engine.transcribePcm(
        pcm.samples,
        language: _selectedLanguage,
      );

      if (!mounted) return;
      setState(() {
        _committedText = result.text;
        _partialText = '';
        _words = result.words;
        _lastElapsed = result.elapsed;
        _lastAudioDuration = pcm.duration;
        _lastSourceLabel = file.name;
        _status =
            'Transcribed ${file.name} in ${result.elapsed?.inMilliseconds ?? 0} ms';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _status = 'File transcription failed.';
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      await _stopRecording(discard: false);
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    final engine = _engine;
    if (engine == null || _busy) return;

    setState(() => _error = null);

    try {
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final perm = await Permission.microphone.request();
        if (!perm.isGranted) {
          setState(() => _error = 'Microphone permission denied.');
          return;
        }
      }

      if (!await _recorder.hasPermission()) {
        setState(() => _error = 'Microphone permission not granted.');
        return;
      }

      final stream = await engine.startStream(language: _selectedLanguage);
      final audioStream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: tinyAsrSampleRate,
          numChannels: 1,
        ),
      );

      _partialSub = stream.partials.listen((snapshot) {
        if (!mounted) return;
        setState(() {
          _committedText = snapshot.committed;
          _partialText = snapshot.partial;
          _words = snapshot.committedWords;
        });
      });

      _micSub = audioStream.listen(
        (chunk) {
          if (chunk.isNotEmpty) {
            unawaited(stream.feedPcm16(chunk));
          }
        },
        onError: (Object err) {
          if (!mounted) return;
          setState(() => _error = 'Microphone error: $err');
        },
      );

      setState(() {
        _stream = stream;
        _recording = true;
        _committedText = '';
        _partialText = '';
        _words = const [];
        _lastElapsed = null;
        _lastAudioDuration = null;
        _lastSourceLabel = 'Live microphone';
        _status = 'Listening ($_selectedLanguage)...';
      });
    } catch (e) {
      await _stopRecording(discard: true);
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _status = 'Could not start microphone streaming.';
      });
    }
  }

  Future<void> _stopRecording({required bool discard}) async {
    await _micSub?.cancel();
    _micSub = null;
    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {}

    final stream = _stream;
    _stream = null;
    if (stream != null) {
      if (discard) {
        await stream.dispose();
      } else {
        try {
          final finalResult = await stream.finish();
          if (mounted) {
            setState(() {
              _committedText = finalResult.text;
              _partialText = '';
              _words = finalResult.words;
              _lastElapsed = finalResult.elapsed;
              _status =
                  'Finished live session (${finalResult.words.length} words).';
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() => _error = e.toString());
          }
        }
      }
    }
    await _partialSub?.cancel();
    _partialSub = null;
    if (mounted) {
      setState(() => _recording = false);
    }
  }

  String get _displayText {
    if (_committedText.isEmpty) return _partialText;
    if (_partialText.isEmpty) return _committedText;
    return '$_committedText $_partialText';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String? _realtimeFactorLabel() {
    final elapsed = _lastElapsed;
    final audio = _lastAudioDuration;
    if (elapsed == null || audio == null || elapsed.inMicroseconds <= 0) {
      return null;
    }
    final speed = audio.inMicroseconds / elapsed.inMicroseconds;
    return '${speed.toStringAsFixed(1)}× realtime';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rtf = _realtimeFactorLabel();

    return Scaffold(
      appBar: AppBar(
        title: const Text('TinyASR Offline Speech Recognition'),
        actions: [
          if (_cacheBytes > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: _busy || _recording ? null : _clearAllCache,
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: Text('Cache: ${_formatBytes(_cacheBytes)}'),
              ),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 1. Language & Model Picker Card
              Card(
                elevation: 0,
                color: cs.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Language & Model Pack',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final preset in _featuredPresets)
                            ChoiceChip(
                              key: ValueKey('lang-chip-${preset.code}'),
                              label: Text(
                                '${preset.label} (${preset.nativeLabel})',
                              ),
                              selected:
                                  _selectedModel.id == preset.model.id &&
                                  _selectedLanguage == preset.code,
                              onSelected: _busy || _recording
                                  ? null
                                  : (_) => _selectModel(
                                      preset.model,
                                      preferredLanguage: preset.code,
                                    ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: const ValueKey('model-dropdown'),
                              initialValue: _selectedModel.id,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'All official packs (75 languages)',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: [
                                for (final m in TinyAsrModels.asr)
                                  DropdownMenuItem(
                                    value: m.id,
                                    child: Text(
                                      '${m.displayName} (${m.id}) — ${(m.file.bytes / (1024 * 1024)).toStringAsFixed(0)} MB${_cachedIds.contains(m.id) ? ' ✓' : ''}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: _busy || _recording
                                  ? null
                                  : (id) {
                                      if (id == null) return;
                                      final model = TinyAsrModels.byId(id);
                                      if (model != null) {
                                        _selectModel(model);
                                      }
                                    },
                            ),
                          ),
                          if (_selectedModel.languages.length > 1) ...[
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 130,
                              child: DropdownButtonFormField<String>(
                                key: const ValueKey('sub-lang-dropdown'),
                                initialValue: _selectedLanguage,
                                decoration: const InputDecoration(
                                  labelText: 'Language',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  for (final code in _selectedModel.languages)
                                    DropdownMenuItem(
                                      value: code,
                                      child: Text(code),
                                    ),
                                ],
                                onChanged: _busy || _recording
                                    ? null
                                    : (code) {
                                        if (code != null) {
                                          setState(
                                            () => _selectedLanguage = code,
                                          );
                                        }
                                      },
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton.icon(
                            key: const ValueKey('load-model-btn'),
                            onPressed: _busy || _recording ? null : _loadModel,
                            icon: Icon(
                              _isModelLoaded
                                  ? Icons.check_circle_outline
                                  : Icons.download_outlined,
                            ),
                            label: Text(
                              _isModelLoaded
                                  ? 'Model Loaded (${_selectedModel.id})'
                                  : _cachedIds.contains(_selectedModel.id)
                                  ? 'Load Cached Model'
                                  : 'Download & Load Model',
                            ),
                          ),
                          if (_cachedIds.contains(_selectedModel.id))
                            OutlinedButton.icon(
                              onPressed: _busy || _recording
                                  ? null
                                  : _deleteSelectedModel,
                              icon: const Icon(Icons.delete_outline, size: 18),
                              label: const Text('Delete Cached'),
                            ),
                        ],
                      ),
                      if (_downloadProgress != null) ...[
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value: _downloadProgress!.fraction,
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        _status,
                        key: const ValueKey('status-text'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Card(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, color: cs.onErrorContainer),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _error!,
                            style: TextStyle(color: cs.onErrorContainer),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close, color: cs.onErrorContainer),
                          onPressed: () => setState(() => _error = null),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // 2. Controls Card (Live Mic + WAV File)
              Card(
                elevation: 0,
                color: cs.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.start,
                    children: [
                      FilledButton.tonalIcon(
                        key: const ValueKey('mic-btn'),
                        onPressed: (!_isModelLoaded || _busy)
                            ? null
                            : _toggleRecording,
                        style: _recording
                            ? FilledButton.styleFrom(
                                backgroundColor: cs.error,
                                foregroundColor: cs.onError,
                              )
                            : null,
                        icon: Icon(_recording ? Icons.stop : Icons.mic),
                        label: Text(
                          _recording ? 'Stop Recording' : 'Start Live Mic',
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('pick-wav-btn'),
                        onPressed: (!_isModelLoaded || _busy || _recording)
                            ? null
                            : _transcribeWavFile,
                        icon: const Icon(Icons.audio_file_outlined),
                        label: const Text('Transcribe WAV File'),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 3. Transcript Output Card
              Card(
                elevation: 0,
                color: cs.surfaceContainerLowest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Transcript',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          if (_lastElapsed != null)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                rtf != null
                                    ? '${_lastElapsed!.inMilliseconds} ms • $rtf'
                                    : '${_lastElapsed!.inMilliseconds} ms',
                              ),
                            ),
                          IconButton(
                            tooltip: 'Copy transcript',
                            onPressed: _displayText.isEmpty
                                ? null
                                : () {
                                    Clipboard.setData(
                                      ClipboardData(text: _displayText),
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Copied transcript'),
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.copy_outlined, size: 20),
                          ),
                          IconButton(
                            tooltip: 'Clear transcript',
                            onPressed: _displayText.isEmpty
                                ? null
                                : () => setState(() {
                                    _committedText = '';
                                    _partialText = '';
                                    _words = const [];
                                    _lastElapsed = null;
                                    _lastAudioDuration = null;
                                    _lastSourceLabel = null;
                                  }),
                            icon: const Icon(Icons.clear, size: 20),
                          ),
                        ],
                      ),
                      if (_lastSourceLabel != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Source: $_lastSourceLabel • Language: $_selectedLanguage • ${_words.length} words',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                      const Divider(),
                      const SizedBox(height: 8),
                      Directionality(
                        textDirection: _isRtl
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 140),
                          alignment: _isRtl
                              ? Alignment.topRight
                              : Alignment.topLeft,
                          child: _displayText.isEmpty
                              ? Text(
                                  _isRtl
                                      ? 'متن پیاده‌سازی‌شده اینجا نمایش داده می‌شود...'
                                      : 'Transcribed text will appear here...',
                                  style: Theme.of(context).textTheme.bodyLarge
                                      ?.copyWith(color: cs.outline),
                                )
                              : SelectableText.rich(
                                  key: const ValueKey('transcript-text'),
                                  TextSpan(
                                    style: Theme.of(context).textTheme.bodyLarge
                                        ?.copyWith(height: 1.7),
                                    children: [
                                      TextSpan(text: _committedText),
                                      if (_partialText.isNotEmpty)
                                        TextSpan(
                                          text: _committedText.isEmpty
                                              ? _partialText
                                              : ' $_partialText',
                                          style: TextStyle(color: cs.outline),
                                        ),
                                    ],
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
