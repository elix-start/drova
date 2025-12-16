import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';
import 'server_service.dart';
import 'api_service.dart';

// ID бота Echo для тестового режима
const int echoBotId = -1;
const String echoBotUsername = 'Echo Bot';

class WsService {
  final String token;
  final int userId;

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  final _controller = StreamController<Map<String, dynamic>>.broadcast();
  
  bool _isDisposed = false;
  bool _isConnecting = false;
  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;
  static const int _maxReconnectAttempts = 10;
  static const Duration _initialReconnectDelay = Duration(seconds: 1);

  Stream<Map<String, dynamic>> get messages => _controller.stream;

  WsService({required this.token, required this.userId}) {
    _connect();
  }

  bool get _isTestMode {
    final server = ServerService().selectedServer;
    return server?.isTestMode ?? false;
  }

  void _connect() {
    if (_isDisposed || _isConnecting) return;
    
    _isConnecting = true;
    
    if (_isTestMode) {
      // В тестовом режиме не подключаемся к WebSocket
      _isConnecting = false;
      return;
    }
    
    final server = ServerService().selectedServer;
    final wsUrl = server?.wsUrl ?? 'ws://5.83.140.100:3000';
    final uri = Uri.parse('$wsUrl/?token=$token');
    _channel = WebSocketChannel.connect(uri);

    _subscription?.cancel();
    _subscription = _channel!.stream.listen(
      (event) {
        _isConnecting = false; // Соединение установлено
        try {
          final data = jsonDecode(event as String) as Map<String, dynamic>;
          _controller.add(data);
          // При успешном получении сообщения сбрасываем счетчик переподключений
          _reconnectAttempts = 0;
        } catch (_) {
          // игнорируем некорректные сообщения
        }
      },
      onError: (error) {
        _isConnecting = false;
        if (!_isDisposed) {
          _scheduleReconnect();
        }
      },
      onDone: () {
        _isConnecting = false;
        if (!_isDisposed) {
          _scheduleReconnect();
        }
      },
      cancelOnError: false,
    );
  }

  void _scheduleReconnect() {
    if (_isDisposed || _reconnectAttempts >= _maxReconnectAttempts) {
      return;
    }

    _reconnectTimer?.cancel();
    final delay = Duration(
      milliseconds: (_initialReconnectDelay.inMilliseconds * 
                     (1 << _reconnectAttempts.clamp(0, 6))).clamp(
        _initialReconnectDelay.inMilliseconds,
        60000, // максимум 60 секунд
      ),
    );

    _reconnectTimer = Timer(delay, () {
      if (!_isDisposed) {
        _reconnectAttempts++;
        _connect();
      }
    });
  }

  void sendMessage({required int receiverId, required String text}) {
    if (_isTestMode) {
      // В тестовом режиме добавляем сообщение в тестовые данные
      final timestamp = DateTime.now().toIso8601String();
      ApiService.addTestMessage(
        senderId: userId,
        receiverId: receiverId,
        text: text,
        timestamp: timestamp,
      );
      
      // Имитируем отправку сообщения обратно отправителю
      final messageData = {
        'senderId': userId,
        'receiverId': receiverId,
        'text': text,
        'timestamp': timestamp,
        'status': 'sent',
      };
      _controller.add(messageData);
      
      // Если получатель не бот, отправляем ответ от бота Echo
      if (receiverId != echoBotId && text.trim().isNotEmpty) {
        // Имитируем задержку ответа бота
        Future.delayed(const Duration(milliseconds: 800), () {
          if (!_isDisposed) {
            final botTimestamp = DateTime.now().toIso8601String();
            ApiService.addTestMessage(
              senderId: echoBotId,
              receiverId: userId,
              text: text, // Echo бот отвечает тем же текстом
              timestamp: botTimestamp,
            );
            
            // Отправляем ответ бота
            final botMessageData = {
              'senderId': echoBotId,
              'receiverId': userId,
              'text': text,
              'timestamp': botTimestamp,
            };
            _controller.add(botMessageData);
          }
        });
      }
      return;
    }
    
    if (_channel != null && !_isConnecting) {
      try {
        final payload = jsonEncode({
          'receiverId': receiverId,
          'text': text,
        });
        _channel!.sink.add(payload);
      } catch (e) {
        // Если отправка не удалась, пытаемся переподключиться
        _scheduleReconnect();
      }
    }
  }

  void dispose() {
    _isDisposed = true;
    _reconnectTimer?.cancel();
    _subscription?.cancel();
    _channel?.sink.close();
    _controller.close();
  }
}
