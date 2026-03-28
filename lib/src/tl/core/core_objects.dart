import 'dart:typed_data';
import 'package:archive/archive.dart';
import '../../extensions/binary_reader.dart';
import '../../extensions/binary_writer.dart';
import '../tl_object.dart';

// TLMessage
class TLMessage extends TLObject {
  static const int sizeOverhead = 12;

  int msgId;
  int seqNo;
  TLObject obj;

  TLMessage(this.msgId, this.seqNo, this.obj);

  @override
  int get constructorId => 0;
  @override
  int get subclassOfId => 0;

  @override
  Uint8List toBytes() {
    final writer = BinaryWriter();
    writer.writeLong(msgId);
    writer.writeInt(seqNo);
    final body = obj.toBytes();
    writer.writeInt(body.length);
    writer.write(body);
    return writer.toBytes();
  }

  @override
  Map<String, dynamic> toDict() => {
    '_': 'TLMessage',
    'msg_id': msgId,
    'seq_no': seqNo,
    'obj': obj.toDict(),
  };
}

// RpcResult
class RpcResult extends TLObject {
  static const int constructorIdValue = 0xf35c6d01;

  int reqMsgId;
  Uint8List body;
  TLObject? error;

  RpcResult(this.reqMsgId, this.body, this.error);

  @override
  int get constructorId => constructorIdValue;
  @override
  int get subclassOfId => 0;

  static RpcResult fromReader(BinaryReader reader) {
    final reqMsgId = reader.readLong();
    final innerCode = reader.readInt(signed: false);

    if (innerCode == 0x2144ca19) {
      // RpcError
      final errorCode = reader.readInt();
      final errorMessage = reader.tgReadString();
      return RpcResult(
        reqMsgId,
        Uint8List(0),
        RpcErrorObj(errorCode, errorMessage),
      );
    }

    if (innerCode == GzipPacked.constructorIdValue) {
      final packed = GzipPacked.fromReader(reader);
      return RpcResult(reqMsgId, packed.data, null);
    }

    // Regular result - need to go back 4 bytes (constructor was already read)
    reader.seek(-4);
    final remaining = reader.read(-1);
    return RpcResult(reqMsgId, Uint8List.fromList(remaining), null);
  }

  @override
  Uint8List toBytes() {
    final writer = BinaryWriter();
    writer.writeInt(constructorIdValue, signed: false);
    writer.writeLong(reqMsgId);
    writer.write(body);
    return writer.toBytes();
  }

  @override
  Map<String, dynamic> toDict() => {'_': 'RpcResult', 'req_msg_id': reqMsgId};
}

class RpcErrorObj extends TLObject {
  final int errorCode;
  final String errorMessage;

  RpcErrorObj(this.errorCode, this.errorMessage);

  @override
  int get constructorId => 0x2144ca19;
  @override
  int get subclassOfId => 0;
  @override
  Uint8List toBytes() => Uint8List(0);
  @override
  Map<String, dynamic> toDict() => {
    '_': 'RpcError',
    'error_code': errorCode,
    'error_message': errorMessage,
  };
}

// MessageContainer
class MessageContainer extends TLObject {
  static const int constructorIdValue = 0x73f1f8dc;
  static const int maximumSize = 262144;
  static const int maximumLength = 1024;

  List<TLMessage> messages;

  MessageContainer(this.messages);

  @override
  int get constructorId => constructorIdValue;
  @override
  int get subclassOfId => 0;

  static MessageContainer fromReader(BinaryReader reader) {
    final count = reader.readInt();
    final messages = <TLMessage>[];
    for (var i = 0; i < count; i++) {
      final msgId = reader.readLong();
      final seqNo = reader.readInt();
      reader
          .readInt(); // length — consumed but not used; body follows immediately
      final obj = reader.tgReadObject();
      messages.add(TLMessage(msgId, seqNo, obj));
    }
    return MessageContainer(messages);
  }

  @override
  Uint8List toBytes() {
    final writer = BinaryWriter();
    writer.writeInt(constructorIdValue, signed: false);
    writer.writeInt(messages.length);
    for (final msg in messages) {
      writer.write(msg.toBytes());
    }
    return writer.toBytes();
  }

  @override
  Map<String, dynamic> toDict() => {
    '_': 'MessageContainer',
    'messages': messages.map((m) => m.toDict()).toList(),
  };
}

// GzipPacked
class GzipPacked extends TLObject {
  static const int constructorIdValue = 0x3072cfa1;

  Uint8List data;

  GzipPacked(this.data);

  @override
  int get constructorId => constructorIdValue;
  @override
  int get subclassOfId => 0;

  static GzipPacked fromReader(BinaryReader reader) {
    final packedData = reader.tgReadBytes();
    final decompressed = GZipDecoder().decodeBytes(packedData);
    return GzipPacked(Uint8List.fromList(decompressed));
  }

  static Uint8List gzipIfSmaller(bool contentRelated, Uint8List data) {
    // Only gzip large content-related requests
    if (!contentRelated || data.length < 512) return data;

    final compressed = GZipEncoder().encode(data);
    if (compressed.length + 8 >= data.length) return data;

    final writer = BinaryWriter();
    writer.writeInt(constructorIdValue, signed: false);
    writer.tgWriteBytes(Uint8List.fromList(compressed));
    return writer.toBytes();
  }

  @override
  Uint8List toBytes() {
    final writer = BinaryWriter();
    writer.writeInt(constructorIdValue, signed: false);
    final compressed = GZipEncoder().encode(data);
    writer.tgWriteBytes(Uint8List.fromList(compressed));
    return writer.toBytes();
  }

  @override
  Map<String, dynamic> toDict() => {
    '_': 'GzipPacked',
    'data_length': data.length,
  };
}

// Map of core objects by constructor ID
final Map<int, TLObjectFactory> coreObjects = {
  RpcResult.constructorIdValue: (r) => RpcResult.fromReader(r),
  MessageContainer.constructorIdValue: (r) => MessageContainer.fromReader(r),
  GzipPacked.constructorIdValue: (r) => GzipPacked.fromReader(r),
};
