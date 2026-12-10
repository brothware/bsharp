import 'package:bsharp/app/providers/messages_providers.dart';
import 'package:bsharp/data/providers/mobireg/parsers/json_fields.dart';
import 'package:bsharp/data/services/mobireg_translations.dart';
import 'package:bsharp/domain/entities/poczta.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

List<PocztaMessage> parsePocztaMessages(List<dynamic> data, String folder) {
  final view = 'poczta $folder';
  return _objectsOf(data, view).map((item) {
    final author = item['author'];
    final recipients = item['recipients'];
    return PocztaMessage(
      id: _idOf(item, view),
      title: nullableStringField(item, 'subject', view) ?? '',
      senderName: author is Map<String, dynamic>
          ? nullableStringField(author, 'name', view) ?? ''
          : '',
      sender: author is Map<String, dynamic> && author['id'] != null
          ? _receiverOf(author, view)
          : null,
      sendTime: _dateOf(item, view),
      preview: nullableStringField(item, 'content', view),
      isRead: item['read_at'] != null,
      isStarred: item['stared'] == true,
      recipients: recipients == null
          ? const []
          : _objectsOf(
              recipients as Object,
              view,
            ).map((json) => _recipientOf(json, view)).toList(),
    );
  }).toList();
}

PocztaMessageDetail parsePocztaMessageDetail(Map<String, dynamic> item) {
  const view = 'poczta read';
  final files = item['files'];
  return PocztaMessageDetail(
    content: nullableStringField(item, 'content', view),
    files: files == null
        ? null
        : _objectsOf(
            files as Object,
            view,
          ).map((json) => _attachmentOf(json, view)).toList(),
  );
}

List<PocztaReceiver> parsePocztaReceivers(List<dynamic> data) {
  const view = 'poczta receivers/search';
  return _objectsOf(
    data,
    view,
  ).map((json) => _receiverOf(json, view)).toList();
}

PocztaReceiver _receiverOf(Map<String, dynamic> json, String view) {
  return PocztaReceiver(
    id: _receiverIdOf(json['id']),
    name: nullableStringField(json, 'name', view) ?? '',
    role: _roleOf(json['role']),
  );
}

String? _roleOf(Object? role) {
  return role is String ? normalizeMobiregReceiverRole(role) : null;
}

String _receiverIdOf(Object? id) {
  const userPrefix = 'user_';
  final raw = switch (id) {
    int() => '$id',
    String() when id.isNotEmpty => id,
    _ => throw FormatException('Poczta receiver has no usable id', id),
  };
  return raw.startsWith(userPrefix) ? raw : '$userPrefix$raw';
}

PocztaAttachment _attachmentOf(Map<String, dynamic> json, String view) {
  return PocztaAttachment(
    name: nullableStringField(json, 'name', view) ?? '',
    url: nullableStringField(json, 'url', view) ?? '',
    size: int.tryParse('${json['size'] ?? ''}'),
  );
}

List<Map<String, dynamic>> _objectsOf(Object data, String view) {
  if (data is! List) {
    throw FormatException('View $view: expected a list', data.runtimeType);
  }
  return data.map((item) {
    if (item is! Map<String, dynamic>) {
      throw FormatException('View $view: expected objects', item.runtimeType);
    }
    return item;
  }).toList();
}

int _idOf(Map<String, dynamic> item, String view) {
  final id = item['id'];
  if (id is! int) {
    throw FormatException('View $view: "id" is not an int', item.keys.toList());
  }
  return id;
}

DateTime _dateOf(Map<String, dynamic> item, String view) {
  final raw = item['date'];
  final parsed = raw is String ? DateTime.tryParse(raw) : null;
  if (parsed == null) {
    throw FormatException(
      'View $view: "date" is not a date, message ${item['id']}',
      item.keys.toList(),
    );
  }
  return parsed;
}

PocztaRecipient _recipientOf(Map<String, dynamic> json, String view) {
  final readAt = nullableStringField(json, 'read_at', view);
  return PocztaRecipient(
    name: nullableStringField(json, 'name', view) ?? '',
    role: _roleOf(json['roleName']),
    readAt: readAt != null ? DateTime.tryParse(readAt) : null,
  );
}

void applyMessages(Ref ref, String folder, List<dynamic> data) {
  final messages = parsePocztaMessages(data, folder);
  switch (folder) {
    case 'inbox':
      ref.read(inboxProvider.notifier).value = messages;
    case 'sent':
      ref.read(sentProvider.notifier).value = messages;
    case 'trash':
      ref.read(trashProvider.notifier).value = messages;
  }
}
