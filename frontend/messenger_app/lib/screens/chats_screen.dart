import 'dart:async';

import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/ws_service.dart';
import 'chat_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({
    super.key,
    required this.token,
    required this.currentUser,
  });

  final String token;
  final UserProfile currentUser;

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  final ApiService _api = ApiService();
  late WsService _wsService;
  late UserProfile _currentUser;

  final TextEditingController _searchController = TextEditingController();
  List<UserSummary> _searchResults = [];
  bool _searching = false;
  List<ChatSummary> _chats = [];
  bool _loadingChats = true;
  StreamSubscription<Map<String, dynamic>>? _wsSub;

  @override
  void initState() {
    super.initState();
    _currentUser = widget.currentUser;
    _wsService = WsService(token: widget.token, userId: widget.currentUser.id);
    _wsSub = _wsService.messages.listen((data) {
      final receiverId = data['receiverId'] as int?;
      if (receiverId == _currentUser.id) {
        // пришло новое входящее сообщение этому пользователю — обновляем чаты
        _loadChats();
      }
    });
    _loadChats();
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _wsService.dispose();
    super.dispose();
  }

  Future<void> _loadChats() async {
    setState(() {
      _loadingChats = true;
    });

    try {
      final chats = await _api.getChats(_currentUser.id);
      setState(() {
        _chats = chats;
      });
    } catch (_) {
      // можно добавить отображение ошибки
    } finally {
      setState(() {
        _loadingChats = false;
      });
    }
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _searching = true;
    });

    try {
      final results = await _api.searchUsers(query);
      setState(() {
        _searchResults = results
            .where((u) => u.id != _currentUser.id)
            .toList();
      });
    } catch (_) {
      // можно добавить отображение ошибки
    } finally {
      setState(() {
        _searching = false;
      });
    }
  }

  void _openChat(UserSummary user) {
    // Отмечаем чат как открытый, чтобы он появился в списке даже без сообщений
    ApiService.markChatOpened(_currentUser.id, user.id);
    
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          currentUserId: _currentUser.id,
          currentUsername: _currentUser.displayName,
          peer: user,
          wsService: _wsService,
        ),
      ),
    ).then((_) {
      // после закрытия чата обновляем список диалогов, чтобы новый чат появился
      _loadChats();
      // Очищаем поле поиска и результаты
      setState(() {
        _searchController.clear();
        _searchResults.clear();
      });
    });
  }

  void _openChatFromSummary(ChatSummary chat) {
    _openChat(UserSummary(id: chat.peerId, username: chat.peerUsername));
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: const Color(0xFF0088CC).withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.chat_bubble_outline,
                  size: 80,
                  color: const Color(0xFF0088CC).withOpacity(0.6),
                ),
              ),
              const SizedBox(height: 32),
              Text(
                'Нет чатов',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Начните новый диалог,\nнайдя пользователя через поиск',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey.shade600,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChatCard(ChatSummary chat) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => _openChatFromSummary(chat),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Аватар с градиентом
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFF0088CC),
                        const Color(0xFF0088CC).withOpacity(0.7),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0088CC).withOpacity(0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      chat.peerUsername.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                // Информация о чате
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              chat.peerUsername,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1A1A1A),
                                letterSpacing: 0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.chevron_right,
                            color: Colors.grey.shade400,
                            size: 18,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        chat.lastMessage,
                        style: TextStyle(
                          fontSize: 14.5,
                          color: Colors.grey.shade600,
                          height: 1.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerTile({
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: color, size: 24),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: Icon(Icons.chevron_right, color: Colors.grey.shade400),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: Drawer(
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF0088CC),
                const Color(0xFF0088CC).withOpacity(0.9),
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                // Заголовок с профилем
                Container(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: Colors.white.withOpacity(0.3),
                        child: CircleAvatar(
                          radius: 28,
                          backgroundColor: Colors.white,
                          child: Text(
                            _currentUser.displayName.isNotEmpty
                                ? _currentUser.displayName[0].toUpperCase()
                                : _currentUser.username[0].toUpperCase(),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0088CC),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _currentUser.displayName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _currentUser.atUsername,
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.9),
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Меню
                Expanded(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(20),
                        topRight: Radius.circular(20),
                      ),
                    ),
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      children: [
                        _buildDrawerTile(
                          icon: Icons.person_outline,
                          title: 'Профиль',
                          color: const Color(0xFF0088CC),
                          onTap: () async {
                            // Не закрываем drawer, просто переходим
                            final updated = await Navigator.of(context).push<UserProfile>(
                              MaterialPageRoute(
                                builder: (_) => ProfileScreen(
                                  profile: _currentUser,
                                  api: _api,
                                ),
                              ),
                            );
                            if (updated != null && mounted) {
                              setState(() {
                                _currentUser = updated;
                              });
                            }
                          },
                        ),
                        _buildDrawerTile(
                          icon: Icons.settings,
                          title: 'Настройки',
                          color: Colors.grey.shade700,
                          onTap: () {
                            // Не закрываем drawer, просто переходим
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const SettingsScreen(),
                              ),
                            );
                          },
                        ),
                        _buildDrawerTile(
                          icon: Icons.info_outline,
                          title: 'О приложении',
                          color: Colors.blue.shade600,
                          onTap: () {
                            Navigator.of(context).pop();
                            showDialog(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Row(
                                  children: [
                                    Icon(Icons.telegram, color: Color(0xFF0088CC)),
                                    SizedBox(width: 8),
                                    Text('ElixGram'),
                                  ],
                                ),
                                content: const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Версия: 1.0.0',
                                      style: TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      'Мессенджер на базе Flutter',
                                      style: TextStyle(color: Colors.grey),
                                    ),
                                    SizedBox(height: 16),
                                    Text(
                                      'Разработано для безопасного и быстрого обмена сообщениями.',
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(context).pop(),
                                    child: const Text('Закрыть'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      appBar: AppBar(
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Чаты',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (_chats.isNotEmpty)
              Text(
                '${_chats.length} ${_chats.length == 1 ? 'диалог' : _chats.length < 5 ? 'диалога' : 'диалогов'}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.8),
                ),
              ),
          ],
        ),
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
      body: Column(
        children: [
          // Поиск
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Поиск по @username',
                  hintStyle: TextStyle(color: Colors.grey.shade500),
                  prefixIcon: Icon(Icons.search, color: Colors.grey.shade600),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onChanged: (value) {
                  // Автопоиск при вводе
                  if (value.trim().isEmpty) {
                    setState(() {
                      _searchResults.clear();
                    });
                  } else {
                    _search();
                  }
                },
              ),
            ),
          ),
          if (_searching)
            const LinearProgressIndicator(
              minHeight: 2,
              backgroundColor: Colors.transparent,
            ),
          Expanded(
            child: _searchResults.isNotEmpty
                ? Container(
                    color: Colors.white,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _searchResults.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final user = _searchResults[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Card(
                            elevation: 0,
                            margin: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              leading: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [
                                      const Color(0xFF0088CC),
                                      const Color(0xFF0088CC).withOpacity(0.8),
                                    ],
                                  ),
                                ),
                                child: CircleAvatar(
                                  radius: 28,
                                  backgroundColor: Colors.transparent,
                                  child: Text(
                                    user.username.substring(0, 1).toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              title: Text(
                                (user.firstName != null && user.firstName!.isNotEmpty) ||
                                        (user.lastName != null && user.lastName!.isNotEmpty)
                                    ? '${user.firstName ?? ''} ${user.lastName ?? ''}'.trim()
                                    : user.username,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 16,
                                ),
                              ),
                              subtitle: Text(
                                '@${user.username}',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 14,
                                ),
                              ),
                              trailing: Icon(
                                Icons.arrow_forward_ios,
                                size: 16,
                                color: Colors.grey.shade400,
                              ),
                              onTap: () => _openChat(user),
                            ),
                          ),
                        );
                      },
                    ),
                  )
                : _loadingChats
                    ? const Center(child: CircularProgressIndicator())
                    : _chats.isEmpty
                        ? _buildEmptyState()
                        : Container(
                            color: const Color(0xFFF5F5F5),
                            child: ListView.separated(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              itemCount: _chats.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final chat = _chats[index];
                                return Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  child: _buildChatCard(chat),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
