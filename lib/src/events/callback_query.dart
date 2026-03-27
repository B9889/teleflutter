import '../tl/tl_object.dart';
import 'event_common.dart';

class CallbackQuery extends EventBuilder {
  final List<int>? data;
  final String? pattern;

  CallbackQuery({super.chats, super.filter, this.data, this.pattern});

  @override
  Event? build(TLObject update, {dynamic others, int? selfId}) {
    return CallbackQueryEvent(update);
  }
}

class CallbackQueryEvent extends Event {
  List<int>? data;
  int? queryId;
  int? senderId;
  int? msgId;

  CallbackQueryEvent(super.originalUpdate);

  Future<void> answer({String? message, bool alert = false}) async {
    // Answer callback query using client
  }

  Future<void> edit(String text) async {
    // Edit the message associated with this callback
  }
}
