import '../tl/tl_object.dart';
import 'event_common.dart';

class NewMessage extends EventBuilder {
  final bool incoming;
  final bool outgoing;
  final String? pattern;

  NewMessage({
    super.chats,
    super.blacklistChats,
    super.filter,
    this.incoming = true,
    this.outgoing = false,
    this.pattern,
  });

  @override
  Event? build(TLObject update, {dynamic others, int? selfId}) {
    // Check if update is a new message update
    // Parse the message and create NewMessageEvent
    return NewMessageEvent(update);
  }

  @override
  bool filterEvent(Event event) {
    if (!super.filterEvent(event)) return false;
    if (event is NewMessageEvent && pattern != null) {
      final regex = RegExp(pattern!);
      if (event.text != null && !regex.hasMatch(event.text!)) return false;
    }
    return true;
  }
}

class NewMessageEvent extends Event {
  String? text;
  int? senderId;
  bool isPrivate;
  bool isGroup;
  bool isChannel;

  NewMessageEvent(
    super.originalUpdate, {
    this.text,
    this.senderId,
    this.isPrivate = false,
    this.isGroup = false,
    this.isChannel = false,
  });

  Future<void> reply(String text) async {
    // Send reply using client
  }

  Future<void> respond(String text) async {
    // Send response using client
  }
}
