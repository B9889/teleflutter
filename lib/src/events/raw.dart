import '../tl/tl_object.dart';
import 'event_common.dart';

class Raw extends EventBuilder {
  final List<int>? types;

  Raw({this.types, super.filter});

  @override
  Event? build(TLObject update, {dynamic others, int? selfId}) {
    if (types != null && !types!.contains(update.constructorId)) {
      return null;
    }
    return RawEvent(update);
  }
}

class RawEvent extends Event {
  RawEvent(super.originalUpdate);
}
