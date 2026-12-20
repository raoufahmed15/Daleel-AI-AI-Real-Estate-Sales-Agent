import 'dart:async';
import 'dart:typed_data';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart';

class _ChatEntry {
  const _ChatEntry({
    required this.isUser,
    required this.text,
    this.sources = const [],
    this.handoffReason,
    this.title,
  });

  final bool isUser;
  final String text;
  final List<RagSource> sources;
  final String? handoffReason;
  final String? title;
}

class RagChatScreen extends ConsumerStatefulWidget {
  const RagChatScreen({super.key});

  @override
  ConsumerState<RagChatScreen> createState() => _RagChatScreenState();
}

class _RagChatScreenState extends ConsumerState<RagChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _recorder = AudioRecorder();
  final _audioBytes = BytesBuilder(copy: false);
  late String _sessionId;
  late List<_ChatEntry> _messages;
  StreamSubscription<Uint8List>? _audioSubscription;
  Timer? _recordingLimit;
  bool _busy = false;
  bool _recording = false;
  bool _transcribing = false;
  bool _extractingImage = false;
  bool _guestMode = false;
  bool _guestTurnUsed = false;
  bool _guestStateReady = true;

  String get _greeting {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return isArabic
        ? 'أهلًا بك! أنا مساعد دليل العقاري. اسألني عن الوحدات والأسعار والتوافر وخطط السداد، وسأجيبك من المصادر المعتمدة.'
        : 'Welcome! I am Daleel’s real-estate assistant. Ask about units, prices, availability, or payment plans. I answer using approved sources.';
  }

  @override
  void initState() {
    super.initState();
    _sessionId = _newSessionId();
    _messages = const [];
    _guestMode = ref.read(customerTokenProvider) == null &&
        ref.read(staffTokenProvider) == null;
    if (_guestMode) {
      _guestStateReady = false;
      unawaited(_restoreGuestTurn());
    }
  }

  Future<void> _restoreGuestTurn() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _guestTurnUsed = preferences.getBool('guest_chat_used') ?? false;
      _guestStateReady = true;
    });
  }

  String _newSessionId() =>
      '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(0x7fffffff).toRadixString(16)}';

  @override
  void dispose() {
    _recordingLimit?.cancel();
    unawaited(_audioSubscription?.cancel());
    unawaited(_recorder.dispose());
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      await _stopRecording();
      return;
    }
    if (_busy || _transcribing) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('voice_privacy_title')),
        content: Text(context.tr('voice_privacy_notice')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('voice_continue')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) {
          snack(context, context.tr('microphone_permission_denied'),
              error: true);
        }
        return;
      }
      _audioBytes.clear();
      final stream = await _recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
      ));
      _audioSubscription = stream.listen(
        _audioBytes.add,
        onError: (Object error, StackTrace stack) {
          if (mounted) snack(context, error.toString(), error: true);
        },
      );
      if (!mounted) {
        await _recorder.cancel();
        return;
      }
      setState(() => _recording = true);
      _recordingLimit = Timer(
        const Duration(seconds: 45),
        _stopRecording,
      );
    } catch (error) {
      if (mounted) {
        snack(context, '${context.tr('recording_failed')}: $error',
            error: true);
      }
    }
  }

  Future<void> _stopRecording() async {
    if (!_recording) return;
    _recordingLimit?.cancel();
    _recordingLimit = null;
    if (!mounted) return;
    final emptyRecordingMessage = context.tr('empty_recording');
    setState(() {
      _recording = false;
      _transcribing = true;
    });

    try {
      await _recorder.stop();
      final audioSubscription = _audioSubscription;
      _audioSubscription = null;
      await audioSubscription?.cancel();
      final pcm = _audioBytes.takeBytes();
      if (pcm.isEmpty) {
        throw StateError(emptyRecordingMessage);
      }
      final transcript = await ref
          .read(repoProvider)
          .transcribeAudio(_wavBytes(pcm, sampleRate: 16000));
      if (!mounted) return;
      _messageController.text = transcript;
      _messageController.selection = TextSelection.collapsed(
        offset: transcript.length,
      );
      snack(context, context.tr('transcription_ready'));
    } catch (error) {
      if (mounted) {
        snack(context, '${context.tr('transcription_failed')}: $error',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _transcribing = false);
    }
  }

  Future<void> _pickImageAndExtractText() async {
    if (_busy || _recording || _transcribing || _extractingImage) return;

    final imageReadFailed = context.tr('image_read_failed');
    final imageTooLarge = context.tr('image_too_large');
    final unsupportedImage = context.tr('unsupported_image');
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
        withData: false,
        withReadStream: true,
      );
      if (selection == null || !mounted) return;

      setState(() => _extractingImage = true);
      final file = selection.files.single;
      const maxImageBytes = 10 * 1024 * 1024;
      if (file.size > maxImageBytes) {
        throw StateError(imageTooLarge);
      }

      final imageBuilder = BytesBuilder(copy: false);
      var imageSize = 0;
      final imageStream = file.readStream;
      final imageBytes = file.bytes;
      if (imageStream != null) {
        await for (final chunk in imageStream) {
          imageSize += chunk.length;
          if (imageSize > maxImageBytes) {
            throw StateError(imageTooLarge);
          }
          imageBuilder.add(chunk);
        }
      } else if (imageBytes != null) {
        imageSize = imageBytes.length;
        if (imageSize > maxImageBytes) {
          throw StateError(imageTooLarge);
        }
        imageBuilder.add(imageBytes);
      } else {
        throw StateError(imageReadFailed);
      }
      final image = imageBuilder.takeBytes();
      if (image.isEmpty) throw StateError(imageReadFailed);

      final contentType = switch (file.extension?.toLowerCase()) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => throw StateError(unsupportedImage),
      };

      final text = await ref.read(repoProvider).extractImageText(
            image,
            file.name,
            contentType: contentType,
          );
      if (!mounted) return;
      final extractedText = text.trim();
      if (extractedText.isEmpty) {
        snack(context, context.tr('ocr_no_text'), error: true);
        return;
      }

      setState(() {
        _messages = [
          ..._messages,
          _ChatEntry(
            isUser: false,
            text: extractedText,
            title: context.tr('ocr_result'),
          ),
        ];
        _messageController
          ..text = extractedText
          ..selection = TextSelection.collapsed(offset: extractedText.length);
      });
      _scrollToBottom();
      snack(context, context.tr('ocr_ready'));
    } catch (error) {
      if (mounted) {
        snack(context, '${context.tr('ocr_failed')}: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _extractingImage = false);
    }
  }

  Uint8List _wavBytes(Uint8List pcm, {required int sampleRate}) {
    final bytes = ByteData(44 + pcm.length);
    void writeAscii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        bytes.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    bytes.setUint32(4, 36 + pcm.length, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little);
    bytes.setUint16(22, 1, Endian.little);
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    bytes.setUint32(40, pcm.length, Endian.little);
    bytes.buffer.asUint8List().setRange(44, 44 + pcm.length, pcm);
    return bytes.buffer.asUint8List();
  }

  void _startNewChat() {
    if (_busy || _recording || _transcribing || _extractingImage) return;
    setState(() {
      _sessionId = _newSessionId();
      _messages = [];
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  bool _isAvailableUnitsRequest(String text) {
    final query = text
        .toLowerCase()
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه');
    final hasUnit = query.contains('وحد') ||
        query.contains('عقار') ||
        query.contains('unit') ||
        query.contains('propert') ||
        query.contains('apartment');
    final asksForAvailable =
        query.contains('متاح') || query.contains('available');
    final asksForRecommendation = query.contains('افضل') ||
        query.contains('احسن') ||
        query.contains('best') ||
        query.contains('recommend');
    return hasUnit &&
        (asksForAvailable || asksForRecommendation) &&
        !RegExp(r'\b[A-Z]{1,3}-?\d{3}\b', caseSensitive: false).hasMatch(text);
  }

  String _availableUnitsReply(Map<String, dynamic> feed) {
    final rows =
        (feed['rows'] as List? ?? const []).cast<Map<String, dynamic>>();
    final saleRow = rows.firstWhere(
      (row) => row['market'] == 'sale',
      orElse: () => const {},
    );
    final cards =
        (saleRow['cards'] as List? ?? const []).cast<Map<String, dynamic>>();
    if (cards.isEmpty) return 'لا توجد وحدات للبيع متاحة حاليًا.';

    return [
      'الوحدات المتاحة للبيع حاليًا:',
      for (final item in cards.take(3))
        '- ${item['title'] ?? item['code']} (${item['code']}) — ${fmtMoney(context, item['price'] as num?)}',
    ].join('\n');
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty ||
        _busy ||
        _recording ||
        _transcribing ||
        _extractingImage ||
        (_guestMode && (!_guestStateReady || _guestTurnUsed))) {
      return;
    }

    _messageController.clear();
    setState(() {
      _busy = true;
      _messages = [..._messages, _ChatEntry(isUser: true, text: text)];
    });
    _scrollToBottom();

    try {
      late final _ChatEntry response;
      if (_isAvailableUnitsRequest(text)) {
        final feed = await ref.read(recommendationsHomeProvider.future);
        response = _ChatEntry(
          isUser: false,
          text: _availableUnitsReply(feed),
        );
      } else {
        final answer = await ref.read(repoProvider).askRag(text, _sessionId);
        response = _ChatEntry(
          isUser: false,
          text: answer.reply,
          sources: answer.sources,
          handoffReason: answer.reason,
        );
      }
      if (_guestMode) {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setBool('guest_chat_used', true);
      }
      if (!mounted) return;
      setState(() {
        _messages = [..._messages, response];
        if (_guestMode) _guestTurnUsed = true;
      });
      _scrollToBottom();
    } catch (error) {
      if (mounted) snack(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final messages = _messages.isEmpty && !_guestTurnUsed
        ? [_ChatEntry(isUser: false, text: _greeting)]
        : _messages;
    final showGuestLimitMessage =
        _guestMode && _guestTurnUsed && messages.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: PageHeader(context.tr('nav_chat'))),
            if (!_guestMode)
              IconButton(
                tooltip: context.tr('new_chat'),
                onPressed:
                    _busy || _recording || _transcribing || _extractingImage
                        ? null
                        : _startNewChat,
                icon: const Icon(Icons.add_comment_outlined),
              ),
          ],
        ),
        if (_messages.isEmpty && (!_guestMode || !_guestTurnUsed))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final suggestion in const [
                  'أفضل الوحدات المتاحة',
                  'خطط السداد والتسليم',
                  'وحدات ضمن ميزانيتي',
                  'احجز معاينة',
                ])
                  ActionChip(
                    label: Text(suggestion),
                    onPressed: _busy || (_guestMode && !_guestStateReady)
                        ? null
                        : () {
                            _messageController.text = suggestion;
                            _sendMessage();
                          },
                  ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: messages.length +
                (showGuestLimitMessage ? 1 : 0) +
                (_busy ? 1 : 0),
            itemBuilder: (context, index) {
              if (showGuestLimitMessage && index == 0) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: Text(
                      'استخدمت الرسالة المجانية. سجّل الدخول أو أنشئ حسابًا لمتابعة الشات.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              final messageIndex = index - (showGuestLimitMessage ? 1 : 0);
              if (_busy && messageIndex == messages.length) {
                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                );
              }
              return _MessageBubble(entry: messages[messageIndex]);
            },
          ),
        ),
        const SizedBox(height: 8),
        if (_guestMode && _guestTurnUsed)
          Center(
            child: FilledButton(
              onPressed: () => ref.read(navIndexProvider.notifier).state = 9,
              child: const Text('سجّل الدخول أو أنشئ حسابًا لمتابعة المحادثة'),
            ),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  enabled: !_busy &&
                      !_recording &&
                      !_transcribing &&
                      !_extractingImage &&
                      (!_guestMode || _guestStateReady),
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendMessage(),
                  decoration: InputDecoration(
                    hintText:
                        isArabic ? 'اكتب سؤالك هنا...' : 'Ask a question...',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              if (!_guestMode) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: context.tr('upload_image'),
                  onPressed:
                      _busy || _recording || _transcribing || _extractingImage
                          ? null
                          : _pickImageAndExtractText,
                  icon: _extractingImage
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.image_search_outlined),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  tooltip: _recording
                      ? context.tr('stop_recording')
                      : context.tr('record_voice'),
                  onPressed: _busy || _transcribing || _extractingImage
                      ? null
                      : _toggleRecording,
                  style: _recording
                      ? IconButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        )
                      : null,
                  icon: _transcribing
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(_recording ? Icons.stop : Icons.mic_none),
                ),
              ],
              const SizedBox(width: 4),
              IconButton.filled(
                tooltip: context.tr('send_message'),
                onPressed: _busy ||
                        _recording ||
                        _transcribing ||
                        _extractingImage ||
                        (_guestMode && (!_guestStateReady || _guestTurnUsed))
                    ? null
                    : _sendMessage,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
              ),
            ],
          ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.entry});

  final _ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Align(
      alignment: entry.isUser
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Card(
          color: entry.isUser
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entry.title != null) ...[
                  Text(
                    entry.title!,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                ],
                SelectableText(entry.text),
                if (entry.handoffReason != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${context.tr('human_handoff')}: ${context.tr(entry.handoffReason!)}',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ],
                if (entry.sources.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    context.tr('chat_citations'),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  for (final source in entry.sources)
                    Text(
                      [
                        source.title.isEmpty ? source.docId : source.title,
                        if (source.version.isNotEmpty) source.version,
                        if (source.issueDate.isNotEmpty) source.issueDate,
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
