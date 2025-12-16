import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'server_service.dart';

class AuthResult {
  final String token;
  final UserProfile user;

  AuthResult({required this.token, required this.user});
}

class UserSummary {
  final int id;
  final String username;
  final String? firstName;
  final String? lastName;
  final String? avatarUrl;

  UserSummary({
    required this.id,
    required this.username,
    this.firstName,
    this.lastName,
    this.avatarUrl,
  });
}

class ChatSummary {
  final int peerId;
  final String peerUsername;
  final String lastMessage;
  final String lastTimestamp;

  ChatSummary({
    required this.peerId,
    required this.peerUsername,
    required this.lastMessage,
    required this.lastTimestamp,
  });
}

class UserProfile {
  final int id;
  final String username;
  final String? firstName;
  final String? lastName;
  final String? avatarUrl;

  const UserProfile({
    required this.id,
    required this.username,
    this.firstName,
    this.lastName,
    this.avatarUrl,
  });

  String get displayName {
    final parts = <String>[];
    if (firstName != null && firstName!.isNotEmpty) parts.add(firstName!);
    if (lastName != null && lastName!.isNotEmpty) parts.add(lastName!);
    if (parts.isEmpty) return username;
    return parts.join(' ');
  }

  String get atUsername => '@$username';

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as int,
      username: json['username'] as String,
      firstName: json['firstName'] as String?,
      lastName: json['lastName'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }

  UserProfile copyWith({
    String? firstName,
    String? lastName,
    String? avatarUrl,
  }) {
    return UserProfile(
      id: id,
      username: username,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }
}

class ApiService {
  bool get _isTestMode {
    final server = ServerService().selectedServer;
    return server?.isTestMode ?? false;
  }

  String get baseUrl {
    final server = ServerService().selectedServer;
    return server?.baseUrl ?? 'http://5.83.140.100:3000';
  }

  // Тестовые данные для офлайн режима
  static final Map<String, UserProfile> _testUsers = {};
  static final Map<int, List<Map<String, dynamic>>> _testMessages = {};
  static final Set<int> _openedChats = {}; // Отслеживаем открытые чаты
  static int _nextUserId = 1;

  Future<AuthResult> register(String username, String password) async {
    if (_isTestMode) {
      // Имитация задержки сети
      await Future.delayed(const Duration(milliseconds: 500));
      
      // В тестовом режиме просто создаем пользователя
      final user = UserProfile(
        id: _nextUserId++,
        username: username,
        firstName: null,
        lastName: null,
        avatarUrl: null,
      );
      _testUsers[username] = user;
      return AuthResult(token: 'test_token_${user.id}', user: user);
    }

    final url = Uri.parse('$baseUrl/register');
    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );

    if (response.statusCode == 201) {
      // после регистрации залогинимся
      return login(username, password);
    } else {
      throw Exception('Ошибка регистрации: ${response.body}');
    }
  }

  Future<AuthResult> login(String username, String password) async {
    if (_isTestMode) {
      // Имитация задержки сети
      await Future.delayed(const Duration(milliseconds: 500));
      
      // В тестовом режиме создаем пользователя если его нет
      if (!_testUsers.containsKey(username)) {
        final user = UserProfile(
          id: _nextUserId++,
          username: username,
          firstName: null,
          lastName: null,
          avatarUrl: null,
        );
        _testUsers[username] = user;
      }
      final user = _testUsers[username]!;
      return AuthResult(token: 'test_token_${user.id}', user: user);
    }

    final url = Uri.parse('$baseUrl/login');
    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final token = data['token'] as String;
      final userJson = data['user'] as Map<String, dynamic>;
      final user = UserProfile.fromJson(userJson);
      return AuthResult(token: token, user: user);
    } else {
      throw Exception('Ошибка входа: ${response.body}');
    }
  }

  Future<List<UserSummary>> searchUsers(String query) async {
    if (_isTestMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      
      // Возвращаем тестовых пользователей, соответствующих запросу
      query = query.toLowerCase();
      final results = <UserSummary>[];
      
      // Добавляем бота Echo, если запрос подходит
      if (query.isEmpty || 'echo'.contains(query) || 'bot'.contains(query) || 'эхо'.contains(query)) {
        results.add(UserSummary(
          id: -1,
          username: 'Echo Bot',
          firstName: 'Echo',
          lastName: 'Bot',
        ));
      }
      
      // Добавляем обычных пользователей
      results.addAll(
        _testUsers.values
            .where((user) => user.username.toLowerCase().contains(query))
            .map((user) => UserSummary(
                  id: user.id,
                  username: user.username,
                  firstName: user.firstName,
                  lastName: user.lastName,
                  avatarUrl: user.avatarUrl,
                ))
            .toList(),
      );
      
      return results;
    }

    // поддержка ввода @username
    if (query.startsWith('@')) {
      query = query.substring(1);
    }
    
    if (!_isTestMode) {
      final baseUri = Uri.parse(baseUrl);
      final url = Uri(
        scheme: baseUri.scheme,
        host: baseUri.host,
        port: baseUri.port,
        path: '/search',
        queryParameters: {'username': query},
      );
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return list
            .map((e) => UserSummary(
                  id: e['id'] as int,
                  username: e['username'] as String,
                  firstName: e['firstName'] as String?,
                  lastName: e['lastName'] as String?,
                  avatarUrl: e['avatarUrl'] as String?,
                ))
            .toList();
      } else {
        throw Exception('Ошибка поиска: ${response.body}');
      }
    }
    return [];
  }

  Future<List<ChatSummary>> getChats(int userId) async {
    if (_isTestMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      
      // Собираем уникальных собеседников из сообщений
      final peerIds = <int>{};
      final chatMap = <int, Map<String, dynamic>>{};
      
      for (final messages in _testMessages.values) {
        for (final msg in messages) {
          final senderId = msg['sender_id'] as int;
          final receiverId = msg['receiver_id'] as int;
          int peerId;
          
          if (senderId == userId) {
            peerId = receiverId;
          } else if (receiverId == userId) {
            peerId = senderId;
          } else {
            continue;
          }
          
          peerIds.add(peerId);
          final msgTime = msg['timestamp'] as String;
          if (!chatMap.containsKey(peerId) || 
              (chatMap[peerId]!['timestamp'] as String).compareTo(msgTime) < 0) {
            // Специальная обработка для Echo Bot
            String peerUsername;
            if (peerId == -1) {
              peerUsername = 'Echo Bot';
            } else {
              final peerUser = _testUsers.values.firstWhere(
                (u) => u.id == peerId,
                orElse: () => UserProfile(id: peerId, username: 'user$peerId'),
              );
              peerUsername = peerUser.username;
            }
            chatMap[peerId] = {
              'peerId': peerId,
              'peerUsername': peerUsername,
              'message': msg['message'] as String,
              'timestamp': msgTime,
            };
          }
        }
      }
      
      // Добавляем открытые чаты без сообщений
      for (final peerId in _openedChats) {
        if (!chatMap.containsKey(peerId)) {
          String peerUsername;
          if (peerId == -1) {
            peerUsername = 'Echo Bot';
          } else {
            final peerUser = _testUsers.values.firstWhere(
              (u) => u.id == peerId,
              orElse: () => UserProfile(id: peerId, username: 'user$peerId'),
            );
            peerUsername = peerUser.username;
          }
          chatMap[peerId] = {
            'peerId': peerId,
            'peerUsername': peerUsername,
            'message': 'Нет сообщений',
            'timestamp': DateTime.now().toIso8601String(),
          };
        }
      }
      
      return chatMap.values.map((e) => ChatSummary(
        peerId: e['peerId'] as int,
        peerUsername: e['peerUsername'] as String,
        lastMessage: e['message'] as String,
        lastTimestamp: e['timestamp'] as String,
      )).toList();
    }

    if (!_isTestMode) {
      final baseUri = Uri.parse(baseUrl);
      final url = Uri(
        scheme: baseUri.scheme,
        host: baseUri.host,
        port: baseUri.port,
        path: '/chats',
        queryParameters: {'userId': userId.toString()},
      );
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return list
            .map((e) => ChatSummary(
                  peerId: e['peerId'] as int,
                  peerUsername: e['peerUsername'] as String,
                  lastMessage: e['lastMessage'] as String,
                  lastTimestamp: e['lastTimestamp'] as String,
                ))
            .toList();
      } else {
        throw Exception('Ошибка получения чатов: ${response.body}');
      }
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getMessages({
    required int userId,
    required int peerId,
    int limit = 50,
    int offset = 0,
  }) async {
    if (_isTestMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      
      // Получаем сообщения между двумя пользователями
      final chatKey = userId < peerId ? '$userId-$peerId' : '$peerId-$userId';
      final messages = _testMessages[chatKey.hashCode] ?? [];
      
      // Возвращаем в обратном порядке (самые новые первые)
      final sorted = List<Map<String, dynamic>>.from(messages);
      sorted.sort((a, b) => 
        (b['timestamp'] as String).compareTo(a['timestamp'] as String));
      
      return sorted.skip(offset).take(limit).toList();
    }

    final baseUri = Uri.parse(baseUrl);
    final url = Uri(
      scheme: baseUri.scheme,
      host: baseUri.host,
      port: baseUri.port,
      path: '/messages',
      queryParameters: {
        'userId': userId.toString(),
        'peerId': peerId.toString(),
        'limit': limit.toString(),
        'offset': offset.toString(),
      },
    );
    final response = await http.get(url);

    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } else {
      throw Exception('Ошибка истории сообщений: ${response.body}');
    }
  }

  Future<UserProfile> getProfile(int userId) async {
    if (_isTestMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      
      final user = _testUsers.values.firstWhere(
        (u) => u.id == userId,
        orElse: () => UserProfile(id: userId, username: 'user$userId'),
      );
      return user;
    }

    final url = Uri.parse('$baseUrl/profile/$userId');
    final response = await http.get(url);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return UserProfile.fromJson(data);
    } else {
      throw Exception('Ошибка профиля: ${response.body}');
    }
  }

  Future<UserProfile> updateProfile(UserProfile profile) async {
    if (_isTestMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      
      // Обновляем профиль в тестовых данных
      final user = _testUsers.values.firstWhere(
        (u) => u.id == profile.id,
        orElse: () => profile,
      );
      final updatedUser = user.copyWith(
        firstName: profile.firstName,
        lastName: profile.lastName,
        avatarUrl: profile.avatarUrl,
      );
      _testUsers[updatedUser.username] = updatedUser;
      return updatedUser;
    }

    final url = Uri.parse('$baseUrl/profile/${profile.id}');
    final response = await http.put(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'firstName': profile.firstName,
        'lastName': profile.lastName,
        'avatarUrl': profile.avatarUrl,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return UserProfile.fromJson(data);
    } else {
      throw Exception('Ошибка обновления профиля: ${response.body}');
    }
  }

  // Метод для добавления тестового сообщения (используется WsService в тестовом режиме)
  static void addTestMessage({
    required int senderId,
    required int receiverId,
    required String text,
    required String timestamp,
  }) {
    final chatKey = senderId < receiverId 
        ? '$senderId-$receiverId' 
        : '$receiverId-$senderId';
    final key = chatKey.hashCode;
    
    if (!_testMessages.containsKey(key)) {
      _testMessages[key] = [];
    }
    
    _testMessages[key]!.add({
      'id': _testMessages[key]!.length + 1,
      'sender_id': senderId,
      'receiver_id': receiverId,
      'message': text,
      'timestamp': timestamp,
    });
  }

  // Метод для отметки открытого чата (чтобы он появился в списке даже без сообщений)
  static void markChatOpened(int userId, int peerId) {
    // Добавляем peerId в список открытых чатов для текущего пользователя
    // В тестовом режиме просто добавляем peerId в множество
    _openedChats.add(peerId);
  }
}
