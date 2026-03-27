// Tracks the state of a pending MTProto request.
//
// This is a Dart port of Telethon's RequestState.
import 'dart:async';
import 'dart:typed_data';

import '../tl/tl_object.dart';

/// Holds all information about a request that has been queued or sent
/// but not yet resolved.
///
/// The [future] completer is used to deliver the result (or error) back
/// to the caller of [MTProtoSender.send].
class RequestState {
  /// The container message ID, if this request was packed into a container.
  int? containerId;

  /// The message ID assigned to this request when it was sent.
  int msgId;

  /// The original TL request object.
  final TLRequest request;

  /// The serialized bytes of the request.
  final Uint8List data;

  /// A completer that will be completed with the response or an error.
  final Completer<TLObject> future;

  /// An optional preceding request that this one depends on.
  /// Used with InvokeAfterMsg to enforce ordering.
  final RequestState? after;

  RequestState(this.request, {this.after})
      : msgId = 0,
        data = request.toBytes(),
        future = Completer<TLObject>();
}
