import '../tl/tl_object.dart';
import 'event_common.dart';

class MessageDeleted extends EventBuilder {
  MessageDeleted({super.chats, super.filter});

  @override
  Event? build(TLObject update, {dynamic others, int? selfId}) {
    return MessageDeletedEvent(update);
  }
}

class MessageDeletedEvent extends Event {
  List<int> deletedIds = [];
  int? channelId;

  MessageDeletedEvent(super.originalUpdate);
}
