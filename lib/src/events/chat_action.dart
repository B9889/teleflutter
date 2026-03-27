import '../tl/tl_object.dart';
import 'event_common.dart';

class ChatAction extends EventBuilder {
  ChatAction({super.chats, super.blacklistChats, super.filter});

  @override
  Event? build(TLObject update, {dynamic others, int? selfId}) {
    return ChatActionEvent(update);
  }
}

class ChatActionEvent extends Event {
  bool userJoined = false;
  bool userLeft = false;
  bool userKicked = false;
  bool userAdded = false;
  bool titleChanged = false;
  bool photoChanged = false;
  bool pinned = false;
  String? newTitle;
  int? userId;
  List<int>? addedBy;

  ChatActionEvent(super.originalUpdate);
}
