import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entity/messaging/conversation_list_entry.dart';
import '../../../domain/entity/messaging/message_attachment_entity.dart';
import '../../../domain/entity/messaging/message_entity.dart';
import '../../messaging/forwardable_message.dart';
import '../media/media_provider.dart';
import 'message_provider.dart';
import 'support_provider.dart';
import 'thread_marks_provider.dart';

/// Outlives the screens: the reader goes on while the messages leave.
final messageForwarderProvider = Provider<MessageForwarder>((ref) {
  final forwarder = MessageForwarder(ref);
  ref.onDispose(forwarder.dispose);
  return forwarder;
});

/// Messages that did not leave. `shown` when their bubbles say so in the
/// conversation, false when it could not even be opened.
typedef ForwardFailure = ({ForwardRequest request, bool shown});

final forwardFailureProvider = StreamProvider<ForwardFailure>(
  (ref) => ref.watch(messageForwarderProvider).failures,
);

class ForwardRequest {
  const ForwardRequest({
    required this.owner,
    required this.source,
    required this.destination,
    required this.name,
    required this.messages,
    this.comment = '',
    this.fromDevice = false,
    this.opened = false,
  });

  final String owner;

  /// Conversation ids.
  final String source;
  final String destination;

  /// Display name of the recipient.
  final String name;
  final List<MessageEntity> messages;
  final String comment;

  /// The files are already on the device and no 01 Chat thread holds the
  /// messages (WhatsApp).
  final bool fromDevice;

  /// The conversation was just created: the inbox may not know it yet.
  final bool opened;
}

/// Hands messages of one conversation to the outbox of another.
class MessageForwarder {
  MessageForwarder(this._ref);

  final Ref _ref;
  final _failures = StreamController<ForwardFailure>.broadcast();
  Stream<ForwardFailure> get failures => _failures.stream;

  void dispose() => unawaited(_failures.close());

  static bool canSendTo(
    ConversationListEntry entry, {
    required String? owner,
    required String source,
  }) =>
      entry.conversationId.isNotEmpty &&
      entry.conversationId != source &&
      (owner == null || entry.peerId != owner) &&
      (entry.ticketId != null
          ? owner != null && entry.assigneeId == owner
          : !entry.isSupport);

  /// Throws when the messages cannot go there; otherwise returns at once.
  void forward(ForwardRequest request) {
    checkDestination(request);
    for (final message in request.messages) {
      checkSource(request, message);
    }
    unawaited(_run(request));
  }

  Future<void> _run(ForwardRequest request) async {
    final target = threadProvider(request.destination);
    final lease = _ref.listen(target, (_, _) {});
    // Private files are renewed through their own conversation, which the
    // reader has probably left by then.
    final origin = request.fromDevice
        ? null
        : _ref.listen(threadProvider(request.source), (_, _) {});
    var remaining = request.messages.length;
    void release() {
      if (--remaining == 0) origin?.close();
    }

    var told = false;
    void report({required bool shown}) {
      // Once, however many messages it is.
      if (told || _failures.isClosed) return;
      told = true;
      _failures.add((request: request, shown: shown));
    }

    try {
      await _ref.read(target.future);
      final thread = _ref.read(target.notifier);
      for (final message in request.messages) {
        final files = message.forwardAttachments;
        if (!isCurrent(request) ||
            !thread.enqueueForward(
              message,
              files: files,
              source: _ForwardSource(
                this,
                request,
                message,
                files,
                onFailed: () => report(shown: true),
                onClosed: release,
              ),
            )) {
          throw StateError('The destination conversation cannot be opened.');
        }
      }
      // A comment is its own message: the original content stays as it was.
      thread.enqueueText(request.comment);
    } catch (_) {
      origin?.close();
      if (_ref.mounted && isCurrent(request)) report(shown: false);
    } finally {
      lease.close();
    }
  }

  bool isCurrent(ForwardRequest request) =>
      _ref.mounted && _ref.read(currentUserIdProvider) == request.owner;

  void checkDestination(ForwardRequest request) {
    final entry = _ref
        .read(supportQueueProvider)
        .value
        ?.where((row) => row.conversationId == request.destination)
        .firstOrNull;
    if (entry == null && request.opened) return;
    if (entry == null ||
        !canSendTo(entry, owner: request.owner, source: request.source)) {
      throw StateError('The destination is no longer available');
    }
  }

  void checkSource(ForwardRequest request, MessageEntity selected) {
    if (request.fromDevice) return;
    final thread = _ref.read(threadProvider(request.source)).value;
    final latest = thread is ThreadMessages
        ? thread.messages
              .where((message) => message.id == selected.id)
              .firstOrNull
        : null;
    // A source edit may redact a private detail while an upload is in
    // progress. A matching ID alone is insufficient in that case.
    if (latest == null ||
        selected.conversationId != request.source ||
        latest.conversationId != request.source ||
        !latest.canForward ||
        !selected.canForward ||
        latest.type != selected.type ||
        latest.content != selected.content) {
      throw StateError('A selected message is no longer available.');
    }
    final current = latest.forwardAttachments;
    final previous = selected.forwardAttachments;
    if (current.length != previous.length ||
        previous.indexed.any((item) {
          final (index, file) = item;
          final now = current[index];
          return file.mediaId != null && file.mediaId!.isNotEmpty
              ? file.mediaId != now.mediaId
              : file.url != now.url;
        })) {
      throw StateError('The selected attachments have changed.');
    }
  }

  /// Message media is scoped to the uploader: the file is downloaded through
  /// the source conversation, to be sent as a private media of its own.
  Future<String> download(
    ForwardRequest request,
    MessageAttachmentEntity file,
  ) async {
    final mediaId = file.mediaId;
    final source = request.fromDevice
        ? null
        : _ref.read(threadProvider(request.source).notifier);
    final local = await _ref
        .read(documentFileServiceProvider)
        .obtain(
          source: file.url,
          fileName: forwardFileName(file),
          mediaId: mediaId,
          expectedSize: file.size,
          playbackScope: source?.playbackScope,
          renewUrl: mediaId == null || source == null
              ? null
              : () => source.refreshAttachmentUrl(mediaId),
        );
    return local.path;
  }

  Future<void> mark(ForwardRequest request, String messageId) async {
    if (!isCurrent(request)) return;
    await _ref
        .read(threadMarksProvider(request.destination).notifier)
        .markForwarded(messageId);
  }
}

class _ForwardSource implements OutgoingSource {
  _ForwardSource(
    this._forwarder,
    this._request,
    this._message,
    this._files, {
    required this.onFailed,
    required this.onClosed,
  });

  final MessageForwarder _forwarder;
  final ForwardRequest _request;
  final MessageEntity _message;
  final List<MessageAttachmentEntity> _files;
  final void Function() onFailed;
  final void Function() onClosed;
  bool _closed = false;

  @override
  void check() {
    if (!_forwarder.isCurrent(_request)) throw StateError('Signed out');
    _forwarder
      ..checkSource(_request, _message)
      ..checkDestination(_request);
  }

  @override
  Future<String> file(int index) =>
      _forwarder.download(_request, _files[index]);

  @override
  Future<void> sent(String messageId) => _forwarder.mark(_request, messageId);

  @override
  void failed() => onFailed();

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    onClosed();
  }
}
