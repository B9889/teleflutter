import '../tl/tl_object.dart';
import 'event_common.dart';
import 'new_message.dart';

class MessageEdited extends NewMessage {
  MessageEdited({
    super.chats,
    super.blacklistChats,
    super.filter,
    super.pattern,
  });

  @override
  Event? build(TLObject update, {dynamic others, int? selfId}) {
    return MessageEditedEvent(update);
  }
}

class MessageEditedEvent extends NewMessageEvent {
  MessageEditedEvent(super.originalUpdate);
}
