import 'package:logging/logging.dart';
import 'package:teleflutter/teleflutter.dart';

final _log = Logger('teleflutter.example');

void main() async {
  final client = TelegramClient(
    ':memory:',
    12345,
    'your_api_hash_here',
  );

  await client.connect();
  _log.info('Connected: ${client.isConnected}');

  client.on(NewMessage(pattern: r'hello'), (event) {
    _log.info('New message: ${(event as NewMessageEvent).text}');
  });

  await client.disconnect();
}
