import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class ServerConfig {
  final String name;
  final String host;
  final int port;
  final bool isDefault;
  final bool isTestMode;

  ServerConfig({
    required this.name,
    required this.host,
    required this.port,
    this.isDefault = false,
    this.isTestMode = false,
  });

  String get baseUrl => isTestMode ? 'test://local' : 'http://$host:$port';
  String get wsUrl => isTestMode ? 'ws://test://local' : 'ws://$host:$port';

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'host': host,
      'port': port,
      'isDefault': isDefault,
      'isTestMode': isTestMode,
    };
  }

  factory ServerConfig.fromJson(Map<String, dynamic> json) {
    return ServerConfig(
      name: json['name'] as String,
      host: json['host'] as String,
      port: json['port'] as int,
      isDefault: json['isDefault'] as bool? ?? false,
      isTestMode: json['isTestMode'] as bool? ?? false,
    );
  }

  @override
  String toString() => '$name ($host:$port)';
}

class ServerService {
  static const String _serversKey = 'saved_servers';
  static const String _selectedServerKey = 'selected_server';
  
  static final ServerService _instance = ServerService._internal();
  factory ServerService() => _instance;
  ServerService._internal();

  ServerConfig? _selectedServer;
  List<ServerConfig> _servers = [];

  ServerConfig? get selectedServer => _selectedServer;

  // Инициализация с дефолтным сервером
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    
    // Загружаем список серверов
    final serversJson = prefs.getStringList(_serversKey);
    if (serversJson != null && serversJson.isNotEmpty) {
      _servers = serversJson
          .map((json) => ServerConfig.fromJson(jsonDecode(json)))
          .toList();
    } else {
      // Создаем дефолтные серверы: ElixGram и тестовый
      final defaultServer = ServerConfig(
        name: 'ElixGram',
        host: '5.83.140.100',
        port: 3000,
        isDefault: true,
      );
      _servers = [defaultServer];
    }

    // Всегда добавляем дефолтный сервер, если его нет
    if (!_servers.any((s) => s.isDefault)) {
      final defaultServer = ServerConfig(
        name: 'ElixGram',
        host: '5.83.140.100',
        port: 3000,
        isDefault: true,
      );
      _servers.insert(0, defaultServer); // Добавляем в начало
      await _saveServers();
    }

    // Всегда добавляем тестовый сервер, если его нет
    final testServer = ServerConfig(
      name: 'Test (no backend)',
      host: 'localhost',
      port: 0,
      isDefault: false,
      isTestMode: true,
    );
    if (!_servers.any((s) => s.isTestMode)) {
      _servers.add(testServer); // Добавляем в конец
      await _saveServers();
    }

    // Загружаем выбранный сервер
    final selectedJson = prefs.getString(_selectedServerKey);
    if (selectedJson != null) {
      try {
        final serverJson = jsonDecode(selectedJson);
        final serverName = serverJson['name'] as String;
        final server = _servers.firstWhere(
          (s) => s.name == serverName,
          orElse: () => _servers.first,
        );
        _selectedServer = server;
      } catch (_) {
        _selectedServer = _servers.first;
      }
    } else {
      _selectedServer = _servers.first;
    }
  }

  Future<List<ServerConfig>> getServers() async {
    if (_servers.isEmpty) {
      await initialize();
    }
    // Сортируем серверы: сначала все обычные, потом тестовый сервер
    final sorted = List<ServerConfig>.from(_servers);
    sorted.sort((a, b) {
      // Тестовый сервер всегда в конце
      if (a.isTestMode && !b.isTestMode) return 1;
      if (!a.isTestMode && b.isTestMode) return -1;
      // Остальные серверы сохраняют порядок
      return 0;
    });
    return List.unmodifiable(sorted);
  }

  Future<void> selectServer(ServerConfig server) async {
    _selectedServer = server;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _selectedServerKey,
      jsonEncode({'name': server.name}),
    );
  }

  Future<void> addServer(ServerConfig server) async {
    // Проверяем, что сервер с таким именем не существует
    if (_servers.any((s) => s.name == server.name)) {
      throw Exception('Сервер с именем "${server.name}" уже существует');
    }

    _servers.add(server);
    await _saveServers();
  }

  Future<void> removeServer(ServerConfig server) async {
    if (server.isDefault) {
      throw Exception('Нельзя удалить сервер по умолчанию');
    }
    if (server.isTestMode) {
      throw Exception('Нельзя удалить тестовый сервер');
    }
    _servers.removeWhere((s) => s.name == server.name);
    
    // Если удалили выбранный сервер, выбираем первый
    if (_selectedServer?.name == server.name) {
      _selectedServer = _servers.isNotEmpty ? _servers.first : null;
      if (_selectedServer != null) {
        await selectServer(_selectedServer!);
      }
    }
    
    await _saveServers();
  }

  Future<void> _saveServers() async {
    final prefs = await SharedPreferences.getInstance();
    final serversJson = _servers
        .map((server) => jsonEncode(server.toJson()))
        .toList();
    await prefs.setStringList(_serversKey, serversJson);
  }
}

