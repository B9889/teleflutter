import '../tl/tl_object.dart';

typedef EventFilter = bool Function(Event event);
typedef AsyncEventFilter = Future<bool> Function(Event event);

abstract class EventBuilder {
  final Set<int>? chats;
  final bool blacklistChats;
  final EventFilter? filter;
  bool resolved = false;

  EventBuilder({this.chats, this.blacklistChats = false, this.filter});

  Event? build(TLObject update, {dynamic others, int? selfId});

  Future<void> resolve(dynamic client) async {
    resolved = true;
  }

  bool filterEvent(Event event) {
    if (chats != null) {
      final chatId = event.chatId;
      if (chatId != null) {
        final inChats = chats!.contains(chatId);
        if (blacklistChats ? inChats : !inChats) return false;
      }
    }
    if (filter != null && !filter!(event)) return false;
    return true;
  }
}

class Event {
  dynamic client;
  final TLObject originalUpdate;
  int? chatId;
  int? _messageId;

  Event(this.originalUpdate, {this.chatId});

  int? get messageId => _messageId;
}
